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

// Single application service when integrated; all callers use the same instance.
// Backends additionally CAS persisted bytes so independently opened instances cannot lose updates.
final class ContextAuthoredWorkStore {
    private let backend: AuthoredCheckpointBackend
    private let lock = NSLock()
    private var projects: Set<UUID>
    private let observationAdmission: AuthoredObservationAdmissionChecking?
    init(backend: AuthoredCheckpointBackend, registeredProjectIDs: Set<UUID>,
         observationAdmission: AuthoredObservationAdmissionChecking? = nil) {
        self.backend = backend
        self.projects = registeredProjectIDs
        self.observationAdmission = observationAdmission
    }
    func isRegisteredProject(_ projectID: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return projects.contains(projectID)
    }
    func updateRegisteredProjects(_ projects: Set<UUID>) {
        lock.lock(); defer { lock.unlock() }
        self.projects = projects
    }
    func submit(_ request: AuthoredRequest) -> AuthoredWriteResult {
        lock.lock(); defer { lock.unlock() }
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
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(key.projectID) else { throw AuthoredWorkError.wrongProject }
        return try AuthoredWorkCodec.decodeLedger(backend.read()).works[key.storageKey]
    }
    func receipt(requestID: UUID, projectID: UUID) throws -> AuthoredStoredReceipt? {
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(projectID) else { throw AuthoredWorkError.wrongProject }
        let stored = try AuthoredWorkCodec.decodeLedger(backend.read()).receipts[requestID.uuidString]
        guard stored == nil || stored?.receipt.work.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        return stored
    }
    func associatedWork(_ alias: AuthoredObservationAlias) throws -> AuthoredWorkKey? {
        lock.lock(); defer { lock.unlock() }
        guard projects.contains(alias.projectID) else { throw AuthoredWorkError.wrongProject }
        try alias.validate()
        guard let admission = observationAdmission else { throw AuthoredWorkError.observationUnavailable }
        return try admission.withAdmittedObservation(alias) {
            try AuthoredWorkCodec.decodeLedger(backend.read()).aliases[alias.storageKey]
        }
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
