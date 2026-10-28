//
//  AurelianMetalBridge.swift
//  iTerm2SharedARC
//
//  Packed AurelianCell rows for Metal. Font shaping remains in AppKit (glyph
//  atlas / iTermTextPIU). Visible rows do not convert through screen_char_t.
//  ScreenCharArray conversion is the read adapter for copy/VoiceOver only.
//

import Foundation
import Metal
import AppKit

@objc(AurelianMetalBridge)
public final class AurelianMetalBridge: NSObject {
    /// Read adapter: `AurelianCell` → `ScreenCharArray` for copy/VoiceOver.
    /// Metal visible rows must use `packedCells(forLine:...)` instead.
    @objc
    public static func screenCharArray(forLine line: Int32,
                                       screen: VT100Screen,
                                       width: Int32) -> ScreenCharArray? {
        guard let data = packedCells(forLine: line, screen: screen, width: width) else {
            return nil
        }
        return data.withUnsafeBytes { raw in
            guard let ptr = raw.baseAddress?.assumingMemoryBound(to: AurelianCell.self) else {
                return nil
            }
            return AurelianScreenCharArrayFromCells(ptr, Int32(raw.count / MemoryLayout<AurelianCell>.stride))
        }
    }

    /// Map a host display line to a Rust absolute grid line (0 = oldest).
    /// Type 2: host scrollback stays on LineBuffer (`nil` here).
    /// Type 3 / cutover: host scrollback is 0, so display line 0 is the *live*
    /// viewport top (`totalLines - rows`), not oldest history.
    public static func absoluteGridLine(displayLine: Int,
                                        hostScrollbackLines: Int,
                                        engineTotalLines: UInt64,
                                        engineRows: UInt64,
                                        showingAltScreen: Bool,
                                        serveAllLinesFromRust: Bool) -> UInt64? {
        if !serveAllLinesFromRust && displayLine < hostScrollbackLines {
            return nil
        }
        let vis: Int
        if serveAllLinesFromRust {
            vis = displayLine
        } else {
            vis = displayLine - hostScrollbackLines
        }
        if vis < 0 {
            return nil
        }
        if showingAltScreen {
            return UInt64(vis)
        }
        let rows = max(engineRows, 1)
        if engineTotalLines >= rows {
            return engineTotalLines - rows + UInt64(vis)
        }
        return UInt64(vis)
    }

    /// Packed 16-byte cells for a display line. Nil → use LineBuffer.
    /// Type 2: visible rows only. Type 3: live viewport from Rust SoT.
    @objc
    public static func packedCells(forLine line: Int32,
                                   screen: VT100Screen,
                                   width: Int32) -> Data? {
        guard AurelianEngine.shouldUseRustMetalCells() else {
            return nil
        }
        guard let engine = screen.mutableState.aurelianEngine else {
            return nil
        }
        // Hybrid only: a grid that missed content the host shows (a restored
        // session, tmux history) would draw a different screen from the host
        // buffer and cursor, and every resize would flash between the two.
        // Cutover has no host buffer to fall back on.
        if engine.missedHostContent && !AurelianEngine.shouldUseRustAsMutator() {
            return nil
        }
        let scrollback = Int(screen.numberOfScrollbackLines())
        let cutover = AurelianEngine.shouldUseRustAsMutator()
        guard let abs = absoluteGridLine(displayLine: Int(line),
                                         hostScrollbackLines: scrollback,
                                         engineTotalLines: engine.totalLines,
                                         engineRows: UInt64(max(screen.height(), 1)),
                                         showingAltScreen: engine.showingAltScreen,
                                         serveAllLinesFromRust: cutover) else {
            return nil
        }
        let cols = max(Int(width), 1)
        var data = Data(count: cols * MemoryLayout<AurelianCell>.stride)
        let ok = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ptr = raw.baseAddress?.assumingMemoryBound(to: AurelianCell.self) else {
                return false
            }
            return engine.copyLine(abs, into: ptr, capacity: cols)
        }
        return ok ? data : nil
    }

    @objc
    public static func shouldComposite(textView: NSView?) -> Bool {
        guard let textView else {
            return false
        }
        if textView.window == nil {
            return false
        }
        if textView.isHiddenOrHasHiddenAncestor {
            return false
        }
        if textView.visibleRect.width < 1 || textView.visibleRect.height < 1 {
            return false
        }
        return true
    }

    /// Copy the visible Rust grid into a shared MTLBuffer. Returns cells written.
    @objc
    public static func fillMetalBuffer(_ buffer: MTLBuffer, from engine: AurelianEngine) -> Int {
        let stride = MemoryLayout<AurelianCell>.stride
        guard stride > 0 else { return 0 }
        let cap = buffer.length / stride
        guard cap > 0 else { return 0 }
        let ptr = buffer.contents().assumingMemoryBound(to: AurelianCell.self)
        let n = engine.copyVisibleCells(into: ptr, capacity: cap)
        _ = engine.snapshotUsedIngestLock
        return n
    }
}
