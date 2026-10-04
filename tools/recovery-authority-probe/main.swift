// Disposable owned authority metadata fixture. Never opens app/production roots.
import Darwin
import Foundation

private let marker = "owned recovery authority fixture v1\n"
private enum ProbeError: Error { case arguments, fixture, timeout, injected }
private struct Fixture: Codable {
    let lineage: UUID, project: UUID, namespace: UUID, intentID: UUID, certificateID: UUID
    let pair: RecoveryAuthorityPair
    var intent: RecoveryAuthorityIntent { .init(id: intentID, projectID: project, kind: .retireNamespace(namespace)) }
    var next: RecoveryAuthorityCheckpoint { .init(authoredDigest: ContextWorkHash.sha256Hex(Data("next-authored".utf8)), observationDigest: pair.checkpoint.observationDigest) }
}
private struct Summary: Codable {
    let revision: AuthoredWorkVersion, coverageEpoch: AuthoredWorkVersion
    let stateDigest: String, status: RecoveryAuthorityIntentStatus?, retired: Bool
    let certificate: RecoveryAuthorityCertificateReceipt?
    let checkpoint: RecoveryAuthorityCheckpoint
}
private func emit(_ text: String) { FileHandle.standardOutput.write(Data((text + "\n").utf8)) }
private func execute() throws {
    let args = CommandLine.arguments
    guard args.count == 4 || args.count == 5,
          let candidate = ContextCheckpointBackupCandidate(rawValue: args[2]) else { throw ProbeError.arguments }
    let command = args[1], root = URL(fileURLWithPath: args[3], isDirectory: true)
    guard root.path.hasPrefix("/"), try String(contentsOf: root.appendingPathComponent(".recovery-authority-fixture"), encoding: .utf8) == marker else { throw ProbeError.fixture }
    let configURL = root.appendingPathComponent("fixture.json"), authorityRoot = root.appendingPathComponent("authority")
    if command == "initialize" {
        guard !FileManager.default.fileExists(atPath: configURL.path) else { throw ProbeError.fixture }
        let lineage = UUID(), project = UUID()
        let checkpoint = RecoveryAuthorityCheckpoint(authoredDigest: ContextWorkHash.sha256Hex(Data("authored".utf8)), observationDigest: ContextWorkHash.sha256Hex(Data("observations".utf8)))
        let fixture = Fixture(lineage: lineage, project: project, namespace: UUID(), intentID: UUID(), certificateID: UUID(),
            pair: .init(id: UUID(), lineage: lineage, checkpoint: checkpoint, projects: [project], liveNamespaces: [], authoredRecords: [], format: .fixtureCertifiedPair))
        let backend = try candidate.open(root: authorityRoot, create: true,
            initialData: ContextRecoveryAuthorityMachine.initialCheckpoint(lineage: lineage, projectIDs: [project], checkpoint: checkpoint, policy: .fixtureApproved))
        _ = try ContextRecoveryAuthorityMachine(backend: backend)
        try AuthoredWorkCodec.encode(fixture).write(to: configURL, options: .atomic)
        emit("INITIALIZED"); return
    }
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: configURL))
    let boundary = args.count == 5 ? args[4] : nil
    let fault: AuthoredCheckpointFault? = boundary.map { selected in
        { current in
            let name = current == .beforeCommit ? "beforeCommit" : "afterCommit"
            if name == selected {
                emit("AT_BOUNDARY|" + name)
                _ = DispatchSemaphore(value: 0).wait(timeout: .now() + 60)
                throw ProbeError.injected
            }
        }
    }
    let backend = try candidate.open(root: authorityRoot, fault: fault)
    let machine = try ContextRecoveryAuthorityMachine(backend: backend), owner = try machine.ownerHandle()
    switch command {
    case "intent": _ = try machine.recordIntent(fixture.intent, owner: owner, expectedRevision: machine.head().revision)
    case "reserve": _ = try machine.reserveEffect(id: fixture.intentID, owner: owner, expectedRevision: machine.head().revision)
    case "outcome":
        guard let binding = try machine.reconciliationBinding(id: fixture.intentID, owner: owner) else { throw ProbeError.fixture }
        _ = try machine.recordOutcome(.committed(fixture.next), binding: binding, owner: owner, expectedRevision: machine.head().revision)
    case "certify":
        if try machine.certificateReceipt(requestID: fixture.certificateID, pair: fixture.pair, owner: owner) == nil {
            _ = try machine.certify(machine.prepareCertification(fixture.pair, owner: owner), requestID: fixture.certificateID, owner: owner)
        }
    case "inspect": break
    default: throw ProbeError.arguments
    }
    struct StoredCheckpoint: Decodable { let checkpoint: RecoveryAuthorityCheckpoint }
    guard let bytes = try backend.read() else { throw ProbeError.fixture }
    let checkpoint = try JSONDecoder().decode(StoredCheckpoint.self, from: bytes).checkpoint
    let head = try machine.head()
    let summary = Summary(revision: head.revision, coverageEpoch: head.coverageEpoch, stateDigest: head.stateDigest,
        status: try machine.intentStatus(id: fixture.intentID), retired: try machine.namespaceIsRetired(.init(projectID: fixture.project, namespaceID: fixture.namespace)),
        certificate: try machine.certificateReceipt(requestID: fixture.certificateID, pair: fixture.pair, owner: owner), checkpoint: checkpoint)
    emit(String(decoding: try AuthoredWorkCodec.encode(summary), as: UTF8.self))
}
private final class Completion {
    private let lock = NSLock(); private var error: Error?
    func set(_ value: Error) { lock.lock(); error = value; lock.unlock() }
    func failed() -> Bool { lock.lock(); defer { lock.unlock() }; return error != nil }
}
private let result = Completion(), done = DispatchSemaphore(value: 0)
DispatchQueue.global().async {
    do { try execute() } catch { result.set(error); FileHandle.standardError.write(Data("FIXTURE_ERROR|\(error)\n".utf8)) }
    done.signal()
}
guard done.wait(timeout: .now() + 90) == .success else { exit(2) }
exit(result.failed() ? 1 : 0)
