//
//  ContextWorkReducerTests.swift
//  ModernTests
//

import XCTest
@testable import iTerm2SharedARC

final class ContextWorkReducerTests: XCTestCase {
    func testDuplicateEventIDIsIgnored() {
        let work = ContextWorkID(rawValue: "w1")
        let run = ContextRunID(rawValue: "r1")
        var start = ContextWorkflowEvent.make(
            kind: .runStarted,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            runID: run,
            payload: ContextEventPayload(label: "Run", origin: .importedReport))
        start.eventID = ContextEventID(rawValue: "same")
        var finish = ContextWorkflowEvent.make(
            kind: .runFinished,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 2,
            runID: run,
            payload: ContextEventPayload(label: "Run", outcome: .succeeded, origin: .importedReport))
        finish.eventID = ContextEventID(rawValue: "same")
        let reduced = ContextWorkReducer.reduce(events: [start, finish])
        XCTAssertEqual(reduced?.runs.first?.execution, .running)
    }

    func testLateStartDoesNotRegressTerminalState() {
        let work = ContextWorkID(rawValue: "w1")
        let run = ContextRunID(rawValue: "r1")
        let finish = ContextWorkflowEvent.make(
            kind: .runFinished,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            runID: run,
            payload: ContextEventPayload(outcome: .succeeded, origin: .importedReport))
        let start = ContextWorkflowEvent.make(
            kind: .runStarted,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 2,
            runID: run,
            payload: ContextEventPayload(origin: .importedReport))
        let reduced = ContextWorkReducer.reduce(events: [finish, start])
        XCTAssertEqual(reduced?.runs.first?.execution, .succeeded)
        XCTAssertTrue(reduced?.runs.first?.anomalies.contains(where: { $0.contains("Late start") }) == true)
    }

    func testRetryKeepsFailedAttempt() {
        let work = ContextWorkID(rawValue: "w1")
        let run = ContextRunID(rawValue: "r1")
        let step = ContextStepID(rawValue: "s1")
        let failed = ContextAttemptID(rawValue: "a1")
        let retry = ContextAttemptID(rawValue: "a2")
        let events = [
            ContextWorkflowEvent.make(kind: .runStarted, workID: work, producerID: "p", producerEpoch: "e", producerSeq: 1, runID: run),
            ContextWorkflowEvent.make(
                kind: .attemptRecorded,
                workID: work,
                producerID: "p",
                producerEpoch: "e",
                producerSeq: 2,
                runID: run,
                stepID: step,
                attemptID: failed,
                payload: ContextEventPayload(outcome: .failed, errorCategory: "exit")),
            ContextWorkflowEvent.make(
                kind: .attemptRecorded,
                workID: work,
                producerID: "p",
                producerEpoch: "e",
                producerSeq: 3,
                runID: run,
                stepID: step,
                attemptID: retry,
                payload: ContextEventPayload(outcome: .succeeded, retryOf: failed.rawValue))
        ]
        let reduced = ContextWorkReducer.reduce(events: events)
        let attempts = reduced?.attemptsByStep[step] ?? []
        XCTAssertEqual(attempts.count, 2)
        XCTAssertEqual(attempts[0].outcome, .failed)
        XCTAssertEqual(attempts[1].retryOf, failed)
    }

    func testSequenceGapIsRecorded() {
        let work = ContextWorkID(rawValue: "w1")
        let events = [
            ContextWorkflowEvent.make(kind: .workDeclared, workID: work, producerID: "p", producerEpoch: "e", producerSeq: 1),
            ContextWorkflowEvent.make(kind: .workDeclared, workID: work, producerID: "p", producerEpoch: "e", producerSeq: 4)
        ]
        let reduced = ContextWorkReducer.reduce(events: events)
        XCTAssertTrue(reduced?.anomalies.contains(where: { $0.contains("gap") }) == true)
    }

    func testProducerEpochChangeIsRecorded() {
        let work = ContextWorkID(rawValue: "w1")
        let events = [
            ContextWorkflowEvent.make(kind: .workDeclared, workID: work, producerID: "p", producerEpoch: "e1", producerSeq: 1),
            ContextWorkflowEvent.make(kind: .workDeclared, workID: work, producerID: "p", producerEpoch: "e2", producerSeq: 1)
        ]
        let reduced = ContextWorkReducer.reduce(events: events)
        XCTAssertTrue(reduced?.anomalies.contains(where: { $0.contains("epoch") }) == true)
    }

    func testAgentClaimIsNotEvaluation() {
        let work = ContextWorkID(rawValue: "w1")
        let run = ContextRunID(rawValue: "r1")
        let events = [
            ContextWorkflowEvent.make(kind: .runStarted, workID: work, producerID: "p", producerEpoch: "e", producerSeq: 1, runID: run),
            ContextWorkflowEvent.make(
                kind: .evaluationRecorded,
                workID: work,
                producerID: "p",
                producerEpoch: "e",
                producerSeq: 2,
                runID: run,
                payload: ContextEventPayload(
                    evaluation: ContextEvaluationResult(
                        checkID: "agent-said-passed",
                        checkVersion: "1",
                        subjectRunID: run,
                        result: .pass,
                        sourceEvidenceIDs: [],
                        attributedClaimOnly: true))),
            ContextWorkflowEvent.make(
                kind: .runFinished,
                workID: work,
                producerID: "p",
                producerEpoch: "e",
                producerSeq: 3,
                runID: run,
                payload: ContextEventPayload(outcome: .succeeded))
        ]
        let reduced = ContextWorkReducer.reduce(events: events)
        XCTAssertNil(reduced?.runs.first?.evaluation)
        XCTAssertTrue(reduced?.runs.first?.anomalies.contains(where: { $0.contains("not a verified") }) == true)
    }
}
