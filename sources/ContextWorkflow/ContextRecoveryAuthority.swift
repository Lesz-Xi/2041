// Isolated body-free recovery-authority model. No app/provider/local-effect/restore executor.
// Caller owns the fixture backend and all native IDs. Hashes are not authentication.
import Foundation

enum RecoveryAuthorityError: String, Error {
    case mainThread, authorityUnavailable, corruptState, unsupportedSchema, tooLarge
    case wrongOwner, conflict, idempotencyConflict, pendingIntent, missingIntent, invalidTransition
    case invalidDescriptor, unregisteredProject, privacyConflict, staleCheckpoint, unconfiguredPolicy
}
enum RecoveryAuthorityPolicy: String, Codable { case unconfigured, fixtureApproved }
enum RecoveryAuthorityPairFormat: String, Codable { case fixtureCertifiedPair, legacyV1, portableArchive }
struct RecoveryAuthorityCheckpoint: Codable, Equatable {
    let authoredDigest: String, observationDigest: String
    fileprivate var isValid: Bool { authorityDigestIsValid(authoredDigest) && authorityDigestIsValid(observationDigest) }
}
struct RecoveryAuthorityNamespaceKey: Codable, Hashable {
    let projectID: UUID, namespaceID: UUID
}
struct RecoveryAuthorityRecordKey: Codable, Hashable {
    let projectID: UUID
    let workID: ContextWorkID
    let recordID: UUID
}
// Bounded untrusted metadata description, not a native body snapshot/admission capability.
// Candidate body validation/enrollment is deliberately not supplied by this model.
struct RecoveryAuthorityPair: Codable, Equatable {
    let id: UUID, lineage: UUID
    var checkpoint: RecoveryAuthorityCheckpoint
    var projects: [UUID]
    let liveNamespaces: [RecoveryAuthorityNamespaceKey]
    let payloadNamespaces: [RecoveryAuthorityNamespaceKey]
    let authoredRecords: [RecoveryAuthorityRecordKey]
    let format: RecoveryAuthorityPairFormat
    init(id: UUID, lineage: UUID, checkpoint: RecoveryAuthorityCheckpoint, projects: [UUID],
         liveNamespaces: [RecoveryAuthorityNamespaceKey], authoredRecords: [RecoveryAuthorityRecordKey],
         format: RecoveryAuthorityPairFormat, payloadNamespaces: [RecoveryAuthorityNamespaceKey] = []) {
        self.id = id; self.lineage = lineage; self.checkpoint = checkpoint; self.projects = projects
        self.liveNamespaces = liveNamespaces; self.payloadNamespaces = payloadNamespaces
        self.authoredRecords = authoredRecords; self.format = format
    }
    fileprivate func validate() throws {
        guard projects.count <= 64, liveNamespaces.count <= 256, payloadNamespaces.count <= 256, authoredRecords.count <= 256 else { throw RecoveryAuthorityError.tooLarge }
        let registered = Set(projects)
        guard checkpoint.isValid, registered.count == projects.count,
              Set(liveNamespaces).count == liveNamespaces.count, Set(payloadNamespaces).count == payloadNamespaces.count,
              Set(authoredRecords).count == authoredRecords.count,
              liveNamespaces.allSatisfy({ registered.contains($0.projectID) }),
              payloadNamespaces.allSatisfy({ registered.contains($0.projectID) }),
              authoredRecords.allSatisfy({ registered.contains($0.projectID) && authorityWorkIDIsValid($0.workID) }) else { throw RecoveryAuthorityError.invalidDescriptor }
    }
}
enum RecoveryAuthorityIntentKind: Codable, Equatable {
    case dataChange
    case retireNamespace(UUID)
    case deleteRecord(workID: ContextWorkID, recordID: UUID)
    case removeProject
}
struct RecoveryAuthorityIntent: Codable, Equatable {
    let id: UUID, projectID: UUID
    let kind: RecoveryAuthorityIntentKind
    fileprivate func validate() throws {
        if case .deleteRecord(let work, _) = kind, !authorityWorkIDIsValid(work) { throw RecoveryAuthorityError.invalidDescriptor }
    }
}
enum RecoveryAuthorityIntentStatus: String, Codable { case intentRecorded, effectReserved, localUnknown, committed, rejected }
enum RecoveryAuthorityOutcome: Codable, Equatable {
    case unknown
    case committed(RecoveryAuthorityCheckpoint)
    case rejected(RecoveryAuthorityCheckpoint)
}
// No Codable/memberwise initializer outside this file. Model bindings do not authorize an effect.
struct RecoveryAuthorityOwner {
    fileprivate let client: UUID, lineage: UUID, incarnation: UUID
}
struct RecoveryAuthorityEffectBinding {
    fileprivate let client: UUID, lineage: UUID, incarnation: UUID, intentID: UUID, effectID: UUID
}
struct RecoveryAuthorityCertificateBinding {
    fileprivate let client: UUID, lineage: UUID, incarnation: UUID
    fileprivate let stateDigest: String
    fileprivate let coverageEpoch: AuthoredWorkVersion
    fileprivate let pair: RecoveryAuthorityPair
}
struct RecoveryAuthorityCertificateReceipt: Codable, Equatable {
    let requestID: UUID, pairID: UUID
    let coverageEpoch: AuthoredWorkVersion, installedRevision: AuthoredWorkVersion
}
struct RecoveryAuthorityHead {
    let lineage: UUID, ownerIncarnation: UUID
    let revision: AuthoredWorkVersion, coverageEpoch: AuthoredWorkVersion
    let stateDigest: String
    let unresolvedIntents: Int
}
// Trusted synchronous fixture adapter. Never called under authority/backend locks.
// A production adapter would need a separately reviewed authentication/failure-domain contract.
protocol RecoveryAuthorityWitnessChecking {
    func head(challenge: UUID) throws -> RecoveryAuthorityWitnessHead
}
struct RecoveryAuthorityWitnessHead {
    let challenge: UUID, lineage: UUID, ownerIncarnation: UUID
    let revision: AuthoredWorkVersion
    let stateDigest: String
}
enum RecoveryAuthorityDenial: Equatable {
    case authorityUnavailable, witnessUnavailable, witnessReplay, wrongLineage, authorityHeadMismatch, authorityChanged
    case pendingIntent, unconfiguredPolicy, unsupportedFormat, invalidDescriptor, unregisteredProject, privacyConflict
    case staleCheckpoint, uncertifiedPair
}
// Not Codable, a lease, a restore reservation or an action permit.
enum RecoveryAuthorityAssessment: Equatable {
    case fixtureAdmissibleDiagnostic
    case denied(RecoveryAuthorityDenial)
}

private func requireAuthorityBackground() throws {
    guard !Thread.isMainThread else { throw RecoveryAuthorityError.mainThread }
}
private func authorityDigestIsValid(_ value: String) -> Bool {
    value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
}
private func authorityWorkIDIsValid(_ value: ContextWorkID) -> Bool {
    let text = value.rawValue
    return text.utf8.count <= 1024 && !text.contains("\0") && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
// Native coordinator diagnostic bridge. Pure bounded metadata; not a body/action permit.
struct RecoveryAuthorityMutationEntry {
    let intent: RecoveryAuthorityIntent
    let incarnation: UUID
    let intentRevision: AuthoredWorkVersion
    let startingCheckpoint: RecoveryAuthorityCheckpoint
    let status: RecoveryAuthorityIntentStatus
    let effectID: UUID?
    let outcome: RecoveryAuthorityOutcome?
}
struct RecoveryAuthorityMutationSnapshot {
    let lineage: UUID, incarnation: UUID
    let revision: AuthoredWorkVersion
    let projects: Set<UUID>
    let checkpoint: RecoveryAuthorityCheckpoint
    let retiredNamespaces: Set<RecoveryAuthorityNamespaceKey>
    let entries: [RecoveryAuthorityMutationEntry]
}

private struct RecoveryAuthorityEntry: Codable {
    let intent: RecoveryAuthorityIntent
    let incarnation: UUID
    let intentRevision: AuthoredWorkVersion, coverageEpoch: AuthoredWorkVersion
    let startingCheckpoint: RecoveryAuthorityCheckpoint
    var status: RecoveryAuthorityIntentStatus
    var effectID: UUID?
    var reservationRevision: AuthoredWorkVersion?
    var outcomeRevision: AuthoredWorkVersion?
    var outcome: RecoveryAuthorityOutcome?
    var unresolved: Bool { status == .intentRecorded || status == .effectReserved || status == .localUnknown }
}
private struct RecoveryAuthorityCertificateEntry: Codable {
    let receipt: RecoveryAuthorityCertificateReceipt
    let incarnation: UUID
    let preparedDigest: String
    let pair: RecoveryAuthorityPair
}
private struct RecoveryAuthorityState: Codable {
    static let schemaName = "aurelian.fixture-recovery-authority.v1"
    let schema: String, lineage: UUID
    var ownerIncarnation: UUID
    var revision: AuthoredWorkVersion, coverageEpoch: AuthoredWorkVersion
    var checkpoint: RecoveryAuthorityCheckpoint
    let enrolledCheckpoint: RecoveryAuthorityCheckpoint
    let policy: RecoveryAuthorityPolicy
    var projects: [UUID]
    var retiredNamespaces: [RecoveryAuthorityNamespaceKey]
    var deletedRecords: [RecoveryAuthorityRecordKey]
    var intents: [RecoveryAuthorityEntry]
    var certificates: [RecoveryAuthorityCertificateEntry]
    var protectedRequestID: UUID?

    func validate() throws {
        guard schema == Self.schemaName else { throw RecoveryAuthorityError.unsupportedSchema }
        guard projects.count <= 64, intents.count <= 64, certificates.count <= 64,
              retiredNamespaces.count <= 256, deletedRecords.count <= 256 else { throw RecoveryAuthorityError.tooLarge }
        guard checkpoint.isValid, enrolledCheckpoint.isValid, coverageEpoch.value <= revision.value,
              Set(projects).count == projects.count, Set(retiredNamespaces).count == retiredNamespaces.count,
              Set(deletedRecords).count == deletedRecords.count,
              deletedRecords.allSatisfy({ authorityWorkIDIsValid($0.workID) }),
              Set(intents.map { $0.intent.id }).count == intents.count,
              Set(certificates.map { $0.receipt.requestID }).count == certificates.count,
              intents.filter({ $0.unresolved }).count <= 1 else { throw RecoveryAuthorityError.corruptState }
        var lastIntentRevision: UInt64 = 0, lastCoverage: UInt64 = 0
        var expectedCheckpoint = enrolledCheckpoint
        var recordedRevisions = Set<UInt64>()
        for (index, entry) in intents.enumerated() {
            try entry.intent.validate()
            guard entry.startingCheckpoint == expectedCheckpoint, entry.intentRevision.value > lastIntentRevision,
                  recordedRevisions.insert(entry.intentRevision.value).inserted,
                  entry.coverageEpoch.value > lastCoverage, entry.coverageEpoch.value <= coverageEpoch.value,
                  entry.intentRevision.value <= revision.value, entry.coverageEpoch.value <= entry.intentRevision.value,
                  !entry.unresolved || (index == intents.count - 1 && entry.incarnation == ownerIncarnation) else { throw RecoveryAuthorityError.corruptState }
            lastIntentRevision = entry.intentRevision.value; lastCoverage = entry.coverageEpoch.value
            if entry.unresolved {
                guard entry.coverageEpoch == coverageEpoch else { throw RecoveryAuthorityError.corruptState }
            }
            switch entry.intent.kind {
            case .dataChange: break
            case .retireNamespace(let id):
                guard retiredNamespaces.contains(.init(projectID: entry.intent.projectID, namespaceID: id)) else { throw RecoveryAuthorityError.corruptState }
            case .deleteRecord(let workID, let recordID):
                guard deletedRecords.contains(.init(projectID: entry.intent.projectID, workID: workID, recordID: recordID)) else { throw RecoveryAuthorityError.corruptState }
            case .removeProject:
                guard !projects.contains(entry.intent.projectID) else { throw RecoveryAuthorityError.corruptState }
            }
            switch entry.status {
            case .intentRecorded:
                guard entry.effectID == nil, entry.reservationRevision == nil, entry.outcomeRevision == nil, entry.outcome == nil else { throw RecoveryAuthorityError.corruptState }
            case .effectReserved, .localUnknown, .committed, .rejected:
                guard entry.effectID != nil, let reserved = entry.reservationRevision,
                      reserved.value > entry.intentRevision.value, reserved.value <= revision.value,
                      recordedRevisions.insert(reserved.value).inserted,
                      index == intents.count - 1 || reserved.value < intents[index + 1].intentRevision.value else { throw RecoveryAuthorityError.corruptState }
                if entry.status == .effectReserved {
                    guard entry.outcome == nil, entry.outcomeRevision == nil else { throw RecoveryAuthorityError.corruptState }
                } else {
                    guard let outcomeRevision = entry.outcomeRevision, outcomeRevision.value > reserved.value,
                          outcomeRevision.value <= revision.value, recordedRevisions.insert(outcomeRevision.value).inserted,
                          index == intents.count - 1 || outcomeRevision.value < intents[index + 1].intentRevision.value,
                          let outcome = entry.outcome else { throw RecoveryAuthorityError.corruptState }
                    switch (entry.status, outcome) {
                    case (.localUnknown, .unknown): break
                    case (.committed, .committed(let result)):
                        guard result.isValid else { throw RecoveryAuthorityError.corruptState }
                        expectedCheckpoint = result
                    case (.rejected, .rejected(let result)):
                        guard result == entry.startingCheckpoint else { throw RecoveryAuthorityError.corruptState }
                    default: throw RecoveryAuthorityError.corruptState
                    }
                }
            }
        }
        guard checkpoint == expectedCheckpoint else { throw RecoveryAuthorityError.corruptState }
        var lastCertificateRevision: UInt64 = 0
        var pairIdentities: [UUID: RecoveryAuthorityPair] = [:]
        for entry in certificates {
            try entry.pair.validate()
            guard entry.pair.lineage == lineage, entry.pair.format == .fixtureCertifiedPair,
                  entry.receipt.pairID == entry.pair.id, authorityDigestIsValid(entry.preparedDigest),
                  entry.receipt.coverageEpoch.value <= coverageEpoch.value,
                  entry.receipt.installedRevision.value > lastCertificateRevision,
                  recordedRevisions.insert(entry.receipt.installedRevision.value).inserted,
                  pairIdentities[entry.pair.id] == nil || pairIdentities[entry.pair.id] == entry.pair,
                  entry.receipt.installedRevision.value <= revision.value,
                  entry.receipt.coverageEpoch.value < entry.receipt.installedRevision.value else { throw RecoveryAuthorityError.corruptState }
            lastCertificateRevision = entry.receipt.installedRevision.value
            pairIdentities[entry.pair.id] = entry.pair
        }
        if let id = protectedRequestID, !certificates.contains(where: { $0.receipt.requestID == id }) { throw RecoveryAuthorityError.corruptState }
        // Structural validation preserves historical receipts. Current coverage/denial eligibility
        // is evaluated independently; a retained receipt must never renew permission.
    }
}

final class ContextRecoveryAuthorityMachine {
    static let maximumMetadataBytes = 256 * 1024
    private let backend: AuthoredCheckpointBackend
    private let client = UUID()
    private struct Loaded { let state: RecoveryAuthorityState, digest: String }

    init(backend: AuthoredCheckpointBackend) throws {
        try requireAuthorityBackground()
        self.backend = backend
        _ = try load()
    }
    // Explicit owned-fixture seed only; not missing-mirror enrollment/recovery.
    // Counter arguments exist for native overflow characterization, not rollback/reset.
    static func initialCheckpoint(lineage: UUID, projectIDs: [UUID], checkpoint: RecoveryAuthorityCheckpoint,
                                  policy: RecoveryAuthorityPolicy, revision: AuthoredWorkVersion = .init(0),
                                  coverageEpoch: AuthoredWorkVersion = .init(0)) throws -> Data {
        try requireAuthorityBackground()
        return try encode(RecoveryAuthorityState(schema: RecoveryAuthorityState.schemaName, lineage: lineage,
            ownerIncarnation: UUID(), revision: revision, coverageEpoch: coverageEpoch, checkpoint: checkpoint,
            enrolledCheckpoint: checkpoint, policy: policy, projects: projectIDs, retiredNamespaces: [], deletedRecords: [], intents: [], certificates: [], protectedRequestID: nil))
    }
    private static func encode(_ state: RecoveryAuthorityState) throws -> Data {
        try state.validate()
        let data = try AuthoredWorkCodec.encode(state)
        guard data.count <= maximumMetadataBytes else { throw RecoveryAuthorityError.tooLarge }
        return data
    }
    // Complete a newly generated, unconfigured empty synthetic seed after its managed
    // content envelopes are encoded. Pure bytes only; never writes/re-enrolls a root.
    static func mutationInitialPair(_ seed: Data, checkpoint: RecoveryAuthorityCheckpoint) throws -> Data {
        try requireAuthorityBackground()
        guard seed.count <= maximumMetadataBytes else { throw RecoveryAuthorityError.tooLarge }
        let state = try JSONDecoder().decode(RecoveryAuthorityState.self, from: seed)
        try state.validate()
        guard try encode(state) == seed, state.revision == .init(0), state.coverageEpoch == .init(0), state.policy == .unconfigured,
              state.intents.isEmpty, state.certificates.isEmpty, state.retiredNamespaces.isEmpty,
              state.deletedRecords.isEmpty, state.protectedRequestID == nil else { throw RecoveryAuthorityError.invalidDescriptor }
        return try encode(RecoveryAuthorityState(schema: state.schema, lineage: state.lineage,
            ownerIncarnation: state.ownerIncarnation, revision: state.revision, coverageEpoch: state.coverageEpoch,
            checkpoint: checkpoint, enrolledCheckpoint: checkpoint, policy: state.policy, projects: state.projects,
            retiredNamespaces: [], deletedRecords: [], intents: [], certificates: [], protectedRequestID: nil))
    }
    // Used only by the fixture-managed envelope adapter. Validate the incumbent state
    // without opening a machine, minting an owner or granting execution authority.
    static func mutationSnapshot(_ data: Data) throws -> RecoveryAuthorityMutationSnapshot {
        try requireAuthorityBackground()
        guard data.count <= maximumMetadataBytes else { throw RecoveryAuthorityError.tooLarge }
        let state = try JSONDecoder().decode(RecoveryAuthorityState.self, from: data)
        try state.validate()
        guard try encode(state) == data else { throw RecoveryAuthorityError.corruptState }
        return .init(lineage: state.lineage, incarnation: state.ownerIncarnation, revision: state.revision,
            projects: Set(state.projects), checkpoint: state.checkpoint, retiredNamespaces: Set(state.retiredNamespaces),
            entries: state.intents.map { .init(intent: $0.intent, incarnation: $0.incarnation,
                intentRevision: $0.intentRevision, startingCheckpoint: $0.startingCheckpoint,
                status: $0.status, effectID: $0.effectID, outcome: $0.outcome) })
    }
    private func load() throws -> Loaded {
        guard let data = try backend.read() else { throw RecoveryAuthorityError.authorityUnavailable }
        guard data.count <= Self.maximumMetadataBytes else { throw RecoveryAuthorityError.tooLarge }
        struct Header: Decodable { let schema: String }
        let state: RecoveryAuthorityState
        do {
            let header = try JSONDecoder().decode(Header.self, from: data)
            guard header.schema == RecoveryAuthorityState.schemaName else { throw RecoveryAuthorityError.unsupportedSchema }
            state = try JSONDecoder().decode(RecoveryAuthorityState.self, from: data)
        } catch let error as RecoveryAuthorityError { throw error }
        catch { throw RecoveryAuthorityError.corruptState }
        try state.validate()
        return Loaded(state: state, digest: ContextWorkHash.sha256Hex(data))
    }
    private func write(_ state: RecoveryAuthorityState, replacing current: Loaded) throws {
        // Source-independent metadata CAS. No retry as a new effect on unknown acknowledgment.
        try backend.compareAndSwap(expectedDigest: current.digest, data: Self.encode(state))
    }
    private func checkOwner(_ owner: RecoveryAuthorityOwner, _ state: RecoveryAuthorityState) throws {
        guard owner.client == client && owner.lineage == state.lineage && owner.incarnation == state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }
    }
    private func requireRevision(_ expected: AuthoredWorkVersion, _ state: RecoveryAuthorityState) throws {
        guard expected == state.revision else { throw RecoveryAuthorityError.conflict }
    }
    func ownerHandle() throws -> RecoveryAuthorityOwner {
        try requireAuthorityBackground(); let state = try load().state
        return .init(client: client, lineage: state.lineage, incarnation: state.ownerIncarnation)
    }
    func head() throws -> RecoveryAuthorityHead {
        try requireAuthorityBackground(); let current = try load()
        return .init(lineage: current.state.lineage, ownerIncarnation: current.state.ownerIncarnation,
            revision: current.state.revision, coverageEpoch: current.state.coverageEpoch, stateDigest: current.digest,
            unresolvedIntents: current.state.intents.filter { $0.unresolved }.count)
    }
    func registeredProjectIDs() throws -> [UUID] { try requireAuthorityBackground(); return try load().state.projects }
    func namespaceIsRetired(_ key: RecoveryAuthorityNamespaceKey) throws -> Bool {
        try requireAuthorityBackground(); return try load().state.retiredNamespaces.contains(key)
    }
    func recordIsDeleted(_ key: RecoveryAuthorityRecordKey) throws -> Bool {
        try requireAuthorityBackground(); return try load().state.deletedRecords.contains(key)
    }
    func intentStatus(id: UUID) throws -> RecoveryAuthorityIntentStatus? {
        try requireAuthorityBackground(); return try load().state.intents.first { $0.intent.id == id }?.status
    }
    @discardableResult
    func recordIntent(_ intent: RecoveryAuthorityIntent, owner: RecoveryAuthorityOwner,
                      expectedRevision: AuthoredWorkVersion) throws -> RecoveryAuthorityIntentStatus {
        try requireAuthorityBackground(); try intent.validate()
        let current = try load(); try checkOwner(owner, current.state)
        if let entry = current.state.intents.first(where: { $0.intent.id == intent.id }) {
            guard entry.intent == intent else { throw RecoveryAuthorityError.idempotencyConflict }
            return entry.status
        }
        try requireRevision(expectedRevision, current.state)
        guard !current.state.intents.contains(where: { $0.unresolved }) else { throw RecoveryAuthorityError.pendingIntent }
        guard current.state.projects.contains(intent.projectID) else { throw RecoveryAuthorityError.unregisteredProject }
        guard current.state.intents.count < 64 else { throw RecoveryAuthorityError.tooLarge }
        var state = current.state
        state.revision = try state.revision.advanced(); state.coverageEpoch = try state.coverageEpoch.advanced()
        switch intent.kind {
        case .dataChange: break
        case .retireNamespace(let id): state.retiredNamespaces.append(.init(projectID: intent.projectID, namespaceID: id))
        case .deleteRecord(let workID, let recordID): state.deletedRecords.append(.init(projectID: intent.projectID, workID: workID, recordID: recordID))
        case .removeProject: state.projects.removeAll { $0 == intent.projectID }
        }
        // Repeated denials under different intent IDs must not erase or multiply tombstones.
        state.retiredNamespaces = state.retiredNamespaces.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        state.deletedRecords = state.deletedRecords.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        state.protectedRequestID = nil
        state.intents.append(.init(intent: intent, incarnation: state.ownerIncarnation, intentRevision: state.revision,
            coverageEpoch: state.coverageEpoch, startingCheckpoint: state.checkpoint, status: .intentRecorded,
            effectID: nil, reservationRevision: nil, outcomeRevision: nil, outcome: nil))
        try write(state, replacing: current)
        return .intentRecorded
    }
    func reserveEffect(id: UUID, owner: RecoveryAuthorityOwner, expectedRevision: AuthoredWorkVersion) throws -> RecoveryAuthorityEffectBinding {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        guard let index = current.state.intents.firstIndex(where: { $0.intent.id == id }) else { throw RecoveryAuthorityError.missingIntent }
        let entry = current.state.intents[index]
        guard entry.incarnation == current.state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }
        if entry.status == .effectReserved, let effect = entry.effectID {
            // Metadata reconciliation only. Production exactly-once local execution needs its own
            // coordinator/outcome protocol; this model never invokes or authorizes it.
            return .init(client: client, lineage: current.state.lineage, incarnation: entry.incarnation, intentID: id, effectID: effect)
        }
        try requireRevision(expectedRevision, current.state)
        guard entry.status == .intentRecorded else { throw RecoveryAuthorityError.invalidTransition }
        var state = current.state; state.revision = try state.revision.advanced()
        let effect = UUID()
        state.intents[index].status = .effectReserved; state.intents[index].effectID = effect
        state.intents[index].reservationRevision = state.revision
        try write(state, replacing: current)
        return .init(client: client, lineage: state.lineage, incarnation: state.ownerIncarnation, intentID: id, effectID: effect)
    }
    // Read-only reconstruction after native client/process loss. This does NOT reserve/start
    // another local effect. The only consumer in this model records/reconciles an outcome.
    func reconciliationBinding(id: UUID, owner: RecoveryAuthorityOwner) throws -> RecoveryAuthorityEffectBinding? {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        guard let entry = current.state.intents.first(where: { $0.intent.id == id }), let effect = entry.effectID else { return nil }
        guard entry.incarnation == current.state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }
        return .init(client: client, lineage: current.state.lineage, incarnation: entry.incarnation, intentID: id, effectID: effect)
    }
    @discardableResult
    func recordOutcome(_ outcome: RecoveryAuthorityOutcome, binding: RecoveryAuthorityEffectBinding,
                       owner: RecoveryAuthorityOwner, expectedRevision: AuthoredWorkVersion) throws -> RecoveryAuthorityIntentStatus {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        guard binding.client == client, binding.lineage == current.state.lineage, binding.incarnation == current.state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }
        guard let index = current.state.intents.firstIndex(where: { $0.intent.id == binding.intentID }),
              current.state.intents[index].effectID == binding.effectID else { throw RecoveryAuthorityError.missingIntent }
        let entry = current.state.intents[index]
        if let prior = entry.outcome, prior == outcome { return entry.status }
        guard entry.status == .effectReserved || entry.status == .localUnknown else { throw RecoveryAuthorityError.idempotencyConflict }
        try requireRevision(expectedRevision, current.state)
        var state = current.state; state.revision = try state.revision.advanced()
        switch outcome {
        case .unknown: state.intents[index].status = .localUnknown
        case .committed(let checkpoint):
            guard checkpoint.isValid else { throw RecoveryAuthorityError.invalidDescriptor }
            state.checkpoint = checkpoint; state.intents[index].status = .committed
        case .rejected(let checkpoint):
            guard checkpoint == entry.startingCheckpoint else { throw RecoveryAuthorityError.invalidDescriptor }
            state.intents[index].status = .rejected
        }
        state.intents[index].outcome = outcome; state.intents[index].outcomeRevision = state.revision
        try write(state, replacing: current)
        return state.intents[index].status
    }
    func invalidateOwner(owner: RecoveryAuthorityOwner, expectedRevision: AuthoredWorkVersion) throws {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        try requireRevision(expectedRevision, current.state)
        guard !current.state.intents.contains(where: { $0.unresolved }) else { throw RecoveryAuthorityError.pendingIntent }
        var state = current.state; state.revision = try state.revision.advanced(); state.coverageEpoch = try state.coverageEpoch.advanced()
        state.ownerIncarnation = UUID(); state.protectedRequestID = nil
        try write(state, replacing: current)
    }
    private func pairDenial(_ pair: RecoveryAuthorityPair, _ state: RecoveryAuthorityState) -> RecoveryAuthorityDenial? {
        if state.intents.contains(where: { $0.unresolved }) { return .pendingIntent }
        if state.policy != .fixtureApproved { return .unconfiguredPolicy }
        if pair.format != .fixtureCertifiedPair { return .unsupportedFormat }
        if pair.lineage != state.lineage { return .wrongLineage }
        do { try pair.validate() } catch { return .invalidDescriptor }
        if !Set(pair.projects).isSubset(of: Set(state.projects)) { return .unregisteredProject }
        if !Set(pair.liveNamespaces + pair.payloadNamespaces).isDisjoint(with: Set(state.retiredNamespaces)) || !Set(pair.authoredRecords).isDisjoint(with: Set(state.deletedRecords)) { return .privacyConflict }
        if pair.checkpoint != state.checkpoint { return .staleCheckpoint }
        return nil
    }
    func prepareCertification(_ pair: RecoveryAuthorityPair, owner: RecoveryAuthorityOwner) throws -> RecoveryAuthorityCertificateBinding {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        if let denied = pairDenial(pair, current.state) {
            switch denied {
            case .pendingIntent: throw RecoveryAuthorityError.pendingIntent
            case .privacyConflict: throw RecoveryAuthorityError.privacyConflict
            case .unregisteredProject: throw RecoveryAuthorityError.unregisteredProject
            case .staleCheckpoint: throw RecoveryAuthorityError.staleCheckpoint
            case .unconfiguredPolicy: throw RecoveryAuthorityError.unconfiguredPolicy
            default: throw RecoveryAuthorityError.invalidDescriptor
            }
        }
        guard current.state.certificates.count < 64 else { throw RecoveryAuthorityError.tooLarge }
        return .init(client: client, lineage: current.state.lineage, incarnation: current.state.ownerIncarnation,
            stateDigest: current.digest, coverageEpoch: current.state.coverageEpoch, pair: pair)
    }
    // Query/reconcile a prior certificate after process/client loss. Read-only acknowledgment,
    // not a new certification or current eligibility assertion. Pair content is exact.
    func certificateReceipt(requestID: UUID, pair: RecoveryAuthorityPair, owner: RecoveryAuthorityOwner) throws -> RecoveryAuthorityCertificateReceipt? {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        guard let entry = current.state.certificates.first(where: { $0.receipt.requestID == requestID }) else { return nil }
        guard entry.pair == pair else { throw RecoveryAuthorityError.idempotencyConflict }
        return entry.receipt
    }
    func certify(_ binding: RecoveryAuthorityCertificateBinding, requestID: UUID, owner: RecoveryAuthorityOwner) throws -> RecoveryAuthorityCertificateReceipt {
        try requireAuthorityBackground(); let current = try load(); try checkOwner(owner, current.state)
        guard binding.client == client, binding.lineage == current.state.lineage, binding.incarnation == current.state.ownerIncarnation else { throw RecoveryAuthorityError.wrongOwner }
        if let entry = current.state.certificates.first(where: { $0.receipt.requestID == requestID }) {
            guard entry.preparedDigest == binding.stateDigest, entry.pair == binding.pair,
                  entry.receipt.coverageEpoch == binding.coverageEpoch else { throw RecoveryAuthorityError.idempotencyConflict }
            return entry.receipt
        }
        // prepareCertification validated the entire candidate/state. Exact persisted bytes must
        // still match; rechecking just a number/selected fields would weaken this fence.
        guard binding.stateDigest == current.digest else { throw RecoveryAuthorityError.conflict }
        if current.state.certificates.contains(where: { $0.pair.id == binding.pair.id && $0.pair != binding.pair }) { throw RecoveryAuthorityError.idempotencyConflict }
        guard current.state.certificates.count < 64 else { throw RecoveryAuthorityError.tooLarge }
        var state = current.state; state.revision = try state.revision.advanced()
        let receipt = RecoveryAuthorityCertificateReceipt(requestID: requestID, pairID: binding.pair.id,
            coverageEpoch: binding.coverageEpoch, installedRevision: state.revision)
        state.certificates.append(.init(receipt: receipt, incarnation: state.ownerIncarnation, preparedDigest: binding.stateDigest, pair: binding.pair))
        state.protectedRequestID = requestID
        try write(state, replacing: current)
        return receipt
    }
    func assess(_ pair: RecoveryAuthorityPair, witness: RecoveryAuthorityWitnessChecking) throws -> RecoveryAuthorityAssessment {
        try requireAuthorityBackground()
        let initial: Loaded
        do { initial = try load() } catch { return .denied(.authorityUnavailable) }
        let challenge = UUID(), response: RecoveryAuthorityWitnessHead
        do { response = try witness.head(challenge: challenge) } catch { return .denied(.witnessUnavailable) }
        guard response.challenge == challenge else { return .denied(.witnessReplay) }
        guard response.lineage == initial.state.lineage else { return .denied(.wrongLineage) }
        guard response.ownerIncarnation == initial.state.ownerIncarnation,
              response.revision == initial.state.revision && response.stateDigest == initial.digest else { return .denied(.authorityHeadMismatch) }
        let final: Loaded
        do { final = try load() } catch { return .denied(.authorityUnavailable) }
        guard final.digest == initial.digest else { return .denied(.authorityChanged) }
        if let denied = pairDenial(pair, final.state) { return .denied(denied) }
        guard let id = final.state.protectedRequestID,
              let certificate = final.state.certificates.first(where: { $0.receipt.requestID == id }),
              certificate.incarnation == final.state.ownerIncarnation,
              certificate.receipt.coverageEpoch == final.state.coverageEpoch, certificate.pair == pair else { return .denied(.uncertifiedPair) }
        return .fixtureAdmissibleDiagnostic
    }
}
