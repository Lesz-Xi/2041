import XCTest
@testable import iTerm2SharedARC

final class RustCoreThroughputTests: XCTestCase {
    func testFeedBytesYesFlood() {
        let engine = AurelianEngine(cols: 120, rows: 50, maxScrollback: 100_000)
        let line = Data(repeating: 0x79, count: 80) + Data([0x0d, 0x0a])
        var payload = Data()
        payload.reserveCapacity(line.count * 2048)
        for _ in 0..<2048 {
            payload.append(line)
        }
        measure {
            engine.feed(payload)
        }
        XCTAssertEqual(engine.lastStatus, 0)
    }
}
