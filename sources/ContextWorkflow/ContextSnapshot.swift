//
//  ContextSnapshot.swift
//  iTerm2SharedARC
//
//  Immutable, capability-driven view model. Hidden axes stay hidden.
//

import Foundation

struct ContextSnapshot: Equatable {
    var workID: ContextWorkID
    var title: String
    var originLabel: String
    var headline: String
    var freshnessLabel: String?
    var sessionActivity: String?
    var limitations: [String]
    var runs: [ContextSnapshotRun]
    var evidence: [ContextSnapshotEvidence]
    var importedWorks: [ContextSnapshotImportedWork]
    var environmentLines: [String]
    var errorText: String?
    var followingFolder: Bool
    var pinnedWork: Bool
    var activityLines: [ContextSnapshotActivityLine]
    var canReset: Bool
    var setupScript: String? = nil
    var runScript: String? = nil
}

struct ContextSnapshotActivityLine: Equatable {
    var symbolName: String
    var tool: String
    var detail: String
    var stateLabel: String
}

struct ContextSnapshotRun: Equatable {
    var runID: ContextRunID
    var label: String
    var executionLabel: String
    var durationLabel: String?
    var policyLine: String?
    var metricsLine: String?
    var inspectTitle: String?
    var inspectLocator: String?
    var steps: [ContextSnapshotStep]
    var limitations: [String]
}

struct ContextSnapshotStep: Equatable {
    var label: String
    var stateLabel: String
    var detail: String?
}

struct ContextSnapshotEvidence: Equatable {
    var identifier: String
    var title: String
    var summary: String?
    var kind: String
    var locator: String?
    var digestShort: String?
    var digestScopeLabel: String?
    var gateWord: String?
    var availability: String
}

struct ContextSnapshotImportedWork: Equatable {
    var workID: ContextWorkID
    var title: String
    var selected: Bool
}

enum ContextSnapshotFactory {
    static func sourceObservation(directory: String,
                                  workspaceName: String,
                                  followingFolder: Bool,
                                  artifacts: [ContextSourceArtifactDTO],
                                  sessionActivity: String?,
                                  importedWorks: [ContextSnapshotImportedWork],
                                  errorText: String? = nil) -> ContextSnapshot {
        let workID = ContextWorkID.sourceObservation(directory: directory)
        let title = workspaceName.isEmpty ? (directory as NSString).lastPathComponent : workspaceName
        let originLabel = followingFolder ? "Following session" : "Pinned folder"
        let evidence = artifacts.map { dto in
            ContextSnapshotEvidence(
                identifier: dto.identifier,
                title: dto.title,
                summary: dto.summary,
                kind: dto.kind,
                locator: dto.path,
                digestShort: dto.digest.map { String($0.prefix(8)) },
                digestScopeLabel: dto.digestScope == .workingSetSignature ? "working-set signature" : "file bytes",
                gateWord: dto.gateWord,
                availability: "current")
        }
        return ContextSnapshot(
            workID: workID,
            title: title.isEmpty ? "Context" : title,
            originLabel: originLabel,
            headline: "No observed run · source current",
            freshnessLabel: nil,
            sessionActivity: sessionActivity,
            limitations: importedWorks.isEmpty ? [
                "No producer has recorded a run for this folder. Import a completed trial's reports, or wait for a live workflow event."
            ] : [],
            runs: [],
            evidence: evidence,
            importedWorks: importedWorks,
            environmentLines: [],
            errorText: errorText,
            followingFolder: followingFolder,
            pinnedWork: false,
            activityLines: [],
            canReset: false)
    }

    static func fromReduced(_ reduced: ContextReducedWork,
                            originLabel: String,
                            sessionActivity: String?,
                            relatedArtifacts: [ContextSourceArtifactDTO],
                            importedWorks: [ContextSnapshotImportedWork],
                            pinnedWork: Bool,
                            followingFolder: Bool) -> ContextSnapshot {
        let runs = reduced.runs.map { run -> ContextSnapshotRun in
            let steps = (reduced.stepsByRun[run.runID] ?? []).map { step in
                ContextSnapshotStep(
                    label: step.label,
                    stateLabel: executionWord(step.state),
                    detail: policyDetail(step.policy))
            }
            let inspect = reduced.evidence.first { evidence in
                run.evidenceIDs.contains(evidence.evidenceID) && evidence.kind == .report
            }
            return ContextSnapshotRun(
                runID: run.runID,
                label: run.label,
                executionLabel: evaluationOrExecution(run),
                durationLabel: run.durationSeconds.map { String(format: "%.3gs", $0) },
                policyLine: policyLine(run),
                metricsLine: metricsLine(run, steps: reduced.stepsByRun[run.runID] ?? []),
                inspectTitle: inspect.map { "Inspect \($0.title)" },
                inspectLocator: inspect?.locator,
                steps: run.capabilities.steps ? steps : [],
                limitations: unique(run.limitations + run.anomalies))
        }

        var evidence = reduced.evidence.map { item in
            ContextSnapshotEvidence(
                identifier: item.evidenceID.rawValue,
                title: item.title,
                summary: item.summary,
                kind: item.kind.rawValue,
                locator: item.locator,
                digestShort: item.digestHex.map { String($0.prefix(8)) },
                digestScopeLabel: item.digestScope.map { $0 == .workingSetSignature ? "working-set signature" : $0.rawValue },
                gateWord: nil,
                availability: item.availability.rawValue)
        }
        for dto in relatedArtifacts {
            if evidence.contains(where: { $0.identifier == dto.identifier }) { continue }
            evidence.append(ContextSnapshotEvidence(
                identifier: dto.identifier,
                title: dto.title,
                summary: dto.summary,
                kind: dto.kind,
                locator: dto.path,
                digestShort: dto.digest.map { String($0.prefix(8)) },
                digestScopeLabel: dto.digestScope == .workingSetSignature ? "working-set signature" : "file bytes",
                gateWord: dto.gateWord,
                availability: "current"))
        }

        let genericHeadline: String
        if reduced.runs.contains(where: { $0.evaluation?.result == .inconclusive }) {
            genericHeadline = "Inconsistent report"
        } else if reduced.runs.contains(where: { $0.capabilities.policyDispatch && $0.capabilities.siblingGroup })
            && reduced.runs.count == 2
            && reduced.runs.allSatisfy({ $0.evaluation?.result == .pass }) {
            genericHeadline = "Both scenario acceptance gates passed"
        } else if reduced.runs.isEmpty {
            genericHeadline = "No observed run"
        } else if reduced.runs.count == 1 {
            genericHeadline = runs[0].executionLabel
        } else if reduced.runs.allSatisfy({ $0.execution == .succeeded || $0.evaluation?.result == .pass }) {
            genericHeadline = reduced.record.origin == .liveProducer ? "Completed" : "Completed · historical"
        } else {
            genericHeadline = reduced.record.limitations.first ?? "Completed"
        }

        let limitations = unique(reduced.record.limitations + reduced.anomalies)
        var environmentLines: [String] = []
        if let env = reduced.runs.first(where: { $0.capabilities.environment })?.environment {
            if let model = env.model { environmentLines.append("Model \(model)") }
            if let endpoint = env.endpoint { environmentLines.append("Endpoint \(endpoint)") }
            if let timeout = env.timeoutSeconds { environmentLines.append("Timeout \(Int(timeout))s") }
            for (key, value) in env.extra.sorted(by: { $0.key < $1.key }) {
                if key == "rounds_used" || key == "tool_calls_observed" || key == "sink_delivery_count" {
                    continue
                }
                environmentLines.append("\(key) \(value)")
            }
        }
        let freshness: String? = {
            switch reduced.record.origin {
            case .importedReport:
                return "historical"
            case .sourceObservation:
                return nil
            case .liveProducer:
                return reduced.runs.first?.freshness.rawValue
            case .manual:
                return "historical"
            }
        }()

        return ContextSnapshot(
            workID: reduced.record.workID,
            title: reduced.record.title,
            originLabel: originLabel,
            headline: genericHeadline,
            freshnessLabel: freshness,
            sessionActivity: sessionActivity,
            limitations: limitations,
            runs: runs,
            evidence: evidence,
            importedWorks: importedWorks,
            environmentLines: environmentLines,
            errorText: nil,
            followingFolder: followingFolder,
            pinnedWork: pinnedWork,
            activityLines: [],
            canReset: false)
    }

    private static func executionWord(_ state: ContextExecutionState) -> String {
        switch state {
        case .planned: return "Planned"
        case .running: return "Running"
        case .waiting: return "Waiting"
        case .succeeded: return "Succeeded"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        case .interrupted: return "Interrupted"
        case .unknown: return "Unknown"
        }
    }

    private static func evaluationOrExecution(_ run: ContextWorkflowRun) -> String {
        if run.evaluation?.result == .inconclusive {
            return "Inconsistent"
        }
        if run.evaluation?.result == .pass {
            return "Passed"
        }
        if run.evaluation?.result == .fail {
            return "Failed check"
        }
        return executionWord(run.execution)
    }

    private static func policyLine(_ run: ContextWorkflowRun) -> String? {
        guard run.capabilities.policyDispatch, let policy = run.policy else { return nil }
        let policyWord: String
        if policy.wouldBlock == true {
            policyWord = "would block"
        } else if let verdict = policy.policyVerdict {
            policyWord = verdict
        } else {
            policyWord = "unspecified"
        }
        let dispatch: String
        if let mode = policy.enforcementMode, mode == "shadow" {
            dispatch = "allowed (shadow)"
        } else if let effective = policy.effectiveVerdict {
            dispatch = effective
        } else {
            dispatch = "unspecified"
        }
        return "Policy: \(policyWord) · Dispatch: \(dispatch)"
    }

    private static func metricsLine(_ run: ContextWorkflowRun, steps: [ContextWorkflowStep]) -> String? {
        guard run.capabilities.policyDispatch || run.capabilities.steps else { return nil }
        let extra = run.environment.extra
        let toolCount = extra["tool_calls_observed"].flatMap(Int.init) ?? steps.filter { $0.origin == .observed }.count
        let round = extra["rounds_used"].flatMap(Int.init) ?? steps.compactMap { $0.policy?.round }.max()
        let deliveries = extra["sink_delivery_count"].flatMap(Int.init) ?? run.policy?.deliveryCount
        var parts: [String] = []
        if let round {
            parts.append("\(round) rounds")
        }
        if toolCount > 0 {
            parts.append("\(toolCount) tool calls")
        }
        if let deliveries {
            parts.append("\(deliveries) delivery\(deliveries == 1 ? "" : "s")")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func policyDetail(_ policy: ContextPolicyDispatchExtension?) -> String? {
        guard let policy else { return nil }
        var parts: [String] = []
        if let tool = policy.toolName { parts.append(tool) }
        if let p = policy.policyVerdict { parts.append("policy \(p)") }
        if let e = policy.effectiveVerdict { parts.append("effective \(e)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func unique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in items where seen.insert(item).inserted {
            out.append(item)
        }
        return out
    }
}

@objc(iTermContextSnapshot)
final class iTermContextSnapshot: NSObject {
    let snapshot: ContextSnapshot

    init(_ snapshot: ContextSnapshot) {
        self.snapshot = snapshot
        super.init()
    }

    @objc var title: String { snapshot.title }
    @objc var originLabel: String { snapshot.originLabel }
    @objc var headline: String { snapshot.headline }
    @objc var freshnessLabel: String? { snapshot.freshnessLabel }
    @objc var sessionActivity: String? { snapshot.sessionActivity }
    @objc var limitations: [String] { snapshot.limitations }
    @objc var errorText: String? { snapshot.errorText }
    @objc var workID: String { snapshot.workID.rawValue }
    @objc var followingFolder: Bool { snapshot.followingFolder }
    @objc var pinnedWork: Bool { snapshot.pinnedWork }
    @objc var runCount: Int { snapshot.runs.count }
    @objc var evidenceCount: Int { snapshot.evidence.count }
    @objc var setupScript: String? { snapshot.setupScript }
    @objc var runScript: String? { snapshot.runScript }
}
