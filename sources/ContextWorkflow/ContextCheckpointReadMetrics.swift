// Content-free, opt-in isolated read characterization. Never a Web callback or authority.
import Foundation

enum ContextCheckpointReadDomain: String { case authored, observation }
enum ContextCheckpointReadPhase: String { case queue, io, hashing, decoding, validation, indexing, lookup }

struct ContextCheckpointReadSample {
    let enabled: Bool
    var bytes = 0
    var cacheHit = false
    var succeeded = false
    var nanoseconds: [String: UInt64] = [:]
    var calls: [String: Int] = [:]

    mutating func measure<T>(_ phase: ContextCheckpointReadPhase, _ operation: () throws -> T) rethrows -> T {
        guard enabled else { return try operation() }
        let start = DispatchTime.now().uptimeNanoseconds
        defer {
            nanoseconds[phase.rawValue, default: 0] += DispatchTime.now().uptimeNanoseconds - start
            calls[phase.rawValue, default: 0] += 1
        }
        return try operation()
    }
}

struct ContextCheckpointReadStatistics: Codable {
    var reads = 0
    var failures = 0
    var cacheHits = 0
    var bytes = 0
    var nanoseconds: [String: UInt64] = [:]
    var calls: [String: Int] = [:]
}

// Aggregates a fixed set of domains/phases, not unbounded per-read traces. No identities,
// digests, titles, bodies, paths or locators. Snapshot/reset never calls into a store.
final class ContextCheckpointReadDiagnostics {
    private let lock = NSLock()
    private var statistics: [String: ContextCheckpointReadStatistics] = [:]
    func record(_ sample: ContextCheckpointReadSample, domain: ContextCheckpointReadDomain) {
        lock.lock(); defer { lock.unlock() }
        var value = statistics[domain.rawValue] ?? ContextCheckpointReadStatistics()
        value.reads += 1
        value.failures += sample.succeeded ? 0 : 1
        value.cacheHits += sample.cacheHit ? 1 : 0
        value.bytes += sample.bytes
        for (phase, time) in sample.nanoseconds { value.nanoseconds[phase, default: 0] += time }
        for (phase, count) in sample.calls { value.calls[phase, default: 0] += count }
        statistics[domain.rawValue] = value
    }
    func snapshot() -> [String: ContextCheckpointReadStatistics] {
        lock.lock(); defer { lock.unlock() }
        return statistics
    }
    func reset() {
        lock.lock(); defer { lock.unlock() }
        statistics.removeAll()
    }
}
