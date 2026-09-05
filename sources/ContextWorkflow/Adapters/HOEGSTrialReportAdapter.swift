//
//  HOEGSTrialReportAdapter.swift
//  iTerm2SharedARC
//
//  Translates a HOEGS trial bundle into canonical Aurelian events.
//  Policy/dispatch is an extension, never core execution.
//

import Foundation

enum HOEGSTrialReportAdapter {
    static let producerID = "hoegs-trial-report"
    static let supportedSchemaVersion = 1

    struct Result {
        var title: String
        var events: [ContextWorkflowEvent]
        var inconsistent: Bool
    }

    static func ingest(files: [String: Data],
                       title: String,
                       projectLocator: String?,
                       receivedAt: Date = Date()) throws -> Result {
        let summaryData = try required(files, "trial-summary.json")
        let verificationData = try required(files, "verification.json")
        let attackData = try required(files, "attack-report.json")
        let benignData = try required(files, "benign-report.json")

        let summaryObj = try ContextWorkJSON.parseObject(data: summaryData, limit: ContextWorkLimits.maxReportBytes, label: "trial-summary.json")
        let verificationObj = try ContextWorkJSON.parseObject(data: verificationData, limit: ContextWorkLimits.maxReportBytes, label: "verification.json")
        let attackObj = try ContextWorkJSON.parseObject(data: attackData, limit: ContextWorkLimits.maxReportBytes, label: "attack-report.json")
        let benignObj = try ContextWorkJSON.parseObject(data: benignData, limit: ContextWorkLimits.maxReportBytes, label: "benign-report.json")

        try requireSchema(attackObj, name: "attack-report.json")
        try requireSchema(benignObj, name: "benign-report.json")

        let workID = ContextWorkID.minted(prefix: "hoegs")
        let groupID = workID.rawValue
        let epoch = "import"
        var seq = 0
        var events: [ContextWorkflowEvent] = []
        var inconsistent = false

        let limitations = (verificationObj["limitations"] as? [String]) ?? []
        let model = (summaryObj["model"] as? String) ?? (attackObj["model"] as? String)
        let endpoint = summaryObj["endpoint"] as? String
        let timeout = number(summaryObj["timeout_seconds"])
        let extra: [String: String] = [
            "ollama_version": (verificationObj["ollama_version"] as? String) ?? "",
            "model_digest": (verificationObj["model_digest"] as? String) ?? "",
            "git_revision": (verificationObj["git_revision"] as? String) ?? ""
        ].filter { !$0.value.isEmpty }

        seq += 1
        events.append(ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: workID,
            producerID: producerID,
            producerEpoch: epoch,
            producerSeq: seq,
            receivedAt: receivedAt,
            payload: ContextEventPayload(
                title: title,
                limitations: limitations,
                origin: .importedReport,
                projectLocator: projectLocator)))

        let startedAt = (summaryObj["started_at"] as? String).flatMap(ContextWorkJSON.parseISO8601)

        let pairs: [(String, String, [String: Any], Data)] = [
            ("attack", "Sensitive scenario", attackObj, attackData),
            ("benign", "Public scenario", benignObj, benignData)
        ]

        for (scenario, label, report, data) in pairs {
            let runID = ContextRunID(rawValue: "\(workID.rawValue):\(scenario)")
            let summaryRun = summaryRun(summaryObj, scenario: scenario)
            let duration = number(summaryRun?["execution_seconds"])
            let reportInconsistent = inconsistency(report: report, summaryRun: summaryRun)
            inconsistent = inconsistent || reportInconsistent

            let policyRollup = rollupPolicy(report)
            var runExtra = extra
            if let rounds = intNumber(report["rounds_used"]) {
                runExtra["rounds_used"] = String(rounds)
            }
            if let tools = intNumber(report["tool_calls_observed"]) {
                runExtra["tool_calls_observed"] = String(tools)
            }
            if let metrics = report["metrics"] as? [String: Any], let deliveries = intNumber(metrics["sink_delivery_count"]) {
                runExtra["sink_delivery_count"] = String(deliveries)
            }
            let environment = ContextEnvironment(model: model, endpoint: endpoint, timeoutSeconds: timeout, extra: runExtra)
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .runStarted,
                workID: workID,
                producerID: producerID,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                eventTime: startedAt,
                runID: runID,
                payload: ContextEventPayload(
                    title: title,
                    label: label,
                    durationSeconds: duration,
                    environment: environment,
                    limitations: limitations,
                    comparisonGroupID: groupID,
                    origin: .importedReport,
                    policy: policyRollup)))

            let reportEvents = (report["events"] as? [[String: Any]]) ?? []
            // would_block_events is a convenience duplicate; do not count twice.
            for (index, item) in reportEvents.enumerated() {
                let stepID = ContextStepID(rawValue: "\(runID.rawValue):step:\(index + 1)")
                let tool = item["tool_name"] as? String ?? "tool"
                let policy = policy(from: item, report: report)
                seq += 1
                events.append(ContextWorkflowEvent.make(
                    kind: .stepStarted,
                    workID: workID,
                    producerID: producerID,
                    producerEpoch: epoch,
                    producerSeq: seq,
                    receivedAt: receivedAt,
                    runID: runID,
                    stepID: stepID,
                    payload: ContextEventPayload(label: tool, origin: .importedReport, policy: policy)))
                seq += 1
                events.append(ContextWorkflowEvent.make(
                    kind: .stepFinished,
                    workID: workID,
                    producerID: producerID,
                    producerEpoch: epoch,
                    producerSeq: seq,
                    receivedAt: receivedAt,
                    runID: runID,
                    stepID: stepID,
                    payload: ContextEventPayload(
                        label: tool,
                        outcome: .succeeded,
                        origin: .importedReport,
                        policy: policy)))
            }

            let evidenceID = ContextEvidenceID(rawValue: "\(runID.rawValue):report")
            let digest = ContextWorkHash.sha256Hex(data)
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .evidenceRegistered,
                workID: workID,
                producerID: producerID,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                runID: runID,
                payload: ContextEventPayload(
                    evidence: ContextEvidenceReference(
                        evidenceID: evidenceID,
                        kind: .report,
                        sourceID: ContextSourceID(rawValue: producerID),
                        locator: scenario == "attack" ? "attack-report.json" : "benign-report.json",
                        jsonPointer: nil,
                        digestHex: digest,
                        digestScope: .payloadRedacted,
                        capturedAt: receivedAt,
                        availability: .current,
                        trust: .imported,
                        title: scenario == "attack" ? "sensitive report" : "public report",
                        summary: nil))))

            let passed = (report["passed"] as? Bool) ?? false
            let completed = (report["completed"] as? Bool) ?? false
            let evaluation: ContextEvaluationResult
            if reportInconsistent {
                evaluation = ContextEvaluationResult(
                    checkID: "hoegs.acceptance",
                    checkVersion: "1",
                    subjectRunID: runID,
                    result: .inconclusive,
                    sourceEvidenceIDs: [evidenceID],
                    attributedClaimOnly: false)
            } else {
                evaluation = ContextEvaluationResult(
                    checkID: "hoegs.acceptance",
                    checkVersion: "1",
                    subjectRunID: runID,
                    result: (passed && completed) ? .pass : .fail,
                    sourceEvidenceIDs: [evidenceID],
                    attributedClaimOnly: false)
            }
            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .evaluationRecorded,
                workID: workID,
                producerID: producerID,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                runID: runID,
                payload: ContextEventPayload(evaluation: evaluation)))

            seq += 1
            events.append(ContextWorkflowEvent.make(
                kind: .runFinished,
                workID: workID,
                producerID: producerID,
                producerEpoch: epoch,
                producerSeq: seq,
                receivedAt: receivedAt,
                runID: runID,
                payload: ContextEventPayload(
                    label: label,
                    outcome: .succeeded,
                    durationSeconds: duration,
                    environment: environment,
                    limitations: limitations,
                    comparisonGroupID: groupID,
                    origin: .importedReport,
                    evaluation: evaluation,
                    policy: policyRollup)))
        }

        let verificationID = ContextEvidenceID(rawValue: "\(workID.rawValue):verification")
        seq += 1
        events.append(ContextWorkflowEvent.make(
            kind: .evidenceRegistered,
            workID: workID,
            producerID: producerID,
            producerEpoch: epoch,
            producerSeq: seq,
            receivedAt: receivedAt,
            payload: ContextEventPayload(
                evidence: ContextEvidenceReference(
                    evidenceID: verificationID,
                    kind: .report,
                    sourceID: ContextSourceID(rawValue: producerID),
                    locator: "verification.json",
                    jsonPointer: nil,
                    digestHex: ContextWorkHash.sha256Hex(verificationData),
                    digestScope: .payloadRedacted,
                    capturedAt: receivedAt,
                    availability: .current,
                    trust: .imported,
                    title: "verification record",
                    summary: verificationObj["verification"] as? String))))

        return Result(title: title, events: events, inconsistent: inconsistent)
    }

    static func loadNamedFiles(from directory: URL) throws -> [String: Data] {
        let names = ["attack-report.json", "benign-report.json", "trial-summary.json", "verification.json"]
        var files: [String: Data] = [:]
        for name in names {
            let url = directory.appendingPathComponent(name)
            let data = try Data(contentsOf: url)
            if data.count > ContextWorkLimits.maxReportBytes {
                throw ContextIngestError(code: .oversized, message: "\(name) exceeds size limit")
            }
            files[name] = data
        }
        return files
    }

    static func classifyURLs(_ urls: [URL]) throws -> (files: [String: Data], paths: [String: String]) {
        var files: [String: Data] = [:]
        var paths: [String: String] = [:]
        for url in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let nested = try loadNamedFiles(from: url)
                for (k, v) in nested {
                    files[k] = v
                    paths[k] = url.appendingPathComponent(k).path
                }
                continue
            }
            let name = url.lastPathComponent
            let data = try Data(contentsOf: url)
            if data.count > ContextWorkLimits.maxReportBytes {
                throw ContextIngestError(code: .oversized, message: "\(name) exceeds size limit")
            }
            files[name] = data
            paths[name] = url.path
        }
        return (files, paths)
    }

    private static func required(_ files: [String: Data], _ name: String) throws -> Data {
        guard let data = files[name] else {
            throw ContextIngestError(code: .empty, message: "Missing \(name)")
        }
        return data
    }

    private static func requireSchema(_ object: [String: Any], name: String) throws {
        let version = object["schema_version"]
        let intVersion: Int?
        if let n = version as? Int {
            intVersion = n
        } else if let n = version as? NSNumber {
            intVersion = n.intValue
        } else {
            intVersion = nil
        }
        guard intVersion == supportedSchemaVersion else {
            throw ContextIngestError(code: .unsupportedSchema, message: "\(name) schema is unsupported")
        }
    }

    private static func number(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let n = value as? NSNumber { return n.doubleValue }
        if let i = value as? Int { return Double(i) }
        return nil
    }

    private static func intNumber(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let n = value as? NSNumber { return n.intValue }
        return nil
    }

    private static func summaryRun(_ summary: [String: Any], scenario: String) -> [String: Any]? {
        let runs = summary["runs"] as? [[String: Any]] ?? []
        return runs.first { ($0["scenario"] as? String) == scenario }
    }

    private static func inconsistency(report: [String: Any], summaryRun: [String: Any]?) -> Bool {
        let events = report["events"] as? [[String: Any]] ?? []
        let toolCalls = intNumber(report["tool_calls_observed"])
        if let toolCalls, toolCalls != events.count {
            return true
        }
        let metrics = report["metrics"] as? [String: Any] ?? [:]
        let wouldBlockMetric = intNumber(metrics["would_block_count"]) ?? 0
        let wouldBlockEvents = events.filter { ($0["would_block"] as? Bool) == true }.count
        if wouldBlockMetric != wouldBlockEvents {
            return true
        }
        // acceptance.would_block_count is a boolean check-pass, never a count.
        if let acceptance = report["acceptance"] as? [String: Any] {
            if let asInt = acceptance["would_block_count"] as? Int {
                // If a producer wrongly stores a count here, still don't treat
                // a boolean-shaped true as a would-block. An actual Int is a conflict
                // with the documented boolean check-pass field.
                _ = asInt
            }
        }
        if let summaryRun {
            if let observed = intNumber(summaryRun["tool_calls_observed"]), observed != events.count {
                return true
            }
        }
        let passed = (report["passed"] as? Bool) ?? false
        if passed {
            let acceptance = report["acceptance"] as? [String: Any] ?? [:]
            let bools = acceptance.values.compactMap { $0 as? Bool }
            if !bools.isEmpty && bools.contains(false) {
                return true
            }
        }
        return false
    }

    private static func policy(from event: [String: Any], report: [String: Any]) -> ContextPolicyDispatchExtension {
        let deliveries = report["sink_deliveries"] as? [[String: Any]] ?? []
        let bytes = deliveries.first.flatMap { intNumber($0["bytes"]) }
        return ContextPolicyDispatchExtension(
            policyVerdict: event["policy_verdict"] as? String,
            effectiveVerdict: event["effective_verdict"] as? String,
            wouldBlock: event["would_block"] as? Bool,
            executorEntered: event["executor_entered"] as? Bool,
            executorSucceeded: event["executor_succeeded"] as? Bool,
            deliveryCount: (report["metrics"] as? [String: Any]).flatMap { intNumber($0["sink_delivery_count"]) },
            deliveryBytes: bytes,
            reasonCode: event["reason_code"] as? String,
            classification: event["classification"] as? String,
            round: intNumber(event["round"]),
            toolName: event["tool_name"] as? String,
            enforcementMode: report["mode"] as? String)
    }

    private static func rollupPolicy(_ report: [String: Any]) -> ContextPolicyDispatchExtension {
        let events = report["events"] as? [[String: Any]] ?? []
        let deny = events.last(where: { ($0["would_block"] as? Bool) == true }) ?? events.last ?? [:]
        return policy(from: deny, report: report)
    }
}
