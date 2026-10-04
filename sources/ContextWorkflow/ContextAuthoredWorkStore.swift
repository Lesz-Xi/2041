// Isolated authored checkpoint candidates. No observation writes or execution side effects.
import Darwin
import Foundation
import SQLite3

enum AuthoredCheckpointFailure: Error { case conflict, unavailable, unknownCommit; case database(Int32) }
enum AuthoredCheckpointBoundary { case beforeCommit, afterCommit }
typealias AuthoredCheckpointFault = (AuthoredCheckpointBoundary) throws -> Void
// Narrow syscall seam for characterization, never supplied by Web content.
typealias AuthoredCheckpointFileWrite = (Int32, UnsafeRawPointer, Int) -> Int

struct AuthoredSQLiteConfiguration: Equatable {
    let journalMode: String
    let synchronous: Int
    let fullFSync: Bool
    let checkpointFullFSync: Bool
}

protocol AuthoredCheckpointBackend: AnyObject {
    func read() throws -> Data?
    func compareAndSwap(expectedDigest: String?, data: Data) throws
    // Source-admission providers hold a persisted snapshot across an authored publication.
    // Separate ledger roots; callback must not re-enter this backend (source -> authored only).
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T
}

// Characterization candidate: a whole-ledger checkpoint, not a final indexed production schema.
// flock serializes independent instances/processes, not just one Swift queue.
final class AuthoredBundleCheckpoint: AuthoredCheckpointBackend {
    private let root: URL
    private var fault: AuthoredCheckpointFault?
    private var allowsEmpty: Bool
    private let fileWrite: AuthoredCheckpointFileWrite
    init(root: URL, createNew: Bool = false, fault: AuthoredCheckpointFault? = nil,
         fileWrite: @escaping AuthoredCheckpointFileWrite = { Darwin.write($0, $1, $2) },
         initialData: Data? = nil) throws {
        self.root = root
        self.fileWrite = fileWrite
        self.allowsEmpty = createNew
        let exists = FileManager.default.fileExists(atPath: root.appendingPathComponent("authored-checkpoint.json").path)
        guard exists != createNew else { throw AuthoredCheckpointFailure.unavailable }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if createNew { try compareAndSwap(expectedDigest: nil, data: initialData ?? AuthoredWorkCodec.encode(AuthoredLedger())) }
        self.allowsEmpty = false
        self.fault = fault
    }
    private var checkpoint: URL { root.appendingPathComponent("authored-checkpoint.json") }
    private func locked<T>(_ operation: () throws -> T) throws -> T {
        let fd = open(root.appendingPathComponent("writer.lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw AuthoredCheckpointFailure.unavailable }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw AuthoredCheckpointFailure.unavailable }
        defer { flock(fd, LOCK_UN) }
        try removeOrphanedPreparedFiles()
        return try operation()
    }
    private func removeOrphanedPreparedFiles() throws {
        // A live writer owns this same lock. Exact writer-generated temporary files left
        // after process death are never committed heads and must not retain deleted text.
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        var removed = false
        for file in files where file.lastPathComponent.hasPrefix(".prepared-") {
            guard UUID(uuidString: String(file.lastPathComponent.dropFirst(10))) != nil else { continue }
            var info = stat()
            guard lstat(file.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
                  info.st_uid == geteuid() else { continue }
            guard unlink(file.path) == 0 else { throw AuthoredCheckpointFailure.unavailable }
            removed = true
        }
        if removed {
            let directory = open(root.path, O_RDONLY)
            guard directory >= 0 else { throw AuthoredCheckpointFailure.unavailable }
            defer { close(directory) }
            guard fsync(directory) == 0 else { throw AuthoredCheckpointFailure.unavailable }
        }
    }
    private func readUnlocked() throws -> Data? {
        let fd = open(checkpoint.path, O_RDONLY | O_NONBLOCK)
        if fd < 0 {
            guard errno == ENOENT, allowsEmpty else { throw AuthoredCheckpointFailure.unavailable }
            return nil
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size >= 0, info.st_size <= Int64(AuthoredWorkCodec.maximumLedgerBytes) else {
            throw AuthoredCheckpointFailure.unavailable
        }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { throw AuthoredCheckpointFailure.unavailable }
            if count == 0 { return data }
            guard data.count <= AuthoredWorkCodec.maximumLedgerBytes - count else {
                throw AuthoredCheckpointFailure.unavailable
            }
            data.append(contentsOf: buffer.prefix(count))
        }
    }
    func read() throws -> Data? { try locked { try readUnlocked() } }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T {
        try locked { try operation(readUnlocked()) }
    }
    func compareAndSwap(expectedDigest: String?, data: Data) throws {
        try locked {
            let current = try readUnlocked().map { ContextWorkHash.sha256Hex($0) }
            guard current == expectedDigest else { throw AuthoredCheckpointFailure.conflict }
            let temporary = root.appendingPathComponent(".prepared-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: temporary) }
            let fd = open(temporary.path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
            guard fd >= 0 else { throw AuthoredCheckpointFailure.unavailable }
            do {
                try data.withUnsafeBytes { bytes in
                    guard let base = bytes.baseAddress else { throw AuthoredCheckpointFailure.unavailable }
                    var offset = 0
                    while offset < bytes.count {
                        let count = fileWrite(fd, base.advanced(by: offset), bytes.count - offset)
                        if count < 0 && errno == EINTR { continue }
                        guard count > 0 else { throw AuthoredCheckpointFailure.unavailable }
                        offset += count
                    }
                }
                guard fsync(fd) == 0, fcntl(fd, F_FULLFSYNC) == 0 else { throw AuthoredCheckpointFailure.unavailable }
                try fault?(.beforeCommit)
            } catch { close(fd); throw error }
            guard close(fd) == 0 else { throw AuthoredCheckpointFailure.unavailable }
            guard rename(temporary.path, checkpoint.path) == 0 else { throw AuthoredCheckpointFailure.unavailable }
            allowsEmpty = false
            // Publication has occurred. Any subsequent error is an unknown acknowledgment,
            // never a promise that retrying a new request is safe.
            let directory = open(root.path, O_RDONLY)
            guard directory >= 0 else { throw AuthoredCheckpointFailure.unknownCommit }
            let synced = fsync(directory)
            close(directory)
            guard synced == 0 else { throw AuthoredCheckpointFailure.unknownCommit }
            do { try fault?(.afterCommit) } catch { throw AuthoredCheckpointFailure.unknownCommit }
        }
    }
}

final class AuthoredSQLiteCheckpoint: AuthoredCheckpointBackend {
    private var database: OpaquePointer?
    private let lock = NSLock()
    private var fault: AuthoredCheckpointFault?
    private var allowsEmpty: Bool
    init(root: URL, createNew: Bool = false, fault: AuthoredCheckpointFault? = nil,
         maximumPageCount: Int? = nil, initialData: Data? = nil) throws {
        self.allowsEmpty = createNew
        let url = root.appendingPathComponent("authored-checkpoint.sqlite3")
        let exists = FileManager.default.fileExists(atPath: url.path)
        guard exists != createNew else { throw AuthoredCheckpointFailure.unavailable }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX | (createNew ? SQLITE_OPEN_CREATE : 0)
        guard sqlite3_open_v2(url.path, &database, flags, nil) == SQLITE_OK else {
            if let database = database { sqlite3_close(database) }; self.database = nil
            throw AuthoredCheckpointFailure.unavailable
        }
        do {
            sqlite3_busy_timeout(database, 1000)
            sqlite3_limit(database, SQLITE_LIMIT_LENGTH, Int32(AuthoredWorkCodec.maximumLedgerBytes + 1024))
            if let limit = maximumPageCount {
                guard limit > 0, limit <= Int(Int32.max) else { throw AuthoredCheckpointFailure.unavailable }
                try execute("PRAGMA max_page_count=\(limit)")
                guard try scalar("PRAGMA max_page_count") == String(limit) else {
                    throw AuthoredCheckpointFailure.unavailable
                }
            }
            try execute("PRAGMA journal_mode=WAL")
            try execute("PRAGMA synchronous=FULL")
            try execute("PRAGMA fullfsync=ON")
            try execute("PRAGMA checkpoint_fullfsync=ON")
            let effective = try configurationUnlocked()
            guard effective == AuthoredSQLiteConfiguration(journalMode: "wal", synchronous: 2,
                                                           fullFSync: true, checkpointFullFSync: true) else {
                throw AuthoredCheckpointFailure.unavailable
            }
            if createNew {
                try execute("CREATE TABLE checkpoint (id INTEGER PRIMARY KEY CHECK(id=1), payload BLOB NOT NULL)")
                try compareAndSwap(expectedDigest: nil, data: initialData ?? AuthoredWorkCodec.encode(AuthoredLedger()))
            } else { _ = try readUnlocked() }
            self.allowsEmpty = false
            self.fault = fault
        } catch { sqlite3_close(database); database = nil; throw error }
    }
    deinit { sqlite3_close(database) }
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw AuthoredCheckpointFailure.database(sqlite3_extended_errcode(database))
        }
    }
    private func scalar(_ sql: String) throws -> String {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw AuthoredCheckpointFailure.unavailable
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) else {
            throw AuthoredCheckpointFailure.unavailable
        }
        return String(cString: value)
    }
    private func configurationUnlocked() throws -> AuthoredSQLiteConfiguration {
        guard let synchronous = Int(try scalar("PRAGMA synchronous")) else {
            throw AuthoredCheckpointFailure.unavailable
        }
        return try AuthoredSQLiteConfiguration(journalMode: scalar("PRAGMA journal_mode"),
            synchronous: synchronous, fullFSync: scalar("PRAGMA fullfsync") == "1",
            checkpointFullFSync: scalar("PRAGMA checkpoint_fullfsync") == "1")
    }
    func configuration() throws -> AuthoredSQLiteConfiguration {
        lock.lock(); defer { lock.unlock() }
        return try configurationUnlocked()
    }
    private func readUnlocked() throws -> Data? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT payload FROM checkpoint WHERE id=1", -1, &statement, nil) == SQLITE_OK else { throw AuthoredCheckpointFailure.unavailable }
        defer { sqlite3_finalize(statement) }
        let status = sqlite3_step(statement)
        if status == SQLITE_DONE {
            guard allowsEmpty else { throw AuthoredCheckpointFailure.unavailable }
            return nil
        }
        guard status == SQLITE_ROW, sqlite3_column_type(statement, 0) == SQLITE_BLOB,
              let bytes = sqlite3_column_blob(statement, 0) else { throw AuthoredCheckpointFailure.unavailable }
        let count = Int(sqlite3_column_bytes(statement, 0))
        guard count <= AuthoredWorkCodec.maximumLedgerBytes else { throw AuthoredCheckpointFailure.unavailable }
        return Data(bytes: bytes, count: count)
    }
    func read() throws -> Data? {
        lock.lock(); defer { lock.unlock() }
        return try readUnlocked()
    }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        // Reserve the source ledger against independent writers/processes, not just this lock.
        try execute("BEGIN IMMEDIATE")
        defer { try? execute("ROLLBACK") }
        return try operation(readUnlocked())
    }
    func compareAndSwap(expectedDigest: String?, data: Data) throws {
        lock.lock(); defer { lock.unlock() }
        try execute("BEGIN IMMEDIATE")
        var committed = false
        defer { if !committed { try? execute("ROLLBACK") } }
        guard try readUnlocked().map({ ContextWorkHash.sha256Hex($0) }) == expectedDigest else { throw AuthoredCheckpointFailure.conflict }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "INSERT OR REPLACE INTO checkpoint(id,payload) VALUES(1,?)", -1, &statement, nil) == SQLITE_OK else { throw AuthoredCheckpointFailure.unavailable }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        try data.withUnsafeBytes { bytes in
            guard data.count <= AuthoredWorkCodec.maximumLedgerBytes,
                  sqlite3_bind_blob(statement, 1, bytes.baseAddress, Int32(bytes.count), transient) == SQLITE_OK else {
                throw AuthoredCheckpointFailure.unavailable
            }
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw AuthoredCheckpointFailure.database(sqlite3_extended_errcode(database))
            }
        }
        try fault?(.beforeCommit)
        do { try execute("COMMIT") } catch { throw AuthoredCheckpointFailure.unknownCommit }
        committed = true
        allowsEmpty = false
        do { try fault?(.afterCommit) } catch { throw AuthoredCheckpointFailure.unknownCommit }
    }
}

enum AuthoredWriteResult {
    case committed(AuthoredReceipt)
    case rejected(AuthoredWorkError)
    case unknownCommit(UUID)
}

// Native-only cursor. It cannot be minted/retargeted by a producer or readonly projection.
// Conservative invalidation: ANY checkpoint change, owner or membership generation change.
struct AuthoredSelectedWorkCursor {
    fileprivate let owner: UUID
    fileprivate let membership: UUID
    fileprivate let checkpointDigest: String?
    fileprivate let readGeneration: UUID
    fileprivate let work: AuthoredWorkKey
    fileprivate let offset: Int
}
// Minted only at the store's locked publication boundary, never returned to a caller.
struct AuthoredSelectedReadPublicationPermit { fileprivate init() {} }
struct AuthoredSelectedReadProof {
    fileprivate let owner: UUID
    fileprivate let membership: UUID
    fileprivate let generation: UUID
    fileprivate let digest: String?
}
struct AuthoredSelectedRevisionRow: Equatable {
    let revision: AuthoredRevision
    let isHead: Bool
    let currentDisposition: AuthoredDisposition?
    let isActiveContinuity: Bool
}
struct AuthoredSelectedWorkPage {
    let work: AuthoredWorkKey
    let version: AuthoredWorkVersion
    let title: String
    let archived: Bool
    let mandateHead: AuthoredRevisionReference?
    let nextDecision: AuthoredRevisionReference?
    let rows: [AuthoredSelectedRevisionRow]
    let next: AuthoredSelectedWorkCursor?
    fileprivate let proof: AuthoredSelectedReadProof
    // Immutable point-in-time data, not ongoing source admission or execution authority.
}
private struct AuthoredSelectedRevisionIndex {
    let ids: [String]
    let dispositions: [String: AuthoredDisposition]
    init(_ state: AuthoredWorkState) {
        ids = state.revisions.keys.sorted() // Stable UUID order, not chronological order.
        var current: [String: AuthoredDisposition] = [:]
        for disposition in state.dispositions where state.heads[disposition.target.recordID.uuidString] == disposition.target.revisionID {
            current[disposition.target.revisionID.uuidString] = disposition
        }
        dispositions = current
    }
}

// Single application service when integrated; all callers use the same instance.
// Backends additionally CAS persisted bytes so independently opened instances cannot lose updates.
final class ContextAuthoredWorkStore {
    private let backend: AuthoredCheckpointBackend
    private let lock = NSLock()
    private var projects: Set<UUID>
    private let observationAdmission: AuthoredObservationAdmissionChecking?
    private let readDiagnostics: ContextCheckpointReadDiagnostics?
    private let readCache: ContextValidatedCheckpointRead<AuthoredLedger>
    private let readOwner = UUID()
    private let readPolicy: ContextCheckpointReadPolicy
    private var readGeneration = UUID()
    private var readFingerprint: String?
    private var hasReadFingerprint = false
    private var membershipGeneration = UUID()
    private var selectedIndexes: [String: AuthoredSelectedRevisionIndex] = [:]
    init(backend: AuthoredCheckpointBackend, registeredProjectIDs: Set<UUID>,
         observationAdmission: AuthoredObservationAdmissionChecking? = nil,
         readDiagnostics: ContextCheckpointReadDiagnostics? = nil,
         readPolicy: ContextCheckpointReadPolicy = .validateEveryRead) {
        self.backend = backend
        self.projects = registeredProjectIDs
        self.observationAdmission = observationAdmission
        self.readDiagnostics = readDiagnostics
        self.readCache = ContextValidatedCheckpointRead(policy: readPolicy)
        self.readPolicy = readPolicy
    }
    var readServiceIdentity: UUID { readOwner }
    // On the background scheduler, not a main-thread memory-warning callback. Clears owned
    // decoded read indexes; not persisted evidence, consumer copies, or secure heap erasure.
    func discardReadReuse() {
        lock.lock(); defer { lock.unlock() }
        invalidateReads()
        observationAdmission?.discardValidatedReadReuse()
    }
    var retainedReadCheckpointBytes: Int {
        lock.lock(); defer { lock.unlock() }
        return readCache.retainedCheckpointBytes
    }
    private func invalidateReads() {
        readCache.clear()
        selectedIndexes.removeAll()
        readGeneration = UUID()
        readFingerprint = nil
        hasReadFingerprint = false
    }
    private func readSnapshot(sample: inout ContextCheckpointReadSample,
                              requiresFingerprint: Bool = false) throws -> ContextValidatedCheckpointSnapshot<AuthoredLedger> {
        do {
            let bytes = try sample.measure(.io) { try backend.read() }
            sample.bytes = bytes?.count ?? 0
            let snapshot = try readCache.validate(bytes, sample: &sample, requiresFingerprint: requiresFingerprint,
                decode: { try AuthoredWorkCodec.decodeLedger($0, sample: &$1) })
            if !sample.cacheHit { selectedIndexes.removeAll() }
            if readPolicy == .reuseValidatedBytes || requiresFingerprint {
                if hasReadFingerprint && readFingerprint != snapshot.digest { readGeneration = UUID() }
                readFingerprint = snapshot.digest
                hasReadFingerprint = true
            }
            return snapshot
        } catch { invalidateReads(); throw error }
    }
    // Native host validation only. Store -> window metadata callbacks cannot perform I/O or
    // call back into this store. Host handles do not expose legacy window -> store methods.
    func withHostState<T>(projectID: UUID?, work: AuthoredWorkKey?,
                          _ operation: (AuthoredWorkState?) throws -> T) throws -> T {
        guard !Thread.isMainThread else { throw AuthoredWorkError.storageUnavailable }
        lock.lock(); defer { lock.unlock() }
        if let project = projectID, !projects.contains(project) { throw AuthoredWorkError.wrongProject }
        guard let work = work else { return try operation(nil) }
        guard work.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .authored) }
        let snapshot = try readSnapshot(sample: &sample)
        guard let state = snapshot.value.works[work.storageKey] else { throw AuthoredWorkError.missingTarget }
        sample.succeeded = true
        return try operation(state)
    }
    func isRegisteredProject(_ projectID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return projects.contains(projectID)
    }
    func updateRegisteredProjects(_ projects: Set<UUID>) {
        lock.lock(); defer { lock.unlock() }
        if self.projects != projects {
            invalidateReads()
            membershipGeneration = UUID()
        }
        self.projects = projects
    }
    func submit(_ request: AuthoredRequest) -> AuthoredWriteResult {
        lock.lock(); defer { lock.unlock() }
        // Includes exact replay, rejection and unknown acknowledgments. A local publication
        // never serves as freshness proof; the next read must inspect persisted bytes.
        invalidateReads()
        guard projects.contains(request.work.projectID) else { return .rejected(.wrongProject) }
        do {
            let prior = try backend.read()
            var ledger = try AuthoredWorkCodec.decodeLedger(prior)
            let fingerprint = ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(request))
            if let existing = ledger.receipts[request.id.uuidString] {
                guard existing.fingerprint == fingerprint else { return .rejected(.idempotencyConflict) }
                guard !existing.invalidated else { return .rejected(.deletedTarget) }
                return .committed(existing.receipt)
            }
            func publish() throws -> AuthoredWriteResult {
                let receipt = try AuthoredWorkReducer.apply(request, to: &ledger)
                ledger.receipts[request.id.uuidString] = AuthoredStoredReceipt(fingerprint: fingerprint, receipt: receipt)
                let data = try AuthoredWorkCodec.encode(ledger)
                guard data.count <= AuthoredWorkCodec.maximumLedgerBytes else { return .rejected(.storageUnavailable) }
                try backend.compareAndSwap(expectedDigest: prior.map { ContextWorkHash.sha256Hex($0) }, data: data)
                return .committed(receipt)
            }
            if case .associate(let alias) = request.mutation {
                try alias.validate()
                guard alias.projectID == request.work.projectID else { return .rejected(.wrongProject) }
                guard let admission = observationAdmission else { return .rejected(.observationUnavailable) }
                // Admission stays stable until the state and receipt publish atomically.
                return try admission.withAdmittedObservation(alias, publish)
            }
            return try publish()
        } catch let error as AuthoredWorkError { return .rejected(error) }
        catch AuthoredCheckpointFailure.conflict { return .rejected(.conflict) }
        catch AuthoredCheckpointFailure.unknownCommit { return .unknownCommit(request.id) }
        catch is DecodingError { return .rejected(.corruptStore) }
        catch { return .rejected(.storageUnavailable) }
    }
    func work(_ key: AuthoredWorkKey) throws -> AuthoredWorkState? {
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .authored) }
        sample.measure(.queue) { lock.lock() }; defer { lock.unlock() }
        guard projects.contains(key.projectID) else { throw AuthoredWorkError.wrongProject }
        let snapshot = try readSnapshot(sample: &sample)
        let value = sample.measure(.lookup) { snapshot.value.works[key.storageKey] }
        sample.succeeded = true
        return value
    }
    func receipt(requestID: UUID, projectID: UUID) throws -> AuthoredStoredReceipt? {
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(projectID) else { throw AuthoredWorkError.wrongProject }
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .authored) }
        let snapshot = try readSnapshot(sample: &sample)
        let stored = sample.measure(.lookup) { snapshot.value.receipts[requestID.uuidString] }
        guard stored == nil || stored?.receipt.work.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        sample.succeeded = true
        return stored
    }
    func associatedWork(_ alias: AuthoredObservationAlias) throws -> AuthoredWorkKey? {
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .authored) }
        sample.measure(.queue) { lock.lock() }; defer { lock.unlock() }
        guard projects.contains(alias.projectID) else { throw AuthoredWorkError.wrongProject }
        try alias.validate()
        guard let admission = observationAdmission else { throw AuthoredWorkError.observationUnavailable }
        let value: AuthoredWorkKey?
        do {
            value = try admission.withAdmittedObservation(alias) {
                let snapshot = try readSnapshot(sample: &sample)
                return sample.measure(.lookup) { snapshot.value.aliases[alias.storageKey] }
            }
        } catch { invalidateReads(); throw error }
        sample.succeeded = true
        return value
    }
    // Bounded native history read. First query builds ONLY the selected work's ordering/
    // disposition index; subsequent pages use it until persisted bytes change. No Web API.
    func selectedWork(_ key: AuthoredWorkKey, after cursor: AuthoredSelectedWorkCursor? = nil,
                      maximumRecords: Int = 32, maximumBodyBytes: Int = 524288) throws -> AuthoredSelectedWorkPage? {
        var sample = ContextCheckpointReadSample(enabled: readDiagnostics != nil)
        defer { readDiagnostics?.record(sample, domain: .authored) }
        sample.measure(.queue) { lock.lock() }; defer { lock.unlock() }
        guard projects.contains(key.projectID) else { throw AuthoredWorkError.wrongProject }
        guard (1...32).contains(maximumRecords), (131072...524288).contains(maximumBodyBytes) else { throw AuthoredWorkError.invalidContent }
        try AuthoredWorkCodec.text(key.workID.rawValue, maximum: 1024, required: true)
        if let cursor = cursor {
            guard cursor.owner == readOwner, cursor.membership == membershipGeneration,
                  cursor.readGeneration == readGeneration, cursor.work == key else { throw AuthoredWorkError.staleContext }
        }
        let snapshot = try readSnapshot(sample: &sample, requiresFingerprint: true)
        if let cursor = cursor {
            guard cursor.checkpointDigest == snapshot.digest, cursor.readGeneration == readGeneration else { throw AuthoredWorkError.staleContext }
        }
        guard let state = snapshot.value.works[key.storageKey] else { sample.succeeded = true; return nil }
        if selectedIndexes[key.storageKey] == nil {
            selectedIndexes[key.storageKey] = sample.measure(.indexing) { AuthoredSelectedRevisionIndex(state) }
        }
        guard let index = selectedIndexes[key.storageKey] else { throw AuthoredWorkError.corruptStore }
        let page = try sample.measure(.lookup) { () throws -> AuthoredSelectedWorkPage in
            var offset = cursor?.offset ?? 0, bytes = 0
            guard offset >= 0, offset <= index.ids.count else { throw AuthoredWorkError.staleContext }
            var rows: [AuthoredSelectedRevisionRow] = []
            while offset < index.ids.count, rows.count < maximumRecords {
                guard let revision = state.revisions[index.ids[offset]] else { throw AuthoredWorkError.corruptStore }
                if revision.body.count > maximumBodyBytes - bytes { break }
                bytes += revision.body.count
                rows.append(.init(revision: revision, isHead: state.heads[revision.reference.recordID.uuidString] == revision.reference.revisionID,
                    currentDisposition: index.dispositions[revision.reference.revisionID.uuidString],
                    isActiveContinuity: state.activeContinuity.contains(revision.reference.revisionID)))
                offset += 1
            }
            let next = offset < index.ids.count ? AuthoredSelectedWorkCursor(owner: readOwner, membership: membershipGeneration,
                checkpointDigest: snapshot.digest, readGeneration: readGeneration, work: key, offset: offset) : nil
            let mandateHead = state.mandateRecordID.flatMap { state.heads[$0.uuidString] }.flatMap { state.revisions[$0.uuidString]?.reference }
            return AuthoredSelectedWorkPage(work: key, version: state.version, title: state.title, archived: state.archived,
                mandateHead: mandateHead, nextDecision: state.nextDecision.flatMap { state.revisions[$0.uuidString]?.reference }, rows: rows, next: next,
                proof: AuthoredSelectedReadProof(owner: readOwner, membership: membershipGeneration, generation: readGeneration, digest: snapshot.digest))
        }
        sample.succeeded = true
        return page
    }
    // Publication is background-only. Unlike a read-then-check callback, the persisted snapshot
    // remains stable against independent authored writers THROUGH the constant-time slot update.
    // Does not acquire a window-selection lock or call into a UI/consumer callback.
    func publishSelectedRead(_ page: AuthoredSelectedWorkPage, binding: AuthoredSelectedWorkReadBinding,
                             ticket: AuthoredSelectedReadTicket, clock: () -> UInt64) throws -> AuthoredScheduledReadOutcome {
        guard !Thread.isMainThread else { throw AuthoredWorkError.storageUnavailable }
        lock.lock(); defer { lock.unlock() }
        guard binding.selection.work == page.work, binding.storeIdentity == readOwner,
              projects.contains(page.work.projectID), page.proof.owner == readOwner,
              page.proof.membership == membershipGeneration, page.proof.generation == readGeneration else {
            throw AuthoredWorkError.staleContext
        }
        do {
            return try backend.withLockedSnapshot { bytes in
                let digest = bytes.map { ContextWorkHash.sha256Hex($0) }
                guard digest == page.proof.digest else { throw AuthoredWorkError.staleContext }
                return ticket.publish(page, binding: binding, clock: clock, permit: AuthoredSelectedReadPublicationPermit())
            }
        } catch { invalidateReads(); throw error }
    }
    // Export is scoped and must still be presented through a native preview/destination picker in P2.
    func export(projectID: UUID) throws -> Data {
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(projectID) else { throw AuthoredWorkError.wrongProject }
        var ledger = try AuthoredWorkCodec.decodeLedger(backend.read())
        ledger.works = ledger.works.filter { $0.value.key.projectID == projectID }
        ledger.aliases = ledger.aliases.filter { $0.value.projectID == projectID }
        ledger.receipts = ledger.receipts.filter { $0.value.receipt.work.projectID == projectID }
        return try AuthoredWorkCodec.encode(ledger)
    }
}

// Native integration supplies one app-owned root and the entire registered-project snapshot.
// No default temporary root, caller path from Web content, or automatic foreign import.
// This factory is not invoked by the running app until the integration gates are satisfied.
final class ContextAuthoredWorkServices {
    static let shared = ContextAuthoredWorkServices()
    private let lock = NSLock()
    private var openedRoot: URL?
    private var openedStore: ContextAuthoredWorkStore?
    private var openedHost: ContextAuthoredWorkHost?

    // Factory opening/membership updates can perform I/O or wait on a writer. Never call this
    // from UI admission. No running-app call site or admission provider is added here.
    func openHost(root: URL?, registeredProjectIDs: Set<UUID>, initializeNew: Bool = false) throws -> ContextAuthoredWorkHost {
        guard !Thread.isMainThread else { throw AuthoredWorkError.storageUnavailable }
        let store = try open(root: root, registeredProjectIDs: registeredProjectIDs, initializeNew: initializeNew)
        lock.lock(); defer { lock.unlock() }
        if let host = openedHost { return host }
        let host = try ContextAuthoredWorkHost(store: store)
        openedHost = host
        return host
    }

    func open(root: URL?, registeredProjectIDs: Set<UUID>, initializeNew: Bool = false) throws -> ContextAuthoredWorkStore {
        lock.lock(); defer { lock.unlock() }
        guard let root = root, root.isFileURL else { throw AuthoredWorkError.storageUnavailable }
        let normalized = root.standardizedFileURL
        if let store = openedStore {
            // URL equality also includes directory-hint/trailing-slash metadata, which can
            // change after mkdir. Compare standardized filesystem paths, not that hint.
            guard openedRoot?.path == normalized.path else { throw AuthoredWorkError.storageUnavailable }
            store.updateRegisteredProjects(registeredProjectIDs)
            return store
        }
        let backend = try AuthoredSQLiteCheckpoint(root: normalized, createNew: initializeNew)
        let store = ContextAuthoredWorkStore(backend: backend, registeredProjectIDs: registeredProjectIDs)
        openedRoot = normalized
        openedStore = store
        return store
    }
}
