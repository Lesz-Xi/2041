// Owned synthetic comparison only. Never linked into the application.
import Darwin
import Foundation

private enum ProbeError: Error { case arguments, ownership, outcome, injected }
private enum Candidate: String { case legacy, bundle, sqlite }
private let markerName = ".legacy-observation-storage-fixture"
private let markerText = "owned legacy observation storage comparison v1\n"
private let projects = (1...3).map { UUID(uuidString: String(format: "90000000-0000-0000-0000-%012d", $0))! }
private let namespaceIDs = (1...3).map { UUID(uuidString: String(format: "80000000-0000-0000-0000-%012d", $0))! }

// The incumbent source references this app helper, but this binary never uses appStore.
// Even an accidental lazy appStore access is routed under the checked owned fixture.
extension FileManager {
    func applicationSupportDirectory() -> String? {
        guard CommandLine.arguments.count >= 4 else { return nil }
        let root = URL(fileURLWithPath: CommandLine.arguments[3]).standardizedFileURL
        guard (try? String(contentsOf: root.appendingPathComponent(markerName), encoding: .utf8)) == markerText else { return nil }
        return root.appendingPathComponent("unused-app-support").path
    }
}

private func event(_ work: Int, _ revision: Int) -> ContextWorkflowEvent {
    var value = ContextWorkflowEvent.make(kind: revision == 0 ? .workDeclared : .observationHeartbeat,
        workID: .init(rawValue: String(format: "comparison-work-%03d", work)),
        producerID: "synthetic-producer", producerEpoch: "fixed-epoch", producerSeq: revision,
        receivedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(revision)),
        payload: .init(title: "Synthetic observation", label: String(repeating: "x", count: 1024),
                       origin: .liveProducer, projectLocator: "/synthetic/project-\(work % 3)"))
    value.eventID = .init(rawValue: String(format: "comparison-event-%03d-%d", work, revision))
    return value
}
private func alias(_ work: Int) -> AuthoredObservationAlias {
    .init(projectID: projects[work % 3], nativeAssociationID: namespaceIDs[work % 3],
          sourceNamespace: "liveProducer", externalWorkID: event(work, 0).workID.rawValue)
}
private func output<T: Encodable>(_ value: T) throws {
    var data = try AuthoredWorkCodec.encode(value); data.append(10)
    FileHandle.standardOutput.write(data)
}
private func elapsed<T>(_ operation: () throws -> T) throws -> (T, Double) {
    let start = DispatchTime.now().uptimeNanoseconds
    let value = try operation()
    return (value, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
}
private func stoppedWriter() throws {
    FileHandle.standardOutput.write(Data("READY\n".utf8))
    guard raise(SIGSTOP) == 0 else { throw ProbeError.outcome }
    throw ProbeError.outcome // Harness kills this owned process; no continuation contract.
}
private final class FixtureStore {
    let legacy: ContextWorkStore?
    let native: ContextDurableObservationAdmission?
    private var sources: [ContextDurableObservationSource] = []
    private(set) var registrationMilliseconds: [Double] = []

    init(candidate: Candidate, root: URL, create: Bool = false,
         phase: String? = nil, throwing: Bool = false) throws {
        if candidate == .legacy {
            let storeRoot = root.appendingPathComponent("legacy")
            native = nil
#if CONTEXT_LEGACY_STORAGE_PROBE
            if let phase = phase {
                guard ContextWorkStore.ProbeBoundary(rawValue: phase) != nil else { throw ProbeError.arguments }
                var fired = false
                legacy = ContextWorkStore(rootURL: storeRoot, probeFault: { boundary in
                    if boundary.rawValue == phase && !fired {
                        fired = true
                        if throwing { throw ProbeError.injected }
                        try stoppedWriter()
                    }
                })
            } else { legacy = ContextWorkStore(rootURL: storeRoot) }
#else
            guard phase == nil else { throw ProbeError.arguments }
            legacy = ContextWorkStore(rootURL: storeRoot)
#endif
        } else {
            legacy = nil
            let storeRoot = root.appendingPathComponent("observations")
            let fault: AuthoredCheckpointFault? = phase.map { wanted in
                { boundary in
                    let current: String
                    switch boundary { case .beforeCommit: current = "beforeCommit"; case .afterCommit: current = "afterCommit" }
                    if current == wanted { try stoppedWriter() }
                }
            }
            if let phase = phase, !["beforeCommit", "afterCommit"].contains(phase) { throw ProbeError.arguments }
            let seed = try AuthoredWorkCodec.encode(ContextQualifiedObservationLedger())
            let backend: AuthoredCheckpointBackend
            switch candidate {
            case .bundle: backend = try AuthoredBundleCheckpoint(root: storeRoot, createNew: create, fault: fault, initialData: seed)
            case .sqlite: backend = try AuthoredSQLiteCheckpoint(root: storeRoot, createNew: create, fault: fault, initialData: seed)
            case .legacy: throw ProbeError.arguments
            }
            let admission = try ContextDurableObservationAdmission(backend: backend, registeredProjectIDs: Set(projects))
            native = admission
            for i in 0..<3 {
                if create {
                    let (source, time) = try elapsed {
                        try admission.registerFresh(requestID: namespaceIDs[i], projectID: projects[i], adapter: .liveProducer)
                    }
                    sources.append(source); registrationMilliseconds.append(time)
                } else { sources.append(try admission.source(id: namespaceIDs[i], projectID: projects[i])) }
            }
        }
    }
    @discardableResult
    func append(_ value: ContextWorkflowEvent, work: Int) throws -> Int {
        if let store = legacy {
            return try store.append(events: [value], title: "Synthetic observation", origin: .liveProducer,
                projectLocator: "/synthetic/project-\(work % 3)", sourceID: .init(rawValue: "synthetic-source-\(work % 3)"))
        }
        guard let admission = native else { throw ProbeError.outcome }
        let bytes = try ContextWorkJSON.encode(value)
        let captured = try admission.capture(bytes, source: sources[work % 3])
        guard captured.alias == alias(work), captured.originalEventBytes == bytes else { throw ProbeError.outcome }
        return 1 // Native API has no append count; do not interpret this as a replay receipt.
    }
    func history(_ work: Int) throws -> [ContextWorkflowEvent] {
        if let store = legacy { return store.loadAllEvents(workID: event(work, 0).workID) }
        guard let admission = native else { throw ProbeError.outcome }
        let envelopes: [ContextQualifiedObservationEnvelope]
        do { envelopes = try admission.envelopes(alias(work)) }
        catch AuthoredWorkError.observationUnavailable { return [] }
        return try envelopes.map { envelope in
            let value = try ContextQualifiedObservationLedger.decodeEvent(envelope.originalEventBytes)
            guard envelope.originalEventBytes == (try ContextWorkJSON.encode(value)) else { throw ProbeError.outcome }
            return value
        }.sorted { $0.producerSeq < $1.producerSeq }
    }
    func visible(_ work: Int) throws -> Bool {
        if let store = legacy { return store.allWorks().contains { $0.workID == event(work, 0).workID.rawValue } }
        guard let admission = native else { throw ProbeError.outcome }
        do { return try admission.withAdmittedObservation(alias(work)) { true } }
        catch AuthoredWorkError.observationUnavailable { return false }
    }
}
private func inspection(_ store: FixtureStore) throws -> [String: Int] {
    guard try store.history(0) == [event(0, 0)], try store.visible(0) else { throw ProbeError.outcome }
    let target = try store.history(1)
    guard target.isEmpty || target == [event(1, 0)] else { throw ProbeError.outcome }
    return ["priorPreserved": 1, "targetEvents": target.count,
            "targetVisible": try store.visible(1) ? 1 : 0]
}
private struct Metrics: Codable {
    let works: Int
    let eventsPerWork: Int
    let inputSHA256: String
    let inputBytes: Int
    let registrationMilliseconds: [Double]
    let appendMilliseconds: [Double]
    let warmHistoryMilliseconds: [Double]
    let reopenInventoryMilliseconds: Double
    let storeFileBytes: Int
    let independentlyReopenedEventsMatch: Bool
    let nativeOriginalBytesMatch: Bool?
}
private func fileBytes(_ root: URL) throws -> Int {
    guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { throw ProbeError.outcome }
    var total = 0
    for case let url as URL in walker {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        if values.isRegularFile == true && url.lastPathComponent != markerName { total += values.fileSize ?? 0 }
    }
    return total
}
private func workload(_ profile: String, candidate: Candidate, root: URL) throws {
    let count: Int
    switch profile { case "small": count = 12; case "medium": count = 48; case "large": count = 192; default: throw ProbeError.arguments }
    // Build common inputs outside measured persistence operations.
    let inputs = (0..<count).map { work in (0..<4).map { event(work, $0) } }
    var fingerprintBytes = Data()
    for values in inputs { for value in values { fingerprintBytes.append(try ContextWorkJSON.encode(value)); fingerprintBytes.append(10) } }
    let store = try FixtureStore(candidate: candidate, root: root, create: true)
    var writes: [Double] = []
    for (work, values) in inputs.enumerated() {
        for value in values {
            let (_, time) = try elapsed { try store.append(value, work: work) }
            writes.append(time)
        }
    }
    var warm: [Double] = []
    // Prime both selected-history paths; legacy is already populated by its writes.
    guard try store.history(count - 1) == inputs[count - 1] else { throw ProbeError.outcome }
    for _ in 0..<20 {
        let (values, time) = try elapsed { try store.history(count - 1) }
        guard values == inputs[count - 1] else { throw ProbeError.outcome }; warm.append(time)
    }
    // A new native/store instance, not a new OS process or cold page-cache measurement.
    let (_, reopen) = try elapsed {
        let fresh = try FixtureStore(candidate: candidate, root: root)
        if let legacy = fresh.legacy, legacy.allWorks().count != count { throw ProbeError.outcome }
        for (work, values) in inputs.enumerated() {
            guard try fresh.history(work) == values, try fresh.visible(work) else { throw ProbeError.outcome }
        }
    }
    try output(Metrics(works: count, eventsPerWork: 4,
        inputSHA256: ContextWorkHash.sha256Hex(fingerprintBytes), inputBytes: fingerprintBytes.count,
        registrationMilliseconds: store.registrationMilliseconds, appendMilliseconds: writes,
        warmHistoryMilliseconds: warm, reopenInventoryMilliseconds: reopen,
        storeFileBytes: try fileBytes(root), independentlyReopenedEventsMatch: true,
        nativeOriginalBytesMatch: candidate == .legacy ? nil : true))
}
private func run() throws {
    let args = CommandLine.arguments
    guard (4...5).contains(args.count), let candidate = Candidate(rawValue: args[2]) else { throw ProbeError.arguments }
    let root = URL(fileURLWithPath: args[3], isDirectory: true).standardizedFileURL
    guard try String(contentsOf: root.appendingPathComponent(markerName), encoding: .utf8) == markerText,
          root.resolvingSymlinksInPath().path == root.path else { throw ProbeError.ownership }
    switch args[1] {
    case "bootstrap":
        guard try FileManager.default.contentsOfDirectory(atPath: root.path) == [markerName] else { throw ProbeError.ownership }
        let store = try FixtureStore(candidate: candidate, root: root, create: true)
        _ = try store.append(event(0, 0), work: 0)
        try output(["bootstrapped": true])
    case "inspect": try output(inspection(FixtureStore(candidate: candidate, root: root)))
    case "write":
        guard args.count == 5 else { throw ProbeError.arguments }
        let store = try FixtureStore(candidate: candidate, root: root, phase: args[4])
        _ = try store.append(event(1, 0), work: 1)
        try output(["completedWithoutStop": true])
    case "replay":
        let store = try FixtureStore(candidate: candidate, root: root)
        _ = try store.append(event(1, 0), work: 1)
        try output(inspection(store))
    case "failure":
        guard candidate == .legacy, args.count == 5 else { throw ProbeError.arguments }
        let store = try FixtureStore(candidate: candidate, root: root, phase: args[4], throwing: true)
        var notifications = 0
        let token = NotificationCenter.default.addObserver(forName: ContextWorkStore.didAppendNotification,
            object: nil, queue: nil) { _ in notifications += 1 }
        defer { NotificationCenter.default.removeObserver(token) }
        do { _ = try store.append(event(1, 0), work: 1); throw ProbeError.outcome }
        catch ProbeError.injected {}
        let cached = try inspection(store)
        let disk = try inspection(FixtureStore(candidate: candidate, root: root))
        let retry = try store.append(event(1, 0), work: 1)
        let retryNotifications = notifications
        let final = try inspection(FixtureStore(candidate: candidate, root: root))
        // Prove the observer is live: a subsequent unique event must notify once.
        let positive = try store.append(event(2, 0), work: 2)
        try output(["cacheAfterThrow": cached, "diskAfterThrow": disk, "diskAfterRetry": final,
                    "retry": ["newEventsReported": retry, "notifications": retryNotifications],
                    "notificationPositiveControl": ["newEventsReported": positive, "notifications": notifications]])
    case "workload":
        guard args.count == 5 else { throw ProbeError.arguments }
        try workload(args[4], candidate: candidate, root: root)
    default: throw ProbeError.arguments
    }
}
do { try run() }
catch {
    FileHandle.standardError.write(Data("Observation comparison probe failed: \(type(of: error))\n".utf8))
    exit(1)
}
