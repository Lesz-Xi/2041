//
//  ContextWorkflowEvent.swift
//  iTerm2SharedARC
//
//  Canonical Aurelian workflow events. Schema: aurelian.workflow-event.v1
//

import Foundation

enum ContextWorkflowEventKind: String, Codable {
    case workDeclared = "work.declared"
    case runStarted = "run.started"
    case runWaiting = "run.waiting"
    case runFinished = "run.finished"
    case stepStarted = "step.started"
    case stepFinished = "step.finished"
    case attemptRecorded = "attempt.recorded"
    case evidenceRegistered = "evidence.registered"
    case evaluationRecorded = "evaluation.recorded"
    case observationHeartbeat = "observation.heartbeat"
    case observationDisconnected = "observation.disconnected"
    case correctionRecorded = "correction.recorded"
}

struct ContextEventPayload: Codable, Equatable {
    var title: String?
    var label: String?
    var outcome: ContextExecutionState?
    var durationSeconds: Double?
    var environment: ContextEnvironment?
    var waitingReason: String?
    var retryOf: String?
    var errorCategory: String?
    var limitations: [String]?
    var comparisonGroupID: String?
    var origin: ContextWorkOrigin?
    var projectLocator: String?
    var evaluation: ContextEvaluationResult?
    var evidence: ContextEvidenceReference?
    var policy: ContextPolicyDispatchExtension?
    var sessionID: String?
}

struct ContextWorkflowEvent: Codable, Equatable {
    static let schemaVersion = "aurelian.workflow-event.v1"

    var schemaVersion: String
    var eventID: ContextEventID
    var producerID: String
    var producerEpoch: String
    var producerSeq: Int
    var workID: ContextWorkID
    var runID: ContextRunID?
    var stepID: ContextStepID?
    var attemptID: ContextAttemptID?
    var kind: ContextWorkflowEventKind
    var eventTime: Date?
    var receivedAt: Date
    var payload: ContextEventPayload

    static func make(kind: ContextWorkflowEventKind,
                     workID: ContextWorkID,
                     producerID: String,
                     producerEpoch: String,
                     producerSeq: Int,
                     receivedAt: Date = Date(),
                     eventTime: Date? = nil,
                     runID: ContextRunID? = nil,
                     stepID: ContextStepID? = nil,
                     attemptID: ContextAttemptID? = nil,
                     payload: ContextEventPayload = ContextEventPayload()) -> ContextWorkflowEvent {
        ContextWorkflowEvent(
            schemaVersion: schemaVersion,
            eventID: ContextEventID(rawValue: UUID().uuidString),
            producerID: producerID,
            producerEpoch: producerEpoch,
            producerSeq: producerSeq,
            workID: workID,
            runID: runID,
            stepID: stepID,
            attemptID: attemptID,
            kind: kind,
            eventTime: eventTime,
            receivedAt: receivedAt,
            payload: payload)
    }
}
