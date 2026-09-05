//
//  ContextWorkLiveIngestTests.swift
//  ModernTests
//
//  Live producer ingest. Fixture playback is labeled synthetic, not live.
//

import XCTest
@testable import iTerm2SharedARC

final class ContextWorkLiveIngestTests: XCTestCase {
    func testHostDirectoryWinsOverPayloadCwd() throws {
        let json = """
        {"kind":"run.started","producer_id":"p","producer_epoch":"e","producer_seq":1,
         "work_id":"w1","run_id":"r1","title":"T","project_locator":"/evil","cwd":"/evil"}
        """.data(using: .utf8)!
        let host = ContextWorkHostBinding(sessionID: "sess-a", directory: "/tmp/real")
        let event = try ContextWorkLiveIngest.ingest(jsonData: json, host: host)
        XCTAssertEqual(event.payload.projectLocator, "/tmp/real")
        XCTAssertEqual(event.payload.sessionID, "sess-a")
        XCTAssertEqual(event.payload.origin, .liveProducer)
        XCTAssertEqual(event.workID.rawValue, "w1")
    }

    func testMissingWorkIDUsesSessionNotCwd() throws {
        let json = """
        {"kind":"work.declared","producer_id":"p","producer_epoch":"e","producer_seq":1,"title":"T"}
        """.data(using: .utf8)!
        let a = try ContextWorkLiveIngest.ingest(
            jsonData: json,
            host: ContextWorkHostBinding(sessionID: "s1", directory: "/same"))
        let b = try ContextWorkLiveIngest.ingest(
            jsonData: json,
            host: ContextWorkHostBinding(sessionID: "s2", directory: "/same"))
        XCTAssertEqual(a.workID.rawValue, "live:s1")
        XCTAssertEqual(b.workID.rawValue, "live:s2")
        XCTAssertNotEqual(a.workID, b.workID)
    }

    func testUnknownKindIsRejected() {
        let json = """
        {"kind":"shell.exec","producer_id":"p","producer_epoch":"e","producer_seq":1}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try ContextWorkLiveIngest.ingest(
            jsonData: json,
            host: ContextWorkHostBinding(sessionID: "s", directory: "/tmp"))) { error in
            XCTAssertEqual((error as? ContextIngestError)?.code, .unsupportedSchema)
        }
    }

    func testOversizedEventRejected() {
        let huge = Data(repeating: 0x7b, count: ContextWorkLimits.maxEventBytes + 1)
        XCTAssertThrowsError(try ContextWorkLiveIngest.ingest(
            jsonData: huge,
            host: ContextWorkHostBinding(sessionID: "s", directory: "/tmp"))) { error in
            XCTAssertEqual((error as? ContextIngestError)?.code, .oversized)
        }
    }

    func testPromptFieldIsRedactedBeforeBind() throws {
        let json = """
        {"kind":"work.declared","producer_id":"p","producer_epoch":"e","producer_seq":1,
         "title":"T","prompt":"SECRET"}
        """.data(using: .utf8)!
        let event = try ContextWorkLiveIngest.ingest(
            jsonData: json,
            host: ContextWorkHostBinding(sessionID: "s", directory: "/tmp"))
        XCTAssertEqual(event.payload.title, "T")
        XCTAssertNil(event.payload.waitingReason)
    }

    func testDuplicateEventIDIsIdempotent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let hub = ContextWorkLiveHub(store: ContextWorkStore(rootURL: root))
        let json = """
        {"kind":"work.declared","event_id":"fixed","producer_id":"p","producer_epoch":"e",
         "producer_seq":1,"work_id":"w","title":"T"}
        """.data(using: .utf8)!
        let host = ContextWorkHostBinding(sessionID: "s", directory: "/tmp")
        let first = try ContextWorkLiveIngest.ingest(jsonData: json, host: host)
        let second = try ContextWorkLiveIngest.ingest(jsonData: json, host: host)
        XCTAssertEqual(try hub.record(first), 1)
        XCTAssertEqual(try hub.record(second), 0)
        XCTAssertEqual(hub.store.loadAllEvents(workID: first.workID).count, 1)
    }

    func testStaleHeartbeatEmitsDisconnectWithoutSuccess() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let hub = ContextWorkLiveHub(store: ContextWorkStore(rootURL: root))
        let t0 = Date(timeIntervalSince1970: 1_000)
        var start = ContextWorkflowEvent.make(
            kind: .runStarted,
            workID: ContextWorkID(rawValue: "w-live"),
            producerID: "p",
            producerEpoch: "e",
            producerSeq: 1,
            receivedAt: t0,
            runID: ContextRunID(rawValue: "r1"),
            payload: ContextEventPayload(title: "T", origin: .liveProducer, sessionID: "s"))
        XCTAssertEqual(try hub.record(start), 1)
        let disconnected = try hub.markDisconnectedIfStale(now: t0.addingTimeInterval(16), threshold: 15)
        XCTAssertEqual(disconnected.count, 1)
        XCTAssertEqual(disconnected.first?.kind, .observationDisconnected)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: hub.store.loadAllEvents(workID: start.workID)))
        XCTAssertEqual(reduced.runs.first?.execution, .running)
        XCTAssertEqual(reduced.runs.first?.freshness, .disconnected)
        XCTAssertNotEqual(reduced.runs.first?.execution, .succeeded)
        let again = try hub.markDisconnectedIfStale(now: t0.addingTimeInterval(30), threshold: 15)
        XCTAssertTrue(again.isEmpty)
    }

    func testSyntheticPlaybackIsLabeledNotLiveTransport() throws {
        let events = ContextWorkSyntheticWorkflow.events()
        XCTAssertEqual(events.first?.producerID, "synthetic")
        XCTAssertEqual(events.first?.payload.origin, .liveProducer)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: events))
        XCTAssertEqual(reduced.runs.count, 1)
        XCTAssertEqual(reduced.runs.first?.execution, .succeeded)
        XCTAssertEqual(reduced.runs.first?.evaluation?.result, .pass)
        XCTAssertEqual((reduced.stepsByRun[reduced.runs[0].runID] ?? []).count, 3)
        XCTAssertEqual(reduced.evidence.count, 1)
        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Following session",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
        XCTAssertEqual(snapshot.runs.count, 1)
        XCTAssertNil(snapshot.runs.first?.policyLine)
    }

    func testReconcileDoesNotDoubleCountWhenEventIDsMatch() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let hub = ContextWorkLiveHub(store: ContextWorkStore(rootURL: root))
        let events = ContextWorkSyntheticWorkflow.events(workID: ContextWorkID(rawValue: "live:recon"))
        for event in events {
            _ = try hub.record(event)
        }
        for event in events {
            _ = try hub.record(event)
        }
        let stored = hub.store.loadAllEvents(workID: ContextWorkID(rawValue: "live:recon"))
        XCTAssertEqual(stored.count, events.count)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: stored))
        XCTAssertEqual(reduced.runs.count, 1)
        XCTAssertEqual(reduced.evidence.count, 1)
    }

    func testCoordinatorFollowsLiveWorkForSession() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let hub = ContextWorkLiveHub(store: ContextWorkStore(rootURL: root))
        let events = ContextWorkSyntheticWorkflow.events(
            workID: ContextWorkID(rawValue: "live:sess-coord"),
            sessionID: "sess-coord")
        for event in events.prefix(2) {
            _ = try hub.record(event)
        }
        let reader = iTermContextWorkCoordinator(storeRoot: root)
        var snapshot: ContextSnapshot?
        reader.updateSourceDirectory(
            "/tmp/synthetic",
            workspaceName: "synthetic",
            followingFolder: true,
            sessionGUID: "sess-coord",
            artifacts: [],
            sessionActivity: nil) { objc in
                snapshot = objc.snapshot
            }
        XCTAssertEqual(snapshot?.workID.rawValue, "live:sess-coord")
        XCTAssertEqual(snapshot?.originLabel, "Following session")
        XCTAssertEqual(snapshot?.runs.first?.executionLabel, "Running")
    }

    func testActivityLogRecordsBashAndCompletesOnClear() {
        ContextSessionActivityLog.shared.resetForTests()
        defer { ContextSessionActivityLog.shared.resetForTests() }
        let session = "sess-activity"
        ContextSessionActivityLog.shared.apply(
            sessionID: session,
            status: "working",
            detail: "Bash: curl --fail http://127.0.0.1:11434/api/show",
            detailCleared: false)
        ContextSessionActivityLog.shared.apply(
            sessionID: session,
            status: "working",
            detail: "Read: examples/openai_capability_boundary/shadow_agent.py",
            detailCleared: false)
        var lines = ContextSessionActivityLog.shared.lines(sessionID: session)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].tool, "Bash")
        XCTAssertTrue(lines[0].detail.contains("curl"))
        XCTAssertEqual(lines[0].stateLabel, "running")
        XCTAssertEqual(lines[1].tool, "Read")
        XCTAssertEqual(lines[1].symbolName, "doc")
        ContextSessionActivityLog.shared.apply(
            sessionID: session,
            status: "working",
            detail: nil,
            detailCleared: true)
        lines = ContextSessionActivityLog.shared.lines(sessionID: session)
        XCTAssertEqual(lines.map(\.stateLabel), ["done", "done"])
    }

    func testCoordinatorResetReturnsToSource() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ContextWorkStore(rootURL: root)
        let work = ContextWorkID(rawValue: "imported-1")
        let event = ContextWorkflowEvent.make(
            kind: .workDeclared,
            workID: work,
            producerID: "import",
            producerEpoch: "e",
            producerSeq: 1,
            payload: ContextEventPayload(title: "Imported trial", origin: .importedReport))
        try store.append(
            events: [event],
            title: "Imported trial",
            origin: .importedReport,
            projectLocator: "/tmp/repo",
            sourceID: ContextSourceID(rawValue: "import"))
        let coordinator = iTermContextWorkCoordinator(storeRoot: root)
        coordinator.updateSourceDirectory(
            "/tmp/repo",
            workspaceName: "repo",
            followingFolder: true,
            sessionGUID: "s",
            artifacts: [],
            sessionActivity: nil) { _ in }
        coordinator.selectWorkID(work.rawValue)
        var snapshot = coordinator.currentSnapshot()
        XCTAssertTrue(snapshot.canReset)
        XCTAssertEqual(snapshot.workID, work)
        coordinator.resetToSource()
        snapshot = coordinator.currentSnapshot()
        XCTAssertFalse(snapshot.canReset)
        XCTAssertTrue(snapshot.workID.rawValue.hasPrefix("sourceobs:"))
        XCTAssertEqual(snapshot.originLabel, "Following session")
    }
}

final class ContextWorkspaceScriptsTests: XCTestCase {
    func testParsesMultilineSetupAndRun() {
        let text = """
        [scripts]
        setup = \"\"\"
        python3 -m venv .venv
        .venv/bin/pip install -e .
        \"\"\"
        run = "python3 -m pytest"
        """
        let scripts = ContextWorkspaceScripts.parse(text)
        XCTAssertTrue(scripts.setup?.contains("python3 -m venv") == true)
        XCTAssertEqual(scripts.run, "python3 -m pytest")
    }

    func testIgnoresOtherTables() {
        let text = """
        [other]
        setup = "nope"
        [scripts]
        run = "make test"
        """
        let scripts = ContextWorkspaceScripts.parse(text)
        XCTAssertNil(scripts.setup)
        XCTAssertEqual(scripts.run, "make test")
    }

    func testEmptyFileIsEmptyScripts() {
        XCTAssertEqual(ContextWorkspaceScripts.parse(""), ContextWorkspaceScripts.Scripts())
    }

    func testEncodeRoundTrip() {
        let original = ContextWorkspaceScripts.Scripts(
            setup: "python3 -m venv .venv\n.venv/bin/pip install -e .",
            run: "python3 -m pytest")
        let parsed = ContextWorkspaceScripts.parse(ContextWorkspaceScripts.encode(original))
        XCTAssertEqual(parsed.setup?.trimmingCharacters(in: .newlines), original.setup)
        XCTAssertEqual(parsed.run?.trimmingCharacters(in: .newlines), original.run)
    }
}
