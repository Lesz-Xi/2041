// Owned-fixture native mutation seam. Not app wiring, general writers, certification or restore.
import Darwin
import Foundation

enum NativeMutationFailure: String, Error {
    case mainThread, invalidRoots, unavailable, busy, wrongOwner, invalidEnvelope
    case staleCommand, wrongScope, unsupported, inconsistent, metadataFull
}
struct NativeMutationFixtureRoots {
    let authority: URL, observations: URL, authored: URL
    let candidate: ContextCheckpointBackupCandidate
}
struct NativeMutationFixtureSeed {
    let registeredProjectIDs: Set<UUID>
    let authoredCheckpointBytes: Data, observationCheckpointBytes: Data
}
struct NativeMutationOwner {
    fileprivate let client: UUID, lineage: UUID, incarnation: UUID, roots: String
}
struct NativeNamespaceDeletionCommand {
    fileprivate let client: UUID, record: NativeDeletionRecord
    var requestID: UUID { record.requestID }
}
enum NativeMutationCleanup: String, Equatable {
    case notRecorded, committed, rejectedNoLocalCommit, pendingUnreserved, unknown, inconsistent
}
enum NativeMutationDenial: String, Equatable { case notAccepted, accepted, unknown }
struct NativeMutationResult: Equatable {
    let cleanup: NativeMutationCleanup
    let denial: NativeMutationDenial
}
enum NativeMutationFixtureBoundary {
    case afterIntent, afterReservation, beforeDeletion, afterDeletion, beforeOutcome, afterOutcome
    case authorityBeforeCommit, authorityAfterCommit, observationBeforeCommit, observationAfterCommit
    case beforeSelectedReadPublication, beforeExportPreviewPublication
    case afterBackupPairCapture, beforeBackupDiagnosticPublication
}
// Trusted bounded non-reentrant test seam, never supplied by a producer/UI.
typealias NativeMutationFixtureFault = (NativeMutationFixtureBoundary) throws -> Void

struct NativeManagedObservationCursor {
    fileprivate let client: UUID, authority: String, observation: String
    fileprivate let alias: AuthoredObservationAlias, offset: Int
}
struct NativeManagedObservationPage {
    let envelopes: [ContextQualifiedObservationEnvelope]
    let nextCursor: NativeManagedObservationCursor?
}
struct NativeManagedPairDiagnostic {
    let namespaces: Int, observations: Int, authoredWorks: Int, pendingIntents: Int
}
struct NativeManagedAuthoredCursor {
    fileprivate let client: UUID, authority: String, observation: String
    fileprivate let cursor: AuthoredSelectedWorkCursor
}
struct NativeManagedAuthoredPage {
    let page: AuthoredSelectedWorkPage
    let nextCursor: NativeManagedAuthoredCursor?
}
enum NativeManagedExportKind: String { case authored, observations }
// Explicit scoped preview, not a backup snapshot, live admission or destination grant.
struct NativeManagedExportPreview {
    let projectID: UUID, kind: NativeManagedExportKind
    let bytes: Data
    fileprivate init(projectID: UUID, kind: NativeManagedExportKind, bytes: Data) {
        self.projectID = projectID; self.kind = kind; self.bytes = bytes
    }
}
// Count-only point-in-time diagnostic. No raw bytes/archive/snapshot escape this type.
struct NativeManagedBackupDiagnostic {
    let inspection: ContextCheckpointBackupInspection
    fileprivate init(inspection: ContextCheckpointBackupInspection) { self.inspection = inspection }
}
private struct ManagedExportPreviewDocument: Encodable {
    let schema = "aurelian.fixture-managed-export-preview.v1"
    let projectID: UUID, kind: String
    let authoredLedger: AuthoredLedger?
    let observationArchive: ContextQualifiedObservationArchive?
}
enum NativeManagedRead {
    case source(projectID: UUID, namespaceID: UUID)
    case admission(AuthoredObservationAlias)
    case envelopes(AuthoredObservationAlias, after: NativeManagedObservationCursor?, maximumRecords: Int, maximumBodyBytes: Int)
    case associatedWork(AuthoredObservationAlias)
    case authoredWork(AuthoredWorkKey)
    case authoredReceipt(requestID: UUID, projectID: UUID)
    case selectedWork(AuthoredWorkKey, after: NativeManagedAuthoredCursor?, maximumRecords: Int, maximumBodyBytes: Int)
    case pairDiagnostic
    case authoredExportPreview(projectID: UUID), observationExportPreview(projectID: UUID)
    case backupDiagnostic
}
enum NativeManagedReadResult {
    case source(ContextObservationNamespaceRecord)
    case admission(Bool)
    case envelopes(NativeManagedObservationPage)
    case associatedWork(AuthoredWorkKey?)
    case authoredWork(AuthoredWorkState?)
    case authoredReceipt(AuthoredStoredReceipt?)
    case selectedWork(NativeManagedAuthoredPage)
    case pairDiagnostic(NativeManagedPairDiagnostic)
    case exportPreview(NativeManagedExportPreview)
    case backupDiagnostic(NativeManagedBackupDiagnostic)
}

// Pure metadata/pull surface for a fixed native slot. Snapshots are already-published
// authored copies, never current observation admission or an erasure guarantee.
final class NativeManagedSelectedReadSlot {
    fileprivate let client: UUID
    fileprivate let raw: ContextSelectedWorkReadSlot
    fileprivate init(client: UUID, raw: ContextSelectedWorkReadSlot) { self.client = client; self.raw = raw }
    func replaceSelection(_ selection: AuthoredSelectionContext) { raw.replaceSelection(selection) }
    func discard() { raw.discard() }
    func snapshot(for selection: AuthoredSelectionContext) -> AuthoredSelectedWorkPage? { raw.snapshot(for: selection) }
}
private final class WeakNativeSelectedReadSlot {
    weak var value: NativeManagedSelectedReadSlot?
    init(_ value: NativeManagedSelectedReadSlot) { self.value = value }
}
struct NativeManagedSelectedReadBinding {
    fileprivate let id: UUID, client: UUID, ticketID: UUID
    fileprivate let slot: NativeManagedSelectedReadSlot
    fileprivate let raw: AuthoredSelectedWorkReadBinding
}
struct NativeManagedSelectedReadRequest {
    let binding: NativeManagedSelectedReadBinding
    let ticket: AuthoredSelectedReadTicket
}
struct NativeManagedSelectedReadCandidate {
    fileprivate let client: UUID, bindingID: UUID
    fileprivate let authorityDigest: String
    fileprivate let checkpoint: RecoveryAuthorityCheckpoint
    fileprivate let page: AuthoredSelectedWorkPage
}

fileprivate struct NativeDeletionRecord: Codable, Equatable {
    let schema: String, kind: String
    let requestID: UUID, lineage: UUID, incarnation: UUID, projectID: UUID, namespaceID: UUID
    let rootFingerprint: String
    let expectedAuthorityRevision: AuthoredWorkVersion
    let startingCheckpoint: RecoveryAuthorityCheckpoint
    var fingerprint: String { get throws { ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(self)) } }
    func validate() throws {
        guard schema == "aurelian.fixture-namespace-deletion.command.v1", kind == "deleteObservationNamespacePayloads",
              nativeDigest(rootFingerprint), nativeDigest(startingCheckpoint.authoredDigest),
              nativeDigest(startingCheckpoint.observationDigest) else { throw NativeMutationFailure.invalidEnvelope }
    }
}
fileprivate struct NativeDeletionReceipt: Codable, Equatable {
    let schema: String, commandFingerprint: String
    let requestID: UUID, effectID: UUID, lineage: UUID, incarnation: UUID, projectID: UUID, namespaceID: UUID
    let rootFingerprint: String, startingCheckpoint: RecoveryAuthorityCheckpoint
    let beforeSequence: AuthoredWorkVersion, afterSequence: AuthoredWorkVersion
    let preservedProjectionDigest: String
    func validate() throws {
        guard schema == "aurelian.fixture-namespace-deletion.receipt.v1", nativeDigest(commandFingerprint),
              nativeDigest(rootFingerprint), nativeDigest(preservedProjectionDigest),
              nativeDigest(startingCheckpoint.authoredDigest), nativeDigest(startingCheckpoint.observationDigest),
              try beforeSequence.advanced() == afterSequence else { throw NativeMutationFailure.invalidEnvelope }
    }
}
private enum ManagedDomain: String { case authored, observation, authority
    var schema: String { "aurelian.fixture-managed-\(rawValue).v1" }
}
private func nativeDigest(_ text: String) -> Bool {
    text.utf8.count == 64 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
}
private func mutationBackground() throws {
    guard !Thread.isMainThread else { throw NativeMutationFailure.mainThread }
}
private struct ManagedEnvelope: Codable {
    let schema: String, domain: String, lineage: UUID, incarnation: UUID, rootFingerprint: String
    var sequence: AuthoredWorkVersion
    var payload: Data, payloadDigest: String
    var commands: [String: NativeDeletionRecord]
    var receipts: [String: NativeDeletionReceipt]
    init(_ domain: ManagedDomain, lineage: UUID, incarnation: UUID, roots: String, payload: Data) {
        schema = domain.schema; self.domain = domain.rawValue; self.lineage = lineage; self.incarnation = incarnation
        rootFingerprint = roots; sequence = .init(0); self.payload = payload
        payloadDigest = ContextWorkHash.sha256Hex(payload); commands = [:]; receipts = [:]
    }
    static func decode(_ data: Data, domain: ManagedDomain) throws -> Self {
        guard data.count <= AuthoredWorkCodec.maximumLedgerBytes else { throw NativeMutationFailure.invalidEnvelope }
        let envelope = try JSONDecoder().decode(Self.self, from: data)
        try envelope.validate(domain)
        guard try AuthoredWorkCodec.encode(envelope) == data else { throw NativeMutationFailure.invalidEnvelope }
        return envelope
    }
    func encoded(_ domain: ManagedDomain) throws -> Data {
        try validate(domain)
        let bytes = try AuthoredWorkCodec.encode(self)
        guard bytes.count <= AuthoredWorkCodec.maximumLedgerBytes else { throw NativeMutationFailure.invalidEnvelope }
        return bytes
    }
    func validate(_ wanted: ManagedDomain) throws {
        guard schema == wanted.schema, domain == wanted.rawValue, nativeDigest(rootFingerprint),
              payload.count <= 32 * 1024 * 1024, payloadDigest == ContextWorkHash.sha256Hex(payload),
              commands.count <= 64, receipts.count <= 64,
              try AuthoredWorkCodec.encode(commands).count <= 256 * 1024,
              try AuthoredWorkCodec.encode(receipts).count <= 256 * 1024 else { throw NativeMutationFailure.invalidEnvelope }
        switch wanted {
        case .authored:
            guard commands.isEmpty, receipts.isEmpty,
                  try AuthoredWorkCodec.encode(AuthoredWorkCodec.decodeLedger(payload)) == payload else { throw NativeMutationFailure.invalidEnvelope }
        case .observation:
            guard commands.isEmpty else { throw NativeMutationFailure.invalidEnvelope }
            let ledger = try ContextQualifiedObservationLedger.decode(payload)
            guard try AuthoredWorkCodec.encode(ledger) == payload else { throw NativeMutationFailure.invalidEnvelope }
            for (key, receipt) in receipts {
                try receipt.validate()
                guard key == receipt.requestID.uuidString, receipt.lineage == lineage, receipt.incarnation == incarnation,
                      receipt.rootFingerprint == rootFingerprint, receipt.afterSequence.value <= sequence.value,
                      let source = ledger.namespaces[receipt.namespaceID.uuidString], source.projectID == receipt.projectID,
                      source.origin == .nativeFreshIngress, source.revoked, source.payloadsDeleted == true else {
                    throw NativeMutationFailure.invalidEnvelope
                }
            }
        case .authority:
            guard receipts.isEmpty else { throw NativeMutationFailure.invalidEnvelope }
            let core = try ContextRecoveryAuthorityMachine.mutationSnapshot(payload)
            guard core.lineage == lineage, core.incarnation == incarnation, commands.count == core.entries.count else {
                throw NativeMutationFailure.invalidEnvelope
            }
            for entry in core.entries {
                guard let command = commands[entry.intent.id.uuidString] else { throw NativeMutationFailure.invalidEnvelope }
                try command.validate()
                guard command.requestID == entry.intent.id, command.lineage == lineage, command.incarnation == incarnation,
                      command.rootFingerprint == rootFingerprint, command.projectID == entry.intent.projectID,
                      entry.intent.kind == .retireNamespace(command.namespaceID), entry.incarnation == incarnation,
                      entry.startingCheckpoint == command.startingCheckpoint,
                      try command.expectedAuthorityRevision.advanced() == entry.intentRevision else {
                    throw NativeMutationFailure.invalidEnvelope
                }
            }
        }
    }
    func projectionDigest(namespace: UUID, excludingReceipt: UUID?) throws -> String {
        var ledger = try ContextQualifiedObservationLedger.decode(payload)
        for key in Array(ledger.histories.keys) where try AuthoredObservationAlias.decodeStorageKey(key).nativeAssociationID == namespace {
            ledger.histories.removeValue(forKey: key)
        }
        ledger.namespaces[namespace.uuidString]?.revoked = false
        ledger.namespaces[namespace.uuidString]?.payloadsDeleted = nil
        var metadata = receipts
        if let id = excludingReceipt { metadata.removeValue(forKey: id.uuidString) }
        struct Projection: Encodable {
            let lineage: UUID, incarnation: UUID, roots: String
            let ledger: ContextQualifiedObservationLedger
            let receipts: [String: NativeDeletionReceipt]
        }
        return ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(Projection(lineage: lineage, incarnation: incarnation,
            roots: rootFingerprint, ledger: ledger, receipts: metadata)))
    }
}

private struct PhysicalIdentity: Equatable {
    let device: UInt64, inode: UInt64
    static func capture(_ url: URL, directory: Bool) throws -> Self {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_uid == geteuid(),
              (info.st_mode & S_IFMT) == (directory ? S_IFDIR : S_IFREG),
              directory || info.st_nlink == 1, (info.st_mode & 0o077) == 0 else { throw NativeMutationFailure.invalidRoots }
        return .init(device: UInt64(truncatingIfNeeded: info.st_dev), inode: UInt64(info.st_ino))
    }
    var key: String { "\(device):\(inode)" }
}
private final class ManagedRoots {
    let roots: NativeMutationFixtureRoots
    let directories: [URL], identities: [PhysicalIdentity]
    let gateURL: URL, gateIdentity: PhysicalIdentity, fingerprint: String
    var sqliteIdentities: [PhysicalIdentity] = []
    init(_ roots: NativeMutationFixtureRoots, create: Bool) throws {
        self.roots = roots
        let inputs = [roots.authority, roots.observations, roots.authored]
        guard inputs.allSatisfy({ $0.isFileURL }) else { throw NativeMutationFailure.invalidRoots }
        for root in inputs {
            if create {
                if FileManager.default.fileExists(atPath: root.path) {
                    _ = try PhysicalIdentity.capture(root, directory: true)
                    guard try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty else { throw NativeMutationFailure.invalidRoots }
                } else { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
            }
            _ = try PhysicalIdentity.capture(root, directory: true)
        }
        directories = inputs.map { $0.standardizedFileURL.resolvingSymlinksInPath() }
        for (index, root) in directories.enumerated() {
            for other in directories.dropFirst(index + 1) {
                guard root.path != other.path, !root.path.hasPrefix(other.path + "/"), !other.path.hasPrefix(root.path + "/") else {
                    throw NativeMutationFailure.invalidRoots
                }
            }
        }
        identities = try directories.map { try PhysicalIdentity.capture($0, directory: true) }
        guard Set(identities.map { $0.key }).count == 3 else { throw NativeMutationFailure.invalidRoots }
        gateURL = directories[0].appendingPathComponent("native-mutation.lock")
        if create {
            let fd = Darwin.open(gateURL.path, O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw NativeMutationFailure.invalidRoots }
            defer { close(fd) }
            guard fsync(fd) == 0 else { throw NativeMutationFailure.unavailable }
            let directory = Darwin.open(directories[0].path, O_RDONLY | O_CLOEXEC)
            guard directory >= 0 else { throw NativeMutationFailure.unavailable }
            defer { close(directory) }
            guard fsync(directory) == 0 else { throw NativeMutationFailure.unavailable }
        }
        gateIdentity = try PhysicalIdentity.capture(gateURL, directory: false)
        fingerprint = ContextWorkHash.sha256Hex(Data((identities.map { $0.key }.joined(separator: "|") + "|" + gateIdentity.key + "|" + roots.candidate.rawValue).utf8))
    }
    func bindCheckpoints() throws {
        let files = directories.map { $0.appendingPathComponent(roots.candidate.fileName) }
        let ids = try files.map { try PhysicalIdentity.capture($0, directory: false) }
        if roots.candidate == .sqlite { sqliteIdentities = ids }
    }
    func validate(checkpoints: Bool = true) throws {
        guard try directories.map({ try PhysicalIdentity.capture($0, directory: true) }) == identities,
              try PhysicalIdentity.capture(gateURL, directory: false) == gateIdentity else { throw NativeMutationFailure.invalidRoots }
        if checkpoints {
            let ids = try directories.map { try PhysicalIdentity.capture($0.appendingPathComponent(roots.candidate.fileName), directory: false) }
            if roots.candidate == .sqlite { guard ids == sqliteIdentities else { throw NativeMutationFailure.invalidRoots } }
        }
    }
    func acquire() throws -> Int32 {
        try validate(checkpoints: !sqliteIdentities.isEmpty || roots.candidate == .bundle)
        let fd = Darwin.open(gateURL.path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw NativeMutationFailure.unavailable }
        var info = stat()
        guard fstat(fd, &info) == 0, PhysicalIdentity(device: UInt64(truncatingIfNeeded: info.st_dev), inode: UInt64(info.st_ino)) == gateIdentity else {
            close(fd); throw NativeMutationFailure.invalidRoots
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw NativeMutationFailure.busy }
        return fd
    }
}
private final class ManagedAccessContext {
    let thread: UInt32 = pthread_mach_thread_np(pthread_self())
    var active = true
    var command: NativeDeletionRecord?
    var receipt: NativeDeletionReceipt?
}
private final class ManagedAccessScope { var current: ManagedAccessContext? }
private final class ManagedEnvelopeBackend: AuthoredCheckpointBackend {
    let physical: AuthoredCheckpointBackend
    private let domain: ManagedDomain, roots: ManagedRoots, scope: ManagedAccessScope
    private let lineage: UUID, incarnation: UUID
    private var stamp: (logical: String, physical: String)?
    init(_ physical: AuthoredCheckpointBackend, domain: ManagedDomain, roots: ManagedRoots, scope: ManagedAccessScope,
         lineage: UUID, incarnation: UUID) {
        self.physical = physical; self.domain = domain; self.roots = roots; self.scope = scope
        self.lineage = lineage; self.incarnation = incarnation
    }
    private func context() throws -> ManagedAccessContext {
        guard let current = scope.current, current.active, current.thread == pthread_mach_thread_np(pthread_self()) else {
            throw NativeMutationFailure.unavailable
        }
        try roots.validate()
        return current
    }
    private func decode(_ bytes: Data?) throws -> ManagedEnvelope {
        guard let bytes = bytes else { throw NativeMutationFailure.unavailable }
        let value = try ManagedEnvelope.decode(bytes, domain: domain)
        guard value.rootFingerprint == roots.fingerprint, value.lineage == lineage, value.incarnation == incarnation else {
            throw NativeMutationFailure.wrongOwner
        }
        stamp = (value.payloadDigest, ContextWorkHash.sha256Hex(bytes))
        return value
    }
    func envelope() throws -> (ManagedEnvelope, String) {
        _ = try context()
        let value = try decode(physical.read())
        guard let stamp = stamp else { throw NativeMutationFailure.unavailable }
        return (value, stamp.physical)
    }
    func read() throws -> Data? { try envelope().0.payload }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T {
        _ = try context()
        return try physical.withLockedSnapshot { bytes in try operation(decode(bytes).payload) }
    }
    func compareAndSwap(expectedDigest: String?, data: Data) throws {
        let current = try context()
        guard let stamp = stamp, expectedDigest == stamp.logical else { throw AuthoredCheckpointFailure.conflict }
        let expectedPhysical = stamp.physical
        let (prior, physicalDigest) = try envelope()
        guard physicalDigest == expectedPhysical else { throw AuthoredCheckpointFailure.conflict }
        var next = prior
        next.payload = data; next.payloadDigest = ContextWorkHash.sha256Hex(data); next.sequence = try prior.sequence.advanced()
        switch domain {
        case .authored: throw NativeMutationFailure.unsupported
        case .authority:
            if let command = current.command {
                guard next.commands[command.requestID.uuidString] == nil else { throw NativeMutationFailure.inconsistent }
                next.commands[command.requestID.uuidString] = command
            }
        case .observation:
            guard let receipt = current.receipt, prior.receipts[receipt.requestID.uuidString] == nil,
                  prior.sequence == receipt.beforeSequence, next.sequence == receipt.afterSequence,
                  physicalDigest == receipt.startingCheckpoint.observationDigest,
                  try prior.projectionDigest(namespace: receipt.namespaceID, excludingReceipt: nil) == receipt.preservedProjectionDigest else {
                throw NativeMutationFailure.inconsistent
            }
            var expected = try ContextQualifiedObservationLedger.decode(prior.payload)
            guard var source = expected.namespaces[receipt.namespaceID.uuidString], source.projectID == receipt.projectID,
                  source.origin == .nativeFreshIngress, source.payloadsDeleted != true else { throw NativeMutationFailure.wrongScope }
            source.revoked = true; source.payloadsDeleted = true; expected.namespaces[source.id.uuidString] = source
            for key in Array(expected.histories.keys) where try AuthoredObservationAlias.decodeStorageKey(key).nativeAssociationID == source.id {
                expected.histories.removeValue(forKey: key)
            }
            guard try AuthoredWorkCodec.encode(expected) == data else { throw NativeMutationFailure.inconsistent }
            next.receipts[receipt.requestID.uuidString] = receipt
        }
        let bytes = try next.encoded(domain)
        try physical.compareAndSwap(expectedDigest: expectedPhysical, data: bytes)
        self.stamp = nil
    }
}

final class ContextNativeMutationCoordinator {
    private let client = UUID(), lock = NSLock(), scope = ManagedAccessScope()
    private let roots: ManagedRoots, projects: Set<UUID>
    private let authorityBackend: ManagedEnvelopeBackend, observationBackend: ManagedEnvelopeBackend, authoredBackend: ManagedEnvelopeBackend
    private let machine: ContextRecoveryAuthorityMachine, admission: ContextDurableObservationAdmission
    private let store: ContextAuthoredWorkStore
    private let coreOwner: RecoveryAuthorityOwner, owner: NativeMutationOwner
    private let fault: NativeMutationFixtureFault?
    private let readClock: () -> UInt64
    private var readSlots: [WeakNativeSelectedReadSlot] = []
    private init(roots: ManagedRoots, physical: [AuthoredCheckpointBackend], projects: Set<UUID>,
                 lineage: UUID, incarnation: UUID, fault: NativeMutationFixtureFault?, clock: @escaping () -> UInt64) throws {
        self.roots = roots; self.projects = projects; self.fault = fault; readClock = clock
        authorityBackend = .init(physical[0], domain: .authority, roots: roots, scope: scope, lineage: lineage, incarnation: incarnation)
        observationBackend = .init(physical[1], domain: .observation, roots: roots, scope: scope, lineage: lineage, incarnation: incarnation)
        authoredBackend = .init(physical[2], domain: .authored, roots: roots, scope: scope, lineage: lineage, incarnation: incarnation)
        // Factory already owns the cross-process gate. No API can obtain these raw stores.
        let accessScope = scope
        accessScope.current = ManagedAccessContext()
        defer { accessScope.current?.active = false; accessScope.current = nil }
        machine = try ContextRecoveryAuthorityMachine(backend: authorityBackend)
        coreOwner = try machine.ownerHandle()
        admission = try ContextDurableObservationAdmission(backend: observationBackend, registeredProjectIDs: projects)
        store = ContextAuthoredWorkStore(backend: authoredBackend, registeredProjectIDs: projects, observationAdmission: admission)
        owner = .init(client: client, lineage: lineage, incarnation: incarnation, roots: roots.fingerprint)
        let snapshot = try Self.snapshot(authorityBackend)
        guard snapshot.projects == projects else { throw NativeMutationFailure.wrongScope }
        let authoredPayload = try authoredBackend.read()
        let observationPayload = try observationBackend.read()
        try Self.validatePairScope(authored: authoredPayload, observations: observationPayload, projects: projects)
    }
    private static func validatePairScope(authored: Data?, observations: Data?, projects: Set<UUID>) throws {
        let authored = try AuthoredWorkCodec.decodeLedger(authored)
        let observations = try ContextQualifiedObservationLedger.decode(observations)
        guard authored.works.values.allSatisfy({ projects.contains($0.key.projectID) }),
              observations.namespaces.values.allSatisfy({ projects.contains($0.projectID) }) else { throw NativeMutationFailure.wrongScope }
        for key in authored.aliases.keys {
            let alias = try AuthoredObservationAlias.decodeStorageKey(key)
            guard let source = observations.namespaces[alias.nativeAssociationID.uuidString], source.projectID == alias.projectID,
                  source.adapter.rawValue == alias.sourceNamespace, source.origin == .nativeFreshIngress else {
                throw NativeMutationFailure.wrongScope
            }
        }
    }
    private static func snapshot(_ backend: ManagedEnvelopeBackend) throws -> RecoveryAuthorityMutationSnapshot {
        try ContextRecoveryAuthorityMachine.mutationSnapshot(backend.envelope().0.payload)
    }
    static func createOwnedFixture(roots input: NativeMutationFixtureRoots, seed: NativeMutationFixtureSeed,
                                  fault: NativeMutationFixtureFault? = nil,
                                  clock: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }) throws -> ContextNativeMutationCoordinator {
        try mutationBackground()
        guard !seed.registeredProjectIDs.isEmpty, seed.registeredProjectIDs.count <= 64 else { throw NativeMutationFailure.wrongScope }
        guard seed.authoredCheckpointBytes.count <= 32 * 1024 * 1024,
              seed.observationCheckpointBytes.count <= 32 * 1024 * 1024 else { throw NativeMutationFailure.invalidEnvelope }
        try validatePairScope(authored: seed.authoredCheckpointBytes, observations: seed.observationCheckpointBytes,
                              projects: seed.registeredProjectIDs)
        let roots = try ManagedRoots(input, create: true)
        // Creation uses the newly exclusive gate; checkpoints do not yet exist.
        let fd = Darwin.open(roots.gateURL.path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw NativeMutationFailure.unavailable }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw NativeMutationFailure.busy }
        defer { flock(fd, LOCK_UN) }
        let lineage = UUID()
        // Incarnation is generated by the incumbent authority seed, never caller-controlled.
        let zero = String(repeating: "0", count: 64)
        let temporaryCore = try ContextRecoveryAuthorityMachine.initialCheckpoint(lineage: lineage,
            projectIDs: seed.registeredProjectIDs.sorted { $0.uuidString < $1.uuidString },
            checkpoint: .init(authoredDigest: zero, observationDigest: zero), policy: .unconfigured)
        let incarnation = try ContextRecoveryAuthorityMachine.mutationSnapshot(temporaryCore).incarnation
        let authored = ManagedEnvelope(.authored, lineage: lineage, incarnation: incarnation, roots: roots.fingerprint, payload: seed.authoredCheckpointBytes)
        let observation = ManagedEnvelope(.observation, lineage: lineage, incarnation: incarnation, roots: roots.fingerprint, payload: seed.observationCheckpointBytes)
        let authoredBytes = try authored.encoded(.authored), observationBytes = try observation.encoded(.observation)
        // Patch only the explicit synthetic seed's initial pair; preserve its minted incarnation.
        let coreBytes = try ContextRecoveryAuthorityMachine.mutationInitialPair(temporaryCore,
            checkpoint: .init(authoredDigest: ContextWorkHash.sha256Hex(authoredBytes), observationDigest: ContextWorkHash.sha256Hex(observationBytes)))
        let authority = ManagedEnvelope(.authority, lineage: lineage, incarnation: incarnation, roots: roots.fingerprint, payload: coreBytes)
        let data = [try authority.encoded(.authority), observationBytes, authoredBytes]
        var physical: [AuthoredCheckpointBackend] = []
        for index in 0..<3 {
            physical.append(try input.candidate.open(root: roots.directories[index], create: true, initialData: data[index],
                fault: backendFault(index: index, fault: fault)))
            // SQLite's creation mode follows the process umask. Only tighten files in
            // these exclusively new owned roots, never modify existing/live roots.
            for suffix in ["", "-wal", "-shm"] {
                let file = roots.directories[index].appendingPathComponent(input.candidate.fileName + suffix)
                if FileManager.default.fileExists(atPath: file.path) {
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
                }
            }
        }
        try roots.bindCheckpoints()
        return try .init(roots: roots, physical: physical, projects: seed.registeredProjectIDs, lineage: lineage, incarnation: incarnation, fault: fault, clock: clock)
    }
    static func openExistingFixture(roots input: NativeMutationFixtureRoots, registeredProjectIDs: Set<UUID>,
                                    fault: NativeMutationFixtureFault? = nil,
                                    clock: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }) throws -> ContextNativeMutationCoordinator {
        try mutationBackground()
        let roots = try ManagedRoots(input, create: false)
        try roots.bindCheckpoints()
        let fd = try roots.acquire(); defer { flock(fd, LOCK_UN); close(fd) }
        let physical = try roots.directories.enumerated().map { index, root in
            try input.candidate.open(root: root, fault: backendFault(index: index, fault: fault))
        }
        guard let bytes = try physical[0].read() else { throw NativeMutationFailure.unavailable }
        let header = try ManagedEnvelope.decode(bytes, domain: .authority)
        guard header.rootFingerprint == roots.fingerprint else { throw NativeMutationFailure.wrongOwner }
        return try .init(roots: roots, physical: physical, projects: registeredProjectIDs,
                         lineage: header.lineage, incarnation: header.incarnation, fault: fault, clock: clock)
    }
    private static func backendFault(index: Int, fault: NativeMutationFixtureFault?) -> AuthoredCheckpointFault? {
        guard let fault = fault, index < 2 else { return nil }
        return { boundary in
            switch (index, boundary) {
            case (0, .beforeCommit): try fault(.authorityBeforeCommit)
            case (0, .afterCommit): try fault(.authorityAfterCommit)
            case (1, .beforeCommit): try fault(.observationBeforeCommit)
            case (1, .afterCommit): try fault(.observationAfterCommit)
            default: break
            }
        }
    }
    func ownerHandle() -> NativeMutationOwner { owner }
    private func withAccess<T>(_ supplied: NativeMutationOwner, _ action: (ManagedAccessContext) throws -> T) throws -> T {
        try mutationBackground()
        guard supplied.client == client, supplied.lineage == owner.lineage, supplied.incarnation == owner.incarnation,
              supplied.roots == roots.fingerprint else { throw NativeMutationFailure.wrongOwner }
        guard lock.try() else { throw NativeMutationFailure.busy }
        defer { lock.unlock() }
        let fd = try roots.acquire(); defer { flock(fd, LOCK_UN); close(fd) }
        let context = ManagedAccessContext(); scope.current = context
        defer { context.active = false; scope.current = nil }
        guard try Self.snapshot(authorityBackend).projects == projects else { throw NativeMutationFailure.wrongScope }
        let value = try action(context)
        try roots.validate()
        return value // Fixed synchronous publication while the same gate remains reserved.
    }
    private func pair() throws -> RecoveryAuthorityCheckpoint {
        // Copy only under observation -> authored reservations. Release both before
        // decoding, canonicalization, validation or hashing. The outer gate stays held.
        let bytes: (Data?, Data?) = try observationBackend.physical.withLockedSnapshot { observation in
            try authoredBackend.physical.withLockedSnapshot { authored in (observation, authored) }
        }
        guard let observation = bytes.0, let authored = bytes.1 else { throw NativeMutationFailure.unavailable }
        let observationEnvelope = try ManagedEnvelope.decode(observation, domain: .observation)
        let authoredEnvelope = try ManagedEnvelope.decode(authored, domain: .authored)
        for envelope in [observationEnvelope, authoredEnvelope] {
            guard envelope.rootFingerprint == roots.fingerprint, envelope.lineage == owner.lineage,
                  envelope.incarnation == owner.incarnation else { throw NativeMutationFailure.wrongOwner }
        }
        return .init(authoredDigest: ContextWorkHash.sha256Hex(authored), observationDigest: ContextWorkHash.sha256Hex(observation))
    }
    func prepareNamespaceDeletion(requestID: UUID, projectID: UUID, namespaceID: UUID,
                                  owner supplied: NativeMutationOwner) throws -> NativeNamespaceDeletionCommand {
        try withAccess(supplied) { _ in
            let (authority, _) = try authorityBackend.envelope()
            if let old = authority.commands[requestID.uuidString] {
                guard old.projectID == projectID, old.namespaceID == namespaceID else { throw NativeMutationFailure.wrongScope }
                return .init(client: client, record: old)
            }
            let snapshot = try Self.snapshot(authorityBackend)
            guard projects.contains(projectID) else { throw NativeMutationFailure.wrongScope }
            guard !snapshot.entries.contains(where: { $0.status == .intentRecorded || $0.status == .effectReserved || $0.status == .localUnknown }) else {
                throw RecoveryAuthorityError.pendingIntent
            }
            let ledger = try ContextQualifiedObservationLedger.decode(observationBackend.read())
            guard let source = ledger.namespaces[namespaceID.uuidString], source.projectID == projectID,
                  source.origin == .nativeFreshIngress, source.payloadsDeleted != true else { throw NativeMutationFailure.wrongScope }
            let starting = try pair()
            guard starting == snapshot.checkpoint else { throw NativeMutationFailure.inconsistent }
            return .init(client: client, record: .init(schema: "aurelian.fixture-namespace-deletion.command.v1",
                kind: "deleteObservationNamespacePayloads", requestID: requestID, lineage: self.owner.lineage,
                incarnation: self.owner.incarnation, projectID: projectID, namespaceID: namespaceID,
                rootFingerprint: roots.fingerprint, expectedAuthorityRevision: snapshot.revision, startingCheckpoint: starting))
        }
    }
    func submit(_ command: NativeNamespaceDeletionCommand, owner supplied: NativeMutationOwner) throws -> NativeMutationResult {
        try withAccess(supplied) { context in
            guard command.client == client else { throw NativeMutationFailure.wrongOwner }
            try command.record.validate()
            let (authority, _) = try authorityBackend.envelope()
            if let recorded = authority.commands[command.requestID.uuidString] {
                guard recorded == command.record else { throw NativeMutationFailure.staleCommand }
                return try reconcileLocked(command.requestID)
            }
            let before = try Self.snapshot(authorityBackend)
            guard before.revision == command.record.expectedAuthorityRevision, try pair() == command.record.startingCheckpoint,
                  before.checkpoint == command.record.startingCheckpoint else { throw NativeMutationFailure.staleCommand }
            context.command = command.record
            do {
                _ = try machine.recordIntent(.init(id: command.requestID, projectID: command.record.projectID,
                    kind: .retireNamespace(command.record.namespaceID)), owner: coreOwner, expectedRevision: before.revision)
                context.command = nil
                try fault?(.afterIntent)
                _ = try machine.reserveEffect(id: command.requestID, owner: coreOwner, expectedRevision: machine.head().revision)
                try fault?(.afterReservation)
                let snapshot = try Self.snapshot(authorityBackend)
                guard let entry = snapshot.entries.first(where: { $0.intent.id == command.requestID }), let effect = entry.effectID else {
                    throw NativeMutationFailure.inconsistent
                }
                let (observations, _) = try observationBackend.envelope()
                context.receipt = .init(schema: "aurelian.fixture-namespace-deletion.receipt.v1", commandFingerprint: try command.record.fingerprint,
                    requestID: command.requestID, effectID: effect, lineage: command.record.lineage, incarnation: command.record.incarnation,
                    projectID: command.record.projectID, namespaceID: command.record.namespaceID, rootFingerprint: roots.fingerprint,
                    startingCheckpoint: command.record.startingCheckpoint, beforeSequence: observations.sequence,
                    afterSequence: try observations.sequence.advanced(), preservedProjectionDigest: try observations.projectionDigest(namespace: command.record.namespaceID, excludingReceipt: nil))
                try fault?(.beforeDeletion)
                try admission.deleteSourcePayloads(id: command.record.namespaceID, projectID: command.record.projectID)
                context.receipt = nil
                try fault?(.afterDeletion)
                try fault?(.beforeOutcome)
            } catch {
                // Never infer no commit from a thrown store/hook error. Read persisted evidence.
                context.command = nil; context.receipt = nil
                return try reconcileLocked(command.requestID)
            }
            let result = try reconcileLocked(command.requestID)
            try fault?(.afterOutcome)
            return result
        }
    }
    func reconcile(requestID: UUID, owner supplied: NativeMutationOwner) throws -> NativeMutationResult {
        try withAccess(supplied) { _ in try reconcileLocked(requestID) }
    }
    private func reconcileLocked(_ id: UUID) throws -> NativeMutationResult {
        let (authority, _) = try authorityBackend.envelope()
        guard let command = authority.commands[id.uuidString] else { return .init(cleanup: .notRecorded, denial: .notAccepted) }
        let snapshot = try Self.snapshot(authorityBackend)
        guard let entry = snapshot.entries.first(where: { $0.intent.id == id }),
              snapshot.retiredNamespaces.contains(.init(projectID: command.projectID, namespaceID: command.namespaceID)) else {
            return .init(cleanup: .inconsistent, denial: .unknown)
        }
        let (observations, _) = try observationBackend.envelope()
        let current = try pair()
        let receipt = observations.receipts[id.uuidString]
        if let receipt = receipt {
            guard receipt.commandFingerprint == (try command.fingerprint), receipt.effectID == entry.effectID,
                  receipt.startingCheckpoint == command.startingCheckpoint else {
                return .init(cleanup: .inconsistent, denial: .accepted)
            }
            // A previously finalized effect can acknowledge its prior publication when
            // the current pair is an already recognized native head (e.g. another namespace
            // deletion). This does not advance authority to arbitrary foreign bytes.
            if entry.status == .committed, case .some(.committed(_)) = entry.outcome, current == snapshot.checkpoint {
                return .init(cleanup: .committed, denial: .accepted)
            }
            guard current.authoredDigest == command.startingCheckpoint.authoredDigest,
                  try observations.projectionDigest(namespace: command.namespaceID, excludingReceipt: id) == receipt.preservedProjectionDigest else {
                return .init(cleanup: .inconsistent, denial: .accepted)
            }
            if entry.status == .committed {
                guard entry.outcome == .committed(current) else { return .init(cleanup: .inconsistent, denial: .accepted) }
                return .init(cleanup: .committed, denial: .accepted)
            }
            guard entry.status == .effectReserved || entry.status == .localUnknown else { return .init(cleanup: .inconsistent, denial: .accepted) }
            guard let binding = try machine.reconciliationBinding(id: id, owner: coreOwner) else {
                return .init(cleanup: .inconsistent, denial: .accepted)
            }
            _ = try machine.recordOutcome(.committed(current), binding: binding, owner: coreOwner, expectedRevision: snapshot.revision)
            return .init(cleanup: .committed, denial: .accepted)
        }
        guard current == command.startingCheckpoint else { return .init(cleanup: .inconsistent, denial: .accepted) }
        if entry.status == .intentRecorded { return .init(cleanup: .pendingUnreserved, denial: .accepted) }
        if entry.status == .rejected { return .init(cleanup: .rejectedNoLocalCommit, denial: .accepted) }
        guard entry.status == .effectReserved || entry.status == .localUnknown else { return .init(cleanup: .inconsistent, denial: .accepted) }
        guard let binding = try machine.reconciliationBinding(id: id, owner: coreOwner) else {
            return .init(cleanup: .inconsistent, denial: .accepted)
        }
        _ = try machine.recordOutcome(.rejected(current), binding: binding, owner: coreOwner, expectedRevision: snapshot.revision)
        return .init(cleanup: .rejectedNoLocalCommit, denial: .accepted)
    }
    func makeSelectedReadSlot(selection: AuthoredSelectionContext, owner supplied: NativeMutationOwner) throws -> NativeManagedSelectedReadSlot {
        try withAccess(supplied) { _ in
            guard let key = selection.work, selection.projectID == key.projectID, projects.contains(key.projectID),
                  try store.work(key) != nil else { throw NativeMutationFailure.wrongScope }
            readSlots.removeAll { $0.value == nil }
            guard readSlots.count < 32 else { throw NativeMutationFailure.metadataFull }
            let slot = NativeManagedSelectedReadSlot(client: client, raw: .init(store: store, selection: selection))
            readSlots.append(WeakNativeSelectedReadSlot(slot))
            return slot
        }
    }
    func beginSelectedRead(slot: NativeManagedSelectedReadSlot, selection: AuthoredSelectionContext,
                           lifetimeMilliseconds: Int = 1000, owner supplied: NativeMutationOwner) throws -> NativeManagedSelectedReadRequest {
        try withAccess(supplied) { _ in
            guard slot.client == client, readSlots.contains(where: { $0.value === slot }) else { throw NativeMutationFailure.wrongOwner }
            guard let key = selection.work, selection.projectID == key.projectID, projects.contains(key.projectID),
                  (1...5000).contains(lifetimeMilliseconds) else { throw NativeMutationFailure.wrongScope }
            let now = readClock(), end = now.addingReportingOverflow(UInt64(lifetimeMilliseconds) * 1_000_000)
            guard !end.overflow else { throw NativeMutationFailure.wrongScope }
            let (binding, ticket) = try slot.raw.beginNativeRead(for: selection, owner: client, admittedAt: now, deadline: end.partialValue)
            return .init(binding: .init(id: UUID(), client: client, ticketID: ticket.id, slot: slot, raw: binding), ticket: ticket)
        }
    }
    func prepareSelectedRead(_ binding: NativeManagedSelectedReadBinding, after cursor: NativeManagedAuthoredCursor? = nil,
                             maximumRecords: Int = 32, maximumBodyBytes: Int = 524288,
                             owner supplied: NativeMutationOwner) throws -> NativeManagedSelectedReadCandidate {
        try withAccess(supplied) { _ in
            guard binding.client == client, binding.slot.client == client, let key = binding.raw.selection.work,
                  binding.raw.selection.projectID == key.projectID else { throw NativeMutationFailure.wrongOwner }
            guard case .selectedWork(let selected) = try readLocked(.selectedWork(key, after: cursor, maximumRecords: maximumRecords,
                maximumBodyBytes: maximumBodyBytes)) else { throw NativeMutationFailure.inconsistent }
            let (_, authorityDigest) = try authorityBackend.envelope()
            return .init(client: client, bindingID: binding.id, authorityDigest: authorityDigest, checkpoint: try pair(), page: selected.page)
        }
    }
    func publishSelectedRead(_ candidate: NativeManagedSelectedReadCandidate, binding: NativeManagedSelectedReadBinding,
                             ticket: AuthoredSelectedReadTicket, owner supplied: NativeMutationOwner) throws -> AuthoredScheduledReadOutcome {
        try withAccess(supplied) { _ in
            guard candidate.client == client, binding.client == client, binding.slot.client == client,
                  candidate.bindingID == binding.id, ticket.id == binding.ticketID,
                  candidate.page.work == binding.raw.selection.work else { throw NativeMutationFailure.wrongOwner }
            let (_, authorityDigest) = try authorityBackend.envelope()
            let checkpoint = try pair()
            guard candidate.authorityDigest == authorityDigest, candidate.checkpoint == checkpoint else {
                return ticket.rejectStalePublication()
            }
            // The same cross-process gate excludes denial through the existing authored
            // reservation -> ticket -> slot linearization. No host/window or consumer call.
            try roots.validate()
            try fault?(.beforeSelectedReadPublication)
            return try store.publishSelectedRead(candidate.page, binding: binding.raw, ticket: ticket, clock: readClock)
        }
    }
    func read(_ request: NativeManagedRead, owner supplied: NativeMutationOwner) throws -> NativeManagedReadResult {
        try withAccess(supplied) { _ in try readLocked(request) }
    }
    private func requireNoDeniedPayload(_ ledger: ContextQualifiedObservationLedger,
                                        authority: RecoveryAuthorityMutationSnapshot, projectID: UUID? = nil) throws {
        for (key, history) in ledger.histories where !history.isEmpty {
            let alias = try AuthoredObservationAlias.decodeStorageKey(key)
            if projectID == nil || projectID == alias.projectID {
                guard !authority.retiredNamespaces.contains(.init(projectID: alias.projectID, namespaceID: alias.nativeAssociationID)) else {
                    throw NativeMutationFailure.wrongScope
                }
            }
        }
    }
    private func exportPreview(projectID: UUID, kind: NativeManagedExportKind,
                               ledger: ContextQualifiedObservationLedger,
                               authority: RecoveryAuthorityMutationSnapshot) throws -> NativeManagedExportPreview {
        guard projects.contains(projectID) else { throw NativeMutationFailure.wrongScope }
        let authored: AuthoredLedger?, observations: ContextQualifiedObservationArchive?
        switch kind {
        case .authored:
            authored = try AuthoredWorkCodec.decodeLedger(store.export(projectID: projectID)); observations = nil
        case .observations:
            try requireNoDeniedPayload(ledger, authority: authority, projectID: projectID)
            authored = nil
            observations = .init(schema: "aurelian.native-observation.archive.v1", projectID: projectID,
                namespaces: ledger.namespaces.values.filter { $0.projectID == projectID }.sorted { $0.id.uuidString < $1.id.uuidString },
                envelopes: ledger.histories.sorted { $0.key < $1.key }.flatMap { $0.value.sorted { $0.key < $1.key }.map { $0.value } }.filter { $0.alias.projectID == projectID })
        }
        let bytes = try AuthoredWorkCodec.encode(ManagedExportPreviewDocument(projectID: projectID, kind: kind.rawValue,
            authoredLedger: authored, observationArchive: observations))
        guard bytes.count <= ContextCheckpointBackupSnapshot.maximumDocumentBytes else { throw ContextCheckpointBackupError.tooLarge }
        try fault?(.beforeExportPreviewPublication)
        try roots.validate()
        return .init(projectID: projectID, kind: kind, bytes: bytes)
    }
    private func backupDiagnostic(authority: RecoveryAuthorityMutationSnapshot) throws -> NativeManagedBackupDiagnostic {
        guard !authority.entries.contains(where: { $0.status == .intentRecorded || $0.status == .effectReserved || $0.status == .localUnknown }) else {
            throw NativeMutationFailure.inconsistent
        }
        try roots.validate()
        // Gate/context are already held. These callbacks copy physical bytes only; do not
        // unwrap, hash, validate, encode or call authority/store/admission/window lifecycle.
        let (authoredBytes, observationBytes) = try observationBackend.physical.withLockedSnapshot { observations in
            try authoredBackend.physical.withLockedSnapshot { authored in
                guard let authored = authored, let observations = observations else { throw NativeMutationFailure.unavailable }
                guard observations.count <= ContextCheckpointBackupSnapshot.maximumDocumentBytes,
                      authored.count <= ContextCheckpointBackupSnapshot.maximumDocumentBytes - observations.count else {
                    throw ContextCheckpointBackupError.tooLarge
                }
                return (authored, observations)
            }
        }
        try fault?(.afterBackupPairCapture)
        let authored = try ManagedEnvelope.decode(authoredBytes, domain: .authored)
        let observations = try ManagedEnvelope.decode(observationBytes, domain: .observation)
        for envelope in [authored, observations] {
            guard envelope.rootFingerprint == roots.fingerprint, envelope.lineage == owner.lineage,
                  envelope.incarnation == owner.incarnation else { throw NativeMutationFailure.wrongOwner }
        }
        let capturedPair = RecoveryAuthorityCheckpoint(authoredDigest: ContextWorkHash.sha256Hex(authoredBytes),
            observationDigest: ContextWorkHash.sha256Hex(observationBytes))
        guard capturedPair == authority.checkpoint else { throw NativeMutationFailure.inconsistent }
        let ledger = try ContextQualifiedObservationLedger.decode(observations.payload)
        try requireNoDeniedPayload(ledger, authority: authority)
        try Self.validatePairScope(authored: authored.payload, observations: observations.payload, projects: projects)
        let inspection = try ContextCheckpointBackupSnapshot.inspect(authored: authored.payload, observations: observations.payload)
        try fault?(.beforeBackupDiagnosticPublication)
        try roots.validate()
        return .init(inspection: inspection)
    }
    private func readLocked(_ request: NativeManagedRead) throws -> NativeManagedReadResult {
            let snapshot = try Self.snapshot(authorityBackend)
            let (authority, authorityDigest) = try authorityBackend.envelope()
            let (observations, observationDigest) = try observationBackend.envelope()
            let ledger = try ContextQualifiedObservationLedger.decode(observations.payload)
            func live(_ alias: AuthoredObservationAlias) throws -> Bool {
                try alias.validate()
                guard projects.contains(alias.projectID), let source = ledger.namespaces[alias.nativeAssociationID.uuidString],
                      source.projectID == alias.projectID, source.adapter.rawValue == alias.sourceNamespace,
                      source.origin == .nativeFreshIngress, !source.revoked, source.failure == nil,
                      !snapshot.retiredNamespaces.contains(.init(projectID: alias.projectID, namespaceID: alias.nativeAssociationID)),
                      ledger.histories[alias.storageKey]?.isEmpty == false else { return false }
                return true
            }
            // A current read may not silently accept unrelated persisted drift.
            let currentPair = try pair()
            if currentPair != snapshot.checkpoint {
                guard let pending = snapshot.entries.first(where: { $0.status == .effectReserved || $0.status == .localUnknown }),
                      let command = authority.commands[pending.intent.id.uuidString],
                      let receipt = observations.receipts[pending.intent.id.uuidString],
                      receipt.commandFingerprint == (try command.fingerprint), receipt.effectID == pending.effectID,
                      currentPair.authoredDigest == command.startingCheckpoint.authoredDigest,
                      try observations.projectionDigest(namespace: command.namespaceID, excludingReceipt: command.requestID) == receipt.preservedProjectionDigest else {
                    throw NativeMutationFailure.inconsistent
                }
            }
            switch request {
            case .authoredExportPreview(let projectID):
                return .exportPreview(try exportPreview(projectID: projectID, kind: .authored, ledger: ledger, authority: snapshot))
            case .observationExportPreview(let projectID):
                return .exportPreview(try exportPreview(projectID: projectID, kind: .observations, ledger: ledger, authority: snapshot))
            case .backupDiagnostic:
                return .backupDiagnostic(try backupDiagnostic(authority: snapshot))
            case .admission(let alias): return .admission(try live(alias))
            case .source(let project, let namespace):
                guard projects.contains(project), let source = ledger.namespaces[namespace.uuidString], source.projectID == project,
                      source.origin == .nativeFreshIngress, !source.revoked, source.failure == nil,
                      !snapshot.retiredNamespaces.contains(.init(projectID: project, namespaceID: namespace)) else { throw NativeMutationFailure.wrongScope }
                return .source(source)
            case .envelopes(let alias, let cursor, let maximumRecords, let maximumBytes):
                guard maximumRecords > 0, maximumRecords <= 32, maximumBytes >= 262144, maximumBytes <= 524288,
                      try live(alias) else { throw NativeMutationFailure.wrongScope }
                let offset: Int
                if let cursor = cursor {
                    guard cursor.client == client, cursor.authority == authorityDigest, cursor.observation == observationDigest,
                          cursor.alias == alias else { throw NativeMutationFailure.staleCommand }
                    offset = cursor.offset
                } else { offset = 0 }
                let events = (ledger.histories[alias.storageKey] ?? [:]).sorted { $0.key < $1.key }.map { $0.value }
                guard offset >= 0, offset <= events.count else { throw NativeMutationFailure.staleCommand }
                var rows: [ContextQualifiedObservationEnvelope] = [], bytes = 0, end = offset
                while end < events.count, rows.count < maximumRecords, events[end].originalEventBytes.count <= maximumBytes - bytes {
                    rows.append(events[end]); bytes += events[end].originalEventBytes.count; end += 1
                }
                let next: NativeManagedObservationCursor? = end < events.count ? .init(client: client, authority: authorityDigest,
                    observation: observationDigest, alias: alias, offset: end) : nil
                return .envelopes(.init(envelopes: rows, nextCursor: next))
            case .associatedWork(let alias):
                guard try live(alias) else { throw NativeMutationFailure.wrongScope }
                return .associatedWork(try store.associatedWork(alias))
            case .authoredWork(let key): return .authoredWork(try store.work(key))
            case .authoredReceipt(let requestID, let projectID):
                return .authoredReceipt(try store.receipt(requestID: requestID, projectID: projectID))
            case .selectedWork(let key, let after, let maximumRecords, let maximumBodyBytes):
                guard maximumRecords > 0, maximumRecords <= 32, maximumBodyBytes >= 262144,
                      maximumBodyBytes <= 524288 else { throw NativeMutationFailure.wrongScope }
                if let after = after {
                    guard after.client == client, after.authority == authorityDigest, after.observation == observationDigest else {
                        throw NativeMutationFailure.staleCommand
                    }
                }
                guard let page = try store.selectedWork(key, after: after?.cursor, maximumRecords: maximumRecords, maximumBodyBytes: maximumBodyBytes) else {
                    throw AuthoredWorkError.missingTarget
                }
                let cursor = page.next.map { NativeManagedAuthoredCursor(client: client, authority: authorityDigest,
                    observation: observationDigest, cursor: $0) }
                return .selectedWork(.init(page: page, nextCursor: cursor))
            case .pairDiagnostic:
                let authored = try AuthoredWorkCodec.decodeLedger(authoredBackend.read())
                return .pairDiagnostic(.init(namespaces: ledger.namespaces.count,
                    observations: ledger.histories.values.reduce(0) { $0 + $1.count }, authoredWorks: authored.works.count,
                    pendingIntents: snapshot.entries.filter { $0.status == .intentRecorded || $0.status == .effectReserved || $0.status == .localUnknown }.count))
            }
    }
}
