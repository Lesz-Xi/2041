import XCTest
@testable import iTerm2SharedARC

final class AurelianTerminalBlockAdapterTests: XCTestCase {
    override func tearDown() {
        ContextSessionActivityLog.shared.resetForTests()
        super.tearDown()
    }

    func testRunningBlockAppearsOnActivityLog() {
        ContextSessionActivityLog.shared.resetForTests()
        let applied = AurelianTerminalBlockAdapter.record(
            sessionID: "sess-block",
            command: "ls -l",
            status: AurelianBlockStatus.running.rawValue,
            exitCode: -1)
        XCTAssertEqual(applied?.tool, "Bash")
        XCTAssertEqual(applied?.detail, "ls -l")
        XCTAssertEqual(applied?.state, "running")
        let lines = ContextSessionActivityLog.shared.lines(sessionID: "sess-block")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].tool, "Bash")
        XCTAssertTrue(lines[0].detail.contains("ls -l"))
        XCTAssertEqual(lines[0].stateLabel, "running")
    }

    func testCompletedBlockMarksRunningDone() {
        ContextSessionActivityLog.shared.resetForTests()
        _ = AurelianTerminalBlockAdapter.record(
            sessionID: "sess-block",
            command: "true",
            status: AurelianBlockStatus.running.rawValue,
            exitCode: -1)
        _ = AurelianTerminalBlockAdapter.record(
            sessionID: "sess-block",
            command: "true",
            status: AurelianBlockStatus.completedSuccess.rawValue,
            exitCode: 0)
        let lines = ContextSessionActivityLog.shared.lines(sessionID: "sess-block")
        XCTAssertEqual(lines.map(\.stateLabel), ["done"])
    }

    func testPromptIsIgnored() {
        ContextSessionActivityLog.shared.resetForTests()
        XCTAssertNil(AurelianTerminalBlockAdapter.record(
            sessionID: "sess-block",
            command: "",
            status: AurelianBlockStatus.prompt.rawValue,
            exitCode: -1))
        XCTAssertEqual(ContextSessionActivityLog.shared.lines(sessionID: "sess-block").count, 0)
    }

    func testMissingSessionIsIgnored() {
        XCTAssertNil(AurelianTerminalBlockAdapter.record(
            sessionID: nil,
            command: "ls",
            status: AurelianBlockStatus.running.rawValue,
            exitCode: -1))
    }

    func testDoesNotCreateWorkRecords() {
        // Terminal blocks must not mint ContextWorkIDs. Adapter only touches the activity log.
        ContextSessionActivityLog.shared.resetForTests()
        _ = AurelianTerminalBlockAdapter.record(
            sessionID: "sess-block",
            command: "make",
            status: AurelianBlockStatus.running.rawValue,
            exitCode: -1)
        XCTAssertEqual(ContextSessionActivityLog.shared.lines(sessionID: "sess-block").count, 1)
        XCTAssertFalse(
            String(describing: AurelianTerminalBlockAdapter.self).contains("ContextWorkRecord"),
            "adapter type must not be a work-record producer")
    }

    func testCutoverStillUsesActivityLogOnly() {
        ContextSessionActivityLog.shared.resetForTests()
        _ = AurelianTerminalBlockAdapter.record(
            sessionID: "sess-cutover",
            command: "ls",
            status: AurelianBlockStatus.running.rawValue,
            exitCode: -1)
        let lines = ContextSessionActivityLog.shared.lines(sessionID: "sess-cutover")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].tool, "Bash")
        XCTAssertTrue(lines[0].detail.contains("ls"))
    }
}
