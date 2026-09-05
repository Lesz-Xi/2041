//
//  ContextWorkReducer.swift
//  iTerm2SharedARC
//
//  Deterministic projection from canonical events. Terminal execution never
//  regresses. Duplicates and late starts are recorded, not rewritten.
//

import Foundation

struct ContextReducedWork: Equatable {
    var record: ContextWorkRecord
    var runs: [ContextWorkflowRun]
    var stepsByRun: [ContextRunID: [ContextWorkflowStep]]
    var attemptsByStep: [ContextStepID: [ContextStepAttempt]]
    var evidence: [ContextEvidenceReference]
    var anomalies: [String]
}

enum ContextWorkReducer {
    static func reduce(events: [ContextWorkflowEvent]) -> ContextReducedWork? {
        guard let first = events.first else { return nil }

        var seenEventIDs = Set<String>()
        var seenSeq = Set<String>()
        var lastSeqByEpoch: [String: Int] = [:]
        var anomalies: [String] = []

        var title = "Untitled work"
        var origin = first.payload.origin ?? .importedReport
        var projectLocator: String?
        var limitations: [String] = []
        var createdAt = first.receivedAt
        var lastObserved = first.receivedAt
        var sourceID = ContextSourceID(rawValue: first.producerID)
        var sessionLinks: [String] = []
        let workID = first.workID

        var runs: [ContextRunID: ContextWorkflowRun] = [:]
        var runOrder: [ContextRunID] = []
        var steps: [ContextStepID: ContextWorkflowStep] = [:]
        var stepOrder: [ContextRunID: [ContextStepID]] = [:]
        var attempts: [ContextAttemptID: ContextStepAttempt] = [:]
        var evidence: [ContextEvidenceID: ContextEvidenceReference] = [:]
        var evidenceOrder: [ContextEvidenceID] = []

        for event in events {
            if event.workID != workID {
                anomalies.append("Ignored event for a different workID")
                continue
            }
            if seenEventIDs.contains(event.eventID.rawValue) {
                continue
            }
            let seqKey = "\(event.producerID)|\(event.producerEpoch)|\(event.producerSeq)"
            if seenSeq.contains(seqKey) {
                continue
            }
            seenEventIDs.insert(event.eventID.rawValue)
            seenSeq.insert(seqKey)

            let epochKey = "\(event.producerID)|\(event.producerEpoch)"
            if let last = lastSeqByEpoch[epochKey], event.producerSeq > last + 1 {
                anomalies.append("Observation gap: missing sequence after \(last)")
            }
            if lastSeqByEpoch[epochKey] == nil, !lastSeqByEpoch.isEmpty,
               !lastSeqByEpoch.keys.contains(epochKey) {
                anomalies.append("Producer restart (epoch changed)")
            }
            lastSeqByEpoch[epochKey] = max(lastSeqByEpoch[epochKey] ?? event.producerSeq, event.producerSeq)

            lastObserved = max(lastObserved, event.receivedAt)
            apply(event: event,
                  title: &title,
                  origin: &origin,
                  projectLocator: &projectLocator,
                  limitations: &limitations,
                  createdAt: &createdAt,
                  sourceID: &sourceID,
                  sessionLinks: &sessionLinks,
                  runs: &runs,
                  runOrder: &runOrder,
                  steps: &steps,
                  stepOrder: &stepOrder,
                  attempts: &attempts,
                  evidence: &evidence,
                  evidenceOrder: &evidenceOrder,
                  anomalies: &anomalies)
        }

        let record = ContextWorkRecord(
            workID: workID,
            title: title,
            projectLocator: projectLocator,
            origin: origin,
            sourceID: sourceID,
            sessionLinks: unique(sessionLinks),
            runIDs: runOrder,
            createdAt: createdAt,
            lastObservedAt: lastObserved,
            limitations: unique(limitations))

        var stepsByRun: [ContextRunID: [ContextWorkflowStep]] = [:]
        var attemptsByStep: [ContextStepID: [ContextStepAttempt]] = [:]
        for runID in runOrder {
            let orderedSteps = (stepOrder[runID] ?? []).compactMap { steps[$0] }
            stepsByRun[runID] = orderedSteps
            for step in orderedSteps {
                attemptsByStep[step.stepID] = step.attemptIDs.compactMap { attempts[$0] }
            }
        }

        return ContextReducedWork(
            record: record,
            runs: runOrder.compactMap { runs[$0] },
            stepsByRun: stepsByRun,
            attemptsByStep: attemptsByStep,
            evidence: evidenceOrder.compactMap { evidence[$0] },
            anomalies: unique(anomalies))
    }

    private static func apply(event: ContextWorkflowEvent,
                              title: inout String,
                              origin: inout ContextWorkOrigin,
                              projectLocator: inout String?,
                              limitations: inout [String],
                              createdAt: inout Date,
                              sourceID: inout ContextSourceID,
                              sessionLinks: inout [String],
                              runs: inout [ContextRunID: ContextWorkflowRun],
                              runOrder: inout [ContextRunID],
                              steps: inout [ContextStepID: ContextWorkflowStep],
                              stepOrder: inout [ContextRunID: [ContextStepID]],
                              attempts: inout [ContextAttemptID: ContextStepAttempt],
                              evidence: inout [ContextEvidenceID: ContextEvidenceReference],
                              evidenceOrder: inout [ContextEvidenceID],
                              anomalies: inout [String]) {
        if let payloadTitle = event.payload.title, !payloadTitle.isEmpty {
            title = payloadTitle
        }
        if let payloadOrigin = event.payload.origin {
            origin = payloadOrigin
        }
        if let locator = event.payload.projectLocator {
            projectLocator = locator
        }
        if let more = event.payload.limitations {
            limitations.append(contentsOf: more)
        }
        if let sessionID = event.payload.sessionID, !sessionID.isEmpty,
           !sessionLinks.contains(sessionID) {
            sessionLinks.append(sessionID)
        }
        createdAt = min(createdAt, event.receivedAt)

        switch event.kind {
        case .workDeclared:
            break
        case .runStarted, .runWaiting, .runFinished:
            guard let runID = event.runID else { return }
            upsertRun(runID: runID,
                      event: event,
                      runs: &runs,
                      runOrder: &runOrder,
                      anomalies: &anomalies)
        case .stepStarted, .stepFinished:
            guard let runID = event.runID, let stepID = event.stepID else { return }
            upsertRun(runID: runID, event: event, runs: &runs, runOrder: &runOrder, anomalies: &anomalies)
            upsertStep(stepID: stepID, runID: runID, event: event, steps: &steps, stepOrder: &stepOrder)
            if event.kind == .stepFinished {
                markRunCapabilities(runID, runs: &runs) { $0.steps = true }
            }
        case .attemptRecorded:
            guard let runID = event.runID, let stepID = event.stepID, let attemptID = event.attemptID else { return }
            upsertRun(runID: runID, event: event, runs: &runs, runOrder: &runOrder, anomalies: &anomalies)
            upsertStep(stepID: stepID, runID: runID, event: event, steps: &steps, stepOrder: &stepOrder)
            if attempts[attemptID] == nil {
                let retryOf = event.payload.retryOf.map { ContextAttemptID(rawValue: $0) }
                attempts[attemptID] = ContextStepAttempt(
                    attemptID: attemptID,
                    stepID: stepID,
                    retryOf: retryOf,
                    startedAt: event.eventTime,
                    finishedAt: event.eventTime,
                    outcome: event.payload.outcome ?? .unknown,
                    errorCategory: event.payload.errorCategory,
                    evidenceIDs: [])
                if var step = steps[stepID], !step.attemptIDs.contains(attemptID) {
                    step.attemptIDs.append(attemptID)
                    steps[stepID] = step
                }
                markRunCapabilities(runID, runs: &runs) { $0.attempts = true }
            }
        case .evidenceRegistered:
            if let item = event.payload.evidence {
                if evidence[item.evidenceID] == nil {
                    evidence[item.evidenceID] = item
                    evidenceOrder.append(item.evidenceID)
                }
                if let runID = event.runID, var run = runs[runID], !run.evidenceIDs.contains(item.evidenceID) {
                    run.evidenceIDs.append(item.evidenceID)
                    runs[runID] = run
                }
            }
        case .evaluationRecorded:
            if let runID = event.runID, var run = runs[runID], let evaluation = event.payload.evaluation {
                if evaluation.attributedClaimOnly {
                    run.anomalies.append("Agent claim is not a verified evaluation")
                } else {
                    run.evaluation = evaluation
                    run.capabilities.evaluation = true
                    if evaluation.result == .inconclusive {
                        run.headline = "Inconsistent report"
                        run.limitations.append("Source counts conflict; verified summary withheld")
                    }
                }
                runs[runID] = run
            }
        case .observationHeartbeat, .observationDisconnected, .correctionRecorded:
            if let runID = event.runID, var run = runs[runID] {
                if event.kind == .observationDisconnected, !run.execution.isTerminal {
                    run.freshness = .disconnected
                }
                if event.kind == .observationHeartbeat, run.freshness != .historical {
                    run.freshness = .live
                    run.capabilities.liveHeartbeat = true
                }
                if event.kind == .correctionRecorded {
                    run.anomalies.append("Explicit correction recorded")
                }
                runs[runID] = run
            }
        }
    }

    private static func upsertRun(runID: ContextRunID,
                                  event: ContextWorkflowEvent,
                                  runs: inout [ContextRunID: ContextWorkflowRun],
                                  runOrder: inout [ContextRunID],
                                  anomalies: inout [String]) {
        if runs[runID] == nil {
            runOrder.append(runID)
            runs[runID] = ContextWorkflowRun(
                runID: runID,
                workID: event.workID,
                comparisonGroupID: event.payload.comparisonGroupID,
                label: event.payload.label ?? event.payload.title ?? runID.rawValue,
                execution: .unknown,
                freshness: event.payload.origin == .liveProducer ? .live : .historical,
                startedAt: nil,
                endedAt: nil,
                durationSeconds: event.payload.durationSeconds,
                capabilities: .none,
                headline: "",
                limitations: event.payload.limitations ?? [],
                environment: event.payload.environment ?? ContextEnvironment(),
                evidenceIDs: [],
                evaluation: nil,
                policy: event.payload.policy,
                anomalies: [])
        }
        guard var run = runs[runID] else { return }
        if let group = event.payload.comparisonGroupID {
            run.comparisonGroupID = group
            run.capabilities.siblingGroup = true
        }
        if let env = event.payload.environment, !env.isEmpty {
            run.environment = env
            run.capabilities.environment = true
        }
        if let policy = event.payload.policy {
            run.policy = mergePolicy(run.policy, policy)
            run.capabilities.policyDispatch = true
        }
        if let duration = event.payload.durationSeconds {
            run.durationSeconds = duration
        }
        if let label = event.payload.label, !label.isEmpty {
            run.label = label
        }

        switch event.kind {
        case .runStarted:
            if run.execution.isTerminal {
                run.anomalies.append("Late start after terminal state ignored")
                anomalies.append("Late start after terminal state ignored")
            } else if run.execution != .succeeded {
                run.execution = .running
                run.startedAt = event.eventTime ?? event.receivedAt
                if event.payload.origin == .liveProducer {
                    run.freshness = .live
                }
            }
        case .runWaiting:
            if !run.execution.isTerminal {
                run.execution = .waiting
            }
        case .runFinished:
            if let outcome = event.payload.outcome {
                run.execution = outcome
            } else {
                run.execution = .succeeded
            }
            run.endedAt = event.eventTime ?? event.receivedAt
            if run.headline.isEmpty {
                run.headline = headline(for: run)
            }
        default:
            break
        }
        if run.headline.isEmpty {
            run.headline = headline(for: run)
        }
        runs[runID] = run
    }

    private static func upsertStep(stepID: ContextStepID,
                                   runID: ContextRunID,
                                   event: ContextWorkflowEvent,
                                   steps: inout [ContextStepID: ContextWorkflowStep],
                                   stepOrder: inout [ContextRunID: [ContextStepID]]) {
        if steps[stepID] == nil {
            stepOrder[runID, default: []].append(stepID)
            steps[stepID] = ContextWorkflowStep(
                stepID: stepID,
                runID: runID,
                label: event.payload.label ?? event.payload.policy?.toolName ?? stepID.rawValue,
                origin: .observed,
                state: .unknown,
                attemptIDs: [],
                policy: event.payload.policy,
                evidenceIDs: [])
        }
        guard var step = steps[stepID] else { return }
        if let label = event.payload.label {
            step.label = label
        }
        if let policy = event.payload.policy {
            step.policy = mergePolicy(step.policy, policy)
        }
        switch event.kind {
        case .stepStarted:
            if !step.state.isTerminal {
                step.state = .running
            }
        case .stepFinished:
            step.state = event.payload.outcome ?? .succeeded
        default:
            break
        }
        steps[stepID] = step
    }

    private static func markRunCapabilities(_ runID: ContextRunID,
                                            runs: inout [ContextRunID: ContextWorkflowRun],
                                            mutate: (inout ContextRunCapabilities) -> Void) {
        guard var run = runs[runID] else { return }
        mutate(&run.capabilities)
        runs[runID] = run
    }

    private static func mergePolicy(_ existing: ContextPolicyDispatchExtension?,
                                    _ incoming: ContextPolicyDispatchExtension) -> ContextPolicyDispatchExtension {
        guard var merged = existing else { return incoming }
        merged.policyVerdict = incoming.policyVerdict ?? merged.policyVerdict
        merged.effectiveVerdict = incoming.effectiveVerdict ?? merged.effectiveVerdict
        merged.wouldBlock = incoming.wouldBlock ?? merged.wouldBlock
        merged.executorEntered = incoming.executorEntered ?? merged.executorEntered
        merged.executorSucceeded = incoming.executorSucceeded ?? merged.executorSucceeded
        merged.deliveryCount = incoming.deliveryCount ?? merged.deliveryCount
        merged.deliveryBytes = incoming.deliveryBytes ?? merged.deliveryBytes
        merged.reasonCode = incoming.reasonCode ?? merged.reasonCode
        merged.classification = incoming.classification ?? merged.classification
        merged.round = incoming.round ?? merged.round
        merged.toolName = incoming.toolName ?? merged.toolName
        merged.enforcementMode = incoming.enforcementMode ?? merged.enforcementMode
        if incoming.wouldBlock == true {
            merged.wouldBlock = true
        }
        return merged
    }

    private static func headline(for run: ContextWorkflowRun) -> String {
        switch run.execution {
        case .succeeded:
            return "Completed"
        case .failed:
            return "Failed"
        case .cancelled:
            return "Cancelled"
        case .interrupted:
            return "Interrupted"
        case .running:
            return "Observed running"
        case .waiting:
            return "Waiting"
        case .planned:
            return "Planned"
        case .unknown:
            return "Unknown"
        }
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
