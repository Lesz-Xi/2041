// Owned process boundaries/restore fixtures only; never linked into the app.
import Darwin
import Foundation

private enum ProbeError: Error { case arguments, ownership, outcome }
private let markerName = ".checkpoint-backup-fixture"
private let marker = "owned native checkpoint backup fixture v1\n"
private struct Fixture: Codable {
    let project: UUID
    let work: AuthoredWorkKey
    let sourceID: UUID
    let alias: AuthoredObservationAlias
    let original: Data
    let saved: AuthoredReceipt
    let seedSnapshot: UUID
    var targetSnapshot: UUID?
}
private struct Inspection: Codable {
    let snapshotID: UUID
    let authoredVersion: UInt64
    let observations: Int
    let aliases: Int
    let archived: Bool
    let exactCheckpointBytes: Bool
    let exactReceipt: Bool
    let originalEventBytes: Bool
}
private func output<T: Encodable>(_ value: T) throws {
    var bytes = try AuthoredWorkCodec.encode(value); bytes.append(10)
    FileHandle.standardOutput.write(bytes)
}
private func paused() throws {
    FileHandle.standardOutput.write(Data("READY\n".utf8))
    guard raise(SIGSTOP) == 0 else { throw ProbeError.outcome }
    // Owned parent either SIGKILLs this child or SIGCONTs it to finish the operation.
}
private func committed(_ value: AuthoredWriteResult) throws -> AuthoredReceipt {
    guard case .committed(let receipt) = value else { throw ProbeError.outcome }; return receipt
}
private func sources(_ root: URL, _ candidate: ContextCheckpointBackupCandidate) throws -> ContextCheckpointBackupSources {
    try .init(authoredRoot: root.appendingPathComponent("authored"), observationRoot: root.appendingPathComponent("observations"), candidate: candidate)
}
private func repository(_ root: URL, _ candidate: ContextCheckpointBackupCandidate,
                        name: String = "backup", create: Bool = false,
                        fault: AuthoredCheckpointFault? = nil) throws -> ContextCheckpointBackupRepository {
    try .init(root: root.appendingPathComponent(name), candidate: candidate, createNew: create, fault: fault)
}
private func admission(_ root: URL, _ candidate: ContextCheckpointBackupCandidate, project: UUID) throws -> ContextDurableObservationAdmission {
    try .init(backend: candidate.open(root: root.appendingPathComponent("observations")), registeredProjectIDs: [project])
}
private func event(_ workID: String, id: String) throws -> Data {
    var value = ContextWorkflowEvent.make(kind: .observationHeartbeat, workID: .init(rawValue: workID),
        producerID: "synthetic", producerEpoch: "fixed", producerSeq: id == "seed-event" ? 0 : 1,
        receivedAt: Date(timeIntervalSince1970: 1_700_000_000))
    value.eventID = .init(rawValue: id)
    return try ContextWorkJSON.encode(value)
}
private func inspect(_ root: URL, _ candidate: ContextCheckpointBackupCandidate, fixture: Fixture) throws -> Inspection {
    let snapshot = try repository(root, candidate).load()
    // NEW owned fixture roots only; no live rollback or stale-backup authorization API.
    let restoredRoot = root.appendingPathComponent("owned-rebuild-\(UUID().uuidString)")
    let observation = try candidate.open(root: restoredRoot.appendingPathComponent("observations"), create: true, initialData: snapshot.observationBytes)
    let authored = try candidate.open(root: restoredRoot.appendingPathComponent("authored"), create: true, initialData: snapshot.authoredBytes)
    let provider = try ContextDurableObservationAdmission(backend: observation, registeredProjectIDs: [fixture.project])
    let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [fixture.project], observationAdmission: provider)
    guard let state = try store.work(fixture.work),
          let stored = try store.receipt(requestID: fixture.saved.requestID, projectID: fixture.project),
          stored.receipt == fixture.saved,
          try provider.envelopes(fixture.alias).contains(where: { $0.originalEventBytes == fixture.original }),
          try store.associatedWork(fixture.alias) == fixture.work,
          try authored.read() == snapshot.authoredBytes, try observation.read() == snapshot.observationBytes else { throw ProbeError.outcome }
    return .init(snapshotID: snapshot.id, authoredVersion: state.version.value,
        observations: snapshot.inspection.observations, aliases: snapshot.inspection.aliases,
        archived: state.archived, exactCheckpointBytes: true, exactReceipt: true, originalEventBytes: true)
}
private func run() throws {
    let args = CommandLine.arguments
    guard (4...5).contains(args.count), let candidate = ContextCheckpointBackupCandidate(rawValue: args[2]) else { throw ProbeError.arguments }
    let root = URL(fileURLWithPath: args[3], isDirectory: true).standardizedFileURL
    guard root.resolvingSymlinksInPath().path == root.path,
          try String(contentsOf: root.appendingPathComponent(markerName), encoding: .utf8) == marker else { throw ProbeError.ownership }
    let descriptor = root.appendingPathComponent("fixture.json")
    if args[1] == "bootstrap" {
        guard try FileManager.default.contentsOfDirectory(atPath: root.path) == [markerName] else { throw ProbeError.ownership }
        let project = UUID(), work = AuthoredWorkKey.minted(projectID: project)
        let observation = try candidate.open(root: root.appendingPathComponent("observations"), create: true,
            initialData: AuthoredWorkCodec.encode(ContextQualifiedObservationLedger()))
        let provider = try ContextDurableObservationAdmission(backend: observation, registeredProjectIDs: [project])
        let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
        let original = try event("fixture-work", id: "seed-event")
        let envelope = try provider.capture(original, source: source)
        let authored = try candidate.open(root: root.appendingPathComponent("authored"), create: true)
        let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [project], observationAdmission: provider)
        _ = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: .init(0), mutation: .create(title: "Synthetic backup work"))))
        _ = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: .init(1), mutation: .associate(envelope.alias))))
        let saved = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: .init(2),
            mutation: .saveMandate(.init(purpose: "Exact synthetic receipt"), accept: true, expectedHead: nil))))
        let snapshot = try sources(root, candidate).capture()
        _ = try repository(root, candidate, create: true).publish(snapshot)
        let fixture = Fixture(project: project, work: work, sourceID: source.namespace.id, alias: envelope.alias,
            original: original, saved: saved, seedSnapshot: snapshot.id)
        try AuthoredWorkCodec.encode(fixture).write(to: descriptor, options: .atomic)
        try output(["bootstrapped": true]); return
    }
    var fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: descriptor))
    switch args[1] {
    case "prepare":
        let provider = try admission(root, candidate, project: fixture.project)
        let source = try provider.source(id: fixture.sourceID, projectID: fixture.project)
        _ = try provider.capture(event("fixture-work", id: "target-event"), source: source)
        let store = ContextAuthoredWorkStore(backend: try candidate.open(root: root.appendingPathComponent("authored")), registeredProjectIDs: [fixture.project])
        _ = try committed(store.submit(.init(id: UUID(), work: fixture.work, expectedVersion: .init(3), mutation: .archive(true))))
        let snapshot = try sources(root, candidate).capture()
        // Pending is a second owned NATIVE fixture repository, not imported/archive JSON.
        // It freezes the exact operation ID so death/retry does not mint a new snapshot.
        _ = try repository(root, candidate, name: "pending", create: true).publish(snapshot)
        fixture.targetSnapshot = snapshot.id
        try AuthoredWorkCodec.encode(fixture).write(to: descriptor, options: .atomic)
        try output(["prepared": true])
    case "capture":
        guard args.count == 5, ["observationsReserved", "bothReserved"].contains(args[4]) else { throw ProbeError.arguments }
        let phase = args[4]
        let snapshot = try sources(root, candidate).capture(fault: { boundary in
            switch (boundary, phase) {
            case (.observationsReserved, "observationsReserved"), (.bothReserved, "bothReserved"): try paused()
            default: break
            }
        })
        _ = try repository(root, candidate).publish(snapshot)
        try output(inspect(root, candidate, fixture: fixture))
    case "publish":
        guard args.count == 5, ["beforeCommit", "afterCommit"].contains(args[4]) else { throw ProbeError.arguments }
        let phase = args[4]
        let destination = try repository(root, candidate, fault: { boundary in
            switch (boundary, phase) {
            case (.beforeCommit, "beforeCommit"), (.afterCommit, "afterCommit"): try paused()
            default: break
            }
        })
        _ = try destination.publish(repository(root, candidate, name: "pending").load())
        try output(inspect(root, candidate, fixture: fixture))
    case "association-writer", "authored-writer":
        FileHandle.standardOutput.write(Data("ATTEMPT\n".utf8))
        let authored = try candidate.open(root: root.appendingPathComponent("authored"))
        if args[1] == "association-writer" {
            let provider = try admission(root, candidate, project: fixture.project)
            let source = try provider.source(id: fixture.sourceID, projectID: fixture.project)
            let envelope = try provider.capture(event("independently-added-work", id: "writer-event"), source: source)
            let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [fixture.project], observationAdmission: provider)
            _ = try committed(store.submit(.init(id: UUID(), work: fixture.work, expectedVersion: .init(3), mutation: .associate(envelope.alias))))
        } else {
            // No observation backend construction/read: isolates the authored reservation.
            let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: [fixture.project])
            _ = try committed(store.submit(.init(id: UUID(), work: fixture.work, expectedVersion: .init(3), mutation: .archive(true))))
        }
        try output(["writerCompleted": true])
    case "inspect": try output(inspect(root, candidate, fixture: fixture))
    case "replay":
        _ = try repository(root, candidate).publish(repository(root, candidate, name: "pending").load())
        try output(inspect(root, candidate, fixture: fixture))
    default: throw ProbeError.arguments
    }
}
DispatchQueue.global().async {
    do { try run(); exit(0) }
    catch {
        FileHandle.standardError.write(Data("Checkpoint backup probe failed: \(type(of: error))\n".utf8))
        exit(1)
    }
}
dispatchMain()
