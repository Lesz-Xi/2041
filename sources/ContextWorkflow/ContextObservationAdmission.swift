// Native namespace foundation; not connected to legacy ingestion or the running app.
// This bounded in-memory catalog establishes namespace-before-merge in fixtures, NOT durable
// observation storage. P1B/P2 must supply persistence/backpressure/restart admission evidence.
import Foundation

enum ContextObservationAdapterNamespace: String, Codable { case liveProducer, importedReport }

// Not Codable: Web/producer JSON cannot mint this native registration handle.
final class ContextNativeObservationSource {
    let projectID: UUID
    let associationID: UUID
    let namespace: ContextObservationAdapterNamespace
    fileprivate let ownerID: UUID
    fileprivate init(projectID: UUID, namespace: ContextObservationAdapterNamespace, ownerID: UUID) {
        self.projectID = projectID
        self.associationID = UUID()
        self.namespace = namespace
        self.ownerID = ownerID
    }
}

struct ContextQualifiedObservationEnvelope: Codable, Equatable {
    let alias: AuthoredObservationAlias
    let originalEventBytes: Data
    let digest: String
}

final class ContextObservationAdmissionCatalog: AuthoredObservationAdmissionChecking {
    // Characterization bounds, not UI latency/capacity claims. Overflow quarantines admission
    // and throws; it never silently drops a unique observation while reporting eligibility.
    static let maximumSources = 256
    static let maximumEventBytes = 256 * 1024
    static let maximumCatalogBytes = 8 * 1024 * 1024
    static let maximumCatalogEvents = 16 * 1024
    private let lock = NSLock()
    private let ownerID = UUID()
    private var projects: Set<UUID>
    private var sources: [UUID: ContextNativeObservationSource] = [:]
    private var histories: [AuthoredObservationAlias: [ContextEventID: ContextQualifiedObservationEnvelope]] = [:]
    private var quarantine: [AuthoredObservationAlias: AuthoredWorkError] = [:]
    private var byteCount = 0
    private var eventCount = 0
    private var failedSources: Set<UUID> = []

    init(registeredProjectIDs: Set<UUID>) { projects = registeredProjectIDs }

    func updateRegisteredProjects(_ projects: Set<UUID>) {
        lock.lock(); defer { lock.unlock() }
        self.projects = projects
        // Removed handles do not revive if a project is re-registered. Explicit native
        // re-admission/reload is required; old event bytes remain unchanged.
        sources = sources.filter { projects.contains($0.value.projectID) }
    }

    func registerSource(projectID: UUID, namespace: ContextObservationAdapterNamespace) throws -> ContextNativeObservationSource {
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(projectID) else { throw AuthoredWorkError.wrongProject }
        guard sources.count < Self.maximumSources else { throw AuthoredWorkError.observationUnavailable }
        let source = ContextNativeObservationSource(projectID: projectID, namespace: namespace, ownerID: ownerID)
        sources[source.associationID] = source
        return source
    }

    func alias(for externalWorkID: String, source: ContextNativeObservationSource) throws -> AuthoredObservationAlias {
        lock.lock(); defer { lock.unlock() }
        try validateSource(source)
        let alias = makeAlias(externalWorkID, source: source)
        try alias.validate()
        return alias
    }

    // Call only at native ingress, BEFORE any raw-ID aggregation. This does not import or
    // re-qualify existing legacy histories. The supplied project comes from native registration,
    // never cwd, a producer label, or event.payload.projectLocator.
    @discardableResult
    func capture(_ originalEventBytes: Data, source: ContextNativeObservationSource) throws -> ContextQualifiedObservationEnvelope {
        lock.lock(); defer { lock.unlock() }
        try validateSource(source)
        guard originalEventBytes.count <= Self.maximumEventBytes else {
            failedSources.insert(source.associationID)
            throw AuthoredWorkError.observationUnavailable
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let event: ContextWorkflowEvent
        do { event = try decoder.decode(ContextWorkflowEvent.self, from: originalEventBytes) }
        catch {
            failedSources.insert(source.associationID)
            throw AuthoredWorkError.invalidContent
        }
        let alias = makeAlias(event.workID.rawValue, source: source)
        do {
            guard event.schemaVersion == ContextWorkflowEvent.schemaVersion, event.producerSeq >= 0 else {
                throw AuthoredWorkError.invalidContent
            }
            try AuthoredWorkCodec.text(event.eventID.rawValue, maximum: 1024, required: true)
            try alias.validate()
        } catch {
            failedSources.insert(source.associationID)
            throw error
        }
        if let reason = quarantine[alias] { throw reason }
        let envelope = ContextQualifiedObservationEnvelope(alias: alias, originalEventBytes: originalEventBytes,
                                                          digest: ContextWorkHash.sha256Hex(originalEventBytes))
        if let old = histories[alias]?[event.eventID] {
            guard old == envelope else {
                quarantine[alias] = .ambiguousObservation
                throw AuthoredWorkError.ambiguousObservation
            }
            return old
        }
        guard byteCount <= Self.maximumCatalogBytes - originalEventBytes.count,
              eventCount < Self.maximumCatalogEvents else {
            quarantine[alias] = .observationUnavailable
            throw AuthoredWorkError.observationUnavailable
        }
        histories[alias, default: [:]][event.eventID] = envelope
        byteCount += originalEventBytes.count
        eventCount += 1
        return envelope
    }

    // Legacy evidence is inspectable elsewhere but never admitted by relabeling. Locator
    // diversity is a diagnostic hint, not project identity. Even single-locator history is denied.
    func quarantineLegacy(_ alias: AuthoredObservationAlias, events: [ContextWorkflowEvent]) throws {
        lock.lock(); defer { lock.unlock() }
        try alias.validate()
        guard projects.contains(alias.projectID) else { throw AuthoredWorkError.wrongProject }
        let locators = Set(events.compactMap { $0.payload.projectLocator })
        let mixed = locators.count > 1 || events.contains { $0.workID.rawValue != alias.externalWorkID }
        quarantine[alias] = mixed ? .ambiguousObservation : .observationUnavailable
    }

    func withAdmittedObservation<T>(_ alias: AuthoredObservationAlias,
                                   _ operation: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        try alias.validate()
        guard projects.contains(alias.projectID) else { throw AuthoredWorkError.wrongProject }
        if let reason = quarantine[alias] { throw reason }
        guard !failedSources.contains(alias.nativeAssociationID),
              let source = sources[alias.nativeAssociationID], source.projectID == alias.projectID,
              source.namespace.rawValue == alias.sourceNamespace, histories[alias]?.isEmpty == false else {
            throw AuthoredWorkError.observationUnavailable
        }
        return try operation()
    }

    func envelopes(_ alias: AuthoredObservationAlias) throws -> [ContextQualifiedObservationEnvelope] {
        try withAdmittedObservation(alias) {
            // Deterministic inspection order, not an execution/event-order claim.
            (histories[alias] ?? [:]).sorted { $0.key.rawValue < $1.key.rawValue }.map { $0.value }
        }
    }

    private func validateSource(_ source: ContextNativeObservationSource) throws {
        guard projects.contains(source.projectID) else { throw AuthoredWorkError.wrongProject }
        guard !failedSources.contains(source.associationID),
              source.ownerID == ownerID, sources[source.associationID] === source else {
            throw AuthoredWorkError.observationUnavailable
        }
    }
    private func makeAlias(_ externalWorkID: String, source: ContextNativeObservationSource) -> AuthoredObservationAlias {
        AuthoredObservationAlias(projectID: source.projectID, nativeAssociationID: source.associationID,
                                 sourceNamespace: source.namespace.rawValue, externalWorkID: externalWorkID)
    }
}
