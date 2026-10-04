// Isolated logical-checkpoint backup foundation. Not app-wired; no live restore API.
// Native caller owns roots. Hashes detect mismatch, not hostile filesystem provenance.
import Darwin
import Foundation

enum ContextCheckpointBackupError: String, Error {
    case mainThread, invalidSources, missingSnapshot, tooLarge, unsupportedSchema
    case corruptPair, inconsistentPair, wrongSources, idempotencyConflict
}
// Diagnostic only. Not Codable, a restore permit, or a lease on subsequent state.
enum ContextCheckpointRestoreDenial: Equatable {
    case currentRegistrationUnavailable, wrongSources, staleState, unregisteredProject
}
enum ContextCheckpointRestoreAssessment: Equatable {
    case matchesCurrentNativeState
    case denied(ContextCheckpointRestoreDenial)
}
enum ContextCheckpointBackupCaptureBoundary { case observationsReserved, bothReserved }
// Owned, synchronous fault/gate seam only. Must be bounded and never re-enter stores/backends.
typealias ContextCheckpointBackupCaptureFault = (ContextCheckpointBackupCaptureBoundary) throws -> Void

enum ContextCheckpointBackupCandidate: String, CaseIterable {
    case bundle, sqlite
    var fileName: String { self == .bundle ? "authored-checkpoint.json" : "authored-checkpoint.sqlite3" }
    func open(root: URL, create: Bool = false, initialData: Data? = nil,
              fault: AuthoredCheckpointFault? = nil) throws -> AuthoredCheckpointBackend {
        try requireBackupBackground()
        switch self {
        case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: create, fault: fault, initialData: initialData)
        case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: create, fault: fault, initialData: initialData)
        }
    }
}

struct ContextCheckpointBackupInspection: Equatable {
    let works: Int, receipts: Int, invalidatedReceipts: Int, aliases: Int
    let namespaces: Int, observations: Int, revokedNamespaces: Int, quarantinedNamespaces: Int
    let deletedNamespaces: Int
    // Historical counts only. No current project-registration, admission or execution proof.
}
private struct ContextCheckpointBackupPayload: Codable, Equatable {
    let id: UUID
    let sourceRoots: [String] // Ordered physical directory identities, no source paths/bodies.
    let sourceDigest: String
    let authoredBytes: Data
    let observationBytes: Data
    let authoredDigest: String
    let observationDigest: String
}
private struct ContextCheckpointBackupDocument: Codable {
    let schema: String
    let snapshot: ContextCheckpointBackupPayload?
}
private struct ContextCheckpointBackupHeader: Decodable { let schema: String }

private func requireBackupBackground() throws {
    guard !Thread.isMainThread else { throw ContextCheckpointBackupError.mainThread }
}
private func backupIdentity(_ url: URL, kind: mode_t) throws -> String {
    var info = stat()
    guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == kind,
          info.st_uid == geteuid() else { throw ContextCheckpointBackupError.invalidSources }
    return "\(UInt64(bitPattern: Int64(info.st_dev))):\(UInt64(info.st_ino))"
}
private func validBackupIdentity(_ value: String) -> Bool {
    let parts = value.split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 2, let device = UInt64(parts[0]), let inode = UInt64(parts[1]) else { return false }
    return value == "\(device):\(inode)"
}
private func backupScopeDigest(_ roots: [String]) throws -> String {
    ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(roots))
}

// No Codable/memberwise initializer exposed. Only native capture or an owned repository load
// constructs this value. Inspection of arbitrary bytes returns counts, not this capability.
struct ContextCheckpointBackupSnapshot {
    static let maximumRawBytes = 40 * 1024 * 1024
    static let maximumDocumentBytes = 64 * 1024 * 1024
    static let nativeSchema = "aurelian.native-checkpoint-backup.v1"
    static let archiveSchema = "aurelian.checkpoint-backup-archive.v1"
    fileprivate let payload: ContextCheckpointBackupPayload
    let inspection: ContextCheckpointBackupInspection
    var id: UUID { payload.id }
    var authoredBytes: Data { payload.authoredBytes }
    var observationBytes: Data { payload.observationBytes }
    fileprivate init(_ payload: ContextCheckpointBackupPayload) throws {
        guard payload.authoredBytes.count <= Self.maximumRawBytes,
              payload.observationBytes.count <= Self.maximumRawBytes - payload.authoredBytes.count else {
            throw ContextCheckpointBackupError.tooLarge
        }
        guard payload.sourceRoots.count == 2, payload.sourceRoots[0] != payload.sourceRoots[1],
              payload.sourceRoots.allSatisfy(validBackupIdentity),
              payload.sourceDigest == (try backupScopeDigest(payload.sourceRoots)),
              payload.authoredDigest == ContextWorkHash.sha256Hex(payload.authoredBytes),
              payload.observationDigest == ContextWorkHash.sha256Hex(payload.observationBytes) else {
            throw ContextCheckpointBackupError.corruptPair
        }
        self.inspection = try Self.inspect(authored: payload.authoredBytes, observations: payload.observationBytes)
        self.payload = payload
    }
    static func inspect(authored: Data, observations: Data) throws -> ContextCheckpointBackupInspection {
        guard authored.count <= maximumRawBytes, observations.count <= maximumRawBytes - authored.count else {
            throw ContextCheckpointBackupError.tooLarge
        }
        let ledger: AuthoredLedger, observed: ContextQualifiedObservationLedger
        do {
            ledger = try AuthoredWorkCodec.decodeLedger(authored)
            observed = try ContextQualifiedObservationLedger.decode(observations)
        } catch AuthoredWorkError.unsupportedSchema { throw ContextCheckpointBackupError.unsupportedSchema }
        catch { throw ContextCheckpointBackupError.corruptPair }
        for key in ledger.aliases.keys {
            let alias = try AuthoredObservationAlias.decodeStorageKey(key)
            guard let source = observed.namespaces[alias.nativeAssociationID.uuidString],
                  source.projectID == alias.projectID, source.adapter.rawValue == alias.sourceNamespace,
                  source.origin == .nativeFreshIngress,
                  source.payloadsDeleted == true || observed.histories[key]?.isEmpty == false else {
                throw ContextCheckpointBackupError.inconsistentPair
            }
            // Revocation/quarantine do not erase historical links. Never require or grant live
            // eligibility here; reopening admission separately rechecks those persisted states.
        }
        return .init(works: ledger.works.count, receipts: ledger.receipts.count,
            invalidatedReceipts: ledger.receipts.values.filter { $0.invalidated }.count,
            aliases: ledger.aliases.count, namespaces: observed.namespaces.count,
            observations: observed.histories.values.reduce(0) { $0 + $1.count },
            revokedNamespaces: observed.namespaces.values.filter { $0.revoked }.count,
            quarantinedNamespaces: observed.namespaces.values.filter { $0.failure != nil }.count,
            deletedNamespaces: observed.namespaces.values.filter { $0.payloadsDeleted == true }.count)
    }
    fileprivate static func decodeDocument(_ bytes: Data?) throws -> ContextCheckpointBackupDocument {
        guard let bytes = bytes else { throw ContextCheckpointBackupError.missingSnapshot }
        guard bytes.count <= maximumDocumentBytes else { throw ContextCheckpointBackupError.tooLarge }
        do {
            let header = try JSONDecoder().decode(ContextCheckpointBackupHeader.self, from: bytes)
            guard header.schema == nativeSchema else { throw ContextCheckpointBackupError.unsupportedSchema }
            let document = try JSONDecoder().decode(ContextCheckpointBackupDocument.self, from: bytes)
            if let payload = document.snapshot { _ = try Self(payload) }
            return document
        } catch let error as ContextCheckpointBackupError { throw error }
        catch { throw ContextCheckpointBackupError.corruptPair }
    }
    static func inspectNativeDocument(_ bytes: Data) throws -> ContextCheckpointBackupInspection {
        let document = try decodeDocument(bytes)
        guard let payload = document.snapshot else { throw ContextCheckpointBackupError.missingSnapshot }
        return try Self(payload).inspection
    }
    func portableArchive() throws -> Data {
        let bytes = try AuthoredWorkCodec.encode(ContextCheckpointBackupDocument(schema: Self.archiveSchema, snapshot: payload))
        guard bytes.count <= Self.maximumDocumentBytes else { throw ContextCheckpointBackupError.tooLarge }
        return bytes // Distinct archive schema; cannot be loaded as native admission/backup.
    }
}

final class ContextCheckpointBackupSources {
    private let authoredRoot: URL, observationRoot: URL
    private let candidate: ContextCheckpointBackupCandidate
    private let sourceRoots: [String]
    private let sourceFiles: [String]
    private let authoredBackend: AuthoredCheckpointBackend
    private let observationBackend: AuthoredCheckpointBackend
    init(authoredRoot: URL, observationRoot: URL, candidate: ContextCheckpointBackupCandidate) throws {
        try requireBackupBackground()
        guard authoredRoot.isFileURL, observationRoot.isFileURL else { throw ContextCheckpointBackupError.invalidSources }
        let authored = authoredRoot.standardizedFileURL.resolvingSymlinksInPath()
        let observations = observationRoot.standardizedFileURL.resolvingSymlinksInPath()
        guard authored.path != observations.path,
              !authored.path.hasPrefix(observations.path + "/"),
              !observations.path.hasPrefix(authored.path + "/") else { throw ContextCheckpointBackupError.invalidSources }
        let roots = try [backupIdentity(authored, kind: S_IFDIR), backupIdentity(observations, kind: S_IFDIR)]
        let files = try [backupIdentity(authored.appendingPathComponent(candidate.fileName), kind: S_IFREG),
                         backupIdentity(observations.appendingPathComponent(candidate.fileName), kind: S_IFREG)]
        guard roots[0] != roots[1], files[0] != files[1] else { throw ContextCheckpointBackupError.invalidSources }
        self.authoredRoot = authored; self.observationRoot = observations
        self.candidate = candidate; self.sourceRoots = roots; self.sourceFiles = files
        authoredBackend = try candidate.open(root: authored)
        observationBackend = try candidate.open(root: observations)
    }
    // Read-only conservative preflight against current trusted native sources and independently
    // supplied native registration. A past result never authorizes a later restore. Missing or
    // invalid current stores throw rather than using the backup as replacement authority.
    func assessRestore(_ snapshot: ContextCheckpointBackupSnapshot,
                       registeredProjectIDs: Set<UUID>?) throws -> ContextCheckpointRestoreAssessment {
        try requireBackupBackground()
        guard let registeredProjectIDs = registeredProjectIDs else { return .denied(.currentRegistrationUnavailable) }
        let current = try capture()
        if current.payload.sourceRoots != snapshot.payload.sourceRoots {
            return .denied(.wrongSources)
        }
        if snapshot.authoredBytes != current.authoredBytes || snapshot.observationBytes != current.observationBytes {
            return .denied(.staleState)
        }
        let authored = try AuthoredWorkCodec.decodeLedger(current.authoredBytes)
        let observed = try ContextQualifiedObservationLedger.decode(current.observationBytes)
        let projects = Set(authored.works.values.map { $0.key.projectID })
            .union(observed.namespaces.values.map { $0.projectID })
        if !projects.isSubset(of: registeredProjectIDs) {
            return .denied(.unregisteredProject)
        }
        return .matchesCurrentNativeState
    }
    func capture(fault: ContextCheckpointBackupCaptureFault? = nil) throws -> ContextCheckpointBackupSnapshot {
        try requireBackupBackground()
        // Detect disappeared/rebound source roots/files before using retained backend handles.
        let currentRoots = try [backupIdentity(authoredRoot, kind: S_IFDIR), backupIdentity(observationRoot, kind: S_IFDIR)]
        let currentFiles = try [backupIdentity(authoredRoot.appendingPathComponent(candidate.fileName), kind: S_IFREG),
                                backupIdentity(observationRoot.appendingPathComponent(candidate.fileName), kind: S_IFREG)]
        // SQLite retains an open DB handle: a replaced pathname must not silently read the
        // unlinked old database. Bundle publication intentionally replaces its file inode.
        guard currentRoots == sourceRoots, currentFiles[0] != currentFiles[1],
              candidate != .sqlite || currentFiles == sourceFiles else { throw ContextCheckpointBackupError.invalidSources }
        let (authored, observations) = try observationBackend.withLockedSnapshot { observation in
            try fault?(.observationsReserved)
            return try authoredBackend.withLockedSnapshot { authored in
                try fault?(.bothReserved)
                guard let authored = authored, let observation = observation else { throw ContextCheckpointBackupError.missingSnapshot }
                guard authored.count <= ContextCheckpointBackupSnapshot.maximumRawBytes,
                      observation.count <= ContextCheckpointBackupSnapshot.maximumRawBytes - authored.count else {
                    throw ContextCheckpointBackupError.tooLarge
                }
                return (authored, observation)
            }
        }
        // No source reservation held across codec/linkage work or destination publication.
        return try ContextCheckpointBackupSnapshot(.init(id: UUID(), sourceRoots: sourceRoots,
            sourceDigest: backupScopeDigest(sourceRoots), authoredBytes: authored, observationBytes: observations,
            authoredDigest: ContextWorkHash.sha256Hex(authored), observationDigest: ContextWorkHash.sha256Hex(observations)))
    }
}

final class ContextCheckpointBackupRepository {
    private let backend: AuthoredCheckpointBackend
    private let root: URL
    private let candidate: ContextCheckpointBackupCandidate
    private let rootIdentity: String
    private let fileIdentity: String
    init(root: URL, candidate: ContextCheckpointBackupCandidate, createNew: Bool = false,
         fault: AuthoredCheckpointFault? = nil) throws {
        try requireBackupBackground()
        guard root.isFileURL else { throw ContextCheckpointBackupError.invalidSources }
        let root = root.standardizedFileURL.resolvingSymlinksInPath()
        self.root = root; self.candidate = candidate
        let empty = try AuthoredWorkCodec.encode(ContextCheckpointBackupDocument(schema: ContextCheckpointBackupSnapshot.nativeSchema, snapshot: nil))
        backend = try candidate.open(root: root, create: createNew, initialData: empty, fault: fault)
        rootIdentity = try backupIdentity(root, kind: S_IFDIR)
        fileIdentity = try backupIdentity(root.appendingPathComponent(candidate.fileName), kind: S_IFREG)
        _ = try ContextCheckpointBackupSnapshot.decodeDocument(backend.read())
    }
    private func requireCurrentRepository() throws {
        guard try backupIdentity(root, kind: S_IFDIR) == rootIdentity else { throw ContextCheckpointBackupError.invalidSources }
        let currentFile = try backupIdentity(root.appendingPathComponent(candidate.fileName), kind: S_IFREG)
        guard candidate != .sqlite || currentFile == fileIdentity else { throw ContextCheckpointBackupError.invalidSources }
    }
    func publish(_ snapshot: ContextCheckpointBackupSnapshot) throws -> UUID {
        try requireBackupBackground()
        try requireCurrentRepository()
        guard !snapshot.payload.sourceRoots.contains(rootIdentity) else { throw ContextCheckpointBackupError.invalidSources }
        let prior = try backend.read()
        let document = try ContextCheckpointBackupSnapshot.decodeDocument(prior)
        if let old = document.snapshot {
            if old.id == snapshot.id {
                guard old == snapshot.payload else { throw ContextCheckpointBackupError.idempotencyConflict }
                return old.id // Exact replay acknowledges prior publication, not current source eligibility.
            }
            guard old.sourceRoots == snapshot.payload.sourceRoots else { throw ContextCheckpointBackupError.wrongSources }
        }
        let bytes = try AuthoredWorkCodec.encode(ContextCheckpointBackupDocument(schema: ContextCheckpointBackupSnapshot.nativeSchema, snapshot: snapshot.payload))
        guard bytes.count <= ContextCheckpointBackupSnapshot.maximumDocumentBytes else { throw ContextCheckpointBackupError.tooLarge }
        // Incumbent CAS preserves conflicts and unknown-commit acknowledgment; do not turn
        // an after-publication failure into false rejection or retry under a new snapshot ID.
        try backend.compareAndSwap(expectedDigest: prior.map { ContextWorkHash.sha256Hex($0) }, data: bytes)
        return snapshot.id
    }
    func load() throws -> ContextCheckpointBackupSnapshot {
        try requireBackupBackground()
        try requireCurrentRepository()
        let document = try ContextCheckpointBackupSnapshot.decodeDocument(backend.read())
        guard let payload = document.snapshot else { throw ContextCheckpointBackupError.missingSnapshot }
        return try ContextCheckpointBackupSnapshot(payload)
    }
}
