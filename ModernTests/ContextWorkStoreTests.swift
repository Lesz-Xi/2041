//
//  ContextWorkStoreTests.swift
//  ModernTests
//

import AppKit
import XCTest
@testable import iTerm2SharedARC

final class ContextWorkStoreTests: XCTestCase {
    private func tempRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ContextWorkStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testAppendIsIdempotentByEventID() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "w-store")
        var event = ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            payload: ContextEventPayload(title: "T", origin: .importedReport))
        event.eventID = ContextEventID(rawValue: "fixed")
        try store.append(events: [event], title: "T", origin: .importedReport, projectLocator: "/proj", sourceID: ContextSourceID(rawValue: "s"))
        try store.append(events: [event], title: "T", origin: .importedReport, projectLocator: "/proj", sourceID: ContextSourceID(rawValue: "s"))
        XCTAssertEqual(store.loadAllEvents(workID: work).count, 1)
    }

    func testLegacyRawIDCollisionIsCharacterizedNotAnIsolationProof() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "legacy:reused-external-id")
        for (index, project) in ["/fixture/project-A", "/fixture/project-B"].enumerated() {
            let event = ContextWorkflowEvent.make(kind: .workDeclared, workID: work,
                producerID: "reused-producer", producerEpoch: "same-epoch", producerSeq: index + 1,
                payload: ContextEventPayload(title: "Legacy fixture", origin: .liveProducer,
                                             projectLocator: project, sessionID: "session-\(index)"))
            try store.append(events: [event], title: "Legacy fixture", origin: .liveProducer,
                             projectLocator: project, sourceID: .init(rawValue: "source-\(index)"),
                             sessionID: "session-\(index)")
        }
        let reopened = ContextWorkStore(rootURL: root)
        // Documents a compatibility limitation, NOT the new namespace acceptance contract.
        // A qualified authored alias must not turn this already mixed history into evidence.
        XCTAssertEqual(reopened.allWorks().count, 1)
        XCTAssertEqual(Set(reopened.loadAllEvents(workID: work).compactMap { $0.payload.projectLocator }),
                       Set(["/fixture/project-A", "/fixture/project-B"]))
    }

    func testManifestPreservesLiveSessionAssociationAfterReopen() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "live:manifest-reopen")
        let observedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let event = ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            receivedAt: observedAt,
            payload: ContextEventPayload(title: "Live", origin: .liveProducer,
                                         projectLocator: "/fixture", sessionID: "fixture-session"))
        try store.append(events: [event], title: "Live", origin: .liveProducer,
                         projectLocator: "/fixture", sourceID: ContextSourceID(rawValue: "p"),
                         sessionID: "fixture-session")

        let reopened = ContextWorkStore(rootURL: root)
        let entry = try XCTUnwrap(reopened.liveWorks(sessionID: "fixture-session").first)
        XCTAssertEqual(entry.workID, work.rawValue)
        XCTAssertEqual(entry.projectLocator, "/fixture")
        XCTAssertEqual(entry.lastObservedAt, observedAt)
        XCTAssertEqual(reopened.loadAllEvents(workID: work).count, 1)
    }

    func testForgetRemovesJSONL() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "w-forget")
        let event = ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1)
        try store.append(events: [event], title: "T", origin: .importedReport, projectLocator: nil, sourceID: ContextSourceID(rawValue: "s"))
        try store.forget(workID: work)
        XCTAssertTrue(store.loadAllEvents(workID: work).isEmpty)
        XCTAssertTrue(store.allWorks().isEmpty)
    }

    // Characterization regressions: these passing assertions document limitations,
    // not authored-receipt, freshness, or corruption-rejection guarantees.
    func testLegacyFailedWriteLeavesCacheAheadOfDisk() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "failed-cache")
        let event = ContextWorkflowEvent.make(kind: .workDeclared, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
        // An owned directory replaced by a file deterministically denies child writes.
        try FileManager.default.removeItem(at: root)
        try Data("owned obstruction".utf8).write(to: root)
        XCTAssertThrowsError(try store.append(events: [event], title: "T", origin: .liveProducer,
            projectLocator: nil, sourceID: .init(rawValue: "s")))
        XCTAssertEqual(store.loadAllEvents(workID: work), [event])
        XCTAssertTrue(store.allWorks().isEmpty)
        XCTAssertTrue(ContextWorkStore(rootURL: root).loadAllEvents(workID: work).isEmpty)
        try FileManager.default.removeItem(at: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // Retrying persists the cached event but reports zero newly appended events.
        XCTAssertEqual(try store.append(events: [event], title: "T", origin: .liveProducer,
            projectLocator: nil, sourceID: .init(rawValue: "s")), 0)
        XCTAssertEqual(ContextWorkStore(rootURL: root).loadAllEvents(workID: work), [event])
    }

    func testLegacyCorruptManifestHidesInventoryButKnownIDRemainsReadable() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let work = ContextWorkID(rawValue: "corrupt-manifest")
        let event = ContextWorkflowEvent.make(kind: .workDeclared, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try ContextWorkStore(rootURL: root).append(events: [event], title: "T", origin: .liveProducer,
            projectLocator: nil, sourceID: .init(rawValue: "s"))
        try Data("malformed manifest".utf8).write(to: root.appendingPathComponent("manifest.json"))
        let reopened = ContextWorkStore(rootURL: root)
        XCTAssertTrue(reopened.allWorks().isEmpty)
        XCTAssertEqual(reopened.loadAllEvents(workID: work), [event])
    }

    func testLegacyWarmCacheDoesNotObserveIndependentAppend() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let work = ContextWorkID(rawValue: "stale-cache")
        let first = ContextWorkflowEvent.make(kind: .workDeclared, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let second = ContextWorkflowEvent.make(kind: .runFinished, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 2,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_001))
        let reader = ContextWorkStore(rootURL: root)
        try reader.append(events: [first], title: "T", origin: .liveProducer,
            projectLocator: nil, sourceID: .init(rawValue: "s"))
        try ContextWorkStore(rootURL: root).append(events: [second], title: "T", origin: .liveProducer,
            projectLocator: nil, sourceID: .init(rawValue: "s"))
        XCTAssertEqual(reader.loadAllEvents(workID: work), [first])
        XCTAssertEqual(ContextWorkStore(rootURL: root).loadAllEvents(workID: work), [first, second])
    }

    func testLegacyMalformedMiddleLineQuarantinesAndContinues() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let work = ContextWorkID(rawValue: "corrupt-middle")
        let first = ContextWorkflowEvent.make(kind: .workDeclared, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let second = ContextWorkflowEvent.make(kind: .runFinished, workID: work,
            producerID: "p", producerEpoch: "e", producerSeq: 2,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_001))
        var data = try ContextWorkJSON.encode(first)
        data.append(Data("\nmalformed middle\n".utf8))
        data.append(try ContextWorkJSON.encode(second)); data.append(0x0a)
        try data.write(to: root.appendingPathComponent("corrupt-middle.jsonl"))
        let original = data
        let reopened = ContextWorkStore(rootURL: root)
        XCTAssertEqual(reopened.loadAllEvents(workID: work), [first, second])
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("corrupt-middle.corrupt.jsonl"),
            encoding: .utf8), "malformed middle\n")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("corrupt-middle.jsonl")), original)
    }

    func testTrailingIncompleteLineIsIgnored() throws {
        let root = try tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let work = ContextWorkID(rawValue: "w-trail")
        let store = ContextWorkStore(rootURL: root)
        let event = ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: work,
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            payload: ContextEventPayload(title: "T", origin: .importedReport))
        try store.append(events: [event], title: "T", origin: .importedReport, projectLocator: nil, sourceID: ContextSourceID(rawValue: "s"))
        let url = root.appendingPathComponent("w-trail.jsonl")
        var data = try Data(contentsOf: url)
        data.append(Data("{\"partial\"".utf8))
        try data.write(to: url)
        let reopened = ContextWorkStore(rootURL: root)
        XCTAssertEqual(reopened.loadAllEvents(workID: work).count, 1)
    }
}

final class SourceObservationAdapterTests: XCTestCase {
    func testDirtyGitIsNotARun() {
        let artifacts = [
            ContextSourceArtifactDTO(
                identifier: "codechange:/tmp/repo",
                title: "Code changes",
                kind: "codeChange",
                summary: "12 changed",
                path: nil,
                digest: "abc12345deadbeef",
                digestScope: .workingSetSignature,
                gateWord: "Locked")
        ]
        let snapshot = SourceObservationAdapter.snapshot(
            directory: "/tmp/repo",
            workspaceName: "Aurelian_v2",
            followingFolder: true,
            artifacts: artifacts,
            sessionActivity: "working")
        XCTAssertTrue(snapshot.runs.isEmpty)
        XCTAssertTrue(snapshot.headline.contains("No observed run"))
        XCTAssertEqual(snapshot.evidence.count, 1)
        XCTAssertEqual(snapshot.evidence[0].digestScopeLabel, "working-set signature")
        XCTAssertEqual(snapshot.sessionActivity, "working")
        XCTAssertEqual(snapshot.originLabel, "Following session")
        XCTAssertEqual(snapshot.workspaceLocator, "/tmp/repo")
        XCTAssertEqual(snapshot.taskRun.state, .noTaskRun)
        XCTAssertNil(snapshot.taskRun.objective)
    }

    func testCleanTreeStillNoSuccess() {
        let snapshot = SourceObservationAdapter.snapshot(
            directory: "/tmp/empty",
            workspaceName: "empty",
            followingFolder: true,
            artifacts: [],
            sessionActivity: nil)
        XCTAssertTrue(snapshot.runs.isEmpty)
        XCTAssertFalse(snapshot.headline.lowercased().contains("succeed"))
        XCTAssertEqual(snapshot.originLabel, "Following session")
    }

    func testPinnedFolderLabel() {
        let snapshot = SourceObservationAdapter.snapshot(
            directory: "/tmp/x",
            workspaceName: "x",
            followingFolder: false,
            artifacts: [],
            sessionActivity: nil)
        XCTAssertEqual(snapshot.originLabel, "Pinned folder")
    }
}

final class CanonicalBundleAdapterTests: XCTestCase {
    private func fixtureURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources")
            .appendingPathComponent("ContextWorkflow")
            .appendingPathComponent("generic-completed-run.json")
    }

    func testGenericBundleHasNoPolicySection() throws {
        let data = try Data(contentsOf: fixtureURL())
        let ingested = try CanonicalBundleAdapter.ingest(data: data, defaultTitle: "fallback", projectLocator: nil)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: ingested.events))
        XCTAssertEqual(reduced.runs.count, 1)
        XCTAssertFalse(reduced.runs[0].capabilities.policyDispatch)
        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Imported record",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
        XCTAssertNil(snapshot.runs.first?.policyLine)
        XCTAssertFalse(snapshot.headline.contains("scenario"))
        XCTAssertEqual(ingested.title, "Publish release notes")
        XCTAssertEqual(snapshot.taskRun.objective, "Publish release notes")
        XCTAssertEqual(snapshot.taskRun.state, .blocked)
        XCTAssertEqual(snapshot.taskRun.blocker, "Verification has not been recorded")
        XCTAssertNil(snapshot.taskRun.approval)
        XCTAssertTrue(snapshot.taskRun.sections.contains { $0.kind == .verification })
        XCTAssertEqual(
            snapshot.taskRun.sections.first(where: { $0.kind == .memory })?.items.first?.title,
            "Not considered")
    }
}

final class ContextTaskRunProjectionTests: XCTestCase {
    private func snapshot(runs: [ContextWorkflowRun],
                          evidence: [ContextEvidenceReference] = []) -> ContextSnapshot {
        let workID = ContextWorkID(rawValue: "projection-audit")
        let record = ContextWorkRecord(
            workID: workID,
            title: "Verify the sidecar",
            projectLocator: "/tmp/aurelian",
            origin: .liveProducer,
            sourceID: ContextSourceID(rawValue: "test"),
            sessionLinks: [],
            runIDs: runs.map(\.runID),
            createdAt: Date(),
            lastObservedAt: Date(),
            limitations: [])
        let reduced = ContextReducedWork(
            record: record,
            runs: runs,
            stepsByRun: [:],
            attemptsByStep: [:],
            evidence: evidence,
            anomalies: [])
        return ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Following session",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
    }

    private func run(_ id: String,
                     execution: ContextExecutionState,
                     freshness: ContextObservationFreshness = .live,
                     evaluation: ContextEvaluationResult? = nil) -> ContextWorkflowRun {
        ContextWorkflowRun(
            runID: ContextRunID(rawValue: id),
            workID: ContextWorkID(rawValue: "projection-audit"),
            comparisonGroupID: nil,
            label: id,
            execution: execution,
            freshness: freshness,
            startedAt: Date(),
            endedAt: execution.isTerminal ? Date() : nil,
            durationSeconds: nil,
            capabilities: .none,
            headline: execution.rawValue,
            limitations: [],
            environment: ContextEnvironment(),
            evidenceIDs: [],
            evaluation: evaluation,
            policy: nil,
            anomalies: [])
    }

    func testOnlyCurrentRunDeterminesStateAndUnknownStaysUnknown() {
        let oldFailure = run("old", execution: .failed, freshness: .disconnected)
        XCTAssertEqual(snapshot(runs: [oldFailure, run("new", execution: .running)]).taskRun.state, .working)
        XCTAssertEqual(snapshot(runs: [oldFailure, run("new", execution: .succeeded)]).taskRun.state, .blocked)
        XCTAssertEqual(snapshot(runs: [run("new", execution: .unknown)]).taskRun.state, .blocked)
        XCTAssertEqual(snapshot(runs: [run("new", execution: .running, freshness: .disconnected)]).taskRun.state,
                       .dataUnavailable)
        XCTAssertEqual(snapshot(runs: []).taskRun.state, .working)
    }

    func testCompletionRequiresAddressableClaimSpecificEvidence() throws {
        let evidenceID = ContextEvidenceID(rawValue: "proof")
        let evaluation = ContextEvaluationResult(
            checkID: "acceptance",
            checkVersion: "1",
            subjectRunID: ContextRunID(rawValue: "current"),
            result: .pass,
            sourceEvidenceIDs: [evidenceID],
            attributedClaimOnly: false)
        let completed = run("current", execution: .succeeded, evaluation: evaluation)
        let noEvidence = snapshot(runs: [completed])
        XCTAssertEqual(noEvidence.taskRun.state, .blocked)
        XCTAssertTrue(try XCTUnwrap(noEvidence.taskRun.sections.first { $0.kind == .verification }?.items.first?.detail)
            .contains("evidence unavailable"))

        let proof = ContextEvidenceReference(
            evidenceID: evidenceID,
            kind: .report,
            sourceID: ContextSourceID(rawValue: "test"),
            locator: "/tmp/aurelian/report.json",
            jsonPointer: nil,
            digestHex: nil,
            digestScope: nil,
            capturedAt: Date(),
            availability: .current,
            trust: .imported,
            title: "Acceptance report",
            summary: nil)
        let verified = snapshot(runs: [completed], evidence: [proof])
        XCTAssertEqual(verified.taskRun.state, .complete)
        let recovered = snapshot(runs: [run("old", execution: .failed, freshness: .disconnected), completed],
                                 evidence: [proof])
        XCTAssertEqual(recovered.taskRun.state, .complete)
        XCTAssertEqual(recovered.taskRun.sections.first { $0.kind == .verification }?.items.count, 2)
        let item = try XCTUnwrap(verified.taskRun.sections.first { $0.kind == .verification }?.items.first)
        XCTAssertEqual(item.locator, proof.locator)
        XCTAssertEqual(item.runIdentifier, completed.runID.rawValue)
        XCTAssertTrue(try XCTUnwrap(item.detail).contains("Acceptance report (current, imported)"))
        var missing = proof
        missing.availability = .missing
        XCTAssertEqual(snapshot(runs: [completed], evidence: [missing]).taskRun.state, .blocked)
    }

    func testFailedRunPreservesEvidenceAndNamesRecovery() throws {
        let workID = ContextWorkID(rawValue: "task-run-failed")
        let runID = ContextRunID(rawValue: "run-failed")
        let events = [
            ContextWorkflowEvent.make(
                kind: .workDeclared,
                workID: workID,
                producerID: "test",
                producerEpoch: "one",
                producerSeq: 1,
                payload: ContextEventPayload(
                    title: "Verify the sidecar",
                    origin: .importedReport,
                    projectLocator: "/tmp/aurelian")),
            ContextWorkflowEvent.make(
                kind: .runStarted,
                workID: workID,
                producerID: "test",
                producerEpoch: "one",
                producerSeq: 2,
                runID: runID,
                payload: ContextEventPayload(label: "Compile", origin: .importedReport)),
            ContextWorkflowEvent.make(
                kind: .runFinished,
                workID: workID,
                producerID: "test",
                producerEpoch: "one",
                producerSeq: 3,
                runID: runID,
                payload: ContextEventPayload(
                    label: "Compile",
                    outcome: .failed,
                    limitations: ["Compiler output retained"],
                    origin: .importedReport))
        ]
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: events))
        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Imported record",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)

        XCTAssertEqual(snapshot.taskRun.objective, "Verify the sidecar")
        XCTAssertEqual(snapshot.taskRun.state, .failed)
        XCTAssertTrue(snapshot.taskRun.nextAction.contains("retry or revise"))
        XCTAssertTrue(snapshot.taskRun.sections.contains { $0.kind == .verification })
        XCTAssertTrue(
            snapshot.taskRun.sections
                .first(where: { $0.kind == .risks })?
                .items
                .contains(where: { $0.title.contains("Compiler output retained") }) == true)
    }
}

final class ContextTaskRunLayoutTests: XCTestCase {
    private let preferenceKey = "NoSyncContextTaskRunSplitByWorkspace"

    private func snapshot(locator: String?) -> ContextSnapshot {
        var snapshot = ContextSnapshotFactory.sourceObservation(
            directory: locator ?? "",
            workspaceName: "Layout tests",
            followingFolder: true,
            artifacts: [],
            sessionActivity: nil,
            importedWorks: [])
        snapshot.workspaceLocator = locator
        snapshot.taskRun = ContextTaskRunProjection(
            objective: "Verify Task Run layout",
            state: .working,
            stateDetail: nil,
            blocker: nil,
            blockerResolver: nil,
            approval: nil,
            nextAction: "Inspect evidence",
            nextOwner: "Chief",
            sections: [
                ContextTaskRunSection(
                    kind: .memory,
                    items: [ContextTaskRunSectionItem(
                        title: "Not considered",
                        detail: "Context records are evidence, not durable-memory authority",
                        locator: nil,
                        evidenceIdentifier: nil)])
            ])
        return snapshot
    }

    private func child(label: String, in view: NSView) -> NSView? {
        if view.accessibilityLabel() == label {
            return view
        }
        for descendant in view.subviews {
            if let match = child(label: label, in: descendant) {
                return match
            }
        }
        return nil
    }

    func testSplitPersistsPerWorkspaceAndResetsWithoutLocator() throws {
        let locator = "/tmp/context-task-run-layout-\(UUID().uuidString)"
        defer {
            var preferences = iTermUserDefaults.userDefaults().dictionary(forKey: preferenceKey) ?? [:]
            preferences.removeValue(forKey: locator)
            iTermUserDefaults.userDefaults().set(preferences, forKey: preferenceKey)
        }

        let view = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 700))
        view.apply(iTermContextSnapshot(snapshot(locator: locator)))
        view.layoutSubtreeIfNeeded()

        let review = try XCTUnwrap(child(label: "Task Run review", in: view))
        let operations = try XCTUnwrap(child(label: "Operations", in: view))
        let divider = try XCTUnwrap(child(label: "Review and operations divider", in: view))
        let usableHeight = review.frame.height + operations.frame.height
        XCTAssertEqual(operations.frame.height / usableHeight, 0.36, accuracy: 0.01)
        XCTAssertEqual(divider.frame.height, max(10, iTermWorkspaceChromeSize(10)), accuracy: 0.01)

        let collapse = try XCTUnwrap(child(label: "Collapse operations", in: operations) as? NSButton)
        XCTAssertTrue(collapse.acceptsFirstResponder)
        XCTAssertGreaterThanOrEqual(collapse.frame.width, 28)
        XCTAssertGreaterThanOrEqual(collapse.frame.height, 28)

        XCTAssertTrue(divider.accessibilityPerformDecrement())
        view.layoutSubtreeIfNeeded()
        let adjustedHeight = operations.frame.height

        let reopened = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 700))
        reopened.apply(iTermContextSnapshot(snapshot(locator: locator)))
        reopened.layoutSubtreeIfNeeded()
        let reopenedOperations = try XCTUnwrap(child(label: "Operations", in: reopened))
        XCTAssertEqual(reopenedOperations.frame.height, adjustedHeight, accuracy: 0.5)

        reopened.apply(iTermContextSnapshot(snapshot(locator: nil)))
        reopened.layoutSubtreeIfNeeded()
        let resetReview = try XCTUnwrap(child(label: "Task Run review", in: reopened))
        let resetOperations = try XCTUnwrap(child(label: "Operations", in: reopened))
        XCTAssertEqual(
            resetOperations.frame.height / (resetReview.frame.height + resetOperations.frame.height),
            0.36,
            accuracy: 0.01)
    }

    func testReviewFocusSurvivesStateUpdateAndSessionSelectionRevealsVerification() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false)
        let view = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 700))
        window.contentView = view
        var state = snapshot(locator: "/tmp/focus-layout-test")
        state.taskRun.sections.append(ContextTaskRunSection(
            kind: .verification,
            items: [ContextTaskRunSectionItem(
                title: "Compile",
                detail: "Verification not recorded",
                locator: nil,
                evidenceIdentifier: nil,
                runIdentifier: "compile")]))
        state.runs = [ContextSnapshotRun(
            runID: ContextRunID(rawValue: "compile"),
            label: "Compile",
            executionLabel: "Succeeded",
            durationLabel: nil,
            policyLine: nil,
            metricsLine: nil,
            inspectTitle: nil,
            inspectLocator: nil,
            steps: [],
            limitations: [])]
        view.apply(iTermContextSnapshot(state))
        view.layoutSubtreeIfNeeded()

        let review = try XCTUnwrap(child(label: "Task Run review", in: view))
        let disclosure = try XCTUnwrap(child(label: "Show Memory decision", in: review) as? NSButton)
        XCTAssertTrue(window.makeFirstResponder(disclosure))
        state.taskRun.state = .blocked
        state.taskRun.blocker = "Verification not recorded"
        view.apply(iTermContextSnapshot(state))
        let replacement = try XCTUnwrap(child(label: "Show Memory decision", in: review) as? NSButton)
        XCTAssertTrue(window.firstResponder === replacement)

        let operations = try XCTUnwrap(child(label: "Operations", in: view))
        let tabs = try XCTUnwrap(operations.subviews.first { $0 is NSSegmentedControl } as? NSSegmentedControl)
        tabs.selectedSegment = 2
        tabs.sendAction(tabs.action, to: tabs.target)
        view.layoutSubtreeIfNeeded()
        let action = try XCTUnwrap(child(label: "Review evidence for Compile", in: operations) as? NSButton)
        XCTAssertTrue(window.makeFirstResponder(action))
        action.performClick(nil)
        XCTAssertEqual(tabs.selectedSegment, 2)
        XCTAssertTrue(window.firstResponder === action)
        XCTAssertNotNil(child(label: "Hide Verification", in: review))

        state.workID = ContextWorkID(rawValue: "another-work")
        view.apply(iTermContextSnapshot(state))
        XCTAssertNotNil(child(label: "Show Verification", in: review))
        XCTAssertEqual(tabs.selectedSegment, 2)
    }

    func testDividerSnapsOnReleaseAndShortHeightKeyboardResizeChangesGeometry() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false)
        let view = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 700))
        window.contentView = view
        view.apply(iTermContextSnapshot(snapshot(locator: nil)))
        view.layoutSubtreeIfNeeded()
        let divider = try XCTUnwrap(child(label: "Review and operations divider", in: view))
        let operations = try XCTUnwrap(child(label: "Operations", in: view))
        func mouse(_ type: NSEvent.EventType, y: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type,
                location: NSPoint(x: 150, y: y),
                modifierFlags: [],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1))
        }
        divider.mouseDown(with: try mouse(.leftMouseDown, y: 350))
        divider.mouseDragged(with: try mouse(.leftMouseDragged, y: 100))
        XCTAssertGreaterThan(operations.frame.height, 60)
        divider.mouseUp(with: try mouse(.leftMouseUp, y: 100))
        XCTAssertEqual(operations.frame.height, iTermWorkspaceChromeSize(36), accuracy: 1)

        let compact = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 280))
        let shortWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 280),
            styleMask: [.titled],
            backing: .buffered,
            defer: false)
        shortWindow.contentView = compact
        compact.apply(iTermContextSnapshot(snapshot(locator: nil)))
        compact.layoutSubtreeIfNeeded()
        let shortOperations = try XCTUnwrap(child(label: "Operations", in: compact))
        let restore = try XCTUnwrap(child(label: "Restore operations", in: shortOperations) as? NSButton)
        restore.performClick(nil)
        compact.layoutSubtreeIfNeeded()
        let height = shortOperations.frame.height
        let shortDivider = try XCTUnwrap(child(label: "Review and operations divider", in: compact))
        XCTAssertTrue(shortDivider.accessibilityPerformDecrement())
        compact.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(shortOperations.frame.height, height)

        let severeWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 150),
            styleMask: [.titled],
            backing: .buffered,
            defer: false)
        let severe = iTermContextWorkView(frame: NSRect(x: 0, y: 0, width: 300, height: 150))
        severeWindow.contentView = severe
        severe.apply(iTermContextSnapshot(snapshot(locator: nil)))
        severe.layoutSubtreeIfNeeded()
        let severeOperations = try XCTUnwrap(child(label: "Operations", in: severe))
        let severeRestore = try XCTUnwrap(child(label: "Restore operations", in: severeOperations) as? NSButton)
        severeRestore.performClick(nil)
        severe.layoutSubtreeIfNeeded()
        let severeReview = try XCTUnwrap(child(label: "Task Run review", in: severe))
        let severeDivider = try XCTUnwrap(child(label: "Review and operations divider", in: severe))
        let available = 150 - severeDivider.frame.height
        let header = min(iTermWorkspaceChromeSize(36), available)
        XCTAssertGreaterThanOrEqual(severeReview.frame.height, min(iTermWorkspaceChromeSize(84), available - header))
        XCTAssertGreaterThanOrEqual(severeOperations.frame.height, header)
    }
}
