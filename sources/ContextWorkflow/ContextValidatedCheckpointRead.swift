// A validated byte-bound read index, not a persistence schema or an admission capability.
import Foundation

enum ContextCheckpointReadPolicy { case validateEveryRead, reuseValidatedBytes }
struct ContextValidatedCheckpointSnapshot<Value> {
    let digest: String?
    let value: Value
}

// Owner must serialize every call/clear with its own lock. Never trusts mtime, length,
// a producer version, or a local write counter. Re-read persisted bytes on every operation.
// A changed/unavailable/corrupt snapshot drops the prior value before returning/throwing.
final class ContextValidatedCheckpointRead<Value> {
    private let policy: ContextCheckpointReadPolicy
    private var cached: ContextValidatedCheckpointSnapshot<Value>?
    private(set) var retainedCheckpointBytes = 0 // Original byte count, NOT decoded heap/RSS.
    init(policy: ContextCheckpointReadPolicy) { self.policy = policy }
    func clear() { cached = nil; retainedCheckpointBytes = 0 }
    func validate(_ bytes: Data?, sample: inout ContextCheckpointReadSample,
                  requiresFingerprint: Bool = false,
                  decode: (Data?, inout ContextCheckpointReadSample) throws -> Value) throws -> ContextValidatedCheckpointSnapshot<Value> {
        do {
            guard (bytes?.count ?? 0) <= AuthoredWorkCodec.maximumLedgerBytes else { throw AuthoredWorkError.corruptStore }
            let digest: String?
            if policy == .reuseValidatedBytes || requiresFingerprint {
                digest = sample.measure(.hashing) { bytes.map { ContextWorkHash.sha256Hex($0) } }
            } else { digest = nil }
            if policy == .reuseValidatedBytes, let cached = cached, cached.digest == digest {
                sample.cacheHit = true
                return cached
            }
            clear()
            let value = try decode(bytes, &sample)
            let snapshot = ContextValidatedCheckpointSnapshot(digest: digest, value: value)
            if policy == .reuseValidatedBytes { cached = snapshot; retainedCheckpointBytes = bytes?.count ?? 0 }
            return snapshot
        } catch { clear(); throw error }
    }
}
