import Foundation
import XCTest
#if !AUTHORED_FOUNDATION_STANDALONE
@testable import iTerm2SharedARC
#endif

private enum MutationTestError: Error { case failed, injected }
private final class MutationTestResult<T> {
    private let lock = NSLock()
    private var result: Result<T, Error>?
    func set(_ value: Result<T, Error>) { lock.lock(); result = value; lock.unlock() }
    func get() throws -> T {
        lock.lock(); defer { lock.unlock() }
        guard let result = result else { throw MutationTestError.failed }
        return try result.get()
    }
}
private final class MutationPublicationClock {
    private let lock = NSLock()
    private var now: UInt64 = 10
    func get() -> UInt64 { lock.lock(); defer { lock.unlock() }; return now }
    func set(_ value: UInt64) { lock.lock(); now = value; lock.unlock() }
}
private struct MutationExportPreviewDocument: Decodable {
    let schema: String, kind: String, projectID: UUID
    let authoredLedger: AuthoredLedger?
    let observationArchive: ContextQualifiedObservationArchive?
}
// Read-only probes decode physical fixture bytes, never the coordinator's process-local cache.
private struct MutationPhysicalProbe: Decodable {
    let payload: Data
    let payloadDigest: String
}
private struct MutationFixture {
    let roots: NativeMutationFixtureRoots
    let project: UUID, target: UUID, other: UUID
    let alias: AuthoredObservationAlias, otherAlias: AuthoredObservationAlias
    let seed: NativeMutationFixtureSeed
    let workKey: AuthoredWorkKey, receiptID: UUID
    init(_ root: URL, _ candidate: ContextCheckpointBackupCandidate) throws {
        project = UUID(); target = UUID(); other = UUID()
        roots = .init(authority: root.appendingPathComponent("authority"),
                      observations: root.appendingPathComponent("observations"),
                      authored: root.appendingPathComponent("authored"), candidate: candidate)
        var observations = ContextQualifiedObservationLedger()
        var aliases: [AuthoredObservationAlias] = []
        for (id, work) in [(target, "target-work"), (other, "other-work")] {
            observations.namespaces[id.uuidString] = .init(id: id, projectID: project,
                adapter: .liveProducer, origin: .nativeFreshIngress)
            let event = ContextWorkflowEvent.make(kind: .workDeclared, workID: .init(rawValue: work),
                producerID: "native-owned-fixture", producerEpoch: "fixed", producerSeq: 0,
                receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
            let bytes = try ContextWorkJSON.encode(event)
            let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: id,
                sourceNamespace: ContextObservationAdapterNamespace.liveProducer.rawValue, externalWorkID: work)
            observations.histories[alias.storageKey] = [event.eventID.rawValue:
                .init(alias: alias, originalEventBytes: bytes, digest: ContextWorkHash.sha256Hex(bytes))]
            aliases.append(alias)
        }
        alias = aliases[0]; otherAlias = aliases[1]
        workKey = .minted(projectID: project); receiptID = UUID()
        var authored = AuthoredLedger()
        _ = try AuthoredWorkReducer.apply(.init(id: UUID(), work: workKey, expectedVersion: .init(0), mutation: .create(title: "Native mutation fixture")), to: &authored)
        _ = try AuthoredWorkReducer.apply(.init(id: UUID(), work: workKey, expectedVersion: .init(1), mutation: .associate(alias)), to: &authored)
        let request = AuthoredRequest(id: receiptID, work: workKey, expectedVersion: .init(2),
            mutation: .saveMandate(.init(purpose: "Separately owned authored body"), accept: true, expectedHead: nil))
        let receipt = try AuthoredWorkReducer.apply(request, to: &authored)
        authored.receipts[receiptID.uuidString] = .init(fingerprint: ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(request)), receipt: receipt)
        seed = .init(registeredProjectIDs: [project], authoredCheckpointBytes: try AuthoredWorkCodec.encode(authored),
                     observationCheckpointBytes: try AuthoredWorkCodec.encode(observations))
    }
}

final class ContextNativeMutationCoordinatorTests: XCTestCase {
    private func background<T>(_ action: @escaping () throws -> T) throws -> T {
        let box = MutationTestResult<T>(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async { box.set(Result { try action() }); done.signal() }
        guard done.wait(timeout: .now() + 30) == .success else {
            XCTFail("Native mutation worker timed out"); throw MutationTestError.failed
        }
        do { return try box.get() } catch { XCTFail("Unexpected fixture error: \(error)"); throw error }
    }
    private func each(_ action: @escaping (MutationFixture) throws -> Void) throws {
        for candidate in ContextCheckpointBackupCandidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("NativeMutation-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            try background { try action(MutationFixture(root, candidate)) }
            print("MUTATION_FIXTURE_COMPLETE|\(name)|\(candidate.rawValue)")
        }
    }
    private func bytes(_ fixture: MutationFixture, _ root: URL) throws -> Data {
        guard let bytes = try fixture.roots.candidate.open(root: root).read() else { throw MutationTestError.failed }
        return bytes
    }
    // Privileged raw fixture fault injection; deliberately not an ordinary managed participant.
    private func alterEnvelope(_ fixture: MutationFixture, root: URL, _ alter: (inout [String: Any]) throws -> Void) throws {
        let backend = try fixture.roots.candidate.open(root: root)
        guard let before = try backend.read(), var object = try JSONSerialization.jsonObject(with: before) as? [String: Any] else { throw MutationTestError.failed }
        try alter(&object)
        try backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(before),
            data: JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
    }
    private func physicalPayload(_ fixture: MutationFixture, _ root: URL) throws -> Data {
        let probe = try JSONDecoder().decode(MutationPhysicalProbe.self, from: bytes(fixture, root))
        guard ContextWorkHash.sha256Hex(probe.payload) == probe.payloadDigest else { throw MutationTestError.failed }
        return probe.payload
    }
    func testS1PersistedDenialPrecedesPhysicalDeletion() throws {
        try each { fixture in
            let requestID = UUID()
            var phases: [String] = []
            var observationBefore = Data(), authoredBefore = Data()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                let phase: String
                switch boundary {
                case .afterIntent: phase = "afterIntent"
                case .afterReservation: phase = "afterReservation"
                case .beforeDeletion: phase = "beforeDeletion"
                case .afterDeletion: phase = "afterDeletion"
                default: return
                }
                phases.append(phase)
                let authority = try ContextRecoveryAuthorityMachine.mutationSnapshot(self.physicalPayload(fixture, fixture.roots.authority))
                let entry = authority.entries.first { $0.intent.id == requestID }
                let denied = authority.retiredNamespaces.contains(.init(projectID: fixture.project, namespaceID: fixture.target))
                XCTAssertTrue(denied, phase == "beforeDeletion" ? "S1_DURABLE_DENIAL_BEFORE_EFFECT" : "S1_DURABLE_DENIAL_\(phase)")
                XCTAssertFalse(authority.retiredNamespaces.contains(.init(projectID: fixture.project, namespaceID: fixture.other)))
                XCTAssertEqual(entry?.status, phase == "afterIntent" ? .intentRecorded : .effectReserved)
                if phase == "afterIntent" { XCTAssertNil(entry?.effectID) } else { XCTAssertNotNil(entry?.effectID) }
                let ledger = try ContextQualifiedObservationLedger.decode(self.physicalPayload(fixture, fixture.roots.observations))
                let deleted = ledger.namespaces[fixture.target.uuidString]?.payloadsDeleted == true
                XCTAssertEqual(deleted, phase == "afterDeletion")
                XCTAssertEqual(ledger.histories[fixture.alias.storageKey]?.isEmpty == false, phase != "afterDeletion")
                XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authoredBefore)
                if phase != "afterDeletion" {
                    XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationBefore)
                }
                print("S1_BOUNDARY|\(fixture.roots.candidate.rawValue)|\(phase)|denied=\(denied)|deleted=\(deleted)")
            })
            observationBefore = try self.bytes(fixture, fixture.roots.observations)
            authoredBefore = try self.bytes(fixture, fixture.roots.authored)
            let command = try c.prepareNamespaceDeletion(requestID: requestID, projectID: fixture.project,
                namespaceID: fixture.target, owner: c.ownerHandle())
            let result = try c.submit(command, owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .committed); XCTAssertEqual(result.denial, .accepted)
            XCTAssertEqual(phases, ["afterIntent", "afterReservation", "beforeDeletion", "afterDeletion"])
            let physicalAuthority = try ContextRecoveryAuthorityMachine.mutationSnapshot(self.physicalPayload(fixture, fixture.roots.authority))
            XCTAssertEqual(physicalAuthority.entries.first { $0.intent.id == requestID }?.status, .committed)
            let after = try ContextQualifiedObservationLedger.decode(self.physicalPayload(fixture, fixture.roots.observations))
            let before = try ContextQualifiedObservationLedger.decode(fixture.seed.observationCheckpointBytes)
            XCTAssertEqual(after.histories[fixture.otherAlias.storageKey], before.histories[fixture.otherAlias.storageKey])
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authoredBefore)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try reopened.reconcile(requestID: requestID, owner: reopened.ownerHandle()).cleanup, .committed)
            print("S1_EFFECT_COMPLETED|\(fixture.roots.candidate.rawValue)")
        }
    }
    func testS1AuthorityCommitRefusalNeverStartsLocalEffect() throws {
        try each { fixture in
            var effectBoundaries = 0, authorityAttempts = 0
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                switch boundary {
                case .authorityBeforeCommit: authorityAttempts += 1; throw MutationTestError.injected
                case .afterIntent, .afterReservation, .beforeDeletion, .afterDeletion: effectBoundaries += 1
                default: break
                }
            })
            let authorityBefore = try self.bytes(fixture, fixture.roots.authority)
            let observationBefore = try self.bytes(fixture, fixture.roots.observations)
            let authoredBefore = try self.bytes(fixture, fixture.roots.authored)
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project,
                namespaceID: fixture.target, owner: c.ownerHandle())
            let result = try c.submit(command, owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .notRecorded); XCTAssertEqual(result.denial, .notAccepted)
            XCTAssertEqual(authorityAttempts, 1); XCTAssertEqual(effectBoundaries, 0)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), authorityBefore)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationBefore)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authoredBefore)
            let snapshot = try ContextRecoveryAuthorityMachine.mutationSnapshot(self.physicalPayload(fixture, fixture.roots.authority))
            XCTAssertTrue(snapshot.entries.isEmpty); XCTAssertTrue(snapshot.retiredNamespaces.isEmpty)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try reopened.reconcile(requestID: command.requestID, owner: reopened.ownerHandle()).cleanup, .notRecorded)
            guard case .admission(true) = try reopened.read(.admission(fixture.alias), owner: reopened.ownerHandle()) else {
                throw MutationTestError.failed
            }
            print("S1_AUTHORITY_REFUSAL_NO_EFFECT|\(fixture.roots.candidate.rawValue)")
        }
    }
    func testS1LostIntentAcknowledgmentDoesNotReserveOrDelete() throws {
        try each { fixture in
            var effectBoundaries = 0, authorityPublications = 0
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                switch boundary {
                case .authorityAfterCommit: authorityPublications += 1; throw MutationTestError.injected
                case .afterReservation, .beforeDeletion, .afterDeletion: effectBoundaries += 1
                default: break
                }
            })
            let observationsBefore = try self.bytes(fixture, fixture.roots.observations)
            let authoredBefore = try self.bytes(fixture, fixture.roots.authored)
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project,
                namespaceID: fixture.target, owner: c.ownerHandle())
            let result = try c.submit(command, owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .pendingUnreserved); XCTAssertEqual(result.denial, .accepted)
            XCTAssertEqual(authorityPublications, 1); XCTAssertEqual(effectBoundaries, 0)
            let snapshot = try ContextRecoveryAuthorityMachine.mutationSnapshot(self.physicalPayload(fixture, fixture.roots.authority))
            XCTAssertTrue(snapshot.retiredNamespaces.contains(.init(projectID: fixture.project, namespaceID: fixture.target)))
            let entry = snapshot.entries.first { $0.intent.id == command.requestID }
            XCTAssertEqual(entry?.status, .intentRecorded); XCTAssertNil(entry?.effectID)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationsBefore)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authoredBefore)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try reopened.reconcile(requestID: command.requestID, owner: reopened.ownerHandle()).cleanup, .pendingUnreserved)
            guard case .admission(false) = try reopened.read(.admission(fixture.alias), owner: reopened.ownerHandle()) else {
                throw MutationTestError.failed
            }
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationsBefore)
            print("S1_LOST_ACK_DENIAL_NO_EFFECT|\(fixture.roots.candidate.rawValue)")
        }
    }
    func testManagedExportPreviewAPIKeepsArchivesDistinct() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let authoredBefore = try self.bytes(fixture, fixture.roots.authored)
            let observationsBefore = try self.bytes(fixture, fixture.roots.observations)
            guard case .exportPreview(let authored) = try c.read(.authoredExportPreview(projectID: fixture.project), owner: c.ownerHandle()),
                  case .exportPreview(let observed) = try c.read(.observationExportPreview(projectID: fixture.project), owner: c.ownerHandle()) else {
                throw MutationTestError.failed
            }
            XCTAssertEqual(authored.projectID, fixture.project); XCTAssertEqual(authored.kind, .authored)
            XCTAssertEqual(observed.projectID, fixture.project); XCTAssertEqual(observed.kind, .observations)
            // Match incumbent AuthoredWorkCodec's numeric-date strategy; do not alter production codecs.
            let decoder = JSONDecoder()
            let authoredDocument = try decoder.decode(MutationExportPreviewDocument.self, from: authored.bytes)
            let observedDocument = try decoder.decode(MutationExportPreviewDocument.self, from: observed.bytes)
            XCTAssertEqual(authoredDocument.schema, "aurelian.fixture-managed-export-preview.v1")
            XCTAssertEqual(authoredDocument.kind, "authored"); XCTAssertNil(authoredDocument.observationArchive)
            XCTAssertEqual(authoredDocument.authoredLedger?.works.count, 1)
            XCTAssertEqual(observedDocument.kind, "observations"); XCTAssertNil(observedDocument.authoredLedger)
            XCTAssertEqual(observedDocument.observationArchive?.envelopes.count, 2)
            XCTAssertEqual(observedDocument.observationArchive?.schema, "aurelian.native-observation.archive.v1")
            for preview in [authored, observed] {
                XCTAssertThrowsError(try AuthoredWorkCodec.decodeLedger(preview.bytes))
                XCTAssertThrowsError(try ContextQualifiedObservationLedger.decode(preview.bytes))
                XCTAssertThrowsError(try ContextCheckpointBackupSnapshot.inspectNativeDocument(preview.bytes))
            }
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authoredBefore)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationsBefore)
        }
    }
    func testManagedBackupDiagnosticAPIReturnsCountsNotSnapshot() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            guard case .backupDiagnostic(let diagnostic) = try c.read(.backupDiagnostic, owner: c.ownerHandle()) else {
                throw MutationTestError.failed
            }
            XCTAssertEqual(diagnostic.inspection.works, 1); XCTAssertEqual(diagnostic.inspection.receipts, 1)
            XCTAssertEqual(diagnostic.inspection.aliases, 1); XCTAssertEqual(diagnostic.inspection.namespaces, 2)
            XCTAssertEqual(diagnostic.inspection.observations, 2); XCTAssertEqual(diagnostic.inspection.deletedNamespaces, 0)
            XCTAssertEqual(Mirror(reflecting: diagnostic).children.compactMap { $0.label }, ["inspection"])
            let oldSources = try ContextCheckpointBackupSources(authoredRoot: fixture.roots.authored,
                observationRoot: fixture.roots.observations, candidate: fixture.roots.candidate)
            XCTAssertThrowsError(try oldSources.capture()) { XCTAssertEqual($0 as? ContextCheckpointBackupError, .unsupportedSchema) }
        }
    }
    private func preview(_ c: ContextNativeMutationCoordinator, _ request: NativeManagedRead) throws -> (NativeManagedExportPreview, MutationExportPreviewDocument) {
        guard case .exportPreview(let result) = try c.read(request, owner: c.ownerHandle()) else { throw MutationTestError.failed }
        return (result, try JSONDecoder().decode(MutationExportPreviewDocument.self, from: result.bytes))
    }
    func testManagedRejectedCleanupCannotExportDeniedPayloadOrDiagnoseBackup() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed,
                fault: { if $0 == .beforeDeletion { throw MutationTestError.failed } })
            let authoredBefore = try self.preview(c, .authoredExportPreview(projectID: fixture.project)).0.bytes
            let observationsBefore = try self.bytes(fixture, fixture.roots.observations)
            let result = try c.submit(c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()), owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .rejectedNoLocalCommit); XCTAssertEqual(result.denial, .accepted)
            XCTAssertThrowsError(try c.read(.observationExportPreview(projectID: fixture.project), owner: c.ownerHandle())) {
                XCTAssertEqual($0 as? NativeMutationFailure, .wrongScope)
            }
            XCTAssertThrowsError(try c.read(.backupDiagnostic, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .wrongScope) }
            XCTAssertEqual(try self.preview(c, .authoredExportPreview(projectID: fixture.project)).0.bytes, authoredBefore)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observationsBefore)
        }
    }
    func testManagedPendingIntentCannotExportDeniedPayloadOrDiagnoseBackup() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed,
                fault: { if $0 == .afterIntent { throw MutationTestError.failed } })
            let result = try c.submit(c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()), owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .pendingUnreserved); XCTAssertEqual(result.denial, .accepted)
            XCTAssertThrowsError(try c.read(.observationExportPreview(projectID: fixture.project), owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.read(.backupDiagnostic, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .inconsistent) }
            XCTAssertEqual(try self.preview(c, .authoredExportPreview(projectID: fixture.project)).1.authoredLedger?.works.count, 1)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertThrowsError(try reopened.read(.observationExportPreview(projectID: fixture.project), owner: reopened.ownerHandle()))
            XCTAssertThrowsError(try reopened.read(.backupDiagnostic, owner: reopened.ownerHandle()))
        }
    }
    func testManagedPurgedExportPreservesHistoricalAliasAndUnaffectedOriginalBytes() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let before = try self.preview(c, .observationExportPreview(projectID: fixture.project)).1
            let authoredBefore = try self.preview(c, .authoredExportPreview(projectID: fixture.project)).0.bytes
            let result = try c.submit(c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()), owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .committed); XCTAssertEqual(result.denial, .accepted)
            let observed = try self.preview(c, .observationExportPreview(projectID: fixture.project)).1
            XCTAssertEqual(observed.observationArchive?.envelopes.count, 1)
            XCTAssertEqual(observed.observationArchive?.envelopes.first?.alias, fixture.otherAlias)
            XCTAssertEqual(observed.observationArchive?.envelopes.first?.originalEventBytes,
                before.observationArchive?.envelopes.first(where: { $0.alias == fixture.otherAlias })?.originalEventBytes)
            let tombstone = observed.observationArchive?.namespaces.first(where: { $0.id == fixture.target })
            XCTAssertEqual(tombstone?.payloadsDeleted, true); XCTAssertEqual(tombstone?.revoked, true)
            let authored = try self.preview(c, .authoredExportPreview(projectID: fixture.project))
            XCTAssertEqual(authored.0.bytes, authoredBefore)
            XCTAssertEqual(authored.1.authoredLedger?.aliases[fixture.alias.storageKey], fixture.workKey)
            guard case .admission(false) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else {
                throw MutationTestError.failed
            }
            guard case .backupDiagnostic(let diagnostic) = try c.read(.backupDiagnostic, owner: c.ownerHandle()) else { throw MutationTestError.failed }
            XCTAssertEqual(diagnostic.inspection.observations, 1); XCTAssertEqual(diagnostic.inspection.deletedNamespaces, 1)
            XCTAssertEqual(diagnostic.inspection.aliases, 1); XCTAssertEqual(diagnostic.inspection.receipts, 1)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try self.preview(reopened, .observationExportPreview(projectID: fixture.project)).0.bytes,
                try self.preview(c, .observationExportPreview(projectID: fixture.project)).0.bytes)
        }
    }
    func testManagedScopedExportDoesNotLeakOtherProjectAndPreservesUnaffectedScope() throws {
        try each { fixture in
            let project = UUID(), namespace = UUID()
            var observations = try ContextQualifiedObservationLedger.decode(fixture.seed.observationCheckpointBytes)
            observations.namespaces[namespace.uuidString] = .init(id: namespace, projectID: project,
                adapter: .liveProducer, origin: .nativeFreshIngress)
            let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: namespace,
                sourceNamespace: ContextObservationAdapterNamespace.liveProducer.rawValue, externalWorkID: fixture.alias.externalWorkID)
            guard let original = observations.histories[fixture.alias.storageKey]?.first else { throw MutationTestError.failed }
            let envelope = ContextQualifiedObservationEnvelope(alias: alias,
                originalEventBytes: original.value.originalEventBytes, digest: original.value.digest)
            observations.histories[alias.storageKey] = [original.key: envelope]
            var authoredLedger = try AuthoredWorkCodec.decodeLedger(fixture.seed.authoredCheckpointBytes)
            let otherWork = AuthoredWorkKey.minted(projectID: project)
            _ = try AuthoredWorkReducer.apply(.init(id: UUID(), work: otherWork, expectedVersion: .init(0), mutation: .create(title: "Other project authored work")), to: &authoredLedger)
            _ = try AuthoredWorkReducer.apply(.init(id: UUID(), work: otherWork, expectedVersion: .init(1), mutation: .associate(alias)), to: &authoredLedger)
            let otherRequest = AuthoredRequest(id: UUID(), work: otherWork, expectedVersion: .init(2),
                mutation: .saveMandate(.init(purpose: "Other project independent body"), accept: true, expectedHead: nil))
            let otherReceipt = try AuthoredWorkReducer.apply(otherRequest, to: &authoredLedger)
            authoredLedger.receipts[otherRequest.id.uuidString] = .init(fingerprint: ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(otherRequest)), receipt: otherReceipt)
            let seed = NativeMutationFixtureSeed(registeredProjectIDs: [fixture.project, project], authoredCheckpointBytes: try AuthoredWorkCodec.encode(authoredLedger),
                observationCheckpointBytes: try AuthoredWorkCodec.encode(observations))
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: seed,
                fault: { if $0 == .afterIntent { throw MutationTestError.failed } })
            let authored = try self.preview(c, .authoredExportPreview(projectID: fixture.project)).1
            guard let scoped = authored.authoredLedger else { throw MutationTestError.failed }
            XCTAssertEqual(Set(scoped.works.values.map { $0.key.projectID }), [fixture.project])
            XCTAssertEqual(Set(scoped.aliases.values.map { $0.projectID }), [fixture.project])
            XCTAssertEqual(Set(scoped.receipts.values.map { $0.receipt.work.projectID }), [fixture.project])
            XCTAssertEqual(try self.preview(c, .authoredExportPreview(projectID: project)).1.authoredLedger?.works.first?.value.key, otherWork)
            let unaffected = try self.preview(c, .observationExportPreview(projectID: project)).0.bytes
            XCTAssertEqual(try self.preview(c, .observationExportPreview(projectID: project)).1.observationArchive?.envelopes.first?.alias, alias)
            _ = try c.submit(c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()), owner: c.ownerHandle())
            XCTAssertEqual(try self.preview(c, .observationExportPreview(projectID: project)).0.bytes, unaffected)
            XCTAssertThrowsError(try c.read(.observationExportPreview(projectID: fixture.project), owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.read(.authoredExportPreview(projectID: UUID()), owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.read(.observationExportPreview(projectID: UUID()), owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.read(.backupDiagnostic, owner: c.ownerHandle()))
        }
    }
    func testManagedUnexplainedCleanupDriftNeverBecomesExportOrBackupGrant() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if boundary == .beforeDeletion {
                    try self.alterEnvelope(fixture, root: fixture.roots.observations) { envelope in
                        guard let text = envelope["payload"] as? String, let bytes = Data(base64Encoded: text) else { throw MutationTestError.failed }
                        var ledger = try ContextQualifiedObservationLedger.decode(bytes)
                        ledger.namespaces[fixture.other.uuidString]?.revoked = true
                        let changed = try AuthoredWorkCodec.encode(ledger)
                        envelope["payload"] = changed.base64EncodedString(); envelope["payloadDigest"] = ContextWorkHash.sha256Hex(changed)
                    }
                    throw MutationTestError.failed
                }
            })
            let result = try c.submit(c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()), owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .inconsistent); XCTAssertEqual(result.denial, .accepted)
            let authorityBefore = try self.bytes(fixture, fixture.roots.authority)
            for request in [NativeManagedRead.observationExportPreview(projectID: fixture.project), .backupDiagnostic] {
                XCTAssertThrowsError(try c.read(request, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .inconsistent) }
            }
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), authorityBefore)
        }
    }
    func testManagedExportReturnHoldsSharedGateAgainstIndependentDenial() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let group = DispatchGroup(), output = MutationTestResult<NativeManagedReadResult>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: {
                if $0 == .beforeExportPreviewPublication {
                    arrived.signal(); guard release.wait(timeout: .now() + 5) == .success else { throw MutationTestError.failed }
                }
            })
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let command = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: other.ownerHandle())
            group.enter(); DispatchQueue.global().async {
                output.set(Result { try c.read(.observationExportPreview(projectID: fixture.project), owner: c.ownerHandle()) }); group.leave()
            }
            XCTAssertEqual(arrived.wait(timeout: .now() + 5), .success)
            XCTAssertThrowsError(try other.submit(command, owner: other.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .busy) }
            release.signal(); XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
            guard case .exportPreview(let previous) = try output.get() else { throw MutationTestError.failed }
            XCTAssertEqual(try JSONDecoder().decode(MutationExportPreviewDocument.self, from: previous.bytes).observationArchive?.envelopes.count, 2)
            XCTAssertEqual(try other.submit(command, owner: other.ownerHandle()).cleanup, .committed)
            XCTAssertEqual(try self.preview(other, .observationExportPreview(projectID: fixture.project)).1.observationArchive?.envelopes.count, 1)
            // Previously returned bytes are a historical copy, not revocable live eligibility.
            XCTAssertEqual(try JSONDecoder().decode(MutationExportPreviewDocument.self, from: previous.bytes).observationArchive?.envelopes.count, 2)
        }
    }
    func testManagedBackupDiagnosticReturnHoldsSharedGateAgainstIndependentDenial() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let group = DispatchGroup(), output = MutationTestResult<NativeManagedReadResult>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: {
                if $0 == .beforeBackupDiagnosticPublication {
                    arrived.signal(); guard release.wait(timeout: .now() + 5) == .success else { throw MutationTestError.failed }
                }
            })
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let command = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: other.ownerHandle())
            group.enter(); DispatchQueue.global().async {
                output.set(Result { try c.read(.backupDiagnostic, owner: c.ownerHandle()) }); group.leave()
            }
            XCTAssertEqual(arrived.wait(timeout: .now() + 5), .success)
            XCTAssertThrowsError(try other.submit(command, owner: other.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .busy) }
            release.signal(); XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
            guard case .backupDiagnostic(let prior) = try output.get() else { throw MutationTestError.failed }
            XCTAssertEqual(prior.inspection.observations, 2)
            XCTAssertEqual(try other.submit(command, owner: other.ownerHandle()).cleanup, .committed)
            guard case .backupDiagnostic(let current) = try other.read(.backupDiagnostic, owner: other.ownerHandle()) else { throw MutationTestError.failed }
            XCTAssertEqual(current.inspection.observations, 1); XCTAssertEqual(prior.inspection.observations, 2)
        }
    }
    func testManagedBackupCaptureReleasesBothReservationsBeforeValidationHook() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), group = DispatchGroup(), writer = MutationTestResult<Bool>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: {
                if $0 == .afterBackupPairCapture {
                    if fixture.roots.candidate == .bundle {
                        // Bundle locks require an independent process control, not merely another instance/thread.
                        // Joined, read-only, two-second-bounded actor; no managed lifecycle call or body write.
                        let process = Process(), stdout = Pipe(), stderr = Pipe()
                        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                        let helper = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                            .appendingPathComponent("tools/native_backup_lock_probe.py")
                        process.arguments = [helper.path, fixture.roots.observations.appendingPathComponent("writer.lock").path,
                            fixture.roots.authored.appendingPathComponent("writer.lock").path]
                        process.standardOutput = stdout; process.standardError = stderr
                        try process.run(); process.waitUntilExit()
                        let text = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                        let errors = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                        XCTAssertEqual(process.terminationStatus, 0, "Independent bundle reservation probe: \(text) \(errors)")
                        XCTAssertEqual(text, "BOTH_BUNDLE_RESERVATIONS_RELEASED\n")
                    }
                    arrived.signal(); XCTAssertEqual(group.wait(timeout: .now() + 2), .success,
                        "Physical observation/authored reservations must be released before hook/validation")
                }
            })
            let authored = try self.bytes(fixture, fixture.roots.authored), observations = try self.bytes(fixture, fixture.roots.observations)
            // Trusted test-only physical writer is intentionally outside managed admission.
            // No coordinator/lifecycle call is made from a source reservation callback.
            group.enter(); DispatchQueue.global().async {
                writer.set(Result {
                    guard arrived.wait(timeout: .now() + 5) == .success else { throw MutationTestError.failed }
                    for (root, data) in [(fixture.roots.observations, observations), (fixture.roots.authored, authored)] {
                        let backend = try fixture.roots.candidate.open(root: root)
                        try backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(data), data: data)
                    }
                    return true
                }); group.leave()
            }
            _ = try c.read(.backupDiagnostic, owner: c.ownerHandle())
            XCTAssertEqual(group.wait(timeout: .now() + 5), .success); XCTAssertEqual(try writer.get(), true)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authored)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observations)
        }
    }
    func testManagedExportBackupRejectForeignOwnerAndMissingGateWithoutRepair() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let requests: [NativeManagedRead] = [.authoredExportPreview(projectID: fixture.project),
                .observationExportPreview(projectID: fixture.project), .backupDiagnostic]
            for request in requests {
                XCTAssertThrowsError(try c.read(request, owner: other.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .wrongOwner) }
            }
            let authored = try self.bytes(fixture, fixture.roots.authored), observations = try self.bytes(fixture, fixture.roots.observations)
            let gate = fixture.roots.authority.appendingPathComponent("native-mutation.lock")
            try FileManager.default.removeItem(at: gate)
            for request in requests { XCTAssertThrowsError(try c.read(request, owner: c.ownerHandle())) }
            XCTAssertFalse(FileManager.default.fileExists(atPath: gate.path))
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), authored)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), observations)
        }
    }
    func testManagedUnresolvedEmptyNamespaceStillBlocksAllRootBackupDiagnostic() throws {
        try each { fixture in
            let empty = UUID()
            var ledger = try ContextQualifiedObservationLedger.decode(fixture.seed.observationCheckpointBytes)
            ledger.namespaces[empty.uuidString] = .init(id: empty, projectID: fixture.project, adapter: .liveProducer, origin: .nativeFreshIngress)
            let seed = NativeMutationFixtureSeed(registeredProjectIDs: [fixture.project], authoredCheckpointBytes: fixture.seed.authoredCheckpointBytes,
                observationCheckpointBytes: try AuthoredWorkCodec.encode(ledger))
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: seed,
                fault: { if $0 == .afterIntent { throw MutationTestError.failed } })
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: empty, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(command, owner: c.ownerHandle()).cleanup, .pendingUnreserved)
            // No denied event body exists, and the physical pair still equals authority's head.
            // The unresolved-intent guard must independently deny the all-root diagnostic.
            XCTAssertThrowsError(try c.read(.backupDiagnostic, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .inconsistent) }
            XCTAssertEqual(try self.preview(c, .observationExportPreview(projectID: fixture.project)).1.observationArchive?.envelopes.count, 2)
        }
    }
    func testManagedPurgedReceiptWithoutOutcomeDoesNotBecomeBackupDiagnosticGrant() throws {
        try each { fixture in
            var failOutcome = false
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if boundary == .afterDeletion { failOutcome = true }
                if boundary == .authorityBeforeCommit && failOutcome { throw MutationTestError.injected }
            })
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertThrowsError(try c.submit(command, owner: c.ownerHandle()))
            let observed = try self.preview(c, .observationExportPreview(projectID: fixture.project)).1
            XCTAssertEqual(observed.observationArchive?.envelopes.count, 1)
            XCTAssertEqual(observed.observationArchive?.namespaces.first(where: { $0.id == fixture.target })?.payloadsDeleted, true)
            XCTAssertThrowsError(try c.read(.backupDiagnostic, owner: c.ownerHandle()))
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertThrowsError(try reopened.read(.backupDiagnostic, owner: reopened.ownerHandle()))
            XCTAssertEqual(try reopened.reconcile(requestID: command.requestID, owner: reopened.ownerHandle()).cleanup, .committed)
            guard case .backupDiagnostic(let diagnostic) = try reopened.read(.backupDiagnostic, owner: reopened.ownerHandle()) else { throw MutationTestError.failed }
            XCTAssertEqual(diagnostic.inspection.observations, 1)
        }
    }
    func testManagedExportBackupReadsRemainBackgroundOnly() throws {
        for candidate in ContextCheckpointBackupCandidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("NativeMutationBackground-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            let fixture = try MutationFixture(root, candidate)
            let c = try background { try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed) }
            for request in [NativeManagedRead.authoredExportPreview(projectID: fixture.project),
                            .observationExportPreview(projectID: fixture.project), .backupDiagnostic] {
                XCTAssertThrowsError(try c.read(request, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .mainThread) }
            }
            print("MUTATION_FIXTURE_COMPLETE|\(name)|\(candidate.rawValue)")
        }
    }
    func testFrozenAPIRequiresNativeCoordinator() {
        let _: ContextNativeMutationCoordinator.Type = ContextNativeMutationCoordinator.self
    }
    func testManagedSelectedReadCandidateRequiresFinalPublicationAPI() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            XCTAssertNil(slot.snapshot(for: selection), "An opaque candidate is not a published page")
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .published)
            XCTAssertEqual(request.ticket.result, .published)
            XCTAssertEqual(slot.snapshot(for: selection)?.rows.count, 1)
        }
    }
    func testManagedFinalPublicationRejectsPersistedDenialWithPayloadStillPresent() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project], fault: { boundary in
                if case .afterIntent = boundary { throw MutationTestError.injected }
            })
            let before = try self.bytes(fixture, fixture.roots.observations)
            let command = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: other.ownerHandle())
            XCTAssertEqual(try other.submit(command, owner: other.ownerHandle()).cleanup, .pendingUnreserved)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), before)
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .stale,
                           "Final publication must reject a candidate captured before durable denial")
            XCTAssertEqual(request.ticket.result, .stale)
            XCTAssertNil(slot.snapshot(for: selection), "Denied pending result reached the fixed slot")
            let fresh = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let freshCandidate = try c.prepareSelectedRead(fresh.binding, owner: c.ownerHandle())
            XCTAssertEqual(try c.publishSelectedRead(freshCandidate, binding: fresh.binding, ticket: fresh.ticket, owner: c.ownerHandle()), .published)
            guard case .admission(false) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else {
                XCTFail("Authored publication renewed observation eligibility"); return
            }
        }
    }
    func testManagedPublicationGateExcludesIndependentDenialThroughSlot() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let result = MutationTestResult<AuthoredScheduledReadOutcome>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .beforeSelectedReadPublication = boundary {
                    arrived.signal()
                    guard release.wait(timeout: .now() + 10) == .success else { throw MutationTestError.failed }
                }
            })
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let command = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: other.ownerHandle())
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, lifetimeMilliseconds: 5000, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            DispatchQueue.global().async {
                result.set(Result { try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()) })
                done.signal()
            }
            guard arrived.wait(timeout: .now() + 10) == .success else { release.signal(); throw MutationTestError.failed }
            XCTAssertThrowsError(try other.submit(command, owner: other.ownerHandle())) {
                XCTAssertEqual($0 as? NativeMutationFailure, .busy, "Independent denial crossed the final publication fence")
            }
            XCTAssertNil(slot.snapshot(for: selection))
            release.signal()
            guard done.wait(timeout: .now() + 10) == .success else { throw MutationTestError.failed }
            XCTAssertEqual(try result.get(), .published)
            XCTAssertEqual(slot.snapshot(for: selection)?.rows.count, 1)
            XCTAssertEqual(try other.submit(command, owner: other.ownerHandle()).cleanup, .committed)
            guard case .admission(false) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else {
                XCTFail("Denial failed after earlier legal publication"); return
            }
            // Already-published independent authored copies are not retroactively erased.
            XCTAssertEqual(slot.snapshot(for: selection)?.rows.count, 1)
        }
    }
    func testManagedPublicationRejectsDenialAndPurgeAfterWarmReads() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            for _ in 0..<2 {
                guard case .envelopes(let page) = try c.read(.envelopes(fixture.alias, after: nil, maximumRecords: 32, maximumBodyBytes: 262144), owner: c.ownerHandle()) else { throw MutationTestError.failed }
                XCTAssertEqual(page.envelopes.count, 1)
            }
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let command = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: other.ownerHandle())
            XCTAssertEqual(try other.submit(command, owner: other.ownerHandle()).cleanup, .committed)
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .stale)
            XCTAssertNil(slot.snapshot(for: selection))
            for _ in 0..<2 {
                XCTAssertThrowsError(try c.read(.envelopes(fixture.alias, after: nil, maximumRecords: 32, maximumBodyBytes: 262144), owner: c.ownerHandle()))
            }
            guard case .envelopes(let unaffected) = try c.read(.envelopes(fixture.otherAlias, after: nil, maximumRecords: 32, maximumBodyBytes: 262144), owner: c.ownerHandle()) else { throw MutationTestError.failed }
            XCTAssertEqual(unaffected.envelopes.count, 1)
        }
    }
    func testManagedPublicationRejectsChangedObservationPhysicalStamp() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            // Privileged fixture change preserves the inner payload but changes physical bytes.
            try self.alterEnvelope(fixture, root: fixture.roots.observations) { $0["sequence"] = "1" }
            let changed = try self.bytes(fixture, fixture.roots.observations)
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .stale)
            XCTAssertNil(slot.snapshot(for: selection))
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), changed)
        }
    }
    func testManagedPublicationRejectsReopenedClientAndBorrowedTicket() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertThrowsError(try reopened.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: reopened.ownerHandle())) {
                XCTAssertEqual($0 as? NativeMutationFailure, .wrongOwner)
            }
            XCTAssertThrowsError(try reopened.beginSelectedRead(slot: slot, selection: selection, owner: reopened.ownerHandle()))
            let another = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            XCTAssertThrowsError(try c.publishSelectedRead(candidate, binding: request.binding, ticket: another.ticket, owner: c.ownerHandle())) {
                XCTAssertEqual($0 as? NativeMutationFailure, .wrongOwner)
            }
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .stale)
            XCTAssertNil(slot.snapshot(for: selection))
        }
    }
    func testManagedPublicationChecksLateCancellationAtTicket() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let result = MutationTestResult<AuthoredScheduledReadOutcome>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .beforeSelectedReadPublication = boundary {
                    arrived.signal(); guard release.wait(timeout: .now() + 10) == .success else { throw MutationTestError.failed }
                }
            })
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, lifetimeMilliseconds: 5000, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            DispatchQueue.global().async {
                result.set(Result { try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()) }); done.signal()
            }
            guard arrived.wait(timeout: .now() + 10) == .success else { release.signal(); throw MutationTestError.failed }
            request.ticket.cancelNativeRead()
            release.signal()
            guard done.wait(timeout: .now() + 10) == .success else { throw MutationTestError.failed }
            XCTAssertEqual(try result.get(), .canceled)
            XCTAssertEqual(request.ticket.result, .canceled)
            XCTAssertNil(slot.snapshot(for: selection))
        }
    }
    func testManagedPublicationSamplesDeadlineAtFinalTicket() throws {
        try each { fixture in
            let clock = MutationPublicationClock()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .beforeSelectedReadPublication = boundary { clock.set(100_000_010) }
            }, clock: { clock.get() })
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, lifetimeMilliseconds: 100, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .expired)
            XCTAssertEqual(request.ticket.result, .expired)
            XCTAssertNil(slot.snapshot(for: selection))
        }
    }
    func testManagedPublicationRejectsSelectionReplacementAndDiscard() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let first = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: first, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: first, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            let next = AuthoredSelectionContext(windowID: first.windowID, generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            slot.replaceSelection(next)
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .stale)
            XCTAssertNil(slot.snapshot(for: next))
            let fresh = try c.beginSelectedRead(slot: slot, selection: next, owner: c.ownerHandle())
            let freshCandidate = try c.prepareSelectedRead(fresh.binding, owner: c.ownerHandle())
            slot.discard()
            XCTAssertEqual(try c.publishSelectedRead(freshCandidate, binding: fresh.binding, ticket: fresh.ticket, owner: c.ownerHandle()), .stale)
            XCTAssertNil(slot.snapshot(for: next))
        }
    }
    func testManagedPublicationNeverRepublishesCompletedTicket() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .published)
            slot.discard()
            XCTAssertEqual(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()), .published)
            XCTAssertNil(slot.snapshot(for: selection), "Historical acknowledgment repopulated a discarded slot")
            request.ticket.cancelNativeRead()
            XCTAssertEqual(request.ticket.result, .published, "Late cancellation rewrote an already-published outcome")
        }
    }
    func testManagedPublicationMissingAuthorityGateCannotPublishOrRepair() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            let slot = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            let request = try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle())
            let candidate = try c.prepareSelectedRead(request.binding, owner: c.ownerHandle())
            let gate = fixture.roots.authority.appendingPathComponent("native-mutation.lock")
            try FileManager.default.removeItem(at: gate)
            XCTAssertThrowsError(try c.publishSelectedRead(candidate, binding: request.binding, ticket: request.ticket, owner: c.ownerHandle()))
            XCTAssertNil(request.ticket.result)
            XCTAssertNil(slot.snapshot(for: selection))
            XCTAssertFalse(FileManager.default.fileExists(atPath: gate.path))
        }
    }
    func testManagedPublicationSlotCapacityScopeAndClockOverflow() throws {
        try each { fixture in
            let clock = MutationPublicationClock()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, clock: { clock.get() })
            let selection = AuthoredSelectionContext(windowID: UUID(), generation: UUID(), projectID: fixture.project, work: fixture.workKey)
            XCTAssertThrowsError(try c.makeSelectedReadSlot(selection: .init(windowID: UUID(), generation: UUID(), projectID: UUID(), work: fixture.workKey), owner: c.ownerHandle()))
            var slots: [NativeManagedSelectedReadSlot] = []
            for _ in 0..<32 { slots.append(try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())) }
            XCTAssertThrowsError(try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .metadataFull) }
            guard let slot = slots.first else { throw MutationTestError.failed }
            XCTAssertThrowsError(try c.beginSelectedRead(slot: slot, selection: selection, lifetimeMilliseconds: 5001, owner: c.ownerHandle()))
            clock.set(UInt64.max)
            XCTAssertThrowsError(try c.beginSelectedRead(slot: slot, selection: selection, owner: c.ownerHandle()))
            slots.removeLast()
            let replacement = try c.makeSelectedReadSlot(selection: selection, owner: c.ownerHandle())
            XCTAssertNil(replacement.snapshot(for: selection))
        }
    }
    func testMainThreadDenied() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NoMainMutation-\(UUID().uuidString)")
        let fixture = try MutationFixture(root, .bundle)
        XCTAssertThrowsError(try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)) { error in
            XCTAssertEqual(error as? NativeMutationFailure, .mainThread)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }
    func testIntentInterruptionRemainsPendingAndNeverResumes() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .afterIntent = boundary { throw MutationTestError.injected }
            })
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(request, owner: c.ownerHandle()).cleanup, .pendingUnreserved)
            let before = try self.bytes(fixture, fixture.roots.observations)
            XCTAssertEqual(try c.submit(request, owner: c.ownerHandle()).cleanup, .pendingUnreserved)
            guard case .admission(false) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()),
                  case .admission(true) = try c.read(.admission(fixture.otherAlias), owner: c.ownerHandle()) else {
                XCTFail("Persisted denial must fence target before cleanup without harming other source"); return
            }
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let again = try reopened.prepareNamespaceDeletion(requestID: request.requestID, projectID: fixture.project, namespaceID: fixture.target, owner: reopened.ownerHandle())
            XCTAssertEqual(try reopened.submit(again, owner: reopened.ownerHandle()).cleanup, .pendingUnreserved)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), before)
        }
    }
    func testPersistedDenialFencesPresentPayload() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .afterIntent = boundary { throw MutationTestError.injected }
            })
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(command, owner: c.ownerHandle()).cleanup, .pendingUnreserved)
            guard case .admission(let granted) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else { throw MutationTestError.failed }
            XCTAssertFalse(granted, "A durable denial must fence still-present payload")
        }
    }
    func testReservedUnchangedStateRejectsButPreservesDenial() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .afterReservation = boundary { throw MutationTestError.injected }
            })
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            let before = try self.bytes(fixture, fixture.roots.observations)
            let rejected = try c.submit(request, owner: c.ownerHandle())
            XCTAssertEqual(rejected.cleanup, .rejectedNoLocalCommit); XCTAssertEqual(rejected.denial, .accepted)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), before)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let fresh = try reopened.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: reopened.ownerHandle())
            XCTAssertEqual(try reopened.submit(fresh, owner: reopened.ownerHandle()).cleanup, .committed)
        }
    }
    func testObservationLostAcknowledgmentReconcilesExactReceipt() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .observationAfterCommit = boundary { throw MutationTestError.injected }
            })
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(command, owner: c.ownerHandle()).cleanup, .committed)
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try reopened.reconcile(requestID: command.requestID, owner: reopened.ownerHandle()).cleanup, .committed)
        }
    }
    func testAuthorityLostIntentAcknowledgmentStillDenies() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .authorityAfterCommit = boundary { throw MutationTestError.injected }
            })
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(request, owner: c.ownerHandle()).cleanup, .pendingUnreserved)
            guard case .admission(false) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else { XCTFail("Lost intent ack erased denial"); return }
        }
    }
    func testReceiptRequiredForCommittedResult() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(command, owner: c.ownerHandle()).cleanup, .committed)
            let physical = try self.bytes(fixture, fixture.roots.observations)
            let object = try JSONSerialization.jsonObject(with: physical) as? [String: Any]
            XCTAssertEqual((object?["receipts"] as? [String: Any])?.count, 1)
        }
    }
    func testForeignOwnerCannotRead() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            XCTAssertThrowsError(try c.read(.pairDiagnostic, owner: other.ownerHandle()))
            XCTAssertThrowsError(try c.prepareNamespaceDeletion(requestID: UUID(), projectID: UUID(), namespaceID: fixture.target, owner: c.ownerHandle()))
        }
    }
    func testChangedRequestScopeAndStalePreparedCommandReject() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let original = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let changed = try other.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.other, owner: other.ownerHandle())
            XCTAssertEqual(try other.submit(changed, owner: other.ownerHandle()).cleanup, .committed)
            XCTAssertThrowsError(try c.submit(original, owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.prepareNamespaceDeletion(requestID: changed.requestID, projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle()))
            guard case .admission(true) = try c.read(.admission(fixture.alias), owner: c.ownerHandle()) else { XCTFail("Stale command mutated target"); return }
        }
    }
    func testNonTargetDriftIsPreservedAndNotCertified() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .afterDeletion = boundary {
                    try self.alterEnvelope(fixture, root: fixture.roots.observations) { object in
                        guard let text = object["payload"] as? String, let data = Data(base64Encoded: text) else { throw MutationTestError.failed }
                        var ledger = try ContextQualifiedObservationLedger.decode(data)
                        ledger.namespaces[fixture.other.uuidString]?.revoked = true
                        let changed = try AuthoredWorkCodec.encode(ledger)
                        object["payload"] = changed.base64EncodedString(); object["payloadDigest"] = ContextWorkHash.sha256Hex(changed)
                    }
                }
            })
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            let result = try c.submit(request, owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .inconsistent); XCTAssertEqual(result.denial, .accepted)
            let changed = try self.bytes(fixture, fixture.roots.observations)
            XCTAssertEqual(try c.reconcile(requestID: request.requestID, owner: c.ownerHandle()).cleanup, .inconsistent)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.observations), changed)
        }
    }
    func testOldCodecsAndOrdinaryStoresRejectManagedEnvelope() throws {
        try each { fixture in
            _ = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let authored = try fixture.roots.candidate.open(root: fixture.roots.authored)
            let observations = try fixture.roots.candidate.open(root: fixture.roots.observations)
            XCTAssertThrowsError(try AuthoredWorkCodec.decodeLedger(authored.read()))
            XCTAssertThrowsError(try ContextDurableObservationAdmission(backend: observations, registeredProjectIDs: [fixture.project]))
            XCTAssertThrowsError(try ContextRecoveryAuthorityMachine(backend: fixture.roots.candidate.open(root: fixture.roots.authority)))
            let before = try self.bytes(fixture, fixture.roots.authored)
            let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [fixture.project])
            guard case .rejected = store.submit(.init(id: UUID(), work: .minted(projectID: fixture.project), expectedVersion: .init(0), mutation: .create(title: "Must not write"))) else { XCTFail("Ordinary writer bypassed envelope"); return }
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authored), before)
        }
    }
    func testUnknownEnvelopeFieldsAndUnavailableRootsNeverReinitialize() throws {
        try each { fixture in
            _ = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            try self.alterEnvelope(fixture, root: fixture.roots.authority) { $0["unknownField"] = "cannot drop this" }
            let before = try self.bytes(fixture, fixture.roots.authority)
            XCTAssertThrowsError(try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project]))
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), before)
            try FileManager.default.removeItem(at: fixture.roots.authored)
            XCTAssertThrowsError(try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project]))
            XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.roots.authored.path))
        }
    }
    func testGateIsSharedByIndependentInstancesAndNotRecreated() throws {
        try each { fixture in
            let arrived = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let result = MutationTestResult<NativeMutationResult>()
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed, fault: { boundary in
                if case .afterIntent = boundary {
                    arrived.signal(); guard release.wait(timeout: .now() + 10) == .success else { throw MutationTestError.failed }
                }
            })
            let other = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [fixture.project])
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            DispatchQueue.global().async { result.set(Result { try c.submit(request, owner: c.ownerHandle()) }); done.signal() }
            guard arrived.wait(timeout: .now() + 10) == .success else { release.signal(); XCTFail("Writer never reached gate boundary"); throw MutationTestError.failed }
            XCTAssertThrowsError(try other.read(.pairDiagnostic, owner: other.ownerHandle())) { XCTAssertEqual($0 as? NativeMutationFailure, .busy) }
            release.signal()
            guard done.wait(timeout: .now() + 10) == .success else { XCTFail("Writer not joined"); throw MutationTestError.failed }
            XCTAssertEqual(try result.get().cleanup, .committed)
            let gate = fixture.roots.authority.appendingPathComponent("native-mutation.lock")
            try FileManager.default.removeItem(at: gate)
            XCTAssertThrowsError(try c.read(.pairDiagnostic, owner: c.ownerHandle()))
            XCTAssertFalse(FileManager.default.fileExists(atPath: gate.path))
        }
    }
    func testAuthoredBodiesAndReceiptsRemainIndependentOfObservationDeletion() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            guard case .associatedWork(let work) = try c.read(.associatedWork(fixture.alias), owner: c.ownerHandle()) else { XCTFail("Missing association result"); return }
            XCTAssertEqual(work, fixture.workKey)
            let request = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(request, owner: c.ownerHandle()).cleanup, .committed)
            XCTAssertThrowsError(try c.read(.associatedWork(fixture.alias), owner: c.ownerHandle()))
            guard case .authoredReceipt(let saved) = try c.read(.authoredReceipt(requestID: fixture.receiptID, projectID: fixture.project), owner: c.ownerHandle()),
                  case .selectedWork(let page) = try c.read(.selectedWork(fixture.workKey, after: nil, maximumRecords: 32, maximumBodyBytes: 262144), owner: c.ownerHandle()) else {
                XCTFail("Deletion incorrectly removed authored history"); return
            }
            XCTAssertEqual(saved?.receipt.requestID, fixture.receiptID); XCTAssertFalse(saved?.invalidated ?? true)
            XCTAssertEqual(page.page.rows.count, 1)
        }
    }
    func testFinalizedReplayAcknowledgesPriorPublicationAfterTrackedNativeHead() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let first = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(first, owner: c.ownerHandle()).cleanup, .committed)
            let second = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.other, owner: c.ownerHandle())
            XCTAssertEqual(try c.submit(second, owner: c.ownerHandle()).cleanup, .committed)
            let before = try self.bytes(fixture, fixture.roots.authority)
            XCTAssertEqual(try c.submit(first, owner: c.ownerHandle()).cleanup, .committed)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), before)
        }
    }
    func testEnvelopeSequenceOverflowRejectsBeforeIntentPublication() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            try self.alterEnvelope(fixture, root: fixture.roots.authority) { $0["sequence"] = String(UInt64.max) }
            let before = try self.bytes(fixture, fixture.roots.authority)
            let command = try c.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project, namespaceID: fixture.target, owner: c.ownerHandle())
            let result = try c.submit(command, owner: c.ownerHandle())
            XCTAssertEqual(result.cleanup, .notRecorded); XCTAssertEqual(result.denial, .notAccepted)
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), before)
        }
    }
    func testNativeRegistrationCannotBeReplacedAtReopen() throws {
        try each { fixture in
            _ = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let before = try self.bytes(fixture, fixture.roots.authority)
            XCTAssertThrowsError(try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots, registeredProjectIDs: [UUID()]))
            XCTAssertEqual(try self.bytes(fixture, fixture.roots.authority), before)
        }
    }
    func testBoundedEnvelopesAndInvalidReadBudgets() throws {
        try each { fixture in
            let c = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            guard case .envelopes(let page) = try c.read(.envelopes(fixture.alias, after: nil, maximumRecords: 1, maximumBodyBytes: 262144), owner: c.ownerHandle()) else { XCTFail("No bounded envelope result"); return }
            XCTAssertEqual(page.envelopes.count, 1); XCTAssertNil(page.nextCursor)
            XCTAssertThrowsError(try c.read(.envelopes(fixture.alias, after: nil, maximumRecords: 33, maximumBodyBytes: 262144), owner: c.ownerHandle()))
            XCTAssertThrowsError(try c.read(.envelopes(fixture.alias, after: nil, maximumRecords: 1, maximumBodyBytes: 1), owner: c.ownerHandle()))
        }
    }
    func testOwnedDeletionPreservesOtherNamespaceAndReconcilesOnReopen() throws {
        try each { fixture in
            let coordinator = try ContextNativeMutationCoordinator.createOwnedFixture(roots: fixture.roots, seed: fixture.seed)
            let owner = coordinator.ownerHandle()
            guard case .admission(true) = try coordinator.read(.admission(fixture.alias), owner: owner) else {
                XCTFail("Target must initially admit"); return
            }
            let command = try coordinator.prepareNamespaceDeletion(requestID: UUID(), projectID: fixture.project,
                namespaceID: fixture.target, owner: owner)
            let result = try coordinator.submit(command, owner: owner)
            XCTAssertEqual(result.cleanup, .committed)
            XCTAssertEqual(result.denial, .accepted)
            guard case .admission(false) = try coordinator.read(.admission(fixture.alias), owner: owner),
                  case .admission(true) = try coordinator.read(.admission(fixture.otherAlias), owner: owner) else {
                XCTFail("Denial crossed scope or target remained eligible"); return
            }
            let reopened = try ContextNativeMutationCoordinator.openExistingFixture(roots: fixture.roots,
                registeredProjectIDs: [fixture.project])
            XCTAssertEqual(try reopened.reconcile(requestID: command.requestID, owner: reopened.ownerHandle()).cleanup, .committed)
            XCTAssertThrowsError(try reopened.submit(command, owner: owner))
            XCTAssertEqual(try coordinator.submit(command, owner: owner).cleanup, .committed)
        }
    }
}
