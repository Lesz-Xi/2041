// Isolated native namespace/persistence foundation, NOT running-app ingest or archive-import UI.
// Observation ledger and authored ledger use separate native roots and transactions. Namespace
// publication precedes capture; namespace snapshot stays locked across association publication.
import Foundation

enum ContextObservationNamespaceOrigin: String, Codable { case nativeFreshIngress, unqualifiedLegacy }
enum ContextObservationRetentionError: String, Error { case mainThread, unqualifiedSource }
struct ContextObservationNamespaceRecord: Codable, Equatable {
    let id: UUID
    let projectID: UUID
    let adapter: ContextObservationAdapterNamespace
    let origin: ContextObservationNamespaceOrigin
    var revoked = false
    var failure: AuthoredWorkError?
    // Absent in incumbent v1 records. A true marker is a content-free, irrevocable
    // namespace tombstone, not permission to recreate the source or import old bytes.
    var payloadsDeleted: Bool?
}
final class ContextDurableObservationSource {
    let namespace: ContextObservationNamespaceRecord
    fileprivate let owner: UUID
    fileprivate init(namespace: ContextObservationNamespaceRecord, owner: UUID) {
        self.namespace = namespace; self.owner = owner
    }
}

struct ContextQualifiedObservationLedger: Codable {
    static let schemaVersion = "aurelian.native-observation.checkpoint.v1"
    let schema: String
    init() { schema = Self.schemaVersion }
    var namespaces: [String: ContextObservationNamespaceRecord] = [:]
    var histories: [String: [String: ContextQualifiedObservationEnvelope]] = [:]

    static func decode(_ bytes: Data?) throws -> Self {
        var sample = ContextCheckpointReadSample(enabled: false)
        return try decode(bytes, sample: &sample)
    }
    static func decode(_ bytes: Data?, sample: inout ContextCheckpointReadSample) throws -> Self {
        guard let bytes = bytes, bytes.count <= AuthoredWorkCodec.maximumLedgerBytes else { throw AuthoredWorkError.corruptStore }
        let ledger: Self
        do { ledger = try sample.measure(.decoding) { try JSONDecoder().decode(Self.self, from: bytes) } }
        catch { throw AuthoredWorkError.corruptStore }
        guard ledger.schema == schemaVersion else { throw AuthoredWorkError.unsupportedSchema }
        try sample.measure(.validation) { try ledger.validate() }
        return ledger
    }
    func validate() throws {
        guard namespaces.count <= ContextObservationAdmissionCatalog.maximumSources else { throw AuthoredWorkError.corruptStore }
        for (id, record) in namespaces {
            guard id == record.id.uuidString,
                  record.payloadsDeleted != true || (record.revoked && record.origin == .nativeFreshIngress),
                  record.failure == nil || record.failure == .observationUnavailable || record.failure == .ambiguousObservation else {
                throw AuthoredWorkError.corruptStore
            }
        }
        var bytes = 0, count = 0
        for (key, events) in histories {
            let alias = try AuthoredObservationAlias.decodeStorageKey(key)
            guard !events.isEmpty, let source = namespaces[alias.nativeAssociationID.uuidString],
                  source.projectID == alias.projectID, source.adapter.rawValue == alias.sourceNamespace,
                  source.origin == .nativeFreshIngress, source.payloadsDeleted != true else { throw AuthoredWorkError.corruptStore }
            for (eventID, envelope) in events {
                guard envelope.alias == alias, envelope.originalEventBytes.count <= ContextObservationAdmissionCatalog.maximumEventBytes,
                      envelope.digest == ContextWorkHash.sha256Hex(envelope.originalEventBytes) else { throw AuthoredWorkError.corruptStore }
                let event: ContextWorkflowEvent
                do { event = try Self.decodeEvent(envelope.originalEventBytes) }
                catch { throw AuthoredWorkError.corruptStore }
                guard event.eventID.rawValue == eventID, event.workID.rawValue == alias.externalWorkID else { throw AuthoredWorkError.corruptStore }
                bytes += envelope.originalEventBytes.count; count += 1
                guard bytes <= ContextObservationAdmissionCatalog.maximumCatalogBytes,
                      count <= ContextObservationAdmissionCatalog.maximumCatalogEvents else { throw AuthoredWorkError.corruptStore }
            }
        }
    }
    static func decodeEvent(_ bytes: Data) throws -> ContextWorkflowEvent {
        guard bytes.count <= ContextObservationAdmissionCatalog.maximumEventBytes else { throw AuthoredWorkError.invalidContent }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let event = try decoder.decode(ContextWorkflowEvent.self, from: bytes)
        guard event.schemaVersion == ContextWorkflowEvent.schemaVersion, event.producerSeq >= 0 else { throw AuthoredWorkError.invalidContent }
        try AuthoredWorkCodec.text(event.eventID.rawValue, maximum: 1024, required: true)
        try AuthoredWorkCodec.text(event.workID.rawValue, maximum: 1024, required: true)
        return event
    }
}

// Archive data is provenance, not a reopenable native admission ledger. Different schema/type.
struct ContextQualifiedObservationArchive: Codable {
    let schema: String
    let projectID: UUID
    let namespaces: [ContextObservationNamespaceRecord]
    let envelopes: [ContextQualifiedObservationEnvelope]
}

final class ContextDurableObservationAdmission: AuthoredObservationAdmissionChecking {
    private let backend: AuthoredCheckpointBackend
    private let owner = UUID()
    private let lock = NSLock()
    private var projects: Set<UUID>
    private let readDiagnostics: ContextCheckpointReadDiagnostics?
    private let readCache: ContextValidatedCheckpointRead<ContextQualifiedObservationLedger>
    init(backend: AuthoredCheckpointBackend, registeredProjectIDs: Set<UUID>,
         readDiagnostics: ContextCheckpointReadDiagnostics? = nil,
         readPolicy: ContextCheckpointReadPolicy = .validateEveryRead) throws {
        self.backend = backend; self.projects = registeredProjectIDs
        self.readDiagnostics = readDiagnostics
        self.readCache = ContextValidatedCheckpointRead(policy: readPolicy)
        _ = try ContextQualifiedObservationLedger.decode(backend.read())
    }
    func discardValidatedReadReuse() {
        lock.lock(); defer { lock.unlock() }
        readCache.clear()
    }
    var retainedReadCheckpointBytes: Int {
        lock.lock(); defer { lock.unlock() }
        return readCache.retainedCheckpointBytes
    }
    // Native operation UUID is frozen before submission so an unknown acknowledgment can
    // reconcile by ID. Producer/Web UUIDs are never passed to this constructor path.
    func registerFresh(requestID: UUID, projectID: UUID,
                       adapter: ContextObservationAdapterNamespace) throws -> ContextDurableObservationSource {
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        try requireProject(projectID)
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        let wanted = ContextObservationNamespaceRecord(id: requestID, projectID: projectID, adapter: adapter, origin: .nativeFreshIngress)
        if let old = ledger.namespaces[requestID.uuidString] {
            guard old.projectID == wanted.projectID, old.adapter == wanted.adapter, old.origin == wanted.origin else { throw AuthoredWorkError.idempotencyConflict }
            try requireLive(old)
            return ContextDurableObservationSource(namespace: old, owner: owner)
        }
        guard ledger.namespaces.count < ContextObservationAdmissionCatalog.maximumSources else { throw AuthoredWorkError.observationUnavailable }
        ledger.namespaces[requestID.uuidString] = wanted
        try publish(ledger, prior: prior)
        return ContextDurableObservationSource(namespace: wanted, owner: owner)
    }
    func recordLegacy(requestID: UUID, projectID: UUID, adapter: ContextObservationAdapterNamespace) throws {
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        try requireProject(projectID)
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        let wanted = ContextObservationNamespaceRecord(id: requestID, projectID: projectID, adapter: adapter, origin: .unqualifiedLegacy)
        if let old = ledger.namespaces[requestID.uuidString] {
            guard old == wanted else { throw AuthoredWorkError.idempotencyConflict }
            return
        }
        guard ledger.namespaces.count < ContextObservationAdmissionCatalog.maximumSources else { throw AuthoredWorkError.observationUnavailable }
        ledger.namespaces[requestID.uuidString] = wanted
        try publish(ledger, prior: prior)
        // Original legacy event files are neither copied, split, rewritten nor qualified.
    }
    func source(id: UUID, projectID: UUID) throws -> ContextDurableObservationSource {
        lock.lock(); defer { lock.unlock() }
        try requireProject(projectID)
        let ledger = try ContextQualifiedObservationLedger.decode(backend.read())
        guard let record = ledger.namespaces[id.uuidString] else { throw AuthoredWorkError.observationUnavailable }
        guard record.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        try requireLive(record)
        return ContextDurableObservationSource(namespace: record, owner: owner)
    }
    @discardableResult
    func capture(_ bytes: Data, source: ContextDurableObservationSource) throws -> ContextQualifiedObservationEnvelope {
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        try validateHandle(source, ledger: ledger)
        let event: ContextWorkflowEvent
        do { event = try ContextQualifiedObservationLedger.decodeEvent(bytes) }
        catch {
            ledger.namespaces[source.namespace.id.uuidString]?.failure = .observationUnavailable
            try publish(ledger, prior: prior)
            throw AuthoredWorkError.invalidContent
        }
        let alias = AuthoredObservationAlias(projectID: source.namespace.projectID, nativeAssociationID: source.namespace.id,
            sourceNamespace: source.namespace.adapter.rawValue, externalWorkID: event.workID.rawValue)
        let envelope = ContextQualifiedObservationEnvelope(alias: alias, originalEventBytes: bytes, digest: ContextWorkHash.sha256Hex(bytes))
        if let old = ledger.histories[alias.storageKey]?[event.eventID.rawValue] {
            if old == envelope { return old }
            ledger.namespaces[source.namespace.id.uuidString]?.failure = .ambiguousObservation
            try publish(ledger, prior: prior)
            throw AuthoredWorkError.ambiguousObservation
        }
        let all = ledger.histories.values.flatMap { $0.values }
        guard all.count < ContextObservationAdmissionCatalog.maximumCatalogEvents,
              all.reduce(0, { $0 + $1.originalEventBytes.count }) <= ContextObservationAdmissionCatalog.maximumCatalogBytes - bytes.count else {
            ledger.namespaces[source.namespace.id.uuidString]?.failure = .observationUnavailable
            try publish(ledger, prior: prior)
            throw AuthoredWorkError.observationUnavailable
        }
        ledger.histories[alias.storageKey, default: [:]][event.eventID.rawValue] = envelope
        try publish(ledger, prior: prior)
        return envelope
    }
    func revoke(id: UUID, projectID: UUID) throws {
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        try requireProject(projectID)
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        guard var record = ledger.namespaces[id.uuidString] else { throw AuthoredWorkError.observationUnavailable }
        guard record.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        if record.revoked { return }
        record.revoked = true; ledger.namespaces[id.uuidString] = record
        try publish(ledger, prior: prior)
    }
    // Explicit native retention only; no timer, legacy deletion or secure-erasure claim.
    // One observation-ledger CAS revokes and removes all envelopes for this namespace.
    // Authored aliases/receipts live in another ledger and retain their historical meaning.
    func deleteSourcePayloads(id: UUID, projectID: UUID) throws {
        guard !Thread.isMainThread else { throw ContextObservationRetentionError.mainThread }
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        try requireProject(projectID)
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        guard var record = ledger.namespaces[id.uuidString] else { throw AuthoredWorkError.observationUnavailable }
        guard record.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        guard record.origin == .nativeFreshIngress else { throw ContextObservationRetentionError.unqualifiedSource }
        if record.payloadsDeleted == true { return } // Exact no-write acknowledgment, including unknown-commit reconciliation.
        record.revoked = true; record.payloadsDeleted = true
        ledger.namespaces[id.uuidString] = record
        for key in Array(ledger.histories.keys) {
            if try AuthoredObservationAlias.decodeStorageKey(key).nativeAssociationID == id {
                ledger.histories.removeValue(forKey: key)
            }
        }
        // Incumbent CAS preserves independent-write conflict and unknown acknowledgment.
        // No transient cache reports removal before the durable outcome is known.
        try publish(ledger, prior: prior)
    }
    func updateRegisteredProjects(_ projects: Set<UUID>) throws {
        lock.lock(); defer { readCache.clear(); lock.unlock() }
        // Even if persistence fails/ack is unknown, local admission fails closed immediately.
        self.projects = projects
        let prior = try backend.read(); var ledger = try ContextQualifiedObservationLedger.decode(prior)
        var changed = false
        for (id, var record) in ledger.namespaces where !projects.contains(record.projectID) && !record.revoked {
            record.revoked = true; ledger.namespaces[id] = record; changed = true
        }
        if changed { try publish(ledger, prior: prior) }
    }
    func withAdmittedObservation<T>(_ alias: AuthoredObservationAlias, _ operation: () throws -> T) throws -> T {
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .observation) }
        sample.measure(.queue) { lock.lock() }; defer { lock.unlock() }
        try requireProject(alias.projectID); try alias.validate()
        // Time acquisition/read separately from the protected callback, which can publish.
        let start = DispatchTime.now().uptimeNanoseconds
        var entered = false
        defer {
            if sample.enabled && !entered {
                sample.nanoseconds[ContextCheckpointReadPhase.io.rawValue] = DispatchTime.now().uptimeNanoseconds - start
                sample.calls[ContextCheckpointReadPhase.io.rawValue] = 1
            }
        }
        do {
            let value = try backend.withLockedSnapshot { bytes in
                entered = true
                if sample.enabled {
                    sample.nanoseconds[ContextCheckpointReadPhase.io.rawValue] = DispatchTime.now().uptimeNanoseconds - start
                    sample.calls[ContextCheckpointReadPhase.io.rawValue] = 1
                }
                sample.bytes = bytes?.count ?? 0
                let snapshot = try readCache.validate(bytes, sample: &sample,
                    decode: { try ContextQualifiedObservationLedger.decode($0, sample: &$1) })
                try sample.measure(.lookup) { try requireAlias(alias, ledger: snapshot.value) }
                return try operation()
            }
            sample.succeeded = true
            return value
        } catch { readCache.clear(); throw error }
    }
    func envelopes(_ alias: AuthoredObservationAlias) throws -> [ContextQualifiedObservationEnvelope] {
        lock.lock(); defer { lock.unlock() }
        try requireProject(alias.projectID)
        let ledger = try ContextQualifiedObservationLedger.decode(backend.read())
        try requireAlias(alias, ledger: ledger)
        return (ledger.histories[alias.storageKey] ?? [:]).sorted { $0.key < $1.key }.map { $0.value }
    }
    func export(projectID: UUID) throws -> Data {
        lock.lock(); defer { lock.unlock() }
        try requireProject(projectID)
        let ledger = try ContextQualifiedObservationLedger.decode(backend.read())
        return try AuthoredWorkCodec.encode(ContextQualifiedObservationArchive(schema: "aurelian.native-observation.archive.v1", projectID: projectID,
            namespaces: ledger.namespaces.values.filter { $0.projectID == projectID }.sorted { $0.id.uuidString < $1.id.uuidString },
            envelopes: ledger.histories.sorted { $0.key < $1.key }.flatMap { $0.value.sorted { $0.key < $1.key }.map { $0.value } }.filter { $0.alias.projectID == projectID }))
    }
    private func requireAlias(_ alias: AuthoredObservationAlias, ledger: ContextQualifiedObservationLedger) throws {
        try alias.validate()
        guard let record = ledger.namespaces[alias.nativeAssociationID.uuidString], record.projectID == alias.projectID,
              record.adapter.rawValue == alias.sourceNamespace, ledger.histories[alias.storageKey]?.isEmpty == false else { throw AuthoredWorkError.observationUnavailable }
        try requireLive(record)
    }
    private func validateHandle(_ handle: ContextDurableObservationSource, ledger: ContextQualifiedObservationLedger) throws {
        try requireProject(handle.namespace.projectID)
        guard handle.owner == owner, let current = ledger.namespaces[handle.namespace.id.uuidString],
              current.projectID == handle.namespace.projectID, current.adapter == handle.namespace.adapter,
              current.origin == handle.namespace.origin else { throw AuthoredWorkError.observationUnavailable }
        try requireLive(current)
    }
    private func requireLive(_ record: ContextObservationNamespaceRecord) throws {
        guard record.origin == .nativeFreshIngress, !record.revoked else { throw AuthoredWorkError.observationUnavailable }
        if let failure = record.failure { throw failure }
    }
    private func requireProject(_ projectID: UUID) throws {
        guard projects.contains(projectID) else { throw AuthoredWorkError.wrongProject }
    }
    private func publish(_ ledger: ContextQualifiedObservationLedger, prior: Data?) throws {
        try ledger.validate()
        let data = try AuthoredWorkCodec.encode(ledger)
        guard data.count <= AuthoredWorkCodec.maximumLedgerBytes else { throw AuthoredWorkError.observationUnavailable }
        try backend.compareAndSwap(expectedDigest: prior.map { ContextWorkHash.sha256Hex($0) }, data: data)
    }
}
