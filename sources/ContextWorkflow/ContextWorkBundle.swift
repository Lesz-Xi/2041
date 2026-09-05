//
//  ContextWorkBundle.swift
//  iTerm2SharedARC
//
//  Canonical import format any producer may emit: aurelian.work-bundle.v1
//

import Foundation

struct ContextWorkBundle: Codable, Equatable {
    static let schema = "aurelian.work-bundle.v1"

    var schema: String
    var work: Work
    var runs: [Run]
    var events: [ContextWorkflowEvent]
    var evidence: [ContextEvidenceReference]

    struct Work: Codable, Equatable {
        var workID: String?
        var title: String
        var limitations: [String]?
        var projectLocator: String?
    }

    struct Run: Codable, Equatable {
        var runID: String
        var label: String?
        var execution: ContextExecutionState?
        var startedAt: Date?
        var endedAt: Date?
        var durationSeconds: Double?
        var environment: ContextEnvironment?
        var comparisonGroupID: String?
        var limitations: [String]?
        var policy: ContextPolicyDispatchExtension?
    }
}
