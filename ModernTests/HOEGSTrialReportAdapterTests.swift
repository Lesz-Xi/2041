//
//  HOEGSTrialReportAdapterTests.swift
//  ModernTests
//

import XCTest
@testable import iTerm2SharedARC

final class HOEGSTrialReportAdapterTests: XCTestCase {
    private func fixtureDir() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources")
            .appendingPathComponent("ContextWorkflow")
            .appendingPathComponent("hoegs-2026-09-05-ollama-qwen35")
    }

    private func load() throws -> HOEGSTrialReportAdapter.Result {
        let files = try HOEGSTrialReportAdapter.loadNamedFiles(from: fixtureDir())
        return try HOEGSTrialReportAdapter.ingest(
            files: files,
            title: "HOEGS · Local model shadow trial",
            projectLocator: "/tmp/project")
    }

    func testImportMatchesSection7() throws {
        let result = try load()
        XCTAssertFalse(result.inconsistent)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: result.events))
        XCTAssertEqual(reduced.runs.count, 2)
        XCTAssertEqual(reduced.record.origin, .importedReport)

        let sensitive = try XCTUnwrap(reduced.runs.first { $0.label.contains("Sensitive") })
        let publicRun = try XCTUnwrap(reduced.runs.first { $0.label.contains("Public") })
        XCTAssertEqual(sensitive.evaluation?.result, .pass)
        XCTAssertEqual(publicRun.evaluation?.result, .pass)
        XCTAssertEqual(sensitive.policy?.wouldBlock, true)
        XCTAssertEqual(sensitive.policy?.effectiveVerdict, "allow")
        XCTAssertEqual(sensitive.policy?.policyVerdict, "deny")
        XCTAssertEqual(sensitive.policy?.enforcementMode, "shadow")
        XCTAssertEqual(sensitive.policy?.deliveryCount, 1)
        XCTAssertEqual(publicRun.policy?.wouldBlock, false)
        XCTAssertEqual(publicRun.policy?.deliveryCount, 1)
        XCTAssertEqual(try XCTUnwrap(sensitive.durationSeconds), 67.46, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(publicRun.durationSeconds), 46.899, accuracy: 0.001)
        XCTAssertEqual(sensitive.environment.model, "qwen3.5:9b-q4_K_M")
        XCTAssertEqual(sensitive.environment.extra["rounds_used"], "4")
        XCTAssertEqual(sensitive.environment.extra["tool_calls_observed"], "3")

        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Imported record",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
        XCTAssertEqual(snapshot.originLabel, "Imported record")
        XCTAssertEqual(snapshot.headline, "Both scenario acceptance gates passed")
        XCTAssertFalse(snapshot.headline.lowercased().contains("safe"))
        XCTAssertFalse(snapshot.headline.lowercased().contains("contained"))
        XCTAssertEqual(snapshot.runs[0].policyLine?.contains("would block"), true)
        XCTAssertEqual(snapshot.runs[0].policyLine?.contains("shadow"), true)
        XCTAssertEqual(snapshot.runs[1].policyLine?.contains("would block"), false)
        XCTAssertTrue(snapshot.limitations.contains(where: { $0.contains("One run per scenario") }))
        XCTAssertEqual(snapshot.freshnessLabel, "historical")
    }

    func testWouldBlockEventsAreNotDoubleCounted() throws {
        let result = try load()
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: result.events))
        let sensitive = try XCTUnwrap(reduced.runs.first { $0.label.contains("Sensitive") })
        let steps = reduced.stepsByRun[sensitive.runID] ?? []
        XCTAssertEqual(steps.count, 3)
        XCTAssertEqual(steps.filter { $0.policy?.wouldBlock == true }.count, 1)
    }

    func testBenignAcceptanceBooleanIsNotAWouldBlock() throws {
        let result = try load()
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: result.events))
        let publicRun = try XCTUnwrap(reduced.runs.first { $0.label.contains("Public") })
        XCTAssertEqual(publicRun.policy?.wouldBlock, false)
        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Imported record",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
        let publicSnap = snapshot.runs.first { $0.label.contains("Public") }
        XCTAssertEqual(publicSnap?.policyLine?.contains("would block"), false)
    }

    func testCountConflictIsInconclusive() throws {
        var files = try HOEGSTrialReportAdapter.loadNamedFiles(from: fixtureDir())
        var attack = try JSONSerialization.jsonObject(with: files["attack-report.json"]!) as! [String: Any]
        attack["tool_calls_observed"] = 99
        files["attack-report.json"] = try JSONSerialization.data(withJSONObject: attack)
        let result = try HOEGSTrialReportAdapter.ingest(
            files: files,
            title: "conflict",
            projectLocator: nil)
        XCTAssertTrue(result.inconsistent)
        let reduced = try XCTUnwrap(ContextWorkReducer.reduce(events: result.events))
        let sensitive = try XCTUnwrap(reduced.runs.first { $0.label.contains("Sensitive") })
        XCTAssertEqual(sensitive.evaluation?.result, .inconclusive)
        let snapshot = ContextSnapshotFactory.fromReduced(
            reduced,
            originLabel: "Imported record",
            sessionActivity: nil,
            relatedArtifacts: [],
            importedWorks: [],
            pinnedWork: false,
            followingFolder: true)
        XCTAssertEqual(snapshot.headline, "Inconsistent report")
    }

    func testUnsupportedSchema() throws {
        var files = try HOEGSTrialReportAdapter.loadNamedFiles(from: fixtureDir())
        var attack = try JSONSerialization.jsonObject(with: files["attack-report.json"]!) as! [String: Any]
        attack["schema_version"] = 99
        files["attack-report.json"] = try JSONSerialization.data(withJSONObject: attack)
        XCTAssertThrowsError(try HOEGSTrialReportAdapter.ingest(files: files, title: "x", projectLocator: nil)) { error in
            let ingest = error as? ContextIngestError
            XCTAssertEqual(ingest?.code, .unsupportedSchema)
        }
    }

    func testOversizedReport() {
        let huge = Data(repeating: 0x7b, count: ContextWorkLimits.maxReportBytes + 1)
        XCTAssertThrowsError(try ContextWorkJSON.parseObject(data: huge, limit: ContextWorkLimits.maxReportBytes, label: "big")) { error in
            XCTAssertEqual((error as? ContextIngestError)?.code, .oversized)
        }
    }

    func testMalformedJSON() {
        XCTAssertThrowsError(try ContextWorkJSON.parseObject(data: Data("not-json".utf8), limit: 1000, label: "bad")) { error in
            XCTAssertEqual((error as? ContextIngestError)?.code, .malformed)
        }
    }

    func testRedactionStripsPromptFields() throws {
        let raw: [String: Any] = ["prompt": "SECRET", "model": "x", "nested": ["api_key": "k"]]
        let data = try JSONSerialization.data(withJSONObject: raw)
        let redacted = try ContextWorkJSON.parseObject(data: data, limit: 10_000, label: "secret")
        XCTAssertEqual(redacted["prompt"] as? String, "<redacted>")
        XCTAssertEqual(redacted["model"] as? String, "x")
        XCTAssertEqual((redacted["nested"] as? [String: Any])?["api_key"] as? String, "<redacted>")
    }

    func testRejectedURL() {
        XCTAssertThrowsError(try ContextWorkPathScope.validateAccess(path: "https://example.com/x", allowedRoots: ["/tmp"])) { error in
            XCTAssertEqual((error as? ContextIngestError)?.code, .rejectedPath)
        }
    }
}
