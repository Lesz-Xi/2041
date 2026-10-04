// Owned, synthetic selected-read fixtures only. No running app, migration or producer admission.
import Foundation

private enum ProbeError: Error { case arguments, ownership, outcome }
private enum Candidate: String { case bundle, sqlite }
private struct Fixture: Codable {
    let projects: [UUID]
    let keys: [AuthoredWorkKey]
    let aliases: [AuthoredObservationAlias]
}
private func backend(_ candidate: Candidate, root: URL, seed: Data? = nil) throws -> AuthoredCheckpointBackend {
    switch candidate {
    case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: seed != nil, initialData: seed)
    case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: seed != nil, initialData: seed)
    }
}
private func elapsed<T>(_ operation: () throws -> T) rethrows -> (T, Double) {
    let start = DispatchTime.now().uptimeNanoseconds
    let value = try operation()
    return (value, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
}
private func seed(_ candidate: Candidate, root: URL, count: Int) throws {
    let projects = [UUID(), UUID(), UUID()]
    var keys: [AuthoredWorkKey] = [], aliases: [AuthoredObservationAlias] = []
    var ledger = AuthoredLedger(), observations = ContextQualifiedObservationLedger()
    let body = String(repeating: "Measured synthetic body. ", count: 43)
    for i in 0..<count {
        let project = projects[i % 3], key = AuthoredWorkKey.minted(projectID: project), source = UUID()
        let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: source,
            sourceNamespace: ContextObservationAdapterNamespace.liveProducer.rawValue, externalWorkID: "shared-raw-work")
        observations.namespaces[source.uuidString] = .init(id: source, projectID: project, adapter: .liveProducer, origin: .nativeFreshIngress)
        var event = ContextWorkflowEvent.make(kind: .runStarted, workID: .init(rawValue: alias.externalWorkID),
            producerID: "shared-producer", producerEpoch: "shared-epoch", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 42), runID: .init(rawValue: "shared-raw-run"),
            payload: ContextEventPayload(title: body, projectLocator: "/synthetic/same/cwd"))
        event.eventID = .init(rawValue: "shared-event")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        let bytes = try encoder.encode(event)
        observations.histories[alias.storageKey] = [event.eventID.rawValue: .init(alias: alias,
            originalEventBytes: bytes, digest: ContextWorkHash.sha256Hex(bytes))]
        func apply(_ mutation: AuthoredMutation) throws -> AuthoredReceipt {
            let request = AuthoredRequest(id: UUID(), work: key, expectedVersion: ledger.works[key.storageKey]?.version ?? .init(0), mutation: mutation)
            let receipt = try AuthoredWorkReducer.apply(request, to: &ledger)
            ledger.receipts[request.id.uuidString] = .init(fingerprint: ContextWorkHash.sha256Hex(try AuthoredWorkCodec.encode(request)), receipt: receipt)
            return receipt
        }
        _ = try apply(.create(title: "Synthetic work")); _ = try apply(.associate(alias))
        var head: AuthoredRevisionReference?
        for revision in 0..<4 { head = try apply(.saveMandate(.init(purpose: body + String(revision)), accept: false, expectedHead: head)).references.first }
        keys.append(key); aliases.append(alias)
    }
    let fixture = Fixture(projects: projects, keys: keys, aliases: aliases)
    try ledger.validate(); try observations.validate()
    _ = try backend(candidate, root: root.appendingPathComponent("authored"), seed: AuthoredWorkCodec.encode(ledger))
    _ = try backend(candidate, root: root.appendingPathComponent("observations"), seed: AuthoredWorkCodec.encode(observations))
    try AuthoredWorkCodec.encode(fixture).write(to: root.appendingPathComponent("fixture.json"), options: .atomic)
}
private struct Metrics: Encodable {
    let works: Int
    let coldPairMilliseconds: Double
    let coldStages: [String: ContextCheckpointReadStatistics]
    let warmPairMilliseconds: [Double]
    let warmStages: [String: ContextCheckpointReadStatistics]
    let inventoryMilliseconds: Double
    let inventoryStages: [String: ContextCheckpointReadStatistics]
    let boundedPagePairMilliseconds: [Double]
    let boundedPageStages: [String: ContextCheckpointReadStatistics]
    let integrity: Bool
}
private func profile(_ candidate: Candidate, root: URL, mode: String) throws -> Metrics {
    guard ["baseline", "indexed"].contains(mode) else { throw ProbeError.arguments }
    let policy: ContextCheckpointReadPolicy = mode == "indexed" ? .reuseValidatedBytes : .validateEveryRead
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: root.appendingPathComponent("fixture.json")))
    let expected = try AuthoredWorkCodec.decodeLedger(backend(candidate, root: root.appendingPathComponent("authored")).read())
    let diagnostics = ContextCheckpointReadDiagnostics()
    let (store, cold) = try elapsed {
        let admission = try ContextDurableObservationAdmission(backend: backend(candidate, root: root.appendingPathComponent("observations")),
            registeredProjectIDs: Set(fixture.projects), readDiagnostics: diagnostics, readPolicy: policy)
        let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root.appendingPathComponent("authored")),
            registeredProjectIDs: Set(fixture.projects), observationAdmission: admission, readDiagnostics: diagnostics, readPolicy: policy)
        let key = fixture.keys[0]
        guard try store.work(key) == expected.works[key.storageKey], try store.associatedWork(fixture.aliases[0]) == key else { throw ProbeError.outcome }
        return store
    }
    let coldStages = diagnostics.snapshot(); diagnostics.reset()
    var warm: [Double] = []
    for _ in 0..<16 {
        let (_, time) = try elapsed {
            let key = fixture.keys[0]
            guard try store.work(key) == expected.works[key.storageKey], try store.associatedWork(fixture.aliases[0]) == key else { throw ProbeError.outcome }
        }
        warm.append(time)
    }
    let warmStages = diagnostics.snapshot(); diagnostics.reset()
    let (_, inventory) = try elapsed {
        for (i, key) in fixture.keys.enumerated() {
            guard try store.work(key) == expected.works[key.storageKey], try store.associatedWork(fixture.aliases[i]) == key else { throw ProbeError.outcome }
        }
    }
    let inventoryStages = diagnostics.snapshot(); diagnostics.reset()
    var pages: [Double] = []
    let key = fixture.keys[0]
    guard let expectedState = expected.works[key.storageKey] else { throw ProbeError.outcome }
    for _ in 0..<16 {
        let (_, time) = try elapsed {
            guard let first = try store.selectedWork(key, maximumRecords: 2), let cursor = first.next,
                  let second = try store.selectedWork(key, after: cursor, maximumRecords: 2), second.next == nil,
                  first.version == expectedState.version, second.version == first.version,
                  Set((first.rows + second.rows).map { $0.revision.reference.revisionID }) == Set(expectedState.revisions.values.map { $0.reference.revisionID }),
                  first.rows.allSatisfy({ $0.revision == expectedState.revisions[$0.revision.reference.revisionID.uuidString] }),
                  second.rows.allSatisfy({ $0.revision == expectedState.revisions[$0.revision.reference.revisionID.uuidString] }) else { throw ProbeError.outcome }
        }
        pages.append(time)
    }
    return Metrics(works: fixture.keys.count, coldPairMilliseconds: cold, coldStages: coldStages,
        warmPairMilliseconds: warm, warmStages: warmStages, inventoryMilliseconds: inventory,
        inventoryStages: inventoryStages, boundedPagePairMilliseconds: pages,
        boundedPageStages: diagnostics.snapshot(), integrity: true)
}
private func run() throws {
    let args = CommandLine.arguments
    guard args.count == 5, let candidate = Candidate(rawValue: args[2]) else { throw ProbeError.arguments }
    let root = URL(fileURLWithPath: args[3], isDirectory: true)
    guard try String(contentsOf: root.appendingPathComponent(".selected-work-read-fixture"), encoding: .utf8) == "owned selected read fixture v1\n" else { throw ProbeError.ownership }
    if args[1] == "seed" {
        guard let count = Int(args[4]), [12, 48, 192].contains(count),
              !FileManager.default.fileExists(atPath: root.appendingPathComponent("fixture.json").path) else { throw ProbeError.arguments }
        try seed(candidate, root: root, count: count); return
    }
    guard args[1] == "profile" else { throw ProbeError.arguments }
    var data = try AuthoredWorkCodec.encode(profile(candidate, root: root, mode: args[4])); data.append(10)
    FileHandle.standardOutput.write(data)
}
do { try run() } catch { fputs("Owned read probe failed: \(error)\n", stderr); exit(2) }
