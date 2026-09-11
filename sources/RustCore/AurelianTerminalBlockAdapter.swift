//
//  AurelianTerminalBlockAdapter.swift
//  iTerm2SharedARC
//
//  OSC 133 command blocks are terminal identity, not agent work records.
//  They surface on the sidecar activity log. They must not create
//  ContextWorkRecords (that would invent runs for `ls`).
//

import Foundation

enum AurelianBlockStatus: UInt8 {
    case prompt = 0
    case running = 1
    case completedSuccess = 2
    case completedFailed = 3
}

enum AurelianTerminalBlockAdapter {
    /// Map an OSC 133 block onto the session activity log.
    /// Returns the activity line that was applied, if any (for tests).
    @discardableResult
    static func record(sessionID: String?,
                       command: String,
                       status: UInt8,
                       exitCode: Int32) -> (tool: String, detail: String, state: String)? {
        guard let sessionID, !sessionID.isEmpty else { return nil }
        guard let kind = AurelianBlockStatus(rawValue: status) else { return nil }
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .prompt:
            return nil
        case .running:
            let detail = trimmed.isEmpty ? "command" : trimmed
            ContextSessionActivityLog.shared.apply(
                sessionID: sessionID,
                status: "working",
                detail: "Bash: \(detail)",
                detailCleared: false)
            return ("Bash", detail, "running")
        case .completedSuccess, .completedFailed:
            ContextSessionActivityLog.shared.apply(
                sessionID: sessionID,
                status: "idle",
                detail: nil,
                detailCleared: true)
            let state = kind == .completedSuccess ? "done" : "failed"
            return ("Bash", trimmed, state)
        }
    }
}
