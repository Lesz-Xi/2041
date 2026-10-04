// Owned fixture-only namespace/restart and comparative workload helper. Never app-linked.
import Darwin
import Foundation

private enum ProbeError: Error { case arguments, ownership, outcome }
private enum Candidate: String { case bundle, sqlite }
private struct Fixture: Codable {
    let projects: [UUID]
    let sourceID: UUID
    let work: AuthoredWorkKey
    let original: Data
    let target: Data
}
private struct Metrics: Codable {
    let profile: String
    let works: Int
    let revisionsPerWork: Int
    let authoredWriteMilliseconds: [Double]
    let namespaceWriteMilliseconds: [Double]
    let reopenMilliseconds: Double
    let restoreMilliseconds: Double
    let authoredBytes: Int
    let namespaceBytes: Int
    let storeFileBytes: Int
    let restoredHeadsAndReceipts: Bool
    let restoredScopeAndBytes: Bool
}
private func backend(_ candidate: Candidate, root: URL, create: Bool = false,
                     seed: Data? = nil, fault: AuthoredCheckpointFault? = nil) throws -> AuthoredCheckpointBackend {
    switch candidate {
    case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: create, fault: fault, initialData: seed)
    case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: create, fault: fault, initialData: seed)
    }
}
private func observed(_ candidate: Candidate, root: URL, create: Bool = false,
                      seed: Data? = nil, fault: AuthoredCheckpointFault? = nil) throws -> AuthoredCheckpointBackend {
    try backend(candidate, root: root.appendingPathComponent("observations"), create: create,
                seed: seed ?? AuthoredWorkCodec.encode(ContextQualifiedObservationLedger()), fault: fault)
}
private func event(_ id: String, title: String = "Synthetic fixture") throws -> Data {
    var event = ContextWorkflowEvent.make(kind: .runStarted, workID: .init(rawValue: "shared-raw-work"),
        producerID: "shared-producer", producerEpoch: "shared-epoch", producerSeq: 1,
        receivedAt: Date(timeIntervalSince1970: 42), runID: .init(rawValue: "shared-raw-run"),
        payload: ContextEventPayload(title: title, projectLocator: "/synthetic/same/cwd"))
    event.eventID = .init(rawValue: id)
    let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601; encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(event)
}
private func output<T: Encodable>(_ value: T) throws {
    var data = try AuthoredWorkCodec.encode(value); data.append(10); FileHandle.standardOutput.write(data)
}
private func committed(_ value: AuthoredWriteResult) throws -> AuthoredReceipt {
    guard case .committed(let receipt) = value else { throw ProbeError.outcome }; return receipt
}
private func elapsed<T>(_ operation: () throws -> T) throws -> (T, Double) {
    let start = DispatchTime.now().uptimeNanoseconds
    let value = try operation()
    return (value, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
}
private func physicalBytes(_ root: URL) throws -> Int {
    guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { throw ProbeError.outcome }
    var total = 0
    for case let url as URL in enumerator {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        if values.isRegularFile == true { total += values.fileSize ?? 0 }
    }
    return total
}
private func workload(_ profile: String, candidate: Candidate, root: URL) throws {
    let count: Int
    switch profile { case "small": count = 12; case "medium": count = 48; case "large": count = 192; default: throw ProbeError.arguments }
    let projects = [UUID(), UUID(), UUID()], registered = Set(projects)
    let native = try observed(candidate, root: root, create: true)
    let admission = try ContextDurableObservationAdmission(backend: native, registeredProjectIDs: registered)
    let authored = try backend(candidate, root: root.appendingPathComponent("authored"), create: true)
    let store = ContextAuthoredWorkStore(backend: authored, registeredProjectIDs: registered, observationAdmission: admission)
    var writes: [Double] = [], observations: [Double] = [], keys: [AuthoredWorkKey] = []
    var aliases: [AuthoredObservationAlias] = [], receipts: [AuthoredReceipt] = []
    let body = String(repeating: "Measured synthetic body. ", count: 43) // 1032 UTF-8 bytes, no private content.
    for i in 0..<count {
        let project = projects[i % 3], key = AuthoredWorkKey.minted(projectID: project)
        let (receipt, timing) = try elapsed { try committed(store.submit(.init(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: "Synthetic work")))) }
        writes.append(timing); receipts.append(receipt); keys.append(key)
        let (source, registration) = try elapsed { try admission.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer) }
        observations.append(registration)
        let (envelope, capture) = try elapsed { try admission.capture(event("shared-event", title: body), source: source) }
        observations.append(capture); aliases.append(envelope.alias)
        let (association, associationTiming) = try elapsed { try committed(store.submit(.init(id: UUID(), work: key, expectedVersion: receipt.version, mutation: .associate(envelope.alias)))) }
        writes.append(associationTiming); receipts.append(association)
        var version = association.version
        var head: AuthoredRevisionReference?
        for revision in 0..<4 {
            let (saved, time) = try elapsed { try committed(store.submit(.init(id: UUID(), work: key, expectedVersion: version,
                mutation: .saveMandate(.init(purpose: body + String(revision)), accept: false, expectedHead: head)))) }
            version = saved.version; head = saved.references.first; writes.append(time); receipts.append(saved)
        }
    }
    guard let authoredData = try authored.read(), let namespaceData = try native.read() else { throw ProbeError.outcome }
    let expected = try AuthoredWorkCodec.decodeLedger(authoredData)
    let (_, reopening) = try elapsed {
        let freshAdmission = try ContextDurableObservationAdmission(backend: observed(candidate, root: root), registeredProjectIDs: registered)
        let fresh = ContextAuthoredWorkStore(backend: try backend(candidate, root: root.appendingPathComponent("authored")), registeredProjectIDs: registered, observationAdmission: freshAdmission)
        for (i, key) in keys.enumerated() {
            guard try fresh.work(key) == expected.works[key.storageKey], try fresh.associatedWork(aliases[i]) == key else { throw ProbeError.outcome }
        }
    }
    let measuredStoreFileBytes = try physicalBytes(root)
    // Owned native backup/rebuild into NEW fixture stores. Never import a foreign archive or
    // replace live heads. Restore and inspection are separate from measured write latency.
    let rebuildRoot = root.appendingPathComponent("owned-rebuild")
    let (_, rebuilding) = try elapsed {
        let rebuiltNative = try observed(candidate, root: rebuildRoot, create: true, seed: namespaceData)
        let rebuiltAuthored = try backend(candidate, root: rebuildRoot.appendingPathComponent("authored"), create: true, seed: authoredData)
        let rebuiltAdmission = try ContextDurableObservationAdmission(backend: rebuiltNative, registeredProjectIDs: registered)
        let rebuilt = ContextAuthoredWorkStore(backend: rebuiltAuthored, registeredProjectIDs: registered, observationAdmission: rebuiltAdmission)
        for (i, key) in keys.enumerated() {
            guard try rebuilt.work(key) == expected.works[key.storageKey], try rebuilt.associatedWork(aliases[i]) == key,
                  try rebuiltAdmission.envelopes(aliases[i]).first?.originalEventBytes == event("shared-event", title: body) else { throw ProbeError.outcome }
        }
        // Decode once for receipt equality, avoiding N independent whole-ledger lookups here.
        let restored = try AuthoredWorkCodec.decodeLedger(rebuiltAuthored.read())
        for receipt in receipts { guard restored.receipts[receipt.requestID.uuidString]?.receipt == receipt else { throw ProbeError.outcome } }
    }
    try output(Metrics(profile: profile, works: count, revisionsPerWork: 4, authoredWriteMilliseconds: writes,
        namespaceWriteMilliseconds: observations, reopenMilliseconds: reopening, restoreMilliseconds: rebuilding,
        authoredBytes: authoredData.count, namespaceBytes: namespaceData.count, storeFileBytes: measuredStoreFileBytes,
        restoredHeadsAndReceipts: true, restoredScopeAndBytes: true))
}
private func run() throws {
    let args = CommandLine.arguments
    guard args.count == 4 || args.count == 5, let candidate = Candidate(rawValue: args[2]) else { throw ProbeError.arguments }
    let root = URL(fileURLWithPath: args[3], isDirectory: true)
    guard try String(contentsOf: root.appendingPathComponent(".qualified-observation-fixture"), encoding: .utf8) == "owned qualified observation fixture v1\n" else { throw ProbeError.ownership }
    if args[1] == "workload" { guard args.count == 5 else { throw ProbeError.arguments }; try workload(args[4], candidate: candidate, root: root); return }
    let descriptor = root.appendingPathComponent("fixture.json")
    if args[1] == "bootstrap" {
        guard !FileManager.default.fileExists(atPath: descriptor.path) else { throw ProbeError.ownership }
        let project = UUID(), id = UUID(), work = AuthoredWorkKey.minted(projectID: project)
        let admission = try ContextDurableObservationAdmission(backend: observed(candidate, root: root, create: true), registeredProjectIDs: [project])
        let source = try admission.registerFresh(requestID: id, projectID: project, adapter: .liveProducer)
        let original = try event("original"), target = try event("target")
        let envelope = try admission.capture(original, source: source)
        let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root.appendingPathComponent("authored"), create: true), registeredProjectIDs: [project], observationAdmission: admission)
        let receipt = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: .init(0), mutation: .create(title: "Synthetic"))))
        _ = try committed(store.submit(.init(id: UUID(), work: work, expectedVersion: receipt.version, mutation: .associate(envelope.alias))))
        try AuthoredWorkCodec.encode(Fixture(projects: [project], sourceID: id, work: work, original: original, target: target)).write(to: descriptor, options: .atomic)
        try output(["bootstrapped": true]); return
    }
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: descriptor))
    var fault: AuthoredCheckpointFault?
    if args[1] == "write" {
        guard args.count == 5, ["beforeCommit", "afterCommit"].contains(args[4]) else { throw ProbeError.arguments }
        let phase = args[4]
        fault = { boundary in
            switch (boundary, phase) {
            case (.beforeCommit, "beforeCommit"), (.afterCommit, "afterCommit"):
                FileHandle.standardOutput.write(Data("READY\n".utf8))
                guard raise(SIGSTOP) == 0 else { throw ProbeError.outcome }
                throw ProbeError.outcome
            default: break
            }
        }
    }
    let native = try observed(candidate, root: root, fault: fault)
    let admission = try ContextDurableObservationAdmission(backend: native, registeredProjectIDs: Set(fixture.projects))
    let source = try admission.source(id: fixture.sourceID, projectID: fixture.projects[0])
    switch args[1] {
    case "write", "replay":
        _ = try admission.capture(fixture.target, source: source); try output(["captured": true])
    case "inspect":
        let alias = AuthoredObservationAlias(projectID: fixture.projects[0], nativeAssociationID: fixture.sourceID, sourceNamespace: "liveProducer", externalWorkID: "shared-raw-work")
        let envelopes = try admission.envelopes(alias)
        let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root.appendingPathComponent("authored")), registeredProjectIDs: Set(fixture.projects), observationAdmission: admission)
        guard try store.associatedWork(alias) == fixture.work, try store.work(fixture.work)?.version.value == 2,
              envelopes.contains(where: { $0.originalEventBytes == fixture.original }) else { throw ProbeError.outcome }
        try output(["events": envelopes.count, "targetPresent": envelopes.contains(where: { $0.originalEventBytes == fixture.target }) ? 1 : 0,
                    "authoredVersion": 2, "sourceMembershipAndOriginalBytes": 1])
    default: throw ProbeError.arguments
    }
}
do { try run() }
catch { FileHandle.standardError.write(Data("Qualified probe failed: \(type(of: error))\n".utf8)); exit(1) }
