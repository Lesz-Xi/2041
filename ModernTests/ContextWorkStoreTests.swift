//
//  ContextWorkStoreTests.swift
//  ModernTests
//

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
    }
}
