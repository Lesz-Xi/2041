import Foundation
import XCTest
#if !AUTHORED_FOUNDATION_STANDALONE
@testable import iTerm2SharedARC
#endif

private enum RetentionFixtureError: Error { case failed, injected }
private final class RetentionResult<T> {
    private let lock = NSLock()
    private var result: Result<T, Error>?
    func set(_ value: Result<T, Error>) { lock.lock(); result = value; lock.unlock() }
    func get() throws -> T {
        lock.lock(); defer { lock.unlock() }
        guard let result = result else { throw RetentionFixtureError.failed }
        return try result.get()
    }
}
private final class RetentionInterceptBackend: AuthoredCheckpointBackend {
    let base: AuthoredCheckpointBackend
    var beforeRead: (() throws -> Void)?
    var beforeCAS: (() throws -> Void)?
    init(_ base: AuthoredCheckpointBackend) { self.base = base }
    func read() throws -> Data? { try beforeRead?(); return try base.read() }
    func compareAndSwap(expectedDigest: String?, data: Data) throws {
        let hook = beforeCAS; beforeCAS = nil; try hook?()
        try base.compareAndSwap(expectedDigest: expectedDigest, data: data)
    }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T { try base.withLockedSnapshot(operation) }
}
private final class RetentionFixture {
    let root: URL, project: UUID, key: AuthoredWorkKey
    let authored: AuthoredCheckpointBackend, observations: AuthoredCheckpointBackend
    let admission: ContextDurableObservationAdmission, store: ContextAuthoredWorkStore
    let source: ContextDurableObservationSource, alias: AuthoredObservationAlias
    let event: Data, request: AuthoredRequest, receipt: AuthoredReceipt
    init(root: URL, candidate: ContextCheckpointBackupCandidate) throws {
        self.root = root; project = UUID(); key = .minted(projectID: project)
        authored = try candidate.open(root: root.appendingPathComponent("authored"), create: true)
        observations = try candidate.open(root: root.appendingPathComponent("observations"), create: true,
            initialData: AuthoredWorkCodec.encode(ContextQualifiedObservationLedger()))
        admission = try ContextDurableObservationAdmission(backend: observations, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
        source = try admission.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
        event = try Self.event("retention-fixture-work")
        alias = try admission.capture(event, source: source).alias
        store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [project], observationAdmission: admission)
        guard case .committed = store.submit(.init(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: "Retention fixture"))),
              case .committed = store.submit(.init(id: UUID(), work: key, expectedVersion: .init(1), mutation: .associate(alias))) else { throw RetentionFixtureError.failed }
        request = .init(id: UUID(), work: key, expectedVersion: .init(2),
            mutation: .saveMandate(.init(purpose: "Authored body retained separately"), accept: true, expectedHead: nil))
        guard case .committed(let saved) = store.submit(request) else { throw RetentionFixtureError.failed }
        receipt = saved
    }
    static func event(_ work: String) throws -> Data {
        try ContextWorkJSON.encode(ContextWorkflowEvent.make(kind: .workDeclared, workID: .init(rawValue: work),
            producerID: "owned-fixture", producerEpoch: "fixed", producerSeq: 0,
            receivedAt: Date(timeIntervalSince1970: 1_700_000_000)))
    }
    func sources(_ candidate: ContextCheckpointBackupCandidate) throws -> ContextCheckpointBackupSources {
        try .init(authoredRoot: root.appendingPathComponent("authored"), observationRoot: root.appendingPathComponent("observations"), candidate: candidate)
    }
    func delete() throws { try admission.deleteSourcePayloads(id: source.namespace.id, projectID: project) }
}

final class ContextObservationRetentionTests: XCTestCase {
    private func background<T>(_ operation: @escaping () throws -> T) throws -> T {
        let box = RetentionResult<T>(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { box.set(Result { try operation() }); done.signal() }
        guard done.wait(timeout: .now() + 20) == .success else { throw RetentionFixtureError.failed }
        return try box.get()
    }
    private func each(_ operation: @escaping (ContextCheckpointBackupCandidate, RetentionFixture) throws -> Void) throws {
        for candidate in ContextCheckpointBackupCandidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("RetentionTests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            try background { try operation(candidate, RetentionFixture(root: root, candidate: candidate)) }
        }
    }

    func testDeleteNamespaceRemovesAllPayloadsAndPreservesOtherSourceAndAuthoredState() throws {
        try each { _, f in
            let secondAlias = try f.admission.capture(RetentionFixture.event("another-work"), source: f.source).alias
            let other = try f.admission.registerFresh(requestID: UUID(), projectID: f.project, adapter: .liveProducer)
            let kept = try f.admission.capture(f.event, source: other)
            let authored = try f.authored.read()
            _ = try f.admission.withAdmittedObservation(f.alias) { true }
            XCTAssertGreaterThan(f.admission.retainedReadCheckpointBytes, 0)
            try f.delete()
            XCTAssertEqual(f.admission.retainedReadCheckpointBytes, 0)
            let ledger = try ContextQualifiedObservationLedger.decode(f.observations.read())
            let tombstone = try XCTUnwrap(ledger.namespaces[f.source.namespace.id.uuidString])
            XCTAssertTrue(tombstone.revoked); XCTAssertEqual(tombstone.payloadsDeleted, true)
            XCTAssertEqual(tombstone.origin, .nativeFreshIngress)
            XCTAssertNil(ledger.histories[f.alias.storageKey]); XCTAssertNil(ledger.histories[secondAlias.storageKey])
            XCTAssertEqual(try f.admission.envelopes(kept.alias), [kept])
            XCTAssertEqual(try f.authored.read(), authored)
            let archive = try JSONDecoder().decode(ContextQualifiedObservationArchive.self, from: f.admission.export(projectID: f.project))
            XCTAssertEqual(archive.envelopes, [kept]); XCTAssertEqual(archive.namespaces.count, 2)
            XCTAssertThrowsError(try f.admission.capture(f.event, source: f.source))
            XCTAssertThrowsError(try f.store.associatedWork(f.alias))
            guard case .committed(let replay) = f.store.submit(f.request) else { throw RetentionFixtureError.failed }
            XCTAssertEqual(replay, f.receipt) // Prior authored publication, not renewed source admission.
        }
    }

    func testDeletionReplayAndIndependentReopenCannotRenewNamespace() throws {
        try each { candidate, f in
            try f.delete(); let prior = try f.observations.read()
            try f.delete(); XCTAssertEqual(try f.observations.read(), prior)
            let reopened = try ContextDurableObservationAdmission(backend: candidate.open(root: f.root.appendingPathComponent("observations")), registeredProjectIDs: [f.project])
            try reopened.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project)
            XCTAssertEqual(try f.observations.read(), prior)
            XCTAssertThrowsError(try reopened.registerFresh(requestID: f.source.namespace.id, projectID: f.project, adapter: .liveProducer))
            XCTAssertThrowsError(try reopened.source(id: f.source.namespace.id, projectID: f.project))
            XCTAssertThrowsError(try reopened.capture(f.event, source: f.source))
            XCTAssertThrowsError(try reopened.envelopes(f.alias))
            XCTAssertThrowsError(try reopened.withAdmittedObservation(f.alias) { true })
        }
    }

    func testWrongProjectMissingAndLegacyDeletionDoNotMutateLedger() throws {
        try each { _, f in
            let foreign = UUID(); try f.admission.updateRegisteredProjects([f.project, foreign])
            let legacy = UUID(); try f.admission.recordLegacy(requestID: legacy, projectID: f.project, adapter: .importedReport)
            let before = try f.observations.read()
            XCTAssertThrowsError(try f.admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: foreign))
            XCTAssertThrowsError(try f.admission.deleteSourcePayloads(id: UUID(), projectID: f.project))
            XCTAssertThrowsError(try f.admission.deleteSourcePayloads(id: legacy, projectID: f.project))
            XCTAssertEqual(try f.observations.read(), before)
        }
    }

    func testOldNamespaceEncodingRemainsReadableAndOmitsDeletionMarker() throws {
        try each { _, f in
            let ledger = try ContextQualifiedObservationLedger.decode(f.observations.read())
            let record = try XCTUnwrap(ledger.namespaces[f.source.namespace.id.uuidString])
            XCTAssertNil(record.payloadsDeleted)
            XCTAssertFalse(String(decoding: try AuthoredWorkCodec.encode(record), as: UTF8.self).contains("payloadsDeleted"))
            XCTAssertEqual(try JSONDecoder().decode(ContextObservationNamespaceRecord.self, from: AuthoredWorkCodec.encode(record)), record)
            XCTAssertEqual(try f.admission.envelopes(f.alias).first?.originalEventBytes, f.event)
        }
    }

    func testCorruptDeletionMarkersCannotRetainBodiesOrRemainLive() throws {
        try each { _, f in
            var ledger = try ContextQualifiedObservationLedger.decode(f.observations.read())
            ledger.namespaces[f.source.namespace.id.uuidString]?.revoked = true
            ledger.namespaces[f.source.namespace.id.uuidString]?.payloadsDeleted = true
            XCTAssertThrowsError(try ContextQualifiedObservationLedger.decode(AuthoredWorkCodec.encode(ledger)))
            ledger.histories = [:]
            XCTAssertNoThrow(try ledger.validate())
            ledger.namespaces[f.source.namespace.id.uuidString]?.revoked = false
            XCTAssertThrowsError(try ledger.validate())
            let bad = ContextObservationNamespaceRecord(id: UUID(), projectID: f.project, adapter: .importedReport,
                origin: .unqualifiedLegacy, revoked: true, failure: nil, payloadsDeleted: true)
            ledger.namespaces = [bad.id.uuidString: bad]
            XCTAssertThrowsError(try ledger.validate())
        }
    }

    func testUnknownDeletionAcknowledgmentReconcilesByExactNamespaceWithoutAnotherWrite() throws {
        try each { candidate, f in
            let backend = try candidate.open(root: f.root.appendingPathComponent("observations"), fault: {
                if $0 == .afterCommit { throw RetentionFixtureError.injected }
            })
            let admission = try ContextDurableObservationAdmission(backend: backend, registeredProjectIDs: [f.project])
            XCTAssertThrowsError(try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project)) { error in
                guard case AuthoredCheckpointFailure.unknownCommit = error else { XCTFail("Expected unknown commit"); return }
            }
            let persisted = try f.observations.read()
            XCTAssertTrue(try ContextQualifiedObservationLedger.decode(persisted).histories.isEmpty)
            try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project)
            XCTAssertEqual(try f.observations.read(), persisted)
            XCTAssertThrowsError(try f.admission.capture(f.event, source: f.source))
        }
    }

    func testBeforeCommitFailurePreservesPriorBodiesAndEligibility() throws {
        try each { candidate, f in
            let backend = try candidate.open(root: f.root.appendingPathComponent("observations"), fault: {
                if $0 == .beforeCommit { throw RetentionFixtureError.injected }
            })
            let admission = try ContextDurableObservationAdmission(backend: backend, registeredProjectIDs: [f.project])
            let prior = try f.observations.read()
            XCTAssertThrowsError(try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project))
            XCTAssertEqual(try f.observations.read(), prior)
            XCTAssertEqual(try f.admission.envelopes(f.alias).first?.originalEventBytes, f.event)
            XCTAssertNil(try ContextQualifiedObservationLedger.decode(prior).namespaces[f.source.namespace.id.uuidString]?.payloadsDeleted)
        }
    }

    func testDeletionCASConflictDoesNotLoseIndependentCapture() throws {
        try each { candidate, f in
            let backend = RetentionInterceptBackend(try candidate.open(root: f.root.appendingPathComponent("observations")))
            let admission = try ContextDurableObservationAdmission(backend: backend, registeredProjectIDs: [f.project])
            backend.beforeCAS = { _ = try f.admission.capture(RetentionFixture.event("independent-append"), source: f.source) }
            XCTAssertThrowsError(try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project)) { error in
                guard case AuthoredCheckpointFailure.conflict = error else { XCTFail("Expected CAS conflict"); return }
            }
            let afterConflict = try ContextQualifiedObservationLedger.decode(f.observations.read())
            XCTAssertEqual(afterConflict.histories.count, 2)
            XCTAssertFalse(try XCTUnwrap(afterConflict.namespaces[f.source.namespace.id.uuidString]).revoked)
            try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project)
            XCTAssertTrue(try ContextQualifiedObservationLedger.decode(f.observations.read()).histories.isEmpty)
        }
    }

    func testRetiredAliasesCloseBackupButEarlierPayloadBackupFailsPreflight() throws {
        try each { candidate, f in
            let sources = try f.sources(candidate), old = try sources.capture()
            let repository = try ContextCheckpointBackupRepository(root: f.root.appendingPathComponent("backup"), candidate: candidate, createNew: true)
            _ = try repository.publish(old)
            try f.delete()
            let current = try sources.capture()
            XCTAssertEqual(current.inspection.deletedNamespaces, 1)
            XCTAssertEqual(current.inspection.observations, 0); XCTAssertEqual(current.inspection.aliases, 1)
            XCTAssertEqual(current.authoredBytes, old.authoredBytes)
            let loaded = try repository.load()
            XCTAssertEqual(loaded.observationBytes, old.observationBytes) // Inspection still retains the historical bytes.
            XCTAssertEqual(try sources.assessRestore(loaded, registeredProjectIDs: [f.project]), .denied(.staleState))
            XCTAssertEqual(try sources.assessRestore(current, registeredProjectIDs: [f.project]), .matchesCurrentNativeState)
            _ = try repository.publish(current)
            let loadedCurrent = try repository.load()
            XCTAssertEqual(loadedCurrent.inspection.deletedNamespaces, 1)
            XCTAssertEqual(loadedCurrent.observationBytes, current.observationBytes)
            let rebuilt = try candidate.open(root: f.root.appendingPathComponent("retired-rebuilt"), create: true, initialData: loadedCurrent.observationBytes)
            let admission = try ContextDurableObservationAdmission(backend: rebuilt, registeredProjectIDs: [f.project])
            XCTAssertThrowsError(try admission.withAdmittedObservation(f.alias) { true })
            XCTAssertThrowsError(try admission.registerFresh(requestID: f.source.namespace.id, projectID: f.project, adapter: .liveProducer))
        }
    }

    func testRestoreAssessmentRejectsOlderAuthoredBodiesAfterDeletion() throws {
        try each { candidate, f in
            let sources = try f.sources(candidate), old = try sources.capture()
            let ref = try XCTUnwrap(f.receipt.references.first)
            guard case .committed = f.store.submit(.init(id: UUID(), work: f.key, expectedVersion: .init(3), mutation: .deleteRecord(ref))) else { throw RetentionFixtureError.failed }
            XCTAssertEqual(try sources.assessRestore(old, registeredProjectIDs: [f.project]), .denied(.staleState))
            let current = try sources.capture()
            XCTAssertEqual(try sources.assessRestore(current, registeredProjectIDs: [f.project]), .matchesCurrentNativeState)
            XCTAssertNil(try AuthoredWorkCodec.decodeLedger(current.authoredBytes).works[f.key.storageKey]?.revisions[ref.revisionID.uuidString])
            XCTAssertNotNil(try AuthoredWorkCodec.decodeLedger(old.authoredBytes).works[f.key.storageKey]?.revisions[ref.revisionID.uuidString])
        }
    }

    func testRestoreAssessmentRejectsRevocationQuarantineAndHarmlessAppend() throws {
        try each { candidate, f in
            let sources = try f.sources(candidate), first = try sources.capture()
            _ = try f.admission.capture(RetentionFixture.event("harmless-new-observation"), source: f.source)
            XCTAssertEqual(try sources.assessRestore(first, registeredProjectIDs: [f.project]), .denied(.staleState))
            let beforeFailure = try sources.capture()
            XCTAssertThrowsError(try f.admission.capture(Data("malformed".utf8), source: f.source))
            XCTAssertEqual(try sources.assessRestore(beforeFailure, registeredProjectIDs: [f.project]), .denied(.staleState))
            let beforeRevocation = try sources.capture()
            try f.admission.revoke(id: f.source.namespace.id, projectID: f.project)
            XCTAssertEqual(try sources.assessRestore(beforeRevocation, registeredProjectIDs: [f.project]), .denied(.staleState))
            try f.delete()
            let record = try XCTUnwrap(ContextQualifiedObservationLedger.decode(f.observations.read()).namespaces[f.source.namespace.id.uuidString])
            XCTAssertEqual(record.failure, .observationUnavailable)
        }
    }

    func testRestoreAssessmentRequiresIndependentCurrentProjectRegistration() throws {
        try each { candidate, f in
            let sources = try f.sources(candidate), snapshot = try sources.capture()
            XCTAssertEqual(try sources.assessRestore(snapshot, registeredProjectIDs: nil), .denied(.currentRegistrationUnavailable))
            XCTAssertEqual(try sources.assessRestore(snapshot, registeredProjectIDs: []), .denied(.unregisteredProject))
            XCTAssertEqual(try sources.assessRestore(snapshot, registeredProjectIDs: [UUID()]), .denied(.unregisteredProject))
            XCTAssertEqual(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project]), .matchesCurrentNativeState)
            // Namespace-only and authored-only projects each require independent registration.
            let observationOnly = UUID(), authoredOnly = UUID()
            try f.admission.updateRegisteredProjects([f.project, observationOnly, authoredOnly])
            _ = try f.admission.registerFresh(requestID: UUID(), projectID: observationOnly, adapter: .importedReport)
            let otherStore = ContextAuthoredWorkStore(backend: f.authored, registeredProjectIDs: [authoredOnly])
            guard case .committed = otherStore.submit(.init(id: UUID(), work: .minted(projectID: authoredOnly),
                expectedVersion: .init(0), mutation: .create(title: "Authored-only fixture"))) else { throw RetentionFixtureError.failed }
            let expanded = try sources.capture()
            XCTAssertEqual(try sources.assessRestore(expanded, registeredProjectIDs: [f.project, observationOnly]), .denied(.unregisteredProject))
            XCTAssertEqual(try sources.assessRestore(expanded, registeredProjectIDs: [f.project, authoredOnly]), .denied(.unregisteredProject))
            XCTAssertEqual(try sources.assessRestore(expanded, registeredProjectIDs: [f.project, observationOnly, authoredOnly]), .matchesCurrentNativeState)
        }
    }

    func testRestoreAssessmentRejectsIdenticalBytesAtDifferentNativeRoots() throws {
        try each { candidate, f in
            let snapshot = try f.sources(candidate).capture()
            let root = f.root.appendingPathComponent("identical-copy")
            _ = try candidate.open(root: root.appendingPathComponent("authored"), create: true, initialData: snapshot.authoredBytes)
            _ = try candidate.open(root: root.appendingPathComponent("observations"), create: true, initialData: snapshot.observationBytes)
            let other = try ContextCheckpointBackupSources(authoredRoot: root.appendingPathComponent("authored"), observationRoot: root.appendingPathComponent("observations"), candidate: candidate)
            XCTAssertEqual(try other.assessRestore(snapshot, registeredProjectIDs: [f.project]), .denied(.wrongSources))
        }
    }

    func testRestoreAssessmentDoesNotUseBackupWhenCurrentAuthorityIsCorruptUnsupportedOrMissing() throws {
        try each { candidate, f in
            let sources = try f.sources(candidate), snapshot = try sources.capture()
            try f.authored.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(snapshot.authoredBytes), data: Data("corrupt".utf8))
            XCTAssertThrowsError(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project]))
            let schema = try AuthoredWorkCodec.decodeLedger(snapshot.authoredBytes).schema
            let unsupported = Data(String(decoding: snapshot.authoredBytes, as: UTF8.self).replacingOccurrences(of: schema, with: "unsupported-retention-fixture").utf8)
            try f.authored.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(Data("corrupt".utf8)), data: unsupported)
            XCTAssertThrowsError(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project]))
            try f.authored.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(unsupported), data: snapshot.authoredBytes)
            let file = f.root.appendingPathComponent("observations").appendingPathComponent(candidate.fileName)
            try FileManager.default.removeItem(at: file)
            XCTAssertThrowsError(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project]))
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testAssessmentAndDeletionAreBackgroundOnlyAndAssessmentIsNotContinuedAuthority() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("RetentionMainTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let (f, sources, snapshot) = try background { () -> (RetentionFixture, ContextCheckpointBackupSources, ContextCheckpointBackupSnapshot) in
            let f = try RetentionFixture(root: root, candidate: .bundle), sources = try f.sources(.bundle)
            return (f, sources, try sources.capture())
        }
        XCTAssertTrue(Thread.isMainThread)
        XCTAssertThrowsError(try f.delete()) { XCTAssertEqual($0 as? ContextObservationRetentionError, .mainThread) }
        XCTAssertThrowsError(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project])) { XCTAssertEqual($0 as? ContextCheckpointBackupError, .mainThread) }
        try background {
            let authored = try f.authored.read(), observed = try f.observations.read()
            let assessment = try sources.assessRestore(snapshot, registeredProjectIDs: [f.project])
            XCTAssertEqual(assessment, .matchesCurrentNativeState)
            XCTAssertEqual(try f.authored.read(), authored); XCTAssertEqual(try f.observations.read(), observed)
            try f.delete()
            XCTAssertEqual(assessment, .matchesCurrentNativeState) // Merely a past diagnostic.
            XCTAssertEqual(try sources.assessRestore(snapshot, registeredProjectIDs: [f.project]), .denied(.staleState))
        }
    }

    func testIndependentAdmissionReservationBlocksDeletionUntilRelease() throws {
        try each { candidate, f in
            let backend = RetentionInterceptBackend(try candidate.open(root: f.root.appendingPathComponent("observations")))
            let admission = try ContextDurableObservationAdmission(backend: backend, registeredProjectIDs: [f.project])
            let reserved = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let attempted = DispatchSemaphore(value: 0), readDone = DispatchSemaphore(value: 0), deleteDone = DispatchSemaphore(value: 0)
            let readBox = RetentionResult<Bool>(), deleteBox = RetentionResult<Void>()
            backend.beforeRead = { attempted.signal() }
            defer { release.signal() }
            DispatchQueue.global().async {
                readBox.set(Result { try f.admission.withAdmittedObservation(f.alias) {
                    reserved.signal()
                    guard release.wait(timeout: .now() + 10) == .success else { throw RetentionFixtureError.failed }
                    return true
                } }); readDone.signal()
            }
            guard reserved.wait(timeout: .now() + 10) == .success else { throw RetentionFixtureError.failed }
            DispatchQueue.global().async {
                deleteBox.set(Result { try admission.deleteSourcePayloads(id: f.source.namespace.id, projectID: f.project) }); deleteDone.signal()
            }
            guard attempted.wait(timeout: .now() + 10) == .success else { throw RetentionFixtureError.failed }
            XCTAssertEqual(deleteDone.wait(timeout: .now() + 0.15), .timedOut)
            release.signal()
            guard readDone.wait(timeout: .now() + 10) == .success,
                  deleteDone.wait(timeout: .now() + 10) == .success else { throw RetentionFixtureError.failed }
            XCTAssertTrue(try readBox.get()); try deleteBox.get()
            XCTAssertThrowsError(try f.admission.withAdmittedObservation(f.alias) { true })
        }
    }
}
