//
//  ContextWorkLiveIngest.swift
//  iTerm2SharedARC
//
//  Live producer ingest. Host session/project bind from the session, never
//  from a caller-supplied cwd. Payload is untrusted even after correlation.
//

import Foundation

struct ContextWorkHostBinding: Equatable {
    var sessionID: String
    var directory: String
}

enum ContextWorkLiveLimits {
    static let heartbeatInterval: TimeInterval = 5
    static let staleThreshold: TimeInterval = 15
}

enum ContextWorkLiveIngest {
    static func ingest(jsonData: Data,
                       host: ContextWorkHostBinding,
                       receivedAt: Date = Date()) throws -> ContextWorkflowEvent {
        let object = try ContextWorkJSON.parseObject(
            data: jsonData,
            limit: ContextWorkLimits.maxEventBytes,
            label: "live event")
        guard let kindRaw = string(object, "kind"),
              let kind = ContextWorkflowEventKind(rawValue: kindRaw) else {
            throw ContextIngestError(code: .unsupportedSchema, message: "Unknown or missing event kind")
        }
        let schema = string(object, "schemaVersion", "schema_version", "schema")
            ?? ContextWorkflowEvent.schemaVersion
        if schema != ContextWorkflowEvent.schemaVersion && schema != "aurelian.workflow-event.v1" {
            throw ContextIngestError(code: .unsupportedSchema, message: "Unsupported live event schema \(schema)")
        }
        guard let producerID = string(object, "producerID", "producer_id"), !producerID.isEmpty else {
            throw ContextIngestError(code: .malformed, message: "producer_id is required")
        }
        guard let producerEpoch = string(object, "producerEpoch", "producer_epoch"), !producerEpoch.isEmpty else {
            throw ContextIngestError(code: .malformed, message: "producer_epoch is required")
        }
        guard let producerSeq = intValue(object, "producerSeq", "producer_seq") else {
            throw ContextIngestError(code: .malformed, message: "producer_seq is required")
        }

        let workIDRaw = string(object, "workID", "work_id")
        let workID = ContextWorkID(rawValue: (workIDRaw?.isEmpty == false)
            ? workIDRaw!
            : "live:\(host.sessionID)")

        var payload = decodePayload(object["payload"] as? [String: Any] ?? [:])
        if payload.title == nil { payload.title = string(object, "title") }
        if payload.label == nil { payload.label = string(object, "label") }
        if payload.outcome == nil, let raw = string(object, "outcome") {
            payload.outcome = ContextExecutionState(rawValue: raw)
        }
        if payload.durationSeconds == nil {
            payload.durationSeconds = doubleValue(object, "durationSeconds", "duration_seconds")
        }
        if payload.waitingReason == nil {
            payload.waitingReason = string(object, "waitingReason", "waiting_reason")
        }
        if payload.retryOf == nil {
            payload.retryOf = string(object, "retryOf", "retry_of")
        }
        if payload.errorCategory == nil {
            payload.errorCategory = string(object, "errorCategory", "error_category")
        }
        if payload.limitations == nil {
            payload.limitations = object["limitations"] as? [String]
        }

        // Host authority: producer cwd/project/session cannot overwrite.
        payload.origin = .liveProducer
        payload.projectLocator = host.directory
        payload.sessionID = host.sessionID

        let eventID = string(object, "eventID", "event_id").flatMap { $0.isEmpty ? nil : $0 }
            ?? UUID().uuidString
        let eventTime = string(object, "eventTime", "event_time").flatMap(ContextWorkJSON.parseISO8601)

        return ContextWorkflowEvent(
            schemaVersion: ContextWorkflowEvent.schemaVersion,
            eventID: ContextEventID(rawValue: eventID),
            producerID: producerID,
            producerEpoch: producerEpoch,
            producerSeq: producerSeq,
            workID: workID,
            runID: string(object, "runID", "run_id").map { ContextRunID(rawValue: $0) },
            stepID: string(object, "stepID", "step_id").map { ContextStepID(rawValue: $0) },
            attemptID: string(object, "attemptID", "attempt_id").map { ContextAttemptID(rawValue: $0) },
            kind: kind,
            eventTime: eventTime,
            receivedAt: receivedAt,
            payload: payload)
    }

    private static func decodePayload(_ object: [String: Any]) -> ContextEventPayload {
        var payload = ContextEventPayload()
        payload.title = string(object, "title")
        payload.label = string(object, "label")
        if let raw = string(object, "outcome") {
            payload.outcome = ContextExecutionState(rawValue: raw)
        }
        payload.durationSeconds = doubleValue(object, "durationSeconds", "duration_seconds")
        payload.waitingReason = string(object, "waitingReason", "waiting_reason")
        payload.retryOf = string(object, "retryOf", "retry_of")
        payload.errorCategory = string(object, "errorCategory", "error_category")
        payload.limitations = object["limitations"] as? [String]
        payload.comparisonGroupID = string(object, "comparisonGroupID", "comparison_group_id")
        return payload
    }

    private static func string(_ object: [String: Any], _ keys: String...) -> String? {
        for key in keys {
            if let value = object[key] as? String, !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static func intValue(_ object: [String: Any], _ keys: String...) -> Int? {
        for key in keys {
            if let value = object[key] as? Int { return value }
            if let value = object[key] as? NSNumber { return value.intValue }
        }
        return nil
    }

    private static func doubleValue(_ object: [String: Any], _ keys: String...) -> Double? {
        for key in keys {
            if let value = object[key] as? Double { return value }
            if let value = object[key] as? NSNumber { return value.doubleValue }
        }
        return nil
    }
}

/// Process-wide live receiver. Tests construct their own hub with an isolated store.
final class ContextWorkLiveHub {
    static let shared = ContextWorkLiveHub(store: .appStore)

    let store: ContextWorkStore
    private let lock = NSLock()
    private var lastReceive: [ContextWorkID: Date] = [:]
    private var lastRunID: [ContextWorkID: ContextRunID] = [:]
    private var disconnected: Set<ContextWorkID> = []

    init(store: ContextWorkStore) {
        self.store = store
    }

    @discardableResult
    func record(_ event: ContextWorkflowEvent) throws -> Int {
        let title = event.payload.title ?? event.payload.label ?? "Live work"
        let appended = try store.append(
            events: [event],
            title: title,
            origin: .liveProducer,
            projectLocator: event.payload.projectLocator,
            sourceID: ContextSourceID(rawValue: event.producerID),
            sessionID: event.payload.sessionID)
        lock.lock()
        lastReceive[event.workID] = event.receivedAt
        if let runID = event.runID {
            lastRunID[event.workID] = runID
        }
        if event.kind != .observationDisconnected {
            disconnected.remove(event.workID)
        }
        lock.unlock()
        return appended
    }

    /// Returns newly synthesized disconnect events (also persisted).
    @discardableResult
    func markDisconnectedIfStale(now: Date = Date(),
                                 threshold: TimeInterval = ContextWorkLiveLimits.staleThreshold) throws -> [ContextWorkflowEvent] {
        lock.lock()
        let stale = lastReceive.filter { workID, date in
            now.timeIntervalSince(date) >= threshold && !disconnected.contains(workID)
        }
        lock.unlock()

        var emitted: [ContextWorkflowEvent] = []
        for (workID, _) in stale {
            lock.lock()
            let runID = lastRunID[workID]
            let seq = Int(now.timeIntervalSince1970)
            lock.unlock()
            guard let runID else { continue }
            var event = ContextWorkflowEvent.make(
                kind: .observationDisconnected,
                workID: workID,
                producerID: "host.stale-watch",
                producerEpoch: "host",
                producerSeq: seq,
                receivedAt: now,
                runID: runID,
                payload: ContextEventPayload(origin: .liveProducer, sessionID: nil))
            event.eventID = ContextEventID(rawValue: "disconnect:\(workID.rawValue):\(seq)")
            let appended = try record(event)
            if appended > 0 {
                lock.lock()
                disconnected.insert(workID)
                lock.unlock()
                emitted.append(event)
            }
        }
        return emitted
    }
}

/// In-memory companion tool log, keyed by host session. Fed by `set_status`
/// detail (cc-status PreToolUse). Observational — does not execute commands.
final class ContextSessionActivityLog {
    static let shared = ContextSessionActivityLog()
    static let didChangeNotification = Notification.Name("ContextSessionActivityLogDidChange")
    private static let limit = 24

    private struct Entry: Equatable {
        var tool: String
        var detail: String
        var state: String
    }

    private let lock = NSLock()
    private var bySession: [String: [Entry]] = [:]

    func apply(sessionID: String, status: String?, detail: String?, detailCleared: Bool) {
        guard !sessionID.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var entries = bySession[sessionID] ?? []
        let normalized = status?.lowercased()
        if let detail, !detail.isEmpty, normalized == "working" || normalized == "waiting" {
            let parsed = Self.parse(detail: detail, status: normalized)
            if let last = entries.indices.last,
               entries[last].tool == parsed.tool,
               entries[last].detail == parsed.detail,
               entries[last].state == "running" || entries[last].state == "waiting" {
                entries[last].state = parsed.state
            } else {
                entries.append(parsed)
                if entries.count > Self.limit {
                    entries.removeFirst(entries.count - Self.limit)
                }
            }
            bySession[sessionID] = entries
            notify(sessionID)
            return
        }
        if detailCleared || normalized == "idle" {
            var changed = false
            for i in entries.indices where entries[i].state == "running" || entries[i].state == "waiting" {
                entries[i].state = "done"
                changed = true
            }
            if changed {
                bySession[sessionID] = entries
                notify(sessionID)
            }
        }
    }

    func lines(sessionID: String) -> [ContextSnapshotActivityLine] {
        lock.lock()
        let entries = bySession[sessionID] ?? []
        lock.unlock()
        return entries.map { entry in
            ContextSnapshotActivityLine(
                symbolName: Self.symbol(for: entry.tool),
                tool: entry.tool,
                detail: entry.detail,
                stateLabel: entry.state)
        }
    }

    func resetForTests() {
        lock.lock()
        bySession = [:]
        lock.unlock()
    }

    private func notify(_ sessionID: String) {
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: Self.didChangeNotification,
                object: nil,
                userInfo: ["sessionID": sessionID])
        }
    }

    private static func parse(detail: String, status: String?) -> Entry {
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        var tool = "tool"
        var rest = trimmed
        if trimmed.hasPrefix("Allow "), let q = trimmed.lastIndex(of: "?") {
            rest = String(trimmed.dropFirst(6).prefix(upTo: q))
        }
        if let colon = rest.firstIndex(of: ":") {
            tool = String(rest[..<colon]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[rest.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        } else if let space = rest.firstIndex(of: " ") {
            tool = String(rest[..<space])
            rest = String(rest[rest.index(after: space)...])
        } else {
            tool = rest
            rest = ""
        }
        let state: String
        if trimmed.hasPrefix("Allow ") || status == "waiting" {
            state = "waiting"
        } else if status == "working" {
            state = "running"
        } else {
            state = "done"
        }
        return Entry(tool: tool.isEmpty ? "tool" : tool, detail: rest, state: state)
    }

    private static func symbol(for tool: String) -> String {
        switch tool.lowercased() {
        case "bash", "shell": return "terminal"
        case "read", "edit", "write": return "doc"
        case "grep", "glob", "search_code": return "magnifyingglass"
        case "webfetch", "websearch": return "globe"
        case "agent": return "person"
        default: return "wrench.and.screwdriver"
        }
    }
}

enum ContextWorkSyntheticWorkflow {
    /// Labeled fixture playback — not a live producer. Tests must keep this distinct.
    static func events(workID: ContextWorkID = ContextWorkID(rawValue: "live:synthetic"),
                       sessionID: String = "session-synthetic",
                       directory: String = "/tmp/synthetic",
                       producerEpoch: String = "1",
                       receivedAt: Date = Date()) -> [ContextWorkflowEvent] {
        let run = ContextRunID(rawValue: "\(workID.rawValue):run")
        let prepare = ContextStepID(rawValue: "\(run.rawValue):prepare")
        let execute = ContextStepID(rawValue: "\(run.rawValue):execute")
        let verify = ContextStepID(rawValue: "\(run.rawValue):verify")
        let evidence = ContextEvidenceID(rawValue: "\(run.rawValue):report")
        let host = ContextEventPayload(
            title: "Synthetic live workflow",
            origin: .liveProducer,
            projectLocator: directory,
            sessionID: sessionID)
        func payload(_ extra: (inout ContextEventPayload) -> Void) -> ContextEventPayload {
            var value = host
            extra(&value)
            return value
        }
        var seq = 0
        func next() -> Int {
            seq += 1
            return seq
        }
        return [
            ContextWorkflowEvent.make(
                kind: .workDeclared,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                payload: payload { $0.title = "Synthetic live workflow" }),
            ContextWorkflowEvent.make(
                kind: .runStarted,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                payload: payload { $0.label = "Synthetic live workflow" }),
            ContextWorkflowEvent.make(
                kind: .stepFinished,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                stepID: prepare,
                payload: payload { p in
                    p.label = "Prepare"
                    p.outcome = .succeeded
                }),
            ContextWorkflowEvent.make(
                kind: .stepStarted,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                stepID: execute,
                payload: payload { $0.label = "Execute scenario" }),
            ContextWorkflowEvent.make(
                kind: .observationHeartbeat,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                payload: payload { $0.label = "Execute scenario" }),
            ContextWorkflowEvent.make(
                kind: .stepFinished,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                stepID: execute,
                payload: payload { p in
                    p.label = "Execute scenario"
                    p.outcome = .succeeded
                }),
            ContextWorkflowEvent.make(
                kind: .stepFinished,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                stepID: verify,
                payload: payload { p in
                    p.label = "Publish report"
                    p.outcome = .succeeded
                }),
            ContextWorkflowEvent.make(
                kind: .evidenceRegistered,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                payload: payload { p in
                    p.evidence = ContextEvidenceReference(
                        evidenceID: evidence,
                        kind: .report,
                        sourceID: ContextSourceID(rawValue: "synthetic"),
                        locator: "synthetic-report.json",
                        jsonPointer: nil,
                        digestHex: nil,
                        digestScope: .payloadRedacted,
                        capturedAt: receivedAt,
                        availability: .current,
                        trust: .imported,
                        title: "synthetic report",
                        summary: nil)
                }),
            ContextWorkflowEvent.make(
                kind: .evaluationRecorded,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                payload: payload { p in
                    p.evaluation = ContextEvaluationResult(
                        checkID: "synthetic.acceptance",
                        checkVersion: "1",
                        subjectRunID: run,
                        result: .pass,
                        sourceEvidenceIDs: [evidence],
                        attributedClaimOnly: false)
                }),
            ContextWorkflowEvent.make(
                kind: .runFinished,
                workID: workID,
                producerID: "synthetic",
                producerEpoch: producerEpoch,
                producerSeq: next(),
                receivedAt: receivedAt,
                runID: run,
                payload: payload { p in
                    p.label = "Synthetic live workflow"
                    p.outcome = .succeeded
                })
        ]
    }
}
