//
//  ContextSnapshot.swift
//  iTerm2SharedARC
//
//  Immutable, capability-driven view model. Hidden axes stay hidden.
//

import Foundation

enum ContextTaskRunVisibleState: String, Equatable {
    case noTaskRun
    case working
    case checkingEvidence
    case needsApproval
    case blocked
    case failed
    case cancelled
    case complete
    case dataUnavailable
    case couldNotUpdate

    var label: String {
        switch self {
        case .noTaskRun: return "No Task Run for this conversation"
        case .working: return "Working"
        case .checkingEvidence: return "Checking evidence"
        case .needsApproval: return "Needs your approval"
        case .blocked: return "Blocked"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        case .complete: return "Complete"
        case .dataUnavailable: return "Data unavailable"
        case .couldNotUpdate: return "Could not update this view"
        }
    }
}

enum ContextTaskRunSectionKind: String, Equatable, CaseIterable {
    case context = "context"
    case artifacts = "artifacts"
    case verification = "verification"
    case risks = "risks"
    case memory = "memory"

    var title: String {
        switch self {
        case .context: return "Context & provenance"
        case .artifacts: return "Artifacts"
        case .verification: return "Verification"
        case .risks: return "Risks & corrections"
        case .memory: return "Memory decision"
        }
    }
}

struct ContextTaskRunSectionItem: Equatable {
    var title: String
    var detail: String?
    var locator: String?
    var evidenceIdentifier: String?
    var runIdentifier: String? = nil
}

struct ContextTaskRunSection: Equatable {
    var kind: ContextTaskRunSectionKind
    var items: [ContextTaskRunSectionItem]
}

struct ContextTaskRunProjection: Equatable {
    var objective: String?
    var state: ContextTaskRunVisibleState
    var stateDetail: String?
    var blocker: String?
    var blockerResolver: String?
    var approval: String?
    var nextAction: String
    var nextOwner: String
    var sections: [ContextTaskRunSection]

    static func lightweight(errorText: String? = nil) -> ContextTaskRunProjection {
        if let errorText, !errorText.isEmpty {
            return ContextTaskRunProjection(
                objective: nil,
                state: .dataUnavailable,
                stateDetail: errorText,
                blocker: errorText,
                blockerResolver: "source",
                approval: nil,
                nextAction: "Reconnect the source or continue in the terminal",
                nextOwner: "Chief",
                sections: [])
        }
        return ContextTaskRunProjection(
            objective: nil,
            state: .noTaskRun,
            stateDetail: "This conversation remains lightweight",
            blocker: nil,
            blockerResolver: nil,
            approval: nil,
            nextAction: "Continue in the terminal; consequential producer data will open a reviewable run",
            nextOwner: "Chief",
            sections: [])
    }
}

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
    var workspaceLocator: String? = nil
    var taskRun: ContextTaskRunProjection = .lightweight()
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
            canReset: false,
            workspaceLocator: directory.isEmpty ? nil : directory,
            taskRun: .lightweight(errorText: errorText))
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
                executionLabel: evaluationOrExecution(run, evidence: reduced.evidence),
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
                return reduced.runs.last?.freshness.rawValue
            case .manual:
                return "historical"
            }
        }()

        let taskRun = taskRunProjection(
            reduced: reduced,
            originLabel: originLabel,
            freshness: freshness,
            runs: runs,
            evidence: evidence,
            limitations: limitations)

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
            canReset: false,
            workspaceLocator: reduced.record.projectLocator,
            taskRun: taskRun)
    }

    private static func taskRunProjection(reduced: ContextReducedWork,
                                          originLabel: String,
                                          freshness: String?,
                                          runs: [ContextSnapshotRun],
                                          evidence: [ContextSnapshotEvidence],
                                          limitations: [String]) -> ContextTaskRunProjection {
        // Run order is first-observed order. Only the newest run (or its explicit
        // comparison group) can determine the resting state; older runs remain trace.
        let currentRuns: [ContextWorkflowRun]
        if let latest = reduced.runs.last {
            if let group = latest.comparisonGroupID {
                currentRuns = reduced.runs.filter { $0.comparisonGroupID == group }
            } else {
                currentRuns = [latest]
            }
        } else {
            currentRuns = []
        }
        let disconnected = currentRuns.contains { $0.freshness == .disconnected || $0.freshness == .unavailable }
        let failed = currentRuns.contains { $0.execution == .failed || $0.evaluation?.result == .fail }
        let inconclusive = currentRuns.contains { $0.evaluation?.result == .inconclusive }
        let interrupted = currentRuns.contains { $0.execution == .interrupted }
        let cancelled = currentRuns.contains { $0.execution == .cancelled }
        let active = currentRuns.contains { $0.execution == .planned || $0.execution == .running || $0.execution == .waiting }
        let unknown = currentRuns.contains { $0.execution == .unknown }
        let verified = !currentRuns.isEmpty && currentRuns.allSatisfy {
            $0.execution == .succeeded && $0.evaluation?.result == .pass &&
                verificationEvidence(for: $0, in: reduced.evidence) != nil
        }

        let state: ContextTaskRunVisibleState
        let blocker: String?
        let blockerResolver: String?
        let nextAction: String
        let nextOwner: String
        if currentRuns.isEmpty {
            let live = reduced.record.origin == .liveProducer
            state = live ? .working : .blocked
            blocker = live ? nil : "No run was recorded for this work"
            blockerResolver = live ? nil : "source"
            nextAction = live ? "Await the first observed run; continue in the terminal"
                : "Inspect or import the source run data"
            nextOwner = live ? "Assistant" : "Chief"
        } else if disconnected {
            state = .dataUnavailable
            blocker = "The current producer is disconnected or unavailable"
            blockerResolver = "source"
            nextAction = "Reconnect the producer or inspect the last known evidence"
            nextOwner = "Chief"
        } else if failed {
            state = .failed
            blocker = nil
            blockerResolver = nil
            nextAction = "Inspect Session evidence, then retry or revise the operation"
            nextOwner = "Chief"
        } else if inconclusive || interrupted {
            state = .blocked
            blocker = inconclusive ? "Verification evidence is inconsistent" : "The current operation was interrupted"
            blockerResolver = inconclusive ? "review" : "assistant or source"
            nextAction = "Inspect the evidence and choose whether to retry, revise, or stop"
            nextOwner = "Chief"
        } else if cancelled {
            state = .cancelled
            blocker = nil
            blockerResolver = nil
            nextAction = "Resume from the preserved trace or stop"
            nextOwner = "Chief"
        } else if active {
            state = .working
            blocker = nil
            blockerResolver = nil
            nextAction = "Continue the bounded operation and capture claim-specific evidence"
            nextOwner = "Assistant"
        } else if verified {
            state = .complete
            blocker = nil
            blockerResolver = nil
            nextAction = "Review the evidence and decide whether another bounded action is needed"
            nextOwner = "Chief"
        } else {
            state = .blocked
            if unknown {
                blocker = "The current run outcome is unknown"
            } else if currentRuns.contains(where: { $0.evaluation?.result != .pass }) {
                blocker = "Verification has not been recorded"
            } else {
                blocker = "Verification lacks addressable source evidence"
            }
            blockerResolver = "source or review"
            nextAction = "Inspect the recorded outcome and its evidence before marking work complete"
            nextOwner = "Chief"
        }

        var contextItems = [ContextTaskRunSectionItem(
            title: "Origin",
            detail: originLabel,
            locator: nil,
            evidenceIdentifier: nil)]
        if let freshness, !freshness.isEmpty {
            contextItems.append(ContextTaskRunSectionItem(
                title: "Freshness",
                detail: freshness,
                locator: nil,
                evidenceIdentifier: nil))
        }

        let artifactItems = evidence.map { item in
            var details: [String] = [item.kind, item.availability]
            if let digest = item.digestShort, !digest.isEmpty {
                let scope = item.digestScopeLabel.map { " · \($0)" } ?? ""
                details.append("\(digest)\(scope)")
            }
            if let summary = item.summary, !summary.isEmpty {
                details.append(summary)
            }
            return ContextTaskRunSectionItem(
                title: item.title,
                detail: details.joined(separator: " · "),
                locator: item.locator,
                evidenceIdentifier: item.identifier)
        }

        let runsByID = Dictionary(uniqueKeysWithValues: reduced.runs.map { ($0.runID, $0) })
        let verificationItems = runs.map { run in
            let recorded = runsByID[run.runID]
            let sources = recorded?.evaluation?.sourceEvidenceIDs.compactMap { id in
                reduced.evidence.first { $0.evidenceID == id }
            } ?? []
            var details: [String] = [run.executionLabel]
            if recorded?.evaluation != nil {
                if sources.isEmpty {
                    details.append("No addressable verification evidence")
                } else {
                    details.append("Source: " + sources.map {
                        "\($0.title) (\($0.availability.rawValue), \($0.trust.rawValue))"
                    }.joined(separator: "; "))
                    if let recorded, verificationEvidence(for: recorded, in: reduced.evidence) == nil {
                        details.append("Verification source incomplete or unavailable")
                    }
                }
            } else {
                details.append("Verification not recorded")
            }
            if let duration = run.durationLabel { details.append(duration) }
            if let policy = run.policyLine { details.append(policy) }
            if let metrics = run.metricsLine { details.append(metrics) }
            if !run.limitations.isEmpty { details.append(run.limitations.joined(separator: "; ")) }
            let addressable = recorded.flatMap { verificationEvidence(for: $0, in: reduced.evidence) }?.first
            return ContextTaskRunSectionItem(
                title: run.label,
                detail: details.joined(separator: " · "),
                locator: addressable?.locator ?? run.inspectLocator,
                evidenceIdentifier: addressable?.evidenceID.rawValue,
                runIdentifier: run.runID.rawValue)
        }

        let recordedRisks = unique(limitations + runs.flatMap(\.limitations))
        let riskItems: [ContextTaskRunSectionItem]
        if recordedRisks.isEmpty {
            riskItems = [ContextTaskRunSectionItem(
                title: "No recorded risks or corrections",
                detail: "The current producer does not expose correction history",
                locator: nil,
                evidenceIdentifier: nil)]
        } else {
            riskItems = recordedRisks.map {
                ContextTaskRunSectionItem(
                    title: $0,
                    detail: "Recorded limitation",
                    locator: nil,
                    evidenceIdentifier: nil)
            }
        }

        var sections = [ContextTaskRunSection(kind: .context, items: contextItems)]
        if !artifactItems.isEmpty {
            sections.append(ContextTaskRunSection(kind: .artifacts, items: artifactItems))
        }
        if !verificationItems.isEmpty {
            sections.append(ContextTaskRunSection(kind: .verification, items: verificationItems))
        }
        sections.append(ContextTaskRunSection(kind: .risks, items: riskItems))
        sections.append(ContextTaskRunSection(
            kind: .memory,
            items: [ContextTaskRunSectionItem(
                title: "Not considered",
                detail: "Context records are evidence, not durable-memory authority",
                locator: nil,
                evidenceIdentifier: nil)]))

        return ContextTaskRunProjection(
            objective: reduced.record.title,
            state: state,
            stateDetail: currentRuns.isEmpty ? "No observed run yet" : nil,
            blocker: blocker,
            blockerResolver: blockerResolver,
            approval: nil,
            nextAction: nextAction,
            nextOwner: nextOwner,
            sections: sections)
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

    private static func verificationEvidence(for run: ContextWorkflowRun,
                                             in evidence: [ContextEvidenceReference]) -> [ContextEvidenceReference]? {
        guard let evaluation = run.evaluation,
              !evaluation.attributedClaimOnly,
              !evaluation.sourceEvidenceIDs.isEmpty else { return nil }
        let sources = evaluation.sourceEvidenceIDs.compactMap { id in
            evidence.first { $0.evidenceID == id }
        }
        guard sources.count == evaluation.sourceEvidenceIDs.count,
              sources.allSatisfy({ !$0.locator.isEmpty && $0.availability == .current &&
                  ($0.trust == .host || $0.trust == .imported) }) else { return nil }
        return sources
    }

    private static func evaluationOrExecution(_ run: ContextWorkflowRun,
                                               evidence: [ContextEvidenceReference]) -> String {
        if run.evaluation?.result == .inconclusive {
            return "Inconsistent"
        }
        if run.evaluation?.result == .pass {
            return verificationEvidence(for: run, in: evidence) == nil
                ? "Reported pass · evidence unavailable" : "Passed"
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
