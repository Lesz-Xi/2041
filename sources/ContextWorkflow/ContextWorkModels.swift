//
//  ContextWorkModels.swift
//  iTerm2SharedARC
//
//  Producer-neutral work/run/evidence model. HOEGS types do not belong here.
//

import Foundation

enum ContextWorkOrigin: String, Codable {
    case sourceObservation
    case importedReport
    case liveProducer
    case manual
}

enum ContextExecutionState: String, Codable {
    case planned
    case running
    case waiting
    case succeeded
    case failed
    case cancelled
    case interrupted
    case unknown

    var isTerminal: Bool {
        switch self {
        case .succeeded, .failed, .cancelled, .interrupted:
            return true
        case .planned, .running, .waiting, .unknown:
            return false
        }
    }
}

enum ContextObservationFreshness: String, Codable {
    case live
    case disconnected
    case historical
    case unavailable
}

enum ContextEvaluationOutcome: String, Codable {
    case pass
    case fail
    case unknown
    case skipped
    case inconclusive
}

enum ContextEvidenceKind: String, Codable {
    case artifact
    case report
    case reportField
    case file
    case url
    case evaluation
    case other
}

enum ContextEvidenceAvailability: String, Codable {
    case current
    case changed
    case missing
    case unreadable
    case redacted
    case unsupported
}

enum ContextTrustAttribution: String, Codable {
    case host
    case imported
    case producerClaim
    case manual
}

enum ContextDigestScope: String, Codable {
    case workingSetSignature
    case fileBytes
    case payloadRedacted
}

enum ContextObservationSourceKind: String, Codable {
    case liveHost
    case importedReport
    case legacyScanner
    case agentStatement
    case manual
}

enum ContextStepOrigin: String, Codable {
    case planned
    case observed
}

enum ContextWorkSelection: Equatable {
    case followSource
    case pinnedWork(ContextWorkID)
}

struct ContextRunCapabilities: Codable, Equatable {
    var steps: Bool
    var attempts: Bool
    var environment: Bool
    var evaluation: Bool
    var policyDispatch: Bool
    var siblingGroup: Bool
    var liveHeartbeat: Bool
    var plan: Bool

    static let none = ContextRunCapabilities(
        steps: false,
        attempts: false,
        environment: false,
        evaluation: false,
        policyDispatch: false,
        siblingGroup: false,
        liveHeartbeat: false,
        plan: false)
}

struct ContextEnvironment: Codable, Equatable {
    var model: String?
    var endpoint: String?
    var timeoutSeconds: Double?
    var extra: [String: String]

    init(model: String? = nil,
         endpoint: String? = nil,
         timeoutSeconds: Double? = nil,
         extra: [String: String] = [:]) {
        self.model = model
        self.endpoint = endpoint
        self.timeoutSeconds = timeoutSeconds
        self.extra = extra
    }

    var isEmpty: Bool {
        model == nil && endpoint == nil && timeoutSeconds == nil && extra.isEmpty
    }
}

struct ContextPolicyDispatchExtension: Codable, Equatable {
    var policyVerdict: String?
    var effectiveVerdict: String?
    var wouldBlock: Bool?
    var executorEntered: Bool?
    var executorSucceeded: Bool?
    var deliveryCount: Int?
    var deliveryBytes: Int?
    var reasonCode: String?
    var classification: String?
    var round: Int?
    var toolName: String?
    var enforcementMode: String?
}

struct ContextWorkRecord: Codable, Equatable {
    var workID: ContextWorkID
    var title: String
    var projectLocator: String?
    var origin: ContextWorkOrigin
    var sourceID: ContextSourceID
    var sessionLinks: [String]
    var runIDs: [ContextRunID]
    var createdAt: Date
    var lastObservedAt: Date
    var limitations: [String]
}

struct ContextWorkflowRun: Codable, Equatable {
    var runID: ContextRunID
    var workID: ContextWorkID
    var comparisonGroupID: String?
    var label: String
    var execution: ContextExecutionState
    var freshness: ContextObservationFreshness
    var startedAt: Date?
    var endedAt: Date?
    var durationSeconds: Double?
    var capabilities: ContextRunCapabilities
    var headline: String
    var limitations: [String]
    var environment: ContextEnvironment
    var evidenceIDs: [ContextEvidenceID]
    var evaluation: ContextEvaluationResult?
    var policy: ContextPolicyDispatchExtension?
    var anomalies: [String]
}

struct ContextWorkflowStep: Codable, Equatable {
    var stepID: ContextStepID
    var runID: ContextRunID
    var label: String
    var origin: ContextStepOrigin
    var state: ContextExecutionState
    var attemptIDs: [ContextAttemptID]
    var policy: ContextPolicyDispatchExtension?
    var evidenceIDs: [ContextEvidenceID]
}

struct ContextStepAttempt: Codable, Equatable {
    var attemptID: ContextAttemptID
    var stepID: ContextStepID
    var retryOf: ContextAttemptID?
    var startedAt: Date?
    var finishedAt: Date?
    var outcome: ContextExecutionState
    var errorCategory: String?
    var evidenceIDs: [ContextEvidenceID]
}

struct ContextEvidenceReference: Codable, Equatable {
    var evidenceID: ContextEvidenceID
    var kind: ContextEvidenceKind
    var sourceID: ContextSourceID
    var locator: String
    var jsonPointer: String?
    var digestHex: String?
    var digestScope: ContextDigestScope?
    var capturedAt: Date?
    var availability: ContextEvidenceAvailability
    var trust: ContextTrustAttribution
    var title: String
    var summary: String?
}

struct ContextEvaluationResult: Codable, Equatable {
    var checkID: String
    var checkVersion: String
    var subjectRunID: ContextRunID?
    var result: ContextEvaluationOutcome
    var sourceEvidenceIDs: [ContextEvidenceID]
    var attributedClaimOnly: Bool
}

struct ContextSourceArtifactDTO: Equatable {
    var identifier: String
    var title: String
    var kind: String
    var summary: String?
    var path: String?
    var digest: String?
    var digestScope: ContextDigestScope
    var gateWord: String?
}

struct ContextIngestError: Error, Equatable, LocalizedError, CustomNSError {
    enum Code: String {
        case oversized
        case malformed
        case unsupportedSchema
        case truncated
        case inconsistent
        case unreadable
        case rejectedPath
        case redactedRejection
        case empty
    }

    var code: Code
    var message: String

    var errorDescription: String? { message }

    static var errorDomain: String { "com.iterm2.context-workflow" }

    var errorCode: Int {
        switch code {
        case .oversized: return 1
        case .malformed: return 2
        case .unsupportedSchema: return 3
        case .truncated: return 4
        case .inconsistent: return 5
        case .unreadable: return 6
        case .rejectedPath: return 7
        case .redactedRejection: return 8
        case .empty: return 9
        }
    }

    var errorUserInfo: [String: Any] {
        [NSLocalizedDescriptionKey: message]
    }
}
