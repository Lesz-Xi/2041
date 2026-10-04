import Foundation
import XCTest
#if !AUTHORED_FOUNDATION_STANDALONE
@testable import iTerm2SharedARC
#endif

private enum AuthorityFixtureError: Error { case failed, injected }
private final class AuthorityResult<T> {
    private let lock = NSLock(); private var value: Result<T, Error>?
    func set(_ v: Result<T, Error>) { lock.lock(); value = v; lock.unlock() }
    func get() throws -> T { lock.lock(); defer { lock.unlock() }; guard let value = value else { throw AuthorityFixtureError.failed }; return try value.get() }
}
private final class AuthorityWitnessFixture: RecoveryAuthorityWitnessChecking {
    let machine: ContextRecoveryAuthorityMachine
    var transform: ((RecoveryAuthorityWitnessHead) throws -> RecoveryAuthorityWitnessHead)?
    init(_ machine: ContextRecoveryAuthorityMachine) { self.machine = machine }
    func head(challenge: UUID) throws -> RecoveryAuthorityWitnessHead {
        let state = try machine.head()
        let reply = RecoveryAuthorityWitnessHead(challenge: challenge, lineage: state.lineage,
            ownerIncarnation: state.ownerIncarnation, revision: state.revision, stateDigest: state.stateDigest)
        return try transform?(reply) ?? reply
    }
}
private final class AuthorityStoredWitness: RecoveryAuthorityWitnessChecking {
    let stored: RecoveryAuthorityHead
    init(_ stored: RecoveryAuthorityHead) { self.stored = stored }
    func head(challenge: UUID) throws -> RecoveryAuthorityWitnessHead {
        .init(challenge: challenge, lineage: stored.lineage, ownerIncarnation: stored.ownerIncarnation,
              revision: stored.revision, stateDigest: stored.stateDigest)
    }
}
// Gate before entering the incumbent CAS; no backend reservation is held while waiting.
private final class AuthorityCASGate: AuthoredCheckpointBackend {
    let underlying: AuthoredCheckpointBackend
    let arrived: DispatchSemaphore, release: DispatchSemaphore
    init(_ underlying: AuthoredCheckpointBackend, _ arrived: DispatchSemaphore, _ release: DispatchSemaphore) {
        self.underlying = underlying; self.arrived = arrived; self.release = release
    }
    func read() throws -> Data? { try underlying.read() }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T { try underlying.withLockedSnapshot(operation) }
    func compareAndSwap(expectedDigest: String?, data: Data) throws {
        arrived.signal()
        guard release.wait(timeout: .now() + 10) == .success else { throw AuthorityFixtureError.failed }
        try underlying.compareAndSwap(expectedDigest: expectedDigest, data: data)
    }
}
private final class AuthorityFixture {
    let root: URL, project: UUID, lineage: UUID
    let backend: AuthoredCheckpointBackend, machine: ContextRecoveryAuthorityMachine
    let owner: RecoveryAuthorityOwner
    let checkpoint: RecoveryAuthorityCheckpoint
    init(_ root: URL, _ candidate: ContextCheckpointBackupCandidate, revision: AuthoredWorkVersion = .init(0), coverage: AuthoredWorkVersion = .init(0), policy: RecoveryAuthorityPolicy = .fixtureApproved) throws {
        self.root = root; project = UUID(); lineage = UUID()
        checkpoint = .init(authoredDigest: Self.hash("authored"), observationDigest: Self.hash("observations"))
        backend = try candidate.open(root: root.appendingPathComponent("authority"), create: true,
            initialData: ContextRecoveryAuthorityMachine.initialCheckpoint(lineage: lineage, projectIDs: [project], checkpoint: checkpoint, policy: policy, revision: revision, coverageEpoch: coverage))
        machine = try ContextRecoveryAuthorityMachine(backend: backend); owner = try machine.ownerHandle()
    }
    static func hash(_ text: String) -> String { ContextWorkHash.sha256Hex(Data(text.utf8)) }
    func intent(_ kind: RecoveryAuthorityIntentKind = .dataChange) -> RecoveryAuthorityIntent { .init(id: UUID(), projectID: project, kind: kind) }
    func candidate(checkpoint: RecoveryAuthorityCheckpoint? = nil, namespaces: [RecoveryAuthorityNamespaceKey] = [], records: [RecoveryAuthorityRecordKey] = [], format: RecoveryAuthorityPairFormat = .fixtureCertifiedPair) -> RecoveryAuthorityPair {
        .init(id: UUID(), lineage: lineage, checkpoint: checkpoint ?? self.checkpoint, projects: [project], liveNamespaces: namespaces, authoredRecords: records, format: format)
    }
    func record(_ request: RecoveryAuthorityIntent) throws {
        _ = try machine.recordIntent(request, owner: owner, expectedRevision: machine.head().revision)
    }
    func reserve(_ request: RecoveryAuthorityIntent) throws -> RecoveryAuthorityEffectBinding {
        try machine.reserveEffect(id: request.id, owner: owner, expectedRevision: machine.head().revision)
    }
    func certify(_ pair: RecoveryAuthorityPair) throws -> RecoveryAuthorityCertificateReceipt {
        try machine.certify(machine.prepareCertification(pair, owner: owner), requestID: UUID(), owner: owner)
    }
}

final class ContextRecoveryAuthorityTests: XCTestCase {
    private func background<T>(_ operation: @escaping () throws -> T) throws -> T {
        let box = AuthorityResult<T>(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { box.set(Result { try operation() }); done.signal() }
        guard done.wait(timeout: .now() + 30) == .success else { XCTFail("Fixture worker timed out"); throw AuthorityFixtureError.failed }
        // Standalone defaultTestSuite does not reliably count an escaping Swift test error.
        // Record it explicitly before propagation so an aborted fixture cannot look green.
        do { return try box.get() } catch { XCTFail("Unexpected fixture error: \(error)"); throw error }
    }
    private func each(_ operation: @escaping (ContextCheckpointBackupCandidate, AuthorityFixture) throws -> Void) throws {
        for candidate in ContextCheckpointBackupCandidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("AuthorityTests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            try background { try operation(candidate, AuthorityFixture(root, candidate)) }
            print("AUTHORITY_FIXTURE_COMPLETE|\(name)|\(candidate.rawValue)")
        }
    }
    private func finishRejected(_ f: AuthorityFixture, _ intent: RecoveryAuthorityIntent) throws {
        let binding = try f.reserve(intent)
        _ = try f.machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
    }

    func testCertificateAdvancesRevisionNotCoverageAndAssessmentIsOnlyDiagnostic() throws {
        try each { _, f in
            let pair = f.candidate(), before = try f.machine.head()
            let receipt = try f.certify(pair); let after = try f.machine.head()
            XCTAssertEqual(after.revision.value, before.revision.value + 1)
            XCTAssertEqual(after.coverageEpoch, before.coverageEpoch); XCTAssertEqual(receipt.coverageEpoch, before.coverageEpoch)
            XCTAssertEqual(try f.machine.assess(pair, witness: AuthorityWitnessFixture(f.machine)), .fixtureAdmissibleDiagnostic)
            let intent = f.intent(); try f.record(intent)
            XCTAssertEqual(try f.machine.assess(pair, witness: AuthorityWitnessFixture(f.machine)), .denied(.pendingIntent))
        }
    }

    func testNamespaceDenialExistsBeforeEffectAndSurvivesRejectedPurge() throws {
        try each { _, f in
            let id = UUID(), key = RecoveryAuthorityNamespaceKey(projectID: f.project, namespaceID: id)
            let intent = f.intent(.retireNamespace(id)); try f.record(intent)
            XCTAssertTrue(try f.machine.namespaceIsRetired(key))
            XCTAssertEqual(try f.machine.intentStatus(id: intent.id), .intentRecorded)
            try self.finishRejected(f, intent)
            XCTAssertTrue(try f.machine.namespaceIsRetired(key))
            XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(namespaces: [key]), owner: f.owner)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .privacyConflict) }
            let payloadOnly = RecoveryAuthorityPair(id: UUID(), lineage: f.lineage, checkpoint: f.checkpoint, projects: [f.project],
                liveNamespaces: [], authoredRecords: [], format: .fixtureCertifiedPair, payloadNamespaces: [key])
            XCTAssertThrowsError(try f.machine.prepareCertification(payloadOnly, owner: f.owner)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .privacyConflict) }
            XCTAssertEqual(try f.machine.assess(payloadOnly, witness: AuthorityWitnessFixture(f.machine)), .denied(.privacyConflict))
        }
    }

    func testRecordDenialAndProjectRemovalCannotBeClearedByLocalFailure() throws {
        try each { _, f in
            let work = ContextWorkID.minted(prefix: "authored"), record = UUID()
            let key = RecoveryAuthorityRecordKey(projectID: f.project, workID: work, recordID: record)
            let intent = f.intent(.deleteRecord(workID: work, recordID: record)); try f.record(intent)
            XCTAssertTrue(try f.machine.recordIsDeleted(key)); try self.finishRejected(f, intent)
            XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(records: [key]), owner: f.owner))
            let remove = f.intent(.removeProject); try f.record(remove)
            XCTAssertFalse(try f.machine.registeredProjectIDs().contains(f.project)); try self.finishRejected(f, remove)
            XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(), owner: f.owner)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .unregisteredProject) }
        }
    }

    func testExactIntentAndOutcomeReplayAreNoWriteAndChangedReplayRejects() throws {
        try each { _, f in
            let request = f.intent(); try f.record(request); let recorded = try f.backend.read()
            XCTAssertEqual(try f.machine.recordIntent(request, owner: f.owner, expectedRevision: .init(0)), .intentRecorded)
            XCTAssertEqual(try f.backend.read(), recorded)
            let changed = RecoveryAuthorityIntent(id: request.id, projectID: f.project, kind: .retireNamespace(UUID()))
            XCTAssertThrowsError(try f.machine.recordIntent(changed, owner: f.owner, expectedRevision: f.machine.head().revision))
            let binding = try f.reserve(request)
            _ = try f.machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            let completed = try f.backend.read()
            XCTAssertEqual(try f.machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: f.owner, expectedRevision: .init(0)), .rejected)
            XCTAssertEqual(try f.backend.read(), completed)
            XCTAssertThrowsError(try f.machine.recordOutcome(.committed(f.checkpoint), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision))
        }
    }

    func testUnknownLocalOutcomeBlocksCertificationUntilExactReconciliation() throws {
        try each { _, f in
            let request = f.intent(); try f.record(request); let binding = try f.reserve(request)
            _ = try f.machine.recordOutcome(.unknown, binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            XCTAssertEqual(try f.machine.intentStatus(id: request.id), .localUnknown)
            XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(), owner: f.owner))
            XCTAssertThrowsError(try f.machine.reserveEffect(id: request.id, owner: f.owner, expectedRevision: f.machine.head().revision))
            let next = RecoveryAuthorityCheckpoint(authoredDigest: AuthorityFixture.hash("corrected"), observationDigest: f.checkpoint.observationDigest)
            _ = try f.machine.recordOutcome(.committed(next), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(), owner: f.owner))
            let current = f.candidate(checkpoint: next); _ = try f.certify(current)
            XCTAssertEqual(try f.machine.assess(current, witness: AuthorityWitnessFixture(f.machine)), .fixtureAdmissibleDiagnostic)
        }
    }

    func testPrepareThenIndependentMutationRejectsCertificationCAS() throws {
        try each { candidate, f in
            let pair = f.candidate(), binding = try f.machine.prepareCertification(f.candidate(), owner: f.owner)
            let other = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            let owner = try other.ownerHandle(), request = f.intent()
            _ = try other.recordIntent(request, owner: owner, expectedRevision: other.head().revision)
            XCTAssertThrowsError(try f.machine.certify(binding, requestID: UUID(), owner: f.owner))
            XCTAssertEqual(try f.machine.assess(pair, witness: AuthorityWitnessFixture(f.machine)), .denied(.pendingIntent))
        }
    }

    func testCertificateReceiptReplayDoesNotRenewStaleEligibility() throws {
        try each { _, f in
            let pair = f.candidate(), binding = try f.machine.prepareCertification(f.candidate(), owner: f.owner)
            let requestID = UUID()
            let receipt = try f.machine.certify(binding, requestID: requestID, owner: f.owner)
            let request = f.intent(); try f.record(request); try self.finishRejected(f, request)
            let before = try f.backend.read()
            XCTAssertEqual(try f.machine.certify(binding, requestID: requestID, owner: f.owner), receipt)
            XCTAssertEqual(try f.backend.read(), before)
            XCTAssertEqual(try f.machine.assess(pair, witness: AuthorityWitnessFixture(f.machine)), .denied(.uncertifiedPair))
        }
    }

    func testWitnessChallengeAndLineageCannotBeReplayed() throws {
        try each { _, f in
            let pair = f.candidate(); _ = try f.certify(pair)
            let witness = AuthorityWitnessFixture(f.machine)
            witness.transform = { .init(challenge: UUID(), lineage: $0.lineage, ownerIncarnation: $0.ownerIncarnation, revision: $0.revision, stateDigest: $0.stateDigest) }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.witnessReplay))
            witness.transform = { .init(challenge: $0.challenge, lineage: UUID(), ownerIncarnation: $0.ownerIncarnation, revision: $0.revision, stateDigest: $0.stateDigest) }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.wrongLineage))
            witness.transform = { _ in throw AuthorityFixtureError.injected }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.witnessUnavailable))
        }
    }

    func testWitnessExactStateDigestCannotBeReplacedByMatchingCounter() throws {
        try each { _, f in
            let pair = f.candidate(); _ = try f.certify(pair)
            let witness = AuthorityWitnessFixture(f.machine)
            witness.transform = { .init(challenge: $0.challenge, lineage: $0.lineage, ownerIncarnation: $0.ownerIncarnation, revision: $0.revision, stateDigest: AuthorityFixture.hash("older-state")) }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.authorityHeadMismatch))
            witness.transform = { .init(challenge: $0.challenge, lineage: $0.lineage, ownerIncarnation: UUID(), revision: $0.revision, stateDigest: $0.stateDigest) }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.authorityHeadMismatch))
            witness.transform = { .init(challenge: $0.challenge, lineage: $0.lineage, ownerIncarnation: $0.ownerIncarnation, revision: .init($0.revision.value + 1), stateDigest: $0.stateDigest) }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.authorityHeadMismatch))
        }
    }

    func testWitnessCallMayReenterAndChangeAuthorityWithoutLockDeadlock() throws {
        try each { _, f in
            let pair = f.candidate(); _ = try f.certify(pair)
            let witness = AuthorityWitnessFixture(f.machine)
            witness.transform = { response in try f.record(f.intent()); return response }
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.authorityChanged))
        }
    }

    func testOldOwnerAndForeignClientHandlesFailAfterIncarnationChange() throws {
        try each { candidate, f in
            let binding = try f.machine.prepareCertification(f.candidate(), owner: f.owner)
            try f.machine.invalidateOwner(owner: f.owner, expectedRevision: f.machine.head().revision)
            XCTAssertThrowsError(try f.machine.recordIntent(f.intent(), owner: f.owner, expectedRevision: f.machine.head().revision))
            XCTAssertThrowsError(try f.machine.certify(binding, requestID: UUID(), owner: f.owner))
            let reopened = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            XCTAssertThrowsError(try reopened.recordIntent(f.intent(), owner: f.owner, expectedRevision: reopened.head().revision))
            let current = try reopened.ownerHandle()
            XCTAssertNoThrow(try reopened.recordIntent(f.intent(), owner: current, expectedRevision: reopened.head().revision))
        }
    }

    func testIndependentIntentRevisionConflictAndPendingCapacityHaveNoPartialEffect() throws {
        try each { candidate, f in
            let other = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            let owner = try other.ownerHandle(), revision = try other.head().revision
            let request = f.intent(); try f.record(request); let prior = try f.backend.read()
            XCTAssertThrowsError(try other.recordIntent(f.intent(), owner: owner, expectedRevision: revision))
            XCTAssertThrowsError(try f.machine.recordIntent(f.intent(), owner: f.owner, expectedRevision: f.machine.head().revision))
            XCTAssertThrowsError(try f.machine.invalidateOwner(owner: f.owner, expectedRevision: f.machine.head().revision))
            XCTAssertEqual(try f.backend.read(), prior)
        }
    }

    func testAuthorityFaultBeforeCommitHasNoIntentAndUnknownAckReconcilesExactRequest() throws {
        try each { candidate, f in
            for boundary in [AuthoredCheckpointBoundary.beforeCommit, .afterCommit] {
                let backend = try candidate.open(root: f.root.appendingPathComponent("authority"), fault: { if $0 == boundary { throw AuthorityFixtureError.injected } })
                let machine = try ContextRecoveryAuthorityMachine(backend: backend), owner = try machine.ownerHandle()
                let request = f.intent(.retireNamespace(UUID())), before = try f.backend.read()
                XCTAssertThrowsError(try machine.recordIntent(request, owner: owner, expectedRevision: machine.head().revision))
                if boundary == .beforeCommit { XCTAssertEqual(try f.backend.read(), before); XCTAssertNil(try f.machine.intentStatus(id: request.id)) }
                else {
                    XCTAssertEqual(try f.machine.intentStatus(id: request.id), .intentRecorded)
                    let persisted = try f.backend.read()
                    XCTAssertEqual(try machine.recordIntent(request, owner: owner, expectedRevision: .init(0)), .intentRecorded)
                    XCTAssertEqual(try f.backend.read(), persisted)
                }
            }
        }
    }

    func testUnknownEffectReservationAndCertificationAckReturnNoNewEffect() throws {
        try each { candidate, f in
            let request = f.intent(); try f.record(request)
            let backend = try candidate.open(root: f.root.appendingPathComponent("authority"), fault: { if $0 == .afterCommit { throw AuthorityFixtureError.injected } })
            let machine = try ContextRecoveryAuthorityMachine(backend: backend), owner = try machine.ownerHandle()
            XCTAssertThrowsError(try machine.reserveEffect(id: request.id, owner: owner, expectedRevision: machine.head().revision))
            let persisted = try f.backend.read()
            let binding = try machine.reserveEffect(id: request.id, owner: owner, expectedRevision: .init(0))
            XCTAssertEqual(try f.backend.read(), persisted)
            XCTAssertThrowsError(try machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: owner, expectedRevision: machine.head().revision))
            XCTAssertEqual(try machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: owner, expectedRevision: .init(0)), .rejected)
            let pair = f.candidate(), certificate = try machine.prepareCertification(pair, owner: owner), id = UUID()
            XCTAssertThrowsError(try machine.certify(certificate, requestID: id, owner: owner))
            let certified = try f.backend.read()
            _ = try machine.certify(certificate, requestID: id, owner: owner)
            XCTAssertEqual(try f.backend.read(), certified)
        }
    }

    func testReopenReadbackKeepsDenialsAndCorruptMissingAuthorityNeverInitializesEmpty() throws {
        try each { candidate, f in
            let namespace = UUID(), request = f.intent(.retireNamespace(namespace)); try f.record(request); try self.finishRejected(f, request)
            let reopened = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            XCTAssertTrue(try reopened.namespaceIsRetired(.init(projectID: f.project, namespaceID: namespace)))
            let bytes = try XCTUnwrap(f.backend.read())
            try f.backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(bytes), data: Data("malformed".utf8))
            XCTAssertThrowsError(try ContextRecoveryAuthorityMachine(backend: f.backend))
            XCTAssertEqual(try reopened.assess(f.candidate(), witness: AuthorityWitnessFixture(reopened)), .denied(.authorityUnavailable))
            let file = f.root.appendingPathComponent("authority").appendingPathComponent(candidate.fileName)
            try FileManager.default.removeItem(at: file)
            XCTAssertThrowsError(try candidate.open(root: f.root.appendingPathComponent("authority")))
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testFixturePolicyRegistrationFormatsAndDescriptorBoundsFailClosed() throws {
        try each { _, f in
            for format in [RecoveryAuthorityPairFormat.legacyV1, .portableArchive] {
                XCTAssertThrowsError(try f.machine.prepareCertification(f.candidate(format: format), owner: f.owner))
            }
            var foreign = f.candidate(); foreign.projects = [UUID()]
            XCTAssertThrowsError(try f.machine.prepareCertification(foreign, owner: f.owner))
            var oversized = f.candidate(); oversized.projects = (0..<65).map { _ in UUID() }
            XCTAssertThrowsError(try f.machine.prepareCertification(oversized, owner: f.owner))
            var bad = f.candidate(); bad.checkpoint = .init(authoredDigest: "not-a-digest", observationDigest: f.checkpoint.observationDigest)
            XCTAssertThrowsError(try f.machine.prepareCertification(bad, owner: f.owner))
            let root = f.root.appendingPathComponent("unconfigured")
            let fixture = try AuthorityFixture(root, .bundle, policy: .unconfigured)
            XCTAssertThrowsError(try fixture.machine.prepareCertification(fixture.candidate(), owner: fixture.owner))
        }
    }

    func testJournalBoundAndVersionOverflowNeverEvictDenialsOrPartiallyPublish() throws {
        try each { candidate, f in
            for _ in 0..<64 { let request = f.intent(); try f.record(request); try self.finishRejected(f, request) }
            let before = try f.backend.read()
            XCTAssertThrowsError(try f.record(f.intent())); XCTAssertEqual(try f.backend.read(), before)
            let overflow = try AuthorityFixture(f.root.appendingPathComponent("overflow"), candidate, revision: .init(UInt64.max), coverage: .init(UInt64.max))
            let prior = try overflow.backend.read()
            XCTAssertThrowsError(try overflow.record(overflow.intent()))
            XCTAssertEqual(try overflow.backend.read(), prior)
        }
    }

    func testIndependentWitnessExposesRollbackOfValidAuthorityAndOldPair() throws {
        try each { _, f in
            let pair = f.candidate(); _ = try f.certify(pair)
            let old = try XCTUnwrap(f.backend.read())
            let request = f.intent(.retireNamespace(UUID())); try f.record(request)
            let independent = AuthorityStoredWitness(try f.machine.head())
            let current = try XCTUnwrap(f.backend.read())
            try f.backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(current), data: old)
            XCTAssertEqual(try f.machine.assess(pair, witness: independent), .denied(.authorityHeadMismatch))
        }
    }

    func testOwnedMirrorRecoveryUsesExactReplicaNotEmptyEnrollmentAndLiveBodiesAreIndependent() throws {
        try each { candidate, f in
            let live = f.root.appendingPathComponent("live-bodies"), artifact = f.root.appendingPathComponent("body-artifact")
            try FileManager.default.createDirectory(at: live, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: artifact, withIntermediateDirectories: true)
            for name in ["authored", "observations"] {
                let bytes = Data(name.utf8)
                try bytes.write(to: live.appendingPathComponent(name))
                try bytes.write(to: artifact.appendingPathComponent(name))
            }
            let pair = f.candidate(); _ = try f.certify(pair)
            let replica = try XCTUnwrap(f.backend.read()), witness = AuthorityStoredWitness(try f.machine.head())
            try FileManager.default.removeItem(at: live)
            XCTAssertEqual(AuthorityFixture.hash("authored"), ContextWorkHash.sha256Hex(try Data(contentsOf: artifact.appendingPathComponent("authored"))))
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .fixtureAdmissibleDiagnostic)
            let mirror = f.root.appendingPathComponent("authority")
            try FileManager.default.removeItem(at: mirror)
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), .denied(.authorityUnavailable))
            XCTAssertThrowsError(try candidate.open(root: mirror))
            // Explicit fixture recovery of exact bytes controlled independently of the candidate.
            let backend = try candidate.open(root: mirror, create: true, initialData: replica)
            let recovered = try ContextRecoveryAuthorityMachine(backend: backend)
            XCTAssertEqual(try recovered.head().stateDigest, witness.stored.stateDigest)
            XCTAssertEqual(try recovered.assess(pair, witness: witness), .fixtureAdmissibleDiagnostic)
            XCTAssertEqual(try f.machine.assess(pair, witness: witness), candidate == .sqlite ? .denied(.authorityUnavailable) : .fixtureAdmissibleDiagnostic)
        }
    }

    func testTwoActualCASContendersHaveOneWinnerAndNoPartialOtherIntent() throws {
        try each { candidate, f in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let first = try ContextRecoveryAuthorityMachine(backend: AuthorityCASGate(f.backend, arrived, release))
            let second = try ContextRecoveryAuthorityMachine(backend: AuthorityCASGate(candidate.open(root: f.root.appendingPathComponent("authority")), arrived, release))
            let firstOwner = try first.ownerHandle(), secondOwner = try second.ownerHandle()
            let initial = try f.machine.head().revision, a = f.intent(), b = f.intent()
            let boxes = [AuthorityResult<RecoveryAuthorityIntentStatus>(), AuthorityResult<RecoveryAuthorityIntentStatus>()]
            DispatchQueue.global().async { boxes[0].set(Result { try first.recordIntent(a, owner: firstOwner, expectedRevision: initial) }); done.signal() }
            DispatchQueue.global().async { boxes[1].set(Result { try second.recordIntent(b, owner: secondOwner, expectedRevision: initial) }); done.signal() }
            XCTAssertEqual(arrived.wait(timeout: .now() + 10), .success); XCTAssertEqual(arrived.wait(timeout: .now() + 10), .success)
            release.signal(); release.signal()
            XCTAssertEqual(done.wait(timeout: .now() + 10), .success); XCTAssertEqual(done.wait(timeout: .now() + 10), .success)
            var successes = 0, conflicts = 0
            for box in boxes {
                do { let status = try box.get(); XCTAssertEqual(status, .intentRecorded); successes += 1 }
                catch AuthoredCheckpointFailure.conflict { conflicts += 1 }
                catch { XCTFail("Unexpected CAS error: \(error)") }
            }
            XCTAssertEqual(successes, 1); XCTAssertEqual(conflicts, 1)
            XCTAssertEqual(try f.machine.head().revision.value, 1)
            let statusCount = try [f.machine.intentStatus(id: a.id), f.machine.intentStatus(id: b.id)].compactMap { $0 }.count
            XCTAssertEqual(statusCount, 1)
        }
    }

    func testReopenedCertificateQueryIsExactReadOnlyAndNeverRenewedByReplay() throws {
        try each { candidate, f in
            let pair = f.candidate(), requestID = UUID(), prepared = try f.machine.prepareCertification(f.candidate(), owner: f.owner)
            // Use the exact frozen pair below, not an invented new ID at reconciliation.
            let exact = f.candidate(), binding = try f.machine.prepareCertification(exact, owner: f.owner)
            let receipt = try f.machine.certify(binding, requestID: requestID, owner: f.owner)
            let other = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            let owner = try other.ownerHandle(), before = try f.backend.read()
            XCTAssertEqual(try other.certificateReceipt(requestID: requestID, pair: exact, owner: owner), receipt)
            XCTAssertEqual(try f.backend.read(), before)
            XCTAssertThrowsError(try other.certificateReceipt(requestID: requestID, pair: pair, owner: owner))
            XCTAssertThrowsError(try f.machine.certify(prepared, requestID: requestID, owner: f.owner))
            let request = f.intent(); try f.record(request); try self.finishRejected(f, request)
            XCTAssertEqual(try other.certificateReceipt(requestID: requestID, pair: exact, owner: owner), receipt)
            XCTAssertEqual(try other.assess(exact, witness: AuthorityWitnessFixture(other)), .denied(.uncertifiedPair))
        }
    }

    func testPairIdentityIsImmutableAcrossCertificateRequests() throws {
        try each { _, f in
            let pair = f.candidate(); _ = try f.certify(pair)
            let request = f.intent(); try f.record(request); let binding = try f.reserve(request)
            let next = RecoveryAuthorityCheckpoint(authoredDigest: AuthorityFixture.hash("next"), observationDigest: f.checkpoint.observationDigest)
            _ = try f.machine.recordOutcome(.committed(next), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            var changed = pair; changed.checkpoint = next
            let prepared = try f.machine.prepareCertification(changed, owner: f.owner)
            let before = try f.backend.read()
            XCTAssertThrowsError(try f.machine.certify(prepared, requestID: UUID(), owner: f.owner)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .idempotencyConflict) }
            XCTAssertEqual(try f.backend.read(), before)
        }
    }

    func testCertificateCapacityAndEncodedMetadataLimitPreservePriorProtectedState() throws {
        try each { _, f in
            let pair = f.candidate()
            for _ in 0..<64 { _ = try f.certify(pair) }
            let before = try f.backend.read()
            XCTAssertThrowsError(try f.machine.prepareCertification(pair, owner: f.owner))
            XCTAssertEqual(try f.backend.read(), before)
            XCTAssertEqual(try f.machine.assess(pair, witness: AuthorityWitnessFixture(f.machine)), .fixtureAdmissibleDiagnostic)
            let g = try AuthorityFixture(f.root.appendingPathComponent("encoded-limit"), .bundle)
            let original = g.candidate(); _ = try g.certify(original)
            let records = (0..<256).map { _ in RecoveryAuthorityRecordKey(projectID: g.project, workID: .init(rawValue: String(repeating: "a", count: 970) + UUID().uuidString), recordID: UUID()) }
            let huge = g.candidate(records: records), prepared = try g.machine.prepareCertification(huge, owner: g.owner)
            let prior = try g.backend.read()
            XCTAssertThrowsError(try g.machine.certify(prepared, requestID: UUID(), owner: g.owner)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .tooLarge) }
            XCTAssertEqual(try g.backend.read(), prior)
            XCTAssertEqual(try g.machine.assess(original, witness: AuthorityWitnessFixture(g.machine)), .fixtureAdmissibleDiagnostic)
        }
    }

    func testCorruptSchemaCounterCheckpointAndOversizedMetadataNeverBecomeAuthority() throws {
        try each { _, f in
            let original = try XCTUnwrap(f.backend.read())
            let text = try XCTUnwrap(String(data: original, encoding: .utf8))
            let variants = [
                text.replacingOccurrences(of: "aurelian.fixture-recovery-authority.v1", with: "future-schema"),
                text.replacingOccurrences(of: "\"revision\":\"0\"", with: "\"revision\":\"00\""),
                text.replacingOccurrences(of: "\"coverageEpoch\":\"0\"", with: "\"coverageEpoch\":\"1\""),
                text.replacingOccurrences(of: "\"enrolledCheckpoint\":{\"authoredDigest\":\"" + f.checkpoint.authoredDigest, with: "\"enrolledCheckpoint\":{\"authoredDigest\":\"" + AuthorityFixture.hash("wrong-chain"))
            ]
            for (index, variant) in variants.enumerated() {
                XCTAssertNotEqual(variant, text)
                let current = try XCTUnwrap(f.backend.read())
                try f.backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(current), data: Data(variant.utf8))
                XCTAssertThrowsError(try ContextRecoveryAuthorityMachine(backend: f.backend)) { error in
                    XCTAssertEqual(error as? RecoveryAuthorityError, index == 0 ? .unsupportedSchema : .corruptState)
                }
            }
            let current = try XCTUnwrap(f.backend.read())
            try f.backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(current), data: Data(repeating: 32, count: ContextRecoveryAuthorityMachine.maximumMetadataBytes + 1))
            XCTAssertThrowsError(try ContextRecoveryAuthorityMachine(backend: f.backend)) { XCTAssertEqual($0 as? RecoveryAuthorityError, .tooLarge) }
        }
    }

    func testIntentAndRecordQualificationRejectChangedProjectOrMalformedWorkKey() throws {
        try each { _, f in
            let request = f.intent(); try f.record(request)
            let altered = RecoveryAuthorityIntent(id: request.id, projectID: UUID(), kind: request.kind)
            XCTAssertThrowsError(try f.machine.recordIntent(altered, owner: f.owner, expectedRevision: f.machine.head().revision))
            let binding = try f.reserve(request)
            XCTAssertThrowsError(try f.machine.recordOutcome(.rejected(.init(authoredDigest: AuthorityFixture.hash("not-start"), observationDigest: f.checkpoint.observationDigest)), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision))
            _ = try f.machine.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            for text in ["", "\0", String(repeating: "a", count: 1025)] {
                XCTAssertThrowsError(try f.record(f.intent(.deleteRecord(workID: .init(rawValue: text), recordID: UUID()))))
            }
            let record = UUID(), work = ContextWorkID.minted(prefix: "authored")
            let key = RecoveryAuthorityRecordKey(projectID: f.project, workID: work, recordID: record)
            let deletion = f.intent(.deleteRecord(workID: work, recordID: record)); try f.record(deletion); try self.finishRejected(f, deletion)
            XCTAssertTrue(try f.machine.recordIsDeleted(key))
            XCTAssertFalse(try f.machine.recordIsDeleted(.init(projectID: UUID(), workID: work, recordID: record)))
            XCTAssertFalse(try f.machine.recordIsDeleted(.init(projectID: f.project, workID: .minted(prefix: "other"), recordID: record)))
        }
    }

    func testReopenedUnknownOutcomeReconcilesWithoutReservingAnotherEffect() throws {
        try each { candidate, f in
            let request = f.intent(); try f.record(request); let binding = try f.reserve(request)
            _ = try f.machine.recordOutcome(.unknown, binding: binding, owner: f.owner, expectedRevision: f.machine.head().revision)
            let other = try ContextRecoveryAuthorityMachine(backend: candidate.open(root: f.root.appendingPathComponent("authority")))
            let owner = try other.ownerHandle(), before = try f.backend.read()
            XCTAssertThrowsError(try other.reserveEffect(id: request.id, owner: owner, expectedRevision: other.head().revision))
            let recovered = try XCTUnwrap(other.reconciliationBinding(id: request.id, owner: owner))
            XCTAssertEqual(try f.backend.read(), before)
            XCTAssertThrowsError(try other.recordOutcome(.rejected(f.checkpoint), binding: binding, owner: owner, expectedRevision: other.head().revision))
            _ = try other.recordOutcome(.rejected(f.checkpoint), binding: recovered, owner: owner, expectedRevision: other.head().revision)
            let complete = try f.backend.read()
            XCTAssertEqual(try other.recordOutcome(.rejected(f.checkpoint), binding: recovered, owner: owner, expectedRevision: .init(0)), .rejected)
            XCTAssertEqual(try f.backend.read(), complete)
        }
    }

    func testAllAuthorityIORejectsMainThread() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("AuthorityMain-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let f = try background { try AuthorityFixture(root, .bundle) }
        XCTAssertTrue(Thread.isMainThread)
        XCTAssertThrowsError(try ContextRecoveryAuthorityMachine(backend: f.backend))
        XCTAssertThrowsError(try f.machine.head())
        XCTAssertThrowsError(try f.machine.recordIntent(f.intent(), owner: f.owner, expectedRevision: .init(0)))
        XCTAssertThrowsError(try f.machine.assess(f.candidate(), witness: AuthorityWitnessFixture(f.machine)))
    }
}
