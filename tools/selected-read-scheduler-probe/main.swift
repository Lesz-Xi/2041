// Owned synthetic scheduler/memory probe, never app-linked or a live-session capacity trial.
import Darwin
import Foundation

private enum ProbeError: Error { case arguments, ownership, outcome, memory }
private enum Candidate: String { case bundle, sqlite }
private struct Fixture: Decodable {
    let projects: [UUID]
    let keys: [AuthoredWorkKey]
    let aliases: [AuthoredObservationAlias]
}
private final class Gate {
    let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var armed = true
    func enter() {
        lock.lock(); let pause = armed; armed = false; lock.unlock()
        if pause { ready.signal(); _ = release.wait(timeout: .now() + 3) }
    }
}
private func backend(_ candidate: Candidate, root: URL) throws -> AuthoredCheckpointBackend {
    switch candidate {
    case .bundle: return try AuthoredBundleCheckpoint(root: root)
    case .sqlite: return try AuthoredSQLiteCheckpoint(root: root)
    }
}
private func residentBytes() throws -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    guard result == KERN_SUCCESS else { throw ProbeError.memory }
    return info.resident_size
}
private struct Metrics: Encodable {
    let works: Int
    let syntheticWindowObjects: Int
    let baselineResidentBytes: UInt64
    let warmResidentBytes: UInt64
    let postPressureResidentBytes: UInt64
    let processPeakResidentBytes: Int64
    let admissionMilliseconds: [Double]
    let burstCompletionMilliseconds: Double
    let warmAuthoredCheckpointBytes: Int
    let warmNamespaceCheckpointBytes: Int
    let warmSlotBodyBytes: Int
    let postPressureAuthoredCheckpointBytes: Int
    let postPressureNamespaceCheckpointBytes: Int
    let postPressureSlotBodyBytes: Int
    let statistics: ContextSelectedReadSchedulerStatistics
    let integrity: Bool
}
private func run() throws {
    let args = CommandLine.arguments
    guard args.count == 3, let candidate = Candidate(rawValue: args[1]) else { throw ProbeError.arguments }
    let root = URL(fileURLWithPath: args[2], isDirectory: true)
    guard try String(contentsOf: root.appendingPathComponent(".selected-work-read-fixture"), encoding: .utf8) == "owned selected read fixture v1\n" else { throw ProbeError.ownership }
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: root.appendingPathComponent("fixture.json")))
    guard let first = fixture.keys.first, let alias = fixture.aliases.first else { throw ProbeError.outcome }
    let baseline = try residentBytes()
    let diagnostics = ContextCheckpointReadDiagnostics()
    let admission = try ContextDurableObservationAdmission(backend: backend(candidate, root: root.appendingPathComponent("observations")),
        registeredProjectIDs: Set(fixture.projects), readPolicy: .reuseValidatedBytes)
    let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root.appendingPathComponent("authored")),
        registeredProjectIDs: Set(fixture.projects), observationAdmission: admission, readDiagnostics: diagnostics, readPolicy: .reuseValidatedBytes)
    guard try store.associatedWork(alias) == first else { throw ProbeError.outcome }
    var windows: [ContextAuthoredWindowSelection] = []
    for i in 0..<16 {
        let key = fixture.keys[i % fixture.keys.count]
        let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
        try window.chooseProject(key.projectID); try window.selectWork(key)
        windows.append(window)
    }
    // Selection above is fixture preparation using existing synchronous APIs, not UI proof.
    let gate = Gate()
    let scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { boundary in
        if Thread.isMainThread { fputs("Unexpected main-thread scheduled read\n", stderr); exit(2) }
        if case .afterRead = boundary { gate.enter() }
    })
    defer { gate.release.signal(); scheduler.stop() }
    var tickets: [AuthoredSelectedReadTicket] = []
    var admissionTimes: [Double] = []
    let firstTicket = try scheduler.submit(windows[0].selectedReadBinding()); tickets.append(firstTicket)
    guard gate.ready.wait(timeout: .now() + 2) == .success else { throw ProbeError.outcome }
    for window in windows.dropFirst() {
        let start = DispatchTime.now().uptimeNanoseconds
        do { tickets.append(try scheduler.submit(window.selectedReadBinding())) }
        catch AuthoredScheduledReadAdmissionError.capacity { /* Exact saturation expected. */ }
        admissionTimes.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }
    guard tickets.count == 8, scheduler.snapshot.queued == 7, scheduler.snapshot.active == 1,
          scheduler.snapshot.capacityRejected == 8 else { throw ProbeError.outcome }
    let start = DispatchTime.now().uptimeNanoseconds
    gate.release.signal()
    for ticket in tickets { guard ticket.waitForResult(timeout: 3) == .published else { throw ProbeError.outcome } }
    let completion = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    for window in windows.prefix(8) {
        guard let page = window.selectedReadPage, page.work == window.snapshot.context.work,
              page.rows.count == 4, page.rows.allSatisfy({ (try? $0.revision.decodedContent()) != nil }) else { throw ProbeError.outcome }
    }
    let warmAuthored = store.retainedReadCheckpointBytes, warmNamespace = admission.retainedReadCheckpointBytes
    let warmBodies = windows.reduce(0) { $0 + $1.retainedSelectedReadBodyBytes }
    let warmResident = try residentBytes()
    scheduler.memoryPressure()
    for window in windows { window.discardSelectedRead() }
    let end = Date(timeIntervalSinceNow: 3)
    while store.retainedReadCheckpointBytes != 0 && Date() < end { usleep(1000) }
    let postAuthored = store.retainedReadCheckpointBytes, postNamespace = admission.retainedReadCheckpointBytes
    let postBodies = windows.reduce(0) { $0 + $1.retainedSelectedReadBodyBytes }
    guard postAuthored == 0, postNamespace == 0, postBodies == 0 else { throw ProbeError.outcome }
    var usage = rusage()
    guard getrusage(RUSAGE_SELF, &usage) == 0 else { throw ProbeError.memory }
    let metrics = Metrics(works: fixture.keys.count, syntheticWindowObjects: windows.count,
        baselineResidentBytes: baseline, warmResidentBytes: warmResident, postPressureResidentBytes: try residentBytes(),
        processPeakResidentBytes: Int64(usage.ru_maxrss), admissionMilliseconds: admissionTimes,
        burstCompletionMilliseconds: completion, warmAuthoredCheckpointBytes: warmAuthored,
        warmNamespaceCheckpointBytes: warmNamespace, warmSlotBodyBytes: warmBodies,
        postPressureAuthoredCheckpointBytes: postAuthored, postPressureNamespaceCheckpointBytes: postNamespace,
        postPressureSlotBodyBytes: postBodies, statistics: scheduler.snapshot, integrity: true)
    var data = try AuthoredWorkCodec.encode(metrics); data.append(10); FileHandle.standardOutput.write(data)
}
do { try run() } catch { fputs("Owned scheduler probe failed: \(error)\n", stderr); exit(2) }
