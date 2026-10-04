import Darwin
import Foundation
import XCTest
#if !AUTHORED_FOUNDATION_STANDALONE
@testable import iTerm2SharedARC
#endif

private enum BackupFixtureFailure: Error { case failed, injected }
private final class BackupFixtureResult<T> {
    private let lock = NSLock()
    private var result: Result<T, Error>?
    func set(_ value: Result<T, Error>) { lock.lock(); result = value; lock.unlock() }
    func get() throws -> T {
        lock.lock(); defer { lock.unlock() }
        guard let result = result else { throw BackupFixtureFailure.failed }
        return try result.get()
    }
}
private struct BackupFixturePayload: Codable {
    var id: UUID
    var sourceRoots: [String]
    var sourceDigest: String
    var authoredBytes: Data
    var observationBytes: Data
    var authoredDigest: String
    var observationDigest: String
}
private struct BackupFixtureDocument: Codable {
    var schema: String
    var snapshot: BackupFixturePayload?
}
private final class BackupFixture {
    let root: URL, project: UUID, key: AuthoredWorkKey
    let authored: AuthoredCheckpointBackend, observations: AuthoredCheckpointBackend
    let admission: ContextDurableObservationAdmission, store: ContextAuthoredWorkStore
    let source: ContextDurableObservationSource, alias: AuthoredObservationAlias
    let originalEvent: Data, savedRequest: AuthoredRequest, savedReceipt: AuthoredReceipt
    init(root: URL, candidate: ContextCheckpointBackupCandidate) throws {
        self.root = root; project = UUID(); key = .minted(projectID: project)
        authored = try candidate.open(root: root.appendingPathComponent("authored"), create: true)
        observations = try candidate.open(root: root.appendingPathComponent("observations"), create: true,
            initialData: AuthoredWorkCodec.encode(ContextQualifiedObservationLedger()))
        admission = try ContextDurableObservationAdmission(backend: observations, registeredProjectIDs: [project])
        source = try admission.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
        originalEvent = try ContextWorkJSON.encode(ContextWorkflowEvent.make(kind: .workDeclared,
            workID: .init(rawValue: "backup-fixture-work"), producerID: "fixture", producerEpoch: "fixed", producerSeq: 0,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000)))
        alias = try admission.capture(originalEvent, source: source).alias
        store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [project], observationAdmission: admission)
        guard case .committed = store.submit(.init(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: "Fixture"))),
              case .committed = store.submit(.init(id: UUID(), work: key, expectedVersion: .init(1), mutation: .associate(alias))) else { throw BackupFixtureFailure.failed }
        savedRequest = .init(id: UUID(), work: key, expectedVersion: .init(2),
            mutation: .saveMandate(.init(purpose: "Exact captured body"), accept: true, expectedHead: nil))
        guard case .committed(let receipt) = store.submit(savedRequest) else { throw BackupFixtureFailure.failed }
        savedReceipt = receipt
    }
    func sources(_ candidate: ContextCheckpointBackupCandidate) throws -> ContextCheckpointBackupSources {
        try .init(authoredRoot: root.appendingPathComponent("authored"),
                  observationRoot: root.appendingPathComponent("observations"), candidate: candidate)
    }
}

final class ContextCheckpointBackupTests: XCTestCase {
    private func background<T>(_ operation: @escaping () throws -> T) throws -> T {
        let box = BackupFixtureResult<T>(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { box.set(Result { try operation() }); done.signal() }
        guard done.wait(timeout: .now() + 10) == .success else { throw BackupFixtureFailure.failed }
        return try box.get()
    }
    private func each(_ operation: @escaping (ContextCheckpointBackupCandidate, BackupFixture) throws -> Void) throws {
        for candidate in ContextCheckpointBackupCandidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackupTests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            try background { try operation(candidate, BackupFixture(root: root, candidate: candidate)) }
        }
    }
    private func rawDocument(_ snapshot: ContextCheckpointBackupSnapshot) throws -> BackupFixtureDocument {
        try JSONDecoder().decode(BackupFixtureDocument.self, from: snapshot.portableArchive())
    }

    func testPairedCaptureAndOwnedRebuildPreserveExactReceiptsAndOriginalBytes() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            XCTAssertEqual(snapshot.authoredBytes, try fixture.authored.read())
            XCTAssertEqual(snapshot.observationBytes, try fixture.observations.read())
            XCTAssertEqual(snapshot.inspection.works, 1); XCTAssertEqual(snapshot.inspection.aliases, 1)
            let freshObservation = try candidate.open(root: fixture.root.appendingPathComponent("rebuilt-observations"), create: true, initialData: snapshot.observationBytes)
            let restoredAdmission = try ContextDurableObservationAdmission(backend: freshObservation, registeredProjectIDs: [fixture.project])
            let freshAuthored = try candidate.open(root: fixture.root.appendingPathComponent("rebuilt-authored"), create: true, initialData: snapshot.authoredBytes)
            let restored = ContextAuthoredWorkStore(backend: freshAuthored, registeredProjectIDs: [fixture.project], observationAdmission: restoredAdmission)
            XCTAssertEqual(try restored.receipt(requestID: fixture.savedRequest.id, projectID: fixture.project)?.receipt, fixture.savedReceipt)
            XCTAssertEqual(try restoredAdmission.envelopes(fixture.alias).first?.originalEventBytes, fixture.originalEvent)
            XCTAssertEqual(try restored.associatedWork(fixture.alias), fixture.key)
            XCTAssertThrowsError(try restoredAdmission.capture(fixture.originalEvent, source: fixture.source))
        }
    }

    func testCrossLedgerClosureRejectsSkewedPair() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspect(authored: snapshot.authoredBytes,
                observations: AuthoredWorkCodec.encode(ContextQualifiedObservationLedger()))) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .inconsistentPair)
            }
        }
    }

    func testNativePublicationIsExactReplayAndArchiveIsNotNativeBackup() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            let root = fixture.root.appendingPathComponent("backup")
            let repository = try ContextCheckpointBackupRepository(root: root, candidate: candidate, createNew: true)
            XCTAssertThrowsError(try repository.load())
            XCTAssertEqual(try repository.publish(snapshot), snapshot.id)
            XCTAssertEqual(try repository.publish(snapshot), snapshot.id)
            let reopened = try ContextCheckpointBackupRepository(root: root, candidate: candidate)
            let loaded = try reopened.load()
            XCTAssertEqual(loaded.id, snapshot.id); XCTAssertEqual(loaded.authoredBytes, snapshot.authoredBytes)
            XCTAssertEqual(loaded.observationBytes, snapshot.observationBytes)
            XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspectNativeDocument(snapshot.portableArchive())) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .unsupportedSchema)
            }
        }
    }

    func testPairMemberHashesRejectWellFormedChangedPayload() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            var document = try self.rawDocument(snapshot)
            document.schema = ContextCheckpointBackupSnapshot.nativeSchema
            var payload = try XCTUnwrap(document.snapshot)
            var ledger = try AuthoredWorkCodec.decodeLedger(payload.authoredBytes)
            ledger.works[fixture.key.storageKey]?.archived = true // Individually valid, different bytes.
            payload.authoredBytes = try AuthoredWorkCodec.encode(ledger)
            _ = try ContextCheckpointBackupSnapshot.inspect(authored: payload.authoredBytes, observations: payload.observationBytes)
            document.snapshot = payload
            XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspectNativeDocument(AuthoredWorkCodec.encode(document))) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .corruptPair)
            }
        }
    }

    func testSourceBindingAndSameIDChangedContentAreRejected() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            let repository = try ContextCheckpointBackupRepository(root: fixture.root.appendingPathComponent("backup"), candidate: candidate, createNew: true)
            _ = try repository.publish(snapshot)
            var document = try self.rawDocument(snapshot); document.schema = ContextCheckpointBackupSnapshot.nativeSchema
            var payload = try XCTUnwrap(document.snapshot)
            payload.sourceDigest = String(repeating: "0", count: 64); document.snapshot = payload
            XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspectNativeDocument(AuthoredWorkCodec.encode(document)))
            payload = try XCTUnwrap(self.rawDocument(snapshot).snapshot)
            var ledger = try AuthoredWorkCodec.decodeLedger(payload.authoredBytes)
            ledger.works[fixture.key.storageKey]?.archived = true
            payload.authoredBytes = try AuthoredWorkCodec.encode(ledger)
            payload.authoredDigest = ContextWorkHash.sha256Hex(payload.authoredBytes)
            document.snapshot = payload
            _ = try ContextCheckpointBackupSnapshot.inspectNativeDocument(AuthoredWorkCodec.encode(document))
            // Native filesystem mutation fixture, not an API that mints a snapshot from JSON.
            let raw = try candidate.open(root: fixture.root.appendingPathComponent("backup"))
            let prior = try XCTUnwrap(raw.read())
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(prior), data: AuthoredWorkCodec.encode(document))
            XCTAssertThrowsError(try repository.publish(snapshot)) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .idempotencyConflict)
            }
            let otherRoot = fixture.root.appendingPathComponent("other-scope")
            let other = try BackupFixture(root: otherRoot, candidate: candidate)
            XCTAssertThrowsError(try repository.publish(other.sources(candidate).capture())) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .wrongSources)
            }
        }
    }

    func testInactiveNamespacesRemainHistoricalAndCannotAdmitAfterOwnedRebuild() throws {
        try each { candidate, fixture in
            try fixture.admission.revoke(id: fixture.source.namespace.id, projectID: fixture.project)
            let snapshot = try fixture.sources(candidate).capture()
            XCTAssertEqual(snapshot.inspection.revokedNamespaces, 1)
            let rebuilt = try candidate.open(root: fixture.root.appendingPathComponent("inactive-rebuilt"), create: true, initialData: snapshot.observationBytes)
            let admission = try ContextDurableObservationAdmission(backend: rebuilt, registeredProjectIDs: [fixture.project])
            XCTAssertThrowsError(try admission.withAdmittedObservation(fixture.alias) { true })
            XCTAssertEqual(try rebuilt.read(), snapshot.observationBytes)
        }
    }

    func testQuarantineAndDeletionInvalidationSurviveCapture() throws {
        try each { candidate, fixture in
            XCTAssertThrowsError(try fixture.admission.capture(Data("malformed".utf8), source: fixture.source))
            let reference = try XCTUnwrap(fixture.savedReceipt.references.first)
            guard case .committed = fixture.store.submit(.init(id: UUID(), work: fixture.key, expectedVersion: .init(3), mutation: .deleteRecord(reference))) else { throw BackupFixtureFailure.failed }
            let snapshot = try fixture.sources(candidate).capture()
            XCTAssertEqual(snapshot.inspection.quarantinedNamespaces, 1)
            XCTAssertEqual(snapshot.inspection.invalidatedReceipts, 1)
            let ledger = try AuthoredWorkCodec.decodeLedger(snapshot.authoredBytes)
            XCTAssertTrue(try XCTUnwrap(ledger.works[fixture.key.storageKey]).deletedRecords.contains(reference.recordID))
            XCTAssertNil(ledger.works[fixture.key.storageKey]?.revisions[reference.revisionID.uuidString])
            let rebuiltObs = try candidate.open(root: fixture.root.appendingPathComponent("quarantined-rebuilt"), create: true, initialData: snapshot.observationBytes)
            let admission = try ContextDurableObservationAdmission(backend: rebuiltObs, registeredProjectIDs: [fixture.project])
            let rebuiltAuth = try candidate.open(root: fixture.root.appendingPathComponent("deleted-rebuilt"), create: true, initialData: snapshot.authoredBytes)
            let store = ContextAuthoredWorkStore(backend: rebuiltAuth, registeredProjectIDs: [fixture.project], observationAdmission: admission)
            guard case .rejected(.deletedTarget) = store.submit(fixture.savedRequest) else { throw BackupFixtureFailure.failed }
            XCTAssertThrowsError(try store.associatedWork(fixture.alias))
        }
    }

    func testCaptureReleasesBothReservationsWhenFaultThrows() throws {
        try each { candidate, fixture in
            for phase in [ContextCheckpointBackupCaptureBoundary.observationsReserved, .bothReserved] {
                XCTAssertThrowsError(try fixture.sources(candidate).capture(fault: { boundary in
                    if boundary == phase { throw BackupFixtureFailure.injected }
                }))
                let other = try candidate.open(root: fixture.root.appendingPathComponent("authored"))
                let bytes = try XCTUnwrap(other.read())
                try other.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(bytes), data: bytes)
                let sourceOther = try candidate.open(root: fixture.root.appendingPathComponent("observations"))
                let observationBytes = try XCTUnwrap(sourceOther.read())
                try sourceOther.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(observationBytes), data: observationBytes)
            }
        }
    }

    func testDistinctExistingRootsAndFilesAreRequired() throws {
        try each { candidate, fixture in
            let authored = fixture.root.appendingPathComponent("authored")
            XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: authored, observationRoot: authored, candidate: candidate))
            let link = fixture.root.appendingPathComponent("alias-link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: authored)
            XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: authored, observationRoot: link, candidate: candidate))
            let missing = fixture.root.appendingPathComponent("missing")
            XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: authored, observationRoot: missing, candidate: candidate))
            XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
            let nested = authored.appendingPathComponent("nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
            XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: authored, observationRoot: nested, candidate: candidate))
        }
    }

    func testHardLinkedSourceFilesAreRejectedBeforeNestedReservations() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackupHardLinkTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try background {
            let first = root.appendingPathComponent("first"), second = root.appendingPathComponent("second")
            _ = try ContextCheckpointBackupCandidate.bundle.open(root: first, create: true)
            try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
            try FileManager.default.linkItem(at: first.appendingPathComponent(ContextCheckpointBackupCandidate.bundle.fileName),
                to: second.appendingPathComponent(ContextCheckpointBackupCandidate.bundle.fileName))
            XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: first, observationRoot: second, candidate: .bundle)) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .invalidSources)
            }
        }
    }

    func testWithdrawnContinuityAndMissingRepositoryRemainFailClosed() throws {
        try each { candidate, fixture in
            guard case .committed(let retained) = fixture.store.submit(.init(id: UUID(), work: fixture.key, expectedVersion: .init(3),
                mutation: .retain(.init(kind: .decision, statement: "Historical decision"), designateNext: true))) else { throw BackupFixtureFailure.failed }
            let ref = try XCTUnwrap(retained.references.first)
            guard case .committed = fixture.store.submit(.init(id: UUID(), work: fixture.key, expectedVersion: retained.version, mutation: .withdraw(ref))) else { throw BackupFixtureFailure.failed }
            let snapshot = try fixture.sources(candidate).capture()
            let state = try XCTUnwrap(AuthoredWorkCodec.decodeLedger(snapshot.authoredBytes).works[fixture.key.storageKey])
            XCTAssertNil(state.nextDecision); XCTAssertTrue(state.activeContinuity.isEmpty)
            XCTAssertNotNil(state.revisions[ref.revisionID.uuidString])
            let repositoryRoot = fixture.root.appendingPathComponent("backup")
            let repository = try ContextCheckpointBackupRepository(root: repositoryRoot, candidate: candidate, createNew: true)
            _ = try repository.publish(snapshot)
            try FileManager.default.removeItem(at: repositoryRoot.appendingPathComponent(candidate.fileName))
            XCTAssertThrowsError(try repository.load())
            XCTAssertThrowsError(try repository.publish(snapshot))
        }
    }

    func testSQLiteReboundFilesCannotUseRetainedOldDatabaseHandles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackupReboundTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try background {
            let fixture = try BackupFixture(root: root, candidate: .sqlite)
            let sources = try fixture.sources(.sqlite)
            let snapshot = try sources.capture()
            let backupRoot = root.appendingPathComponent("backup")
            let repository = try ContextCheckpointBackupRepository(root: backupRoot, candidate: .sqlite, createNew: true)
            _ = try repository.publish(snapshot)
            let sourceFile = root.appendingPathComponent("observations").appendingPathComponent(ContextCheckpointBackupCandidate.sqlite.fileName)
            try FileManager.default.removeItem(at: sourceFile)
            try Data("owned replacement".utf8).write(to: sourceFile)
            XCTAssertThrowsError(try sources.capture()) { error in
                XCTAssertEqual(error as? ContextCheckpointBackupError, .invalidSources)
            }
            let backupFile = backupRoot.appendingPathComponent(ContextCheckpointBackupCandidate.sqlite.fileName)
            try FileManager.default.removeItem(at: backupFile)
            try Data("owned replacement".utf8).write(to: backupFile)
            XCTAssertThrowsError(try repository.load())
            XCTAssertThrowsError(try repository.publish(snapshot))
        }
    }

    func testMissingCorruptAndOversizedPayloadsFailBeforeRecovery() throws {
        let emptyAuthored = try AuthoredWorkCodec.encode(AuthoredLedger())
        let emptyObservations = try AuthoredWorkCodec.encode(ContextQualifiedObservationLedger())
        XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspect(authored: Data(), observations: emptyObservations))
        XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspect(authored: emptyAuthored, observations: Data("bad".utf8)))
        XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspect(authored: Data(repeating: 0, count: ContextCheckpointBackupSnapshot.maximumRawBytes + 1), observations: emptyObservations)) { error in
            XCTAssertEqual(error as? ContextCheckpointBackupError, .tooLarge)
        }
        try each { candidate, fixture in
            XCTAssertThrowsError(try ContextCheckpointBackupRepository(root: fixture.root.appendingPathComponent("missing-backup"), candidate: candidate))
            XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.root.appendingPathComponent("missing-backup").path))
            let sources = try fixture.sources(candidate)
            try FileManager.default.removeItem(at: fixture.root.appendingPathComponent("observations").appendingPathComponent(candidate.fileName))
            XCTAssertThrowsError(try sources.capture())
        }
    }

    func testUnknownPublicationAcknowledgmentReconcilesExactSnapshot() throws {
        try each { candidate, fixture in
            let snapshot = try fixture.sources(candidate).capture()
            let repository = try ContextCheckpointBackupRepository(root: fixture.root.appendingPathComponent("backup"), candidate: candidate, createNew: true,
                fault: { if $0 == .afterCommit { throw BackupFixtureFailure.injected } })
            XCTAssertThrowsError(try repository.publish(snapshot)) { error in
                guard case AuthoredCheckpointFailure.unknownCommit = error else { XCTFail("Expected unknown publication acknowledgment"); return }
            }
            XCTAssertEqual(try repository.load().id, snapshot.id)
            XCTAssertEqual(try repository.publish(snapshot), snapshot.id)
        }
    }

    func testBackupIORejectsMainThreadAndSnapshotIsNotContinuedAuthority() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackupMainTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let (fixture, sources, repository, snapshot) = try background { () -> (BackupFixture, ContextCheckpointBackupSources, ContextCheckpointBackupRepository, ContextCheckpointBackupSnapshot) in
            let fixture = try BackupFixture(root: root, candidate: .bundle)
            let sources = try fixture.sources(.bundle)
            let repository = try ContextCheckpointBackupRepository(root: root.appendingPathComponent("backup"), candidate: .bundle, createNew: true)
            let snapshot = try sources.capture(); _ = try repository.publish(snapshot)
            return (fixture, sources, repository, snapshot)
        }
        XCTAssertTrue(Thread.isMainThread)
        XCTAssertThrowsError(try sources.capture())
        XCTAssertThrowsError(try repository.load())
        XCTAssertThrowsError(try repository.publish(snapshot))
        XCTAssertThrowsError(try ContextCheckpointBackupSources(authoredRoot: root.appendingPathComponent("authored"), observationRoot: root.appendingPathComponent("observations"), candidate: .bundle))
        XCTAssertThrowsError(try ContextCheckpointBackupRepository(root: root.appendingPathComponent("backup"), candidate: .bundle))
        try background {
            try fixture.admission.revoke(id: fixture.source.namespace.id, projectID: fixture.project)
            XCTAssertEqual(try repository.load().inspection.revokedNamespaces, 0) // Historical snapshot, not renewed admission.
            XCTAssertThrowsError(try fixture.store.associatedWork(fixture.alias))
            XCTAssertEqual(try sources.capture().inspection.revokedNamespaces, 1)
        }
    }
}
