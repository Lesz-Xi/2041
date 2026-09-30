import XCTest
@testable import iTerm2SharedARC

final class RustCoreParityTests: XCTestCase {
    private var session = FakeSession()

    private func makeScreen(width: Int32, height: Int32) -> VT100Screen {
        let screen = VT100Screen()
        session.screen = screen
        screen.delegate = session
        screen.performBlock(joinedThreads: { _, mutableState, _ in
            mutableState.terminalEnabled = true
            mutableState.terminal?.termType = "xterm"
            screen.destructivelySetScreenWidth(width, height: height, mutableState: mutableState)
        })
        return screen
    }

    private func feedLegacy(_ screen: VT100Screen, _ bytes: [UInt8]) {
        // Parity compares completed parser/terminal transitions, not executor scheduling.
        // Joining pauses the executor; it does not guarantee its token queue is drained.
        screen.performBlock(joinedThreads: { terminal, _, _ in
            guard let terminal = terminal else { return XCTFail("Missing fixture terminal") }
            let parser = VT100Parser()
            parser.encoding = terminal.encoding
            bytes.withUnsafeBufferPointer { buffer in
                parser.putStreamData(buffer.baseAddress, length: Int32(buffer.count))
            }
            var vector = CVector()
            CVectorCreate(&vector, 16)
            defer {
                CVectorReleaseObjects(&vector)
                CVectorDestroy(&vector)
            }
            _ = parser.addParsedTokens(to: &vector)
            for index in 0..<CVectorCount(&vector) {
                guard let token = CVectorGetObject(&vector, index) as? VT100Token else {
                    return XCTFail("Unexpected parser fixture token")
                }
                terminal.execute(token)
            }
        })
    }

    private func feedBoth(width: Int32, height: Int32, bytes: [UInt8]) -> (legacy: String, rust: String, rustCursor: (UInt32, UInt32)) {
        let screen = makeScreen(width: width, height: height)
        feedLegacy(screen, bytes)
        let legacy = screen.compactLineDump() ?? ""

        // Legacy clamps the viewport to its minimum dimensions; compare equal grids.
        let rust = AurelianEngine(cols: Int(screen.width()), rows: Int(screen.height()), maxScrollback: 10_000)
        rust.feed(Data(bytes))
        var col: UInt32 = 0
        var row: UInt32 = 0
        var visible = false
        rust.cursor(&col, row: &row, visible: &visible)
        return (legacy, rust.compactLineDump(), (col, row))
    }

    func testParityFeedCompletesWithoutAsyncExecutorDrain() {
        let screen = makeScreen(width: 4, height: 2)
        let unpauser = TokenExecutor.globalPause()
        defer { unpauser.unpause() }
        feedLegacy(screen, Array("Hi".utf8))
        XCTAssertEqual(screen.compactLineDump(), "Hi..\n....")
    }

    func testAsciiWrapMatchesLegacy() {
        let bytes = Array("abcdefgh\r\nijkl\r\n".utf8)
        let result = feedBoth(width: 5, height: 4, bytes: bytes)
        XCTAssertEqual(result.legacy, result.rust)
        XCTAssertEqual(result.legacy, "abcde\nfgh..\nijkl.\n.....")
    }

    func testCRLFAndBackspace() {
        let bytes = Array("abc\u{08}\u{08}XY\r\n".utf8)
        let result = feedBoth(width: 8, height: 2, bytes: bytes)
        XCTAssertEqual(result.legacy, result.rust)
    }

    func testCUPAndErase() {
        let bytes = Array("abcd\u{1b}[1;1H\u{1b}[K".utf8)
        let result = feedBoth(width: 4, height: 1, bytes: bytes)
        XCTAssertEqual(result.legacy, result.rust)
    }

    func testSGRDoesNotChangeCompactDump() {
        let bytes = Array("\u{1b}[1;31mHi\u{1b}[0m".utf8)
        let result = feedBoth(width: 4, height: 1, bytes: bytes)
        XCTAssertEqual(result.legacy, result.rust)
        XCTAssertEqual(result.rust, "Hi..\n....")
    }

    func testAltScreenRoundTrip() {
        var bytes = Array("abcd".utf8)
        bytes += Array("\u{1b}[?1049hXYZ".utf8)
        let screen = makeScreen(width: 4, height: 2)
        feedLegacy(screen, bytes)
        let rust = AurelianEngine(cols: 4, rows: 2)
        rust.feed(Data(bytes))
        XCTAssertTrue(rust.showingAltScreen)
        XCTAssertEqual(screen.compactLineDump(), rust.compactLineDump())

        let exit = Array("\u{1b}[?1049l".utf8)
        feedLegacy(screen, exit)
        rust.feed(Data(exit))
        XCTAssertFalse(rust.showingAltScreen)
        XCTAssertEqual(screen.compactLineDump(), rust.compactLineDump())
    }

    func testPartialCSIAcrossFeeds() {
        let rust = AurelianEngine(cols: 4, rows: 1)
        rust.feed(Data([0x1b, 0x5b])) // ESC [
        rust.feed(Data("2CHi".utf8))
        XCTAssertEqual(rust.compactLineDump(), "..Hi")
    }

    func testSearchRegex() {
        let rust = AurelianEngine(cols: 10, rows: 3)
        rust.feed(Data("hello\r\nworld\r\n".utf8))
        XCTAssertEqual(rust.searchRegex("wor", caseSensitive: true), 1)
    }

    func testOSC133DoesNotCrash() {
        let rust = AurelianEngine(cols: 20, rows: 4)
        let seq = "\u{1b}]133;A\u{07}\u{1b}]133;B\u{07}ls\u{1b}]133;C\u{07}out\u{1b}]133;D;0\u{07}"
        rust.feed(Data(seq.utf8))
        XCTAssertEqual(rust.lastStatus, 0)
    }

    func testCompiledDefaultEngineTypeIsLegacy() {
        XCTAssertEqual(AurelianEngineType.legacy.rawValue, 0)
        XCTAssertEqual(AurelianEngineType.cutover.rawValue, 3)
        XCTAssertFalse(AurelianEngine.shouldUseRustAsMutator() && iTermAdvancedSettingsModel.aurelianEngineType() == 0)
    }

    func testRustFeedMutatesCopyLine() {
        let rust = AurelianEngine(cols: 8, rows: 2, maxScrollback: 100)
        rust.feed(Data("Hello\r\n".utf8))
        var cells = [AurelianCell](repeating: AurelianCell(codepoint: 0, fg_color: 0, bg_color: 0, flags: 0, width: 1, reserved: 0), count: 8)
        XCTAssertTrue(cells.withUnsafeMutableBufferPointer { rust.copyLine(0, into: $0.baseAddress!, capacity: 8) })
        XCTAssertEqual(cells[0].codepoint, UInt32(UnicodeScalar("H").value))
        XCTAssertEqual(cells[4].codepoint, UInt32(UnicodeScalar("o").value))
        XCTAssertEqual(rust.lastStatus, 0)
    }

    func testVisibleSnapshotDoesNotTakeIngestLock() {
        let rust = AurelianEngine(cols: 8, rows: 2)
        rust.feed(Data("Ab\r\n".utf8))
        var cells = [AurelianCell](repeating: AurelianCell(codepoint: 0, fg_color: 0, bg_color: 0, flags: 0, width: 1, reserved: 0), count: 16)
        let n = cells.withUnsafeMutableBufferPointer { rust.copyVisibleCells(into: $0.baseAddress!, capacity: 16) }
        XCTAssertEqual(n, 16)
        XCTAssertFalse(rust.snapshotUsedIngestLock)
    }

    func testCutoverDisplayLineZeroMapsToLiveViewportNotOldestHistory() {
        let height: UInt64 = 4
        let scrolled: UInt64 = 6
        let liveTop = AurelianMetalBridge.absoluteGridLine(displayLine: 0,
                                                           hostScrollbackLines: 0,
                                                           engineTotalLines: height + scrolled,
                                                           engineRows: height,
                                                           showingAltScreen: false,
                                                           serveAllLinesFromRust: true)
        XCTAssertEqual(liveTop, scrolled)
        let liveBottom = AurelianMetalBridge.absoluteGridLine(displayLine: 3,
                                                              hostScrollbackLines: 0,
                                                              engineTotalLines: height + scrolled,
                                                              engineRows: height,
                                                              showingAltScreen: false,
                                                              serveAllLinesFromRust: true)
        XCTAssertEqual(liveBottom, scrolled + 3)

        let engine = AurelianEngine(cols: 4, rows: 2, maxScrollback: 100)
        engine.feed(Data("AAAA\r\nBBBB\r\nCCCC\r\nDDDD".utf8))
        XCTAssertGreaterThan(engine.totalLines, 2)
        let abs = AurelianMetalBridge.absoluteGridLine(displayLine: 0,
                                                       hostScrollbackLines: 0,
                                                       engineTotalLines: engine.totalLines,
                                                       engineRows: 2,
                                                       showingAltScreen: false,
                                                       serveAllLinesFromRust: true)!
        XCTAssertNotEqual(abs, 0)
        var live = [AurelianCell](repeating: AurelianCell(codepoint: 0, fg_color: 0, bg_color: 0, flags: 0, width: 1, reserved: 0), count: 4)
        var oldest = live
        XCTAssertTrue(live.withUnsafeMutableBufferPointer { engine.copyLine(abs, into: $0.baseAddress!, capacity: 4) })
        XCTAssertTrue(oldest.withUnsafeMutableBufferPointer { engine.copyLine(0, into: $0.baseAddress!, capacity: 4) })
        XCTAssertEqual(oldest[0].codepoint, UInt32(UnicodeScalar("A").value))
        XCTAssertEqual(live[0].codepoint, UInt32(UnicodeScalar("C").value))
        XCTAssertNil(AurelianMetalBridge.absoluteGridLine(displayLine: 0,
                                                          hostScrollbackLines: 5,
                                                          engineTotalLines: engine.totalLines,
                                                          engineRows: 2,
                                                          showingAltScreen: false,
                                                          serveAllLinesFromRust: false))
    }

    func testCutoverIngestSkipsLegacyParserAndRequestsRedraw() {
        let previous = iTermAdvancedSettingsModel.aurelianEngineType()
        defer { iTermAdvancedSettingsModel.setAurelianEngineType(previous) }

        iTermAdvancedSettingsModel.setAurelianEngineType(0)
        let engine = AurelianEngine(cols: 8, rows: 2, maxScrollback: 100)
        XCTAssertFalse(AurelianEngine.ingestAsSoleMutator(Data("nope".utf8), engine: engine),
                       "default 0 must still feed VT100Parser")

        iTermAdvancedSettingsModel.setAurelianEngineType(3)
        XCTAssertTrue(AurelianEngine.shouldUseRustAsMutator())
        let skipLegacy = AurelianEngine.ingestAsSoleMutator(Data("Hi\r\n".utf8), engine: engine)
        XCTAssertTrue(skipLegacy, "cutover ingest must skip VT100Parser")
        XCTAssertTrue(engine.compactLineDump().contains("Hi"))
        XCTAssertEqual(engine.cursorCol, 0)
        XCTAssertEqual(engine.cursorRow, 1)
    }

    func testCutoverCursorComesFromRustSnapshot() {
        let previous = iTermAdvancedSettingsModel.aurelianEngineType()
        defer { iTermAdvancedSettingsModel.setAurelianEngineType(previous) }
        iTermAdvancedSettingsModel.setAurelianEngineType(3)
        let screen = makeScreen(width: 8, height: 2)
        let data = Data("Hi".utf8)
        data.withUnsafeBytes { raw in
            let ptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!).assumingMemoryBound(to: Int8.self)
            screen.mutableState.threadedReadTask(ptr, length: Int32(data.count))
        }
        XCTAssertNotNil(screen.mutableState.aurelianEngine)
        XCTAssertEqual(Int(screen.cursorX()), Int(screen.mutableState.aurelianEngine!.cursorCol) + 1)
        XCTAssertEqual(screen.cursorX(), 3)
        XCTAssertEqual(screen.cursorY(), 1)
    }

    func testGlyphKeysFromPackedCellsSkipScreenChar() {
        var cell = AurelianCell(codepoint: UInt32(UnicodeScalar("Q").value),
                                fg_color: 0,
                                bg_color: 0,
                                flags: 0,
                                width: 1,
                                reserved: 0)
        var keyData = Data(count: MemoryLayout<iTermMetalGlyphKey>.stride)
        let filled = keyData.withUnsafeMutableBytes { raw -> Int32 in
            guard let keys = raw.baseAddress?.assumingMemoryBound(to: iTermMetalGlyphKey.self) else {
                return 0
            }
            return AurelianFillGlyphKeysFromCells(&cell, 1, keys, 1)
        }
        XCTAssertEqual(filled, 1)
        let code: unichar = keyData.withUnsafeBytes { raw in
            raw.baseAddress!.assumingMemoryBound(to: iTermMetalGlyphKey.self).pointee.payload.regular.code
        }
        XCTAssertEqual(code, unichar(UnicodeScalar("Q").value))
    }

    func testPackedCellAttributesClearStaleUnderlineAndAnnotationState() {
        var cells = [
            AurelianCell(codepoint: UInt32(UnicodeScalar("U").value),
                          fg_color: 0,
                          bg_color: 0,
                          flags: 1 << 3,
                          width: 1,
                          reserved: 0),
            AurelianCell(codepoint: UInt32(UnicodeScalar("S").value),
                          fg_color: 0,
                          bg_color: 0,
                          flags: 1 << 4,
                          width: 1,
                          reserved: 0),
            AurelianCell(codepoint: UInt32(UnicodeScalar("B").value),
                          fg_color: 0,
                          bg_color: 0,
                          flags: (1 << 3) | (1 << 4),
                          width: 1,
                          reserved: 0),
        ]
        var attributes = [iTermMetalGlyphAttributes](repeating: iTermMetalGlyphAttributes(), count: 5)
        for index in attributes.indices {
            attributes[index].annotation = true
            attributes[index].hasUnderlineColor = true
            attributes[index].underlineStyle = iTermMetalGlyphAttributesUnderlineSingle
            attributes[index].underlineColor = simd_make_float4(1, 1, 0, 1)
        }

        cells.withUnsafeBufferPointer { cellBuffer in
            attributes.withUnsafeMutableBufferPointer { attributeBuffer in
                guard let cells = cellBuffer.baseAddress,
                      let attributes = attributeBuffer.baseAddress else {
                    XCTFail("Nonempty fixture buffers must have storage")
                    return
                }
                AurelianInitializeMetalGlyphAttributes(cells,
                                                       Int32(cellBuffer.count),
                                                       attributes,
                                                       Int32(attributeBuffer.count))
            }
        }

        XCTAssertEqual(attributes[0].underlineStyle, iTermMetalGlyphAttributesUnderlineSingle)
        XCTAssertEqual(attributes[1].underlineStyle, iTermMetalGlyphAttributesUnderlineStrikethrough)
        XCTAssertEqual(attributes[2].underlineStyle, iTermMetalGlyphAttributesUnderlineStrikethroughAndSingle)
        XCTAssertEqual(attributes[3].underlineStyle, iTermMetalGlyphAttributesUnderlineNone)
        XCTAssertEqual(attributes[4].underlineStyle, iTermMetalGlyphAttributesUnderlineNone)
        for attribute in attributes {
            XCTAssertFalse(attribute.annotation.boolValue)
            XCTAssertFalse(attribute.hasUnderlineColor.boolValue)
            XCTAssert(simd_equal(attribute.underlineColor, simd_make_float4(0, 0, 0, 0)))
        }
    }
}

final class RustCoreFuzzTests: XCTestCase {
    func testMalformedUTF8AndTruncatedCSI() {
        let rust = AurelianEngine(cols: 80, rows: 24)
        var junk = [UInt8](0...255)
        junk.append(contentsOf: [0x1b, 0x5b, 0xff, 0xfe])
        rust.feed(Data(junk))
        XCTAssertEqual(rust.lastStatus, 0)
        _ = rust.compactLineDump()
    }

    func testEightMegabyteBurst() {
        let rust = AurelianEngine(cols: 80, rows: 24, maxScrollback: 10_000)
        let chunk = Data(repeating: 0x79, count: 64 * 1024)
        for _ in 0..<128 {
            rust.feed(chunk)
        }
        XCTAssertEqual(rust.lastStatus, 0)
        XCTAssertFalse(rust.compactLineDump().isEmpty)
    }
}
