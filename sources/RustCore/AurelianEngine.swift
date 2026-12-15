//
//  AurelianEngine.swift
//  iTerm2SharedARC
//
//  Swift FFI wrapper around libaurelian_core.
//  Types: 0 legacy (compiled default), 1 shadow dual-parse, 2 hybrid Metal
//  packed cells, 3 Rust single-mutator cutover (opt-in).
//

import Foundation

@objc
public enum AurelianEngineType: Int {
    case legacy = 0
    case shadow = 1
    case hybridRust = 2
    /// Rust is the only mutator. Legacy VT100Parser/LineBuffer are not fed.
    case cutover = 3

    public static let defaultsKey = "AurelianEngineType"

    public static var current: AurelianEngineType {
        AurelianEngine.currentType()
    }
}

/// Owns the `AurelianEngineOpaque *`. Rust owns the grid buffers.
@objc(AurelianEngine)
public final class AurelianEngine: NSObject {
    private var rawEngine: OpaquePointer?

    /// Host session GUID. Set by VT100ScreenMutableState; used to key sidecar activity.
    @objc public var sessionID: String?

    /// True once the host screen holds content this engine never received: a
    /// restored session, tmux history, injected data, or output parsed before
    /// the engine existed. Its grid then disagrees with the host buffer, so
    /// hybrid display keeps reading the host buffer. Only ever goes false to
    /// true; VT100ScreenMutableState sets it.
    @objc public var missedHostContent = false

    @objc
    public static func currentType() -> AurelianEngineType {
        let advanced = Int(iTermAdvancedSettingsModel.aurelianEngineType())
        if advanced != 0 {
            return AurelianEngineType(rawValue: advanced) ?? .legacy
        }
        let raw = iTermUserDefaults.userDefaults().integer(forKey: AurelianEngineType.defaultsKey)
        return AurelianEngineType(rawValue: raw) ?? .legacy
    }

    @objc
    public static func shouldFeedRust() -> Bool {
        let type = currentType()
        return type == .shadow || type == .hybridRust || type == .cutover
    }

    @objc
    public static func shouldUseRustMetalCells() -> Bool {
        let type = currentType()
        return type == .hybridRust || type == .cutover
    }

    /// Type 3: skip VT100Parser / LineBuffer mutation. Rust is the only mutator.
    @objc
    public static func shouldUseRustAsMutator() -> Bool {
        return currentType() == .cutover
    }

    /// Feed PTY bytes as the sole mutator. Returns true when the caller must
    /// skip `VT100Parser` and schedule a redraw (`setNeedsRedraw`).
    @objc
    public static func ingestAsSoleMutator(_ data: Data, engine: AurelianEngine) -> Bool {
        guard shouldUseRustAsMutator() else {
            return false
        }
        engine.feed(data)
        return true
    }

    @objc
    public init(cols: Int, rows: Int, maxScrollback: Int = 100_000) {
        super.init()
        rawEngine = aurelian_engine_create(UInt32(max(1, cols)),
                                           UInt32(max(1, rows)),
                                           maxScrollback)
        registerBlockCallback()
    }

    deinit {
        if let raw = rawEngine {
            aurelian_engine_destroy(raw)
            rawEngine = nil
        }
    }

    @objc
    public func feed(_ data: Data) {
        guard let raw = rawEngine else { return }
        data.withUnsafeBytes { buffer in
            let ptr = buffer.bindMemory(to: UInt8.self).baseAddress
            aurelian_engine_feed_bytes(raw, ptr, buffer.count)
        }
    }

    /// Enqueue bytes on the SPSC worker without waiting for parse.
    @objc
    public func feedAsync(_ data: Data) {
        guard let raw = rawEngine else { return }
        data.withUnsafeBytes { buffer in
            let ptr = buffer.bindMemory(to: UInt8.self).baseAddress
            aurelian_engine_feed_bytes_async(raw, ptr, buffer.count)
        }
    }

    @objc
    public func flush() {
        guard let raw = rawEngine else { return }
        aurelian_engine_flush(raw)
    }

    /// Visible snapshot copy never takes the ingest mutex.
    @objc
    public var snapshotUsedIngestLock: Bool {
        guard let raw = rawEngine else { return true }
        return aurelian_engine_snapshot_used_ingest_lock(raw)
    }

    @objc
    public func resize(cols: Int, rows: Int) {
        guard let raw = rawEngine else { return }
        aurelian_engine_resize(raw, UInt32(max(1, cols)), UInt32(max(1, rows)))
    }

    /// Zero-copy accessor. `cells_ptr` is valid only until the next mutating call.
    public func withRenderBatch<R>(_ body: (AurelianRenderBatch) -> R) -> R? {
        guard let raw = rawEngine else { return nil }
        let batch = aurelian_engine_get_render_batch(raw)
        let result = body(batch)
        if batch.dirty {
            aurelian_engine_mark_clean(raw, batch.generation)
        }
        return result
    }

    @objc
    public func compactLineDump(includeScrollback: Bool = false) -> String {
        guard let raw = rawEngine else { return "" }
        guard let cstr = aurelian_engine_compact_line_dump(raw, includeScrollback) else {
            return ""
        }
        defer { aurelian_string_free(cstr) }
        return String(cString: cstr)
    }

    @objc
    public var cursorCol: UInt32 {
        var col: UInt32 = 0
        var row: UInt32 = 0
        var visible = false
        cursor(&col, row: &row, visible: &visible)
        return col
    }

    @objc
    public var cursorRow: UInt32 {
        var col: UInt32 = 0
        var row: UInt32 = 0
        var visible = false
        cursor(&col, row: &row, visible: &visible)
        return row
    }

    @objc
    public var showingAltScreen: Bool {
        guard let raw = rawEngine else { return false }
        return aurelian_engine_showing_alt_screen(raw)
    }

    @objc
    public var lastStatus: Int32 {
        guard let raw = rawEngine else { return Int32(AURELIAN_ERR_NULL) }
        return aurelian_engine_last_status(raw)
    }

    public func cursor(_ col: UnsafeMutablePointer<UInt32>,
                       row: UnsafeMutablePointer<UInt32>,
                       visible: UnsafeMutablePointer<Bool>) {
        guard let raw = rawEngine else { return }
        aurelian_engine_cursor(raw, col, row, visible)
    }

    @objc
    public func searchRegex(_ pattern: String, caseSensitive: Bool) -> Int64 {
        guard let raw = rawEngine else { return -1 }
        return pattern.withCString { cstr in
            aurelian_engine_search_regex(raw, cstr, caseSensitive)
        }
    }

    @objc
    public var totalLines: UInt64 {
        guard let raw = rawEngine else { return 0 }
        return aurelian_engine_total_lines(raw)
    }

    /// Copy one logical line (0 = oldest scrollback) into `out`. Thread-safe.
    @objc
    public func copyLine(_ absLine: UInt64, into out: UnsafeMutablePointer<AurelianCell>, capacity: Int) -> Bool {
        guard let raw = rawEngine else { return false }
        return aurelian_engine_copy_line(raw, absLine, out, capacity)
    }

    /// Copy visible grid cells into caller memory. Returns cells written.
    @objc
    public func copyVisibleCells(into out: UnsafeMutablePointer<AurelianCell>, capacity: Int) -> Int {
        guard let raw = rawEngine else { return 0 }
        return Int(aurelian_engine_copy_visible_cells(raw, out, capacity))
    }

    private func registerBlockCallback() {
        guard let raw = rawEngine else { return }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        aurelian_engine_register_block_callback(raw, aurelianBlockTrampoline, ctx)
    }

    fileprivate func publishBlock(_ event: AurelianBlockEvent) {
        let command: String
        if let cstr = event.command_text {
            command = String(cString: cstr)
        } else {
            command = ""
        }
        AurelianTerminalBlockAdapter.record(
            sessionID: sessionID,
            command: command,
            status: event.status,
            exitCode: event.exit_code)
        var info: [String: Any] = [
            "blockID": event.block_id,
            "startRow": event.start_row,
            "endRow": event.end_row,
            "command": command,
            "exitCode": event.exit_code,
            "status": event.status
        ]
        if let sessionID {
            info["sessionID"] = sessionID
        }
        NotificationCenter.default.post(
            name: .aurelianCommandBlockDidUpdate,
            object: self,
            userInfo: info)
    }
}

extension Notification.Name {
    public static let aurelianCommandBlockDidUpdate = Notification.Name("AurelianCommandBlockDidUpdate")
}

private let aurelianBlockTrampoline: @convention(c) (AurelianBlockEvent, UnsafeMutableRawPointer?) -> Void = { event, context in
    guard let context else { return }
    let engine = Unmanaged<AurelianEngine>.fromOpaque(context).takeUnretainedValue()
    engine.publishBlock(event)
}

/// Opt-in dual-dispatch sink. Default off. Never blocks the TaskNotifier thread.
@objc(AurelianShadowSink)
public final class AurelianShadowSink: NSObject {
    private static let queue = DispatchQueue(label: "com.aurelian.rustcore.shadow")
    private static let lock = NSLock()
    private static var engine: AurelianEngine?
    private static var cols: Int32 = 0
    private static var rows: Int32 = 0
    private static var pending = 0
    private static let maxPending = 8

    @objc
    public static func shouldShadow() -> Bool {
        return AurelianEngine.shouldFeedRust()
    }

    @objc
    public static func feed(_ data: Data, cols: Int32, rows: Int32) {
        lock.lock()
        if pending >= maxPending {
            lock.unlock()
            return
        }
        pending += 1
        lock.unlock()
        queue.async {
            defer {
                lock.lock()
                pending -= 1
                lock.unlock()
            }
            if engine == nil {
                engine = AurelianEngine(cols: Int(cols), rows: Int(rows))
                self.cols = cols
                self.rows = rows
            } else if cols != self.cols || rows != self.rows {
                engine?.resize(cols: Int(cols), rows: Int(rows))
                self.cols = cols
                self.rows = rows
            }
            engine?.feed(data)
        }
    }
}
