import Darwin
import Foundation
import SQLite3
import XCTest
#if !AUTHORED_FOUNDATION_STANDALONE
@testable import iTerm2SharedARC
#endif

// Owned fault/gate seam: does not change the underlying checkpoint or bypass its CAS.
private final class PausingAuthoredReadBackend: AuthoredCheckpointBackend {
    let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    private let wrapped: AuthoredCheckpointBackend
    private let lock = NSLock()
    private var pause = false
    private var unavailable = false
    private var pauseSnapshot = false
    init(_ wrapped: AuthoredCheckpointBackend) { self.wrapped = wrapped }
    func arm() { lock.lock(); pause = true; lock.unlock() }
    func armSnapshot() { lock.lock(); pauseSnapshot = true; lock.unlock() }
    func setUnavailable(_ value: Bool) { lock.lock(); unavailable = value; lock.unlock() }
    func read() throws -> Data? {
        lock.lock(); let shouldPause = pause, failed = unavailable; pause = false; lock.unlock()
        if failed { throw AuthoredCheckpointFailure.unavailable }
        if shouldPause {
            ready.signal()
            guard release.wait(timeout: .now() + 5) == .success else { throw AuthoredCheckpointFailure.unavailable }
        }
        return try wrapped.read()
    }
    func compareAndSwap(expectedDigest: String?, data: Data) throws { try wrapped.compareAndSwap(expectedDigest: expectedDigest, data: data) }
    func withLockedSnapshot<T>(_ operation: (Data?) throws -> T) throws -> T {
        try wrapped.withLockedSnapshot { bytes in
            lock.lock(); let shouldPause = pauseSnapshot; pauseSnapshot = false; lock.unlock()
            if shouldPause {
                ready.signal()
                guard release.wait(timeout: .now() + 5) == .success else { throw AuthoredCheckpointFailure.unavailable }
            }
            return try operation(bytes)
        }
    }
}
private final class ScheduledReadFixtureGate {
    let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var armed = true
    func pauseOnce() {
        lock.lock(); let pause = armed; armed = false; lock.unlock()
        if pause { ready.signal(); _ = release.wait(timeout: .now() + 5) }
    }
}
private final class ScheduledReadFixtureClock {
    private let lock = NSLock()
    private var time: UInt64 = 1_000_000_000
    func now() -> UInt64 { lock.lock(); defer { lock.unlock() }; return time }
    func advance(milliseconds: UInt64) { lock.lock(); time += milliseconds * 1_000_000; lock.unlock() }
}

// Owned slow-clock hook proves sampling's lock position, not production clock performance.
private final class HostPublicationFixtureClock {
    let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var armed = false
    func arm() { lock.lock(); armed = true; lock.unlock() }
    func now() -> UInt64 {
        lock.lock(); let pause = armed; armed = false; lock.unlock()
        if pause { ready.signal(); _ = release.wait(timeout: .now() + 5) }
        return 1_000_000_000
    }
}

final class ContextAuthoredWorkTests: XCTestCase {
    private enum Candidate: CaseIterable { case bundle, sqlite }
    private func backend(_ candidate: Candidate, root: URL, create: Bool = false,
                         fault: AuthoredCheckpointFault? = nil) throws -> AuthoredCheckpointBackend {
        switch candidate {
        case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: create, fault: fault)
        case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: create, fault: fault)
        }
    }
    private func each(_ test: (Candidate, URL, UUID, ContextAuthoredWorkStore) throws -> Void) throws {
        for candidate in Candidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("AuthoredTests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            let project = UUID()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, create: true), registeredProjectIDs: [project])
            try test(candidate, root, project, store)
        }
    }
    private func committed(_ result: AuthoredWriteResult, file: StaticString = #filePath, line: UInt = #line) throws -> AuthoredReceipt {
        guard case .committed(let receipt) = result else {
            XCTFail("Expected committed result, received \(result)", file: file, line: line)
            throw AuthoredWorkError.invalidContent
        }
        return receipt
    }
    private func rejected(_ result: AuthoredWriteResult, _ expected: AuthoredWorkError, file: StaticString = #filePath, line: UInt = #line) {
        guard case .rejected(let error) = result else { XCTFail("Expected rejection", file: file, line: line); return }
        XCTAssertEqual(error, expected, file: file, line: line)
    }
    private func create(_ project: UUID, store: ContextAuthoredWorkStore) throws -> AuthoredWorkKey {
        let key = AuthoredWorkKey.minted(projectID: project)
        _ = try committed(store.submit(AuthoredRequest(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: "Work"))))
        return key
    }
    private func request(_ store: ContextAuthoredWorkStore, key: AuthoredWorkKey, _ mutation: AuthoredMutation) throws -> AuthoredRequest {
        let state = try XCTUnwrap(store.work(key))
        return AuthoredRequest(id: UUID(), work: key, expectedVersion: state.version, mutation: mutation)
    }

    private func selectedWindow(_ store: ContextAuthoredWorkStore, _ key: AuthoredWorkKey) throws -> ContextAuthoredWindowSelection {
        let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
        try window.chooseProject(key.projectID); try window.selectWork(key)
        return window
    }
    private func waitForSchedulerIdle(_ scheduler: ContextSelectedWorkReadScheduler, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date(timeIntervalSinceNow: 3)
        while Date() < end {
            let stats = scheduler.snapshot
            if stats.active == 0 && stats.queued == 0 { return }
            usleep(1000)
        }
        XCTFail("Owned scheduler did not drain", file: file, line: line)
    }
    func testHostBlockedSelectionDoesNotBlockMetadataCloseOrPressure() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
            let host = try ContextAuthoredWorkHost(store: store)
            let window = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            gate.arm()
            let ticket = try host.select(window, projectID: project, work: key)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            XCTAssertNil(ticket.result)
            XCTAssertNil(window.snapshot.context.work)
            XCTAssertNil(window.selectedReadPage)
            host.memoryPressure()
            try host.close(window)
            XCTAssertNil(ticket.result) // The native read has not exited.
            XCTAssertEqual(host.registeredWindowCount, 0)
            gate.release.signal()
            guard case .canceled? = ticket.waitForResult(timeout: 3) else { return XCTFail("Expected canceled validation") }
            XCTAssertNil(window.snapshot.context.work)
            XCTAssertThrowsError(try host.select(window, projectID: project, work: key))
        }
    }
    func testHostCommandCapacityAndLatestSelectionAreSharedAcrossWindows() throws {
        try each { candidate, root, project, writer in
            let first = try create(project, store: writer), second = try create(project, store: writer)
            let gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
            let host = try ContextAuthoredWorkHost(store: store, maximumCommands: 2)
            let a = try host.registerWindow(), b = try host.registerWindow(), c = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            gate.arm()
            let old = try host.select(a, projectID: project, work: first)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let queued = try host.select(b, projectID: project, work: first)
            XCTAssertThrowsError(try host.select(c, projectID: project, work: first))
            host.cancel(queued)
            let latest = try host.select(a, projectID: project, work: second)
            gate.release.signal()
            guard case .superseded? = old.waitForResult(timeout: 3) else { return XCTFail("Expected obsolete selection denial") }
            guard case .selected? = latest.waitForResult(timeout: 3) else { return XCTFail("Expected latest selection") }
            XCTAssertEqual(a.snapshot.context.work, second)
            XCTAssertNil(b.snapshot.context.work)
            XCTAssertEqual(host.commandStatistics.maximumOutstanding, 2)
        }
    }
    private func hostSelected(_ host: ContextAuthoredWorkHost, _ window: ContextAuthoredHostWindow,
                              _ key: AuthoredWorkKey) throws {
        let ticket = try host.select(window, projectID: key.projectID, work: key)
        guard case .selected? = ticket.waitForResult(timeout: 3) else { XCTFail("Expected host selection"); throw AuthoredWorkError.invalidContent }
    }
    private func hostEditor(_ host: ContextAuthoredWorkHost, _ window: ContextAuthoredHostWindow) throws -> AuthoredEditorContext {
        let ticket = try host.openEditor(window, kind: .mandate)
        guard case .openedEditor(let binding)? = ticket.waitForResult(timeout: 3) else { XCTFail("Expected host editor"); throw AuthoredWorkError.invalidContent }
        try host.markEditorDirty(window, binding: binding)
        return binding
    }
    func testHostFactorySharesOneOwnerAndRejectsMainThreadAndOtherRoot() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("HostFactory-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let factory = ContextAuthoredWorkServices(), project = UUID(), done = DispatchSemaphore(value: 0)
        XCTAssertThrowsError(try factory.openHost(root: root, registeredProjectIDs: [project], initializeNew: true)) {
            XCTAssertEqual($0 as? AuthoredWorkError, .storageUnavailable)
        }
        DispatchQueue.global().async {
            defer { done.signal() }
            do {
                let a = try factory.openHost(root: root, registeredProjectIDs: [project], initializeNew: true)
                defer { a.stop() }
                let b = try factory.openHost(root: root, registeredProjectIDs: [project])
                XCTAssertTrue(a === b)
                let id = UUID(), window = try a.registerWindow(id: id)
                XCTAssertTrue(window === (try b.registerWindow(id: id)))
                XCTAssertThrowsError(try factory.openHost(root: root.appendingPathComponent("different"), registeredProjectIDs: [project]))
                XCTAssertEqual(a.registeredWindowCount, 1)
            } catch { XCTFail("Owned factory failed: \(error)") }
        }
        XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
    }
    func testHostIndependentWindowsDirtyProtectionAndMembershipLoss() throws {
        try each { _, _, project, store in
            let one = try create(project, store: store), two = try create(project, store: store)
            let host = try ContextAuthoredWorkHost(store: store), a = try host.registerWindow(), b = try host.registerWindow()
            defer { host.stop() }
            try hostSelected(host, a, one); try hostSelected(host, b, two)
            let binding = try hostEditor(host, a)
            let change = try host.select(a, projectID: project, work: two)
            guard case .rejected(.dirtyEditor)? = change.waitForResult(timeout: 3) else { return XCTFail("Expected dirty rejection") }
            XCTAssertEqual(a.snapshot.context.work, one); XCTAssertEqual(b.snapshot.context.work, two)
            host.memoryPressure(); XCTAssertEqual(a.editorContext, binding)
            store.updateRegisteredProjects([])
            let reconcile = try host.reconcileMembership(a)
            guard case .reconciled? = reconcile.waitForResult(timeout: 3) else { return XCTFail("Expected membership reconciliation") }
            XCTAssertNil(a.snapshot.context.work); XCTAssertEqual(a.editorContext, binding)
            XCTAssertThrowsError(try host.save(a, binding: binding, mutation: .saveMandate(.init(purpose: "Wrong membership"), accept: false, expectedHead: nil)))
            try host.close(a); XCTAssertEqual(a.editorContext, binding)
        }
    }
    func testHostLateExpiryAndCancellationInsideValidationDoNotApplySelection() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            for cancel in [false, true] {
                let gate = PausingAuthoredReadBackend(try backend(candidate, root: root)), clock = ScheduledReadFixtureClock()
                let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
                let host = try ContextAuthoredWorkHost(store: store, clock: { clock.now() }), window = try host.registerWindow()
                defer { gate.release.signal(); host.stop() }
                gate.arm()
                let ticket = try host.select(window, projectID: project, work: key)
                XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
                if cancel { host.cancel(ticket) } else { clock.advance(milliseconds: 1001) }
                XCTAssertNil(ticket.result); _ = window.snapshot
                gate.release.signal()
                switch ticket.waitForResult(timeout: 3) {
                case .canceled? where cancel: break
                case .expired? where !cancel: break
                default: XCTFail("Expected late cancellation/deadline denial")
                }
                XCTAssertNil(window.snapshot.context.work)
            }
        }
    }
    func testHostTwoWindowConflictsAndExactReplayStayStoreOwned() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store), host = try ContextAuthoredWorkHost(store: store)
            let a = try host.registerWindow(), b = try host.registerWindow()
            defer { host.stop() }
            try hostSelected(host, a, key); try hostSelected(host, b, key)
            let ea = try hostEditor(host, a), eb = try hostEditor(host, b)
            let mutation = AuthoredMutation.saveMandate(.init(purpose: "Exact reviewed body"), accept: false, expectedHead: nil)
            let sa = try host.save(a, binding: ea, mutation: mutation)
            guard case .saved(let first)? = sa.waitForResult(timeout: 3) else { return XCTFail("Expected store outcome") }
            let receipt = try committed(first)
            let sb = try host.save(b, binding: eb, mutation: mutation)
            guard case .saved(let second)? = sb.waitForResult(timeout: 3) else { return XCTFail("Expected conflict") }
            rejected(second, .conflict); XCTAssertEqual(b.editorContext, eb)
            let replay = try host.save(a, binding: ea, mutation: mutation)
            guard case .saved(let replayed)? = replay.waitForResult(timeout: 3) else { return XCTFail("Expected replay") }
            XCTAssertEqual(try committed(replayed), receipt)
            let changed = try host.save(a, binding: ea, mutation: .saveMandate(.init(purpose: "Changed body"), accept: false, expectedHead: nil))
            guard case .saved(let denied)? = changed.waitForResult(timeout: 3) else { return XCTFail("Expected changed replay denial") }
            rejected(denied, .idempotencyConflict)
            let finish = try host.finishEditor(a, binding: ea)
            guard case .finishedEditor? = finish.waitForResult(timeout: 3) else { return XCTFail("Expected exact editor completion") }
            XCTAssertNil(a.editorContext)
        }
    }
    func testHostUnknownSaveReconcilesByExactRequestWithoutClearingDraftEarly() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: {
                if case .afterCommit = $0 { throw AuthoredCheckpointFailure.unknownCommit }
            }), registeredProjectIDs: [project])
            let host = try ContextAuthoredWorkHost(store: store), window = try host.registerWindow()
            defer { host.stop() }
            try hostSelected(host, window, key); let binding = try hostEditor(host, window)
            let mutation = AuthoredMutation.saveMandate(.init(purpose: "Reconcile exact request"), accept: false, expectedHead: nil)
            let save = try host.save(window, binding: binding, mutation: mutation)
            guard case .saved(.unknownCommit(let id))? = save.waitForResult(timeout: 3) else { return XCTFail("Expected unknown acknowledgment") }
            XCTAssertEqual(id, binding.requestID); XCTAssertEqual(window.editorContext, binding)
            let early = try host.finishEditor(window, binding: binding)
            guard case .rejected(.dirtyEditor)? = early.waitForResult(timeout: 3) else { return XCTFail("Must reconcile before clearing draft") }
            let replay = try host.save(window, binding: binding, mutation: mutation)
            guard case .saved(.committed)? = replay.waitForResult(timeout: 3) else { return XCTFail("Expected reconciled commit") }
            let finish = try host.finishEditor(window, binding: binding)
            guard case .finishedEditor? = finish.waitForResult(timeout: 3) else { return XCTFail("Expected reconciled completion") }
        }
    }
    func testHostReservedSaveReportsActualOutcomeAfterCloseAndStop() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: {
                if case .beforeCommit = $0 { XCTAssertFalse(Thread.isMainThread); gate.pauseOnce() }
            }), registeredProjectIDs: [project])
            let clock = ScheduledReadFixtureClock()
            let host = try ContextAuthoredWorkHost(store: store, clock: { clock.now() }), window = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            try hostSelected(host, window, key); let binding = try hostEditor(host, window)
            let ticket = try host.save(window, binding: binding, mutation: .saveMandate(.init(purpose: "Already reserved native save"), accept: false, expectedHead: nil))
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            XCTAssertNil(ticket.result); XCTAssertEqual(window.editorContext, binding)
            XCTAssertThrowsError(try host.discardEditor(window, binding: binding))
            XCTAssertThrowsError(try host.markEditorDirty(window, binding: binding))
            clock.advance(milliseconds: 1001)
            host.cancel(ticket); host.memoryPressure(); try host.close(window); host.stop()
            XCTAssertNil(ticket.result); XCTAssertEqual(window.editorContext, binding)
            gate.release.signal()
            guard case .saved(let result)? = ticket.waitForResult(timeout: 3) else { return XCTFail("Must report actual reserved save") }
            let receipt = try committed(result)
            XCTAssertEqual(receipt.work, key); XCTAssertEqual(receipt.requestID, binding.requestID)
            XCTAssertNil(window.selectedReadPage)
            XCTAssertThrowsError(try host.registerWindow())
        }
    }
    func testHostEditsDuringReceiptValidationCannotBeSilentlyCleared() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
            let host = try ContextAuthoredWorkHost(store: store), window = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            try hostSelected(host, window, key); let binding = try hostEditor(host, window)
            let save = try host.save(window, binding: binding, mutation: .saveMandate(.init(purpose: "Saved prior draft"), accept: false, expectedHead: nil))
            guard case .saved(.committed)? = save.waitForResult(timeout: 3) else { return XCTFail("Expected commit") }
            gate.arm()
            let finish = try host.finishEditor(window, binding: binding)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            try host.markEditorDirty(window, binding: binding) // New draft generation, no I/O lock.
            gate.release.signal()
            guard case .rejected(.dirtyEditor)? = finish.waitForResult(timeout: 3) else { return XCTFail("Must retain newer draft") }
            XCTAssertEqual(window.editorContext, binding)
        }
    }
    func testHostPressureClearsEveryCompletedSlotAndCloseSuppressesActiveRead() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "Owned slot body"), designateNext: true))))
            let gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let host = try ContextAuthoredWorkHost(store: store), a = try host.registerWindow(), b = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            try hostSelected(host, a, key); try hostSelected(host, b, key)
            XCTAssertEqual(try host.requestRead(a).waitForResult(timeout: 3), .published)
            XCTAssertEqual(try host.requestRead(b).waitForResult(timeout: 3), .published)
            XCTAssertGreaterThan(a.retainedSelectedReadBodyBytes, 0); XCTAssertGreaterThan(b.retainedSelectedReadBodyBytes, 0)
            host.memoryPressure()
            XCTAssertNil(a.selectedReadPage); XCTAssertNil(b.selectedReadPage)
            gate.armSnapshot()
            let read = try host.requestRead(a)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            try host.close(a); XCTAssertNil(read.result)
            let replacement = try host.registerWindow(id: a.windowID)
            XCTAssertFalse(a === replacement)
            XCTAssertThrowsError(try host.requestRead(a))
            gate.release.signal()
            XCTAssertEqual(read.waitForResult(timeout: 3), .canceled)
            XCTAssertNil(a.selectedReadPage); XCTAssertNil(replacement.selectedReadPage)
            host.memoryPressure()
            let end = Date(timeIntervalSinceNow: 3)
            while store.retainedReadCheckpointBytes != 0 && Date() < end { usleep(1000) }
            XCTAssertEqual(store.retainedReadCheckpointBytes, 0)
        }
    }
    func testHostFinalClockSamplingLinearizesWithCancellation() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            for command in [true, false] {
                let gate = PausingAuthoredReadBackend(try backend(candidate, root: root)), clock = HostPublicationFixtureClock()
                let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
                let host = try ContextAuthoredWorkHost(store: store, clock: { clock.now() }), window = try host.registerWindow()
                let attempted = DispatchSemaphore(value: 0), canceled = DispatchSemaphore(value: 0)
                defer { gate.release.signal(); clock.release.signal(); host.stop() }
                if command {
                    gate.arm()
                    let ticket = try host.select(window, projectID: project, work: key)
                    XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
                    clock.arm(); gate.release.signal()
                    XCTAssertEqual(clock.ready.wait(timeout: .now() + 3), .success)
                    DispatchQueue.global().async { attempted.signal(); host.cancel(ticket); canceled.signal() }
                    XCTAssertEqual(attempted.wait(timeout: .now() + 3), .success)
                    let wait = canceled.wait(timeout: .now() + 0.1)
                    XCTAssertEqual(wait, .timedOut) // Clock already owns the final ticket decision lock.
                    clock.release.signal()
                    if case .selected? = ticket.waitForResult(timeout: 3) {} else { XCTFail("Cancellation must linearize after locked selection") }
                    if wait == .timedOut { XCTAssertEqual(canceled.wait(timeout: .now() + 3), .success) }
                } else {
                    try hostSelected(host, window, key)
                    gate.armSnapshot()
                    let ticket = try host.requestRead(window)
                    XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
                    clock.arm(); gate.release.signal()
                    XCTAssertEqual(clock.ready.wait(timeout: .now() + 3), .success)
                    DispatchQueue.global().async { attempted.signal(); host.cancelRead(ticket); canceled.signal() }
                    XCTAssertEqual(attempted.wait(timeout: .now() + 3), .success)
                    let wait = canceled.wait(timeout: .now() + 0.1)
                    XCTAssertEqual(wait, .timedOut)
                    clock.release.signal()
                    XCTAssertEqual(ticket.waitForResult(timeout: 3), .published)
                    if wait == .timedOut { XCTAssertEqual(canceled.wait(timeout: .now() + 3), .success) }
                }
            }
        }
    }
    func testHostReadCapacityIsSharedAcrossRegisteredWindows() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project])
            let host = try ContextAuthoredWorkHost(store: store, maximumReads: 1)
            let a = try host.registerWindow(), b = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            try hostSelected(host, a, key); try hostSelected(host, b, key)
            gate.armSnapshot()
            let read = try host.requestRead(a)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            XCTAssertThrowsError(try host.requestRead(b)) { XCTAssertEqual($0 as? AuthoredScheduledReadAdmissionError, .capacity) }
            XCTAssertEqual(host.readStatistics.maximumOutstanding, 1)
            host.memoryPressure(); XCTAssertNil(read.result)
            gate.release.signal(); XCTAssertEqual(read.waitForResult(timeout: 3), .canceled)
            XCTAssertNil(a.selectedReadPage); XCTAssertNil(b.selectedReadPage)
        }
    }
    func testHostQueuedCommandExpiryDoesNotApplyASecondWindow() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project]), clock = ScheduledReadFixtureClock()
            let host = try ContextAuthoredWorkHost(store: store, clock: { clock.now() })
            let a = try host.registerWindow(), b = try host.registerWindow()
            defer { gate.release.signal(); host.stop() }
            gate.arm()
            let first = try host.select(a, projectID: project, work: key)
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let second = try host.select(b, projectID: project, work: key)
            clock.advance(milliseconds: 251); gate.release.signal()
            guard case .selected? = first.waitForResult(timeout: 3) else { return XCTFail("Expected eligible active command") }
            guard case .expired? = second.waitForResult(timeout: 3) else { return XCTFail("Expected expired queue admission") }
            XCTAssertEqual(a.snapshot.context.work, key); XCTAssertNil(b.snapshot.context.work)
        }
    }
    func testHostForeignHandlesAndRegistrationBoundsFailClosed() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store), host = try ContextAuthoredWorkHost(store: store, maximumWindows: 1)
            let foreign = try ContextAuthoredWorkHost(store: store)
            defer { host.stop(); foreign.stop() }
            let window = try host.registerWindow(), other = try foreign.registerWindow()
            XCTAssertThrowsError(try host.registerWindow())
            XCTAssertThrowsError(try host.select(other, projectID: project, work: key))
            XCTAssertThrowsError(try host.close(other))
            XCTAssertThrowsError(try ContextAuthoredWorkHost(store: store, maximumCommands: 17))
            XCTAssertThrowsError(try ContextAuthoredWorkHost(store: store, maximumWindows: 65))
            try hostSelected(host, window, key); let binding = try hostEditor(host, window)
            XCTAssertThrowsError(try host.save(window, binding: binding,
                mutation: .saveMandate(.init(purpose: String(repeating: "x", count: 131073)), accept: false, expectedHead: nil)))
            XCTAssertEqual(window.editorContext, binding)
        }
    }
    func testScheduledReadsRunOffMainAndPublishBoundedNativeSlot() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "Native readonly result"), designateNext: true))))
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { _ in XCTAssertFalse(Thread.isMainThread) })
            defer { scheduler.stop() }
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .published)
            XCTAssertEqual(window.selectedReadPage?.work, key)
            XCTAssertEqual(window.selectedReadPage?.version, try writer.work(key)?.version)
            XCTAssertLessThanOrEqual(window.retainedSelectedReadBodyBytes, 524288)
            scheduler.cancel(ticket); XCTAssertEqual(ticket.result, .published) // Cannot undo a completed publication.
            waitForSchedulerIdle(scheduler)
            XCTAssertEqual(scheduler.snapshot.published, 1); XCTAssertEqual(scheduler.snapshot.maximumOutstanding, 1)
        }
    }
    func testSchedulerCapacityIncludesActiveAndCancellationFreesQueuedSlot() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let windows = try (0..<3).map { _ in try selectedWindow(store, key) }
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, maximumOutstanding: 2, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let first = try scheduler.submit(windows[0].selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let second = try scheduler.submit(windows[1].selectedReadBinding())
            XCTAssertThrowsError(try scheduler.submit(windows[2].selectedReadBinding())) { XCTAssertEqual($0 as? AuthoredScheduledReadAdmissionError, .capacity) }
            scheduler.cancel(second); XCTAssertEqual(second.result, .canceled)
            let third = try scheduler.submit(windows[2].selectedReadBinding())
            gate.release.signal()
            XCTAssertEqual(first.waitForResult(timeout: 3), .published); XCTAssertEqual(third.waitForResult(timeout: 3), .published)
            XCTAssertNil(windows[1].selectedReadPage)
            waitForSchedulerIdle(scheduler)
            XCTAssertEqual(scheduler.snapshot.maximumOutstanding, 2); XCTAssertEqual(scheduler.snapshot.capacityRejected, 1)
            XCTAssertEqual(scheduler.snapshot.completed, 3)
        }
    }
    func testSchedulerLatestRequestWinsWithoutUnboundedCallbacks() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, maximumOutstanding: 2, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let first = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let second = try scheduler.submit(window.selectedReadBinding()), third = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(second.result, .superseded)
            gate.release.signal()
            XCTAssertEqual(first.waitForResult(timeout: 3), .superseded); XCTAssertEqual(third.waitForResult(timeout: 3), .published)
            waitForSchedulerIdle(scheduler)
            XCTAssertEqual(scheduler.snapshot.superseded, 2); XCTAssertEqual(scheduler.snapshot.maximumOutstanding, 2)
        }
    }
    func testScheduledPublicationRejectsSelectionChurnAndKeepsEditorsBound() throws {
        try each { candidate, root, project, writer in
            let firstKey = try create(project, store: writer), secondKey = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, firstKey)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            try window.selectWork(secondKey)
            let editor = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            try window.markEditorDirty(editor)
            gate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .stale); XCTAssertNil(window.selectedReadPage)
            let next = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(next.waitForResult(timeout: 3), .published); XCTAssertEqual(window.selectedReadPage?.work, secondKey)
            XCTAssertEqual(window.editorContext, editor)
            XCTAssertThrowsError(try window.selectWork(firstKey)) { XCTAssertEqual($0 as? AuthoredWorkError, .dirtyEditor) }
        }
    }
    func testScheduledLateCancellationSuppressesLockedPublication() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), backendGate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: backendGate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), scheduler = try ContextSelectedWorkReadScheduler(store: store)
            defer { backendGate.release.signal(); scheduler.stop() }
            backendGate.armSnapshot()
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(backendGate.ready.wait(timeout: .now() + 3), .success)
            scheduler.cancel(ticket)
            XCTAssertNil(ticket.result) // Non-preemptible call is still in flight, not falsely completed.
            backendGate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .canceled); XCTAssertNil(window.selectedReadPage)
        }
    }
    func testScheduledLateDeadlineSuppressesLockedPublication() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), backendGate = PausingAuthoredReadBackend(try backend(candidate, root: root)), clock = ScheduledReadFixtureClock()
            let store = ContextAuthoredWorkStore(backend: backendGate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), scheduler = try ContextSelectedWorkReadScheduler(store: store, clock: { clock.now() })
            defer { backendGate.release.signal(); scheduler.stop() }
            backendGate.armSnapshot()
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(backendGate.ready.wait(timeout: .now() + 3), .success)
            clock.advance(milliseconds: 1001); backendGate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .expired); XCTAssertNil(window.selectedReadPage)
        }
    }
    func testScheduledQueueExpiryDoesNotStartAnotherRead() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate(), clock = ScheduledReadFixtureClock()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let firstWindow = try selectedWindow(store, key), secondWindow = try selectedWindow(store, key)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, clock: { clock.now() }, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let first = try scheduler.submit(firstWindow.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let second = try scheduler.submit(secondWindow.selectedReadBinding())
            clock.advance(milliseconds: 251); gate.release.signal()
            XCTAssertEqual(first.waitForResult(timeout: 3), .published); XCTAssertEqual(second.waitForResult(timeout: 3), .expired)
            XCTAssertNil(secondWindow.selectedReadPage)
            waitForSchedulerIdle(scheduler); XCTAssertEqual(scheduler.snapshot.expired, 1)
        }
    }
    func testScheduledIndependentWriterChangeRejectsPageBeforePublication() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let saved = try committed(writer.submit(request(writer, key: key, .saveMandate(.init(purpose: "Independent correction"), accept: false, expectedHead: nil))))
            gate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .stale); XCTAssertNil(window.selectedReadPage)
            XCTAssertEqual(store.retainedReadCheckpointBytes, 0)
            let next = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(next.waitForResult(timeout: 3), .published)
            XCTAssertEqual(window.selectedReadPage?.version, saved.version)
        }
    }
    func testScheduledSnapshotLockExcludesIndependentWriterThroughPublication() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), command = try request(writer, key: key, .archive(true))
            let backendGate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: backendGate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), scheduler = try ContextSelectedWorkReadScheduler(store: store)
            let attempted = DispatchSemaphore(value: 0), completed = DispatchSemaphore(value: 0)
            defer { backendGate.release.signal(); scheduler.stop() }
            backendGate.armSnapshot()
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(backendGate.ready.wait(timeout: .now() + 3), .success)
            DispatchQueue.global().async {
                attempted.signal()
                do { _ = try self.committed(writer.submit(command)) } catch { XCTFail("Owned writer failed: \(error)") }
                completed.signal()
            }
            XCTAssertEqual(attempted.wait(timeout: .now() + 3), .success)
            let wait = completed.wait(timeout: .now() + 0.1)
            XCTAssertEqual(wait, .timedOut)
            backendGate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .published)
            if wait == .timedOut { XCTAssertEqual(completed.wait(timeout: .now() + 3), .success) }
            let next = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(next.waitForResult(timeout: 3), .published); XCTAssertTrue(try XCTUnwrap(window.selectedReadPage).archived)
        }
    }
    func testScheduledMetadataBoundaryDoesNotWaitForPersistedLock() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), backendGate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: backendGate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), scheduler = try ContextSelectedWorkReadScheduler(store: store)
            defer { backendGate.release.signal(); scheduler.stop() }
            backendGate.armSnapshot()
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(backendGate.ready.wait(timeout: .now() + 3), .success)
            _ = try window.selectedReadBinding() // Must not acquire the blocked store/backend lock.
            XCTAssertNil(window.selectedReadPage); window.discardSelectedRead()
            backendGate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .stale)
        }
    }
    func testScheduledMemoryPressureClearsOwnedCachesAndPreservesDirtyEditor() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: root.appendingPathComponent("observations"), create: true), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source)
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], observationAdmission: provider, readPolicy: .reuseValidatedBytes)
            _ = try committed(store.submit(request(writer, key: key, .associate(envelope.alias))))
            XCTAssertEqual(try store.associatedWork(envelope.alias), key)
            _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "Retained fixture body"), designateNext: true))))
            let window = try selectedWindow(store, key), other = try selectedWindow(store, key)
            let editor = try window.openEditor(selection: window.snapshot.context, kind: .mandate); try window.markEditorDirty(editor)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            let first = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            let second = try scheduler.submit(other.selectedReadBinding())
            XCTAssertGreaterThan(store.retainedReadCheckpointBytes, 0); XCTAssertGreaterThan(provider.retainedReadCheckpointBytes, 0)
            scheduler.memoryPressure(); window.discardSelectedRead(); other.discardSelectedRead()
            XCTAssertEqual(second.result, .canceled)
            gate.release.signal(); XCTAssertEqual(first.waitForResult(timeout: 3), .canceled)
            waitForSchedulerIdle(scheduler)
            // Drain can be in its purge phase with no active read. Observe actual cache
            // release, not just the empty active/pending counters.
            let end = Date(timeIntervalSinceNow: 3)
            while store.retainedReadCheckpointBytes != 0 && Date() < end { usleep(1000) }
            XCTAssertEqual(store.retainedReadCheckpointBytes, 0); XCTAssertEqual(provider.retainedReadCheckpointBytes, 0)
            XCTAssertEqual(window.retainedSelectedReadBodyBytes, 0); XCTAssertEqual(window.editorContext, editor)
            scheduler.stop()
            XCTAssertThrowsError(try scheduler.submit(window.selectedReadBinding())) { XCTAssertEqual($0 as? AuthoredScheduledReadAdmissionError, .stopped) }
        }
    }
    func testScheduledForeignStoreMembershipAndInvalidBudgetsFailClosed() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), gate = ScheduledReadFixtureGate()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let window = try selectedWindow(store, key), foreignWindow = try selectedWindow(writer, key)
            let scheduler = try ContextSelectedWorkReadScheduler(store: store, boundary: { if case .afterRead = $0 { gate.pauseOnce() } })
            defer { gate.release.signal(); scheduler.stop() }
            XCTAssertThrowsError(try scheduler.submit(foreignWindow.selectedReadBinding())) { XCTAssertEqual($0 as? AuthoredScheduledReadAdmissionError, .foreignStore) }
            XCTAssertThrowsError(try ContextSelectedWorkReadScheduler(store: store, maximumOutstanding: 0))
            XCTAssertThrowsError(try ContextSelectedWorkReadScheduler(store: store, maximumQueueMilliseconds: 1001, lifetimeMilliseconds: 1000))
            XCTAssertThrowsError(try scheduler.submit(window.selectedReadBinding(), maximumRecords: 33))
            let ticket = try scheduler.submit(window.selectedReadBinding())
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 3), .success)
            store.updateRegisteredProjects([])
            gate.release.signal()
            XCTAssertEqual(ticket.waitForResult(timeout: 3), .stale); XCTAssertNil(window.selectedReadPage)
        }
    }
    func testIndexedReadsReuseOnlyValidatedPersistedBytes() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), diagnostics = ContextCheckpointReadDiagnostics()
            _ = try committed(writer.submit(request(writer, key: key, .saveMandate(.init(purpose: "Exact body"), accept: false, expectedHead: nil))))
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project],
                readDiagnostics: diagnostics, readPolicy: .reuseValidatedBytes)
            let expected = try writer.work(key)
            for _ in 0..<4 { XCTAssertEqual(try indexed.work(key), expected) }
            let statistics = try XCTUnwrap(diagnostics.snapshot()["authored"])
            XCTAssertEqual(statistics.reads, 4); XCTAssertEqual(statistics.cacheHits, 3)
            XCTAssertEqual(statistics.calls["io"], 4); XCTAssertEqual(statistics.calls["hashing"], 4)
            XCTAssertEqual(statistics.calls["decoding"], 1); XCTAssertEqual(statistics.calls["validation"], 1)
            XCTAssertGreaterThan(statistics.bytes, 0)
            let serialized = String(decoding: try AuthoredWorkCodec.encode(diagnostics.snapshot()), as: UTF8.self)
            for secret in [project.uuidString, key.storageKey, root.path, "Exact body"] { XCTAssertFalse(serialized.contains(secret)) }
            diagnostics.reset(); XCTAssertTrue(diagnostics.snapshot().isEmpty)
        }
    }
    func testReferenceReadsRemainUncached() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), diagnostics = ContextCheckpointReadDiagnostics()
            let reference = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readDiagnostics: diagnostics)
            for _ in 0..<3 { XCTAssertNotNil(try reference.work(key)) }
            let statistics = try XCTUnwrap(diagnostics.snapshot()["authored"])
            XCTAssertEqual(statistics.cacheHits, 0); XCTAssertEqual(statistics.calls["validation"], 3)
            XCTAssertNil(statistics.calls["hashing"])
        }
    }
    func testSelectedPagesAreBoundedExactAndNativeOwned() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            for i in 0..<40 { _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "Decision \(i)"), designateNext: i == 39)))) }
            let diagnostics = ContextCheckpointReadDiagnostics()
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readDiagnostics: diagnostics, readPolicy: .reuseValidatedBytes)
            let expected = try XCTUnwrap(writer.work(key))
            let first = try XCTUnwrap(indexed.selectedWork(key)); XCTAssertEqual(first.rows.count, 32)
            let cursor = try XCTUnwrap(first.next), second = try XCTUnwrap(indexed.selectedWork(key, after: cursor))
            XCTAssertEqual(second.rows.count, 8); XCTAssertNil(second.next)
            XCTAssertEqual(first.version, expected.version); XCTAssertEqual(second.version, first.version)
            XCTAssertEqual(first.nextDecision, expected.nextDecision.flatMap { expected.revisions[$0.uuidString]?.reference })
            let rows = first.rows + second.rows
            XCTAssertEqual(rows.map { $0.revision.reference.revisionID.uuidString }, expected.revisions.keys.sorted())
            for row in rows {
                XCTAssertEqual(row.revision, expected.revisions[row.revision.reference.revisionID.uuidString])
                XCTAssertTrue(row.isHead); XCTAssertTrue(row.isActiveContinuity)
            }
            let otherOwner = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            XCTAssertThrowsError(try otherOwner.selectedWork(key, after: cursor)) { XCTAssertEqual($0 as? AuthoredWorkError, .staleContext) }
            for limit in [0, 33, Int.max] { XCTAssertThrowsError(try indexed.selectedWork(key, maximumRecords: limit)) }
            for limit in [0, 131071, 524289] { XCTAssertThrowsError(try indexed.selectedWork(key, maximumBodyBytes: limit)) }
            let statistics = try XCTUnwrap(diagnostics.snapshot()["authored"])
            XCTAssertEqual(statistics.calls["indexing"], 1); XCTAssertEqual(statistics.calls["validation"], 1)
        }
    }
    func testSelectedPageByteLimitAlwaysMakesProgress() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let support = (0..<24).map { AuthoredSupportReference(projectID: project, nativeSourceID: UUID(), locator: String(repeating: "s", count: 4000) + String($0), digest: nil, digestScope: nil) }
            for i in 0..<3 { _ = try committed(writer.submit(request(writer, key: key,
                .retain(.init(kind: .decision, statement: "Large \(i)", support: support), designateNext: false)))) }
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            var cursor: AuthoredSelectedWorkCursor?, count = 0
            repeat {
                let page = try XCTUnwrap(indexed.selectedWork(key, after: cursor, maximumBodyBytes: 131072))
                XCTAssertEqual(page.rows.count, 1)
                XCTAssertLessThanOrEqual(page.rows.reduce(0) { $0 + $1.revision.body.count }, 131072)
                count += page.rows.count; cursor = page.next
                guard count <= 3 else { XCTFail("Page failed to advance"); throw AuthoredWorkError.corruptStore }
            } while cursor != nil
            XCTAssertEqual(count, 3)
        }
    }
    func testIndexedCorrectionWithdrawalAndDeletionInvalidateViewsAndReceipts() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let retained = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "Original"), designateNext: true))))
            let old = try XCTUnwrap(retained.references.first)
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            XCTAssertEqual(try indexed.selectedWork(key)?.nextDecision, old)
            let corrected = try committed(writer.submit(request(writer, key: key,
                .retain(.init(kind: .correction, statement: "Corrected", supersedes: old), designateNext: true))))
            let correction = try XCTUnwrap(corrected.references.first)
            let page = try XCTUnwrap(indexed.selectedWork(key, maximumRecords: 1)), cursor = try XCTUnwrap(page.next)
            XCTAssertEqual(page.nextDecision, correction)
            XCTAssertEqual(try indexed.work(key)?.activeContinuity, Set([correction.revisionID]))
            _ = try committed(writer.submit(request(writer, key: key, .withdraw(correction))))
            XCTAssertThrowsError(try indexed.selectedWork(key, after: cursor)) { XCTAssertEqual($0 as? AuthoredWorkError, .staleContext) }
            XCTAssertNil(try indexed.selectedWork(key)?.nextDecision)
            XCTAssertNotNil(try indexed.receipt(requestID: corrected.requestID, projectID: project))
            _ = try committed(writer.submit(request(writer, key: key, .deleteRecord(correction))))
            XCTAssertTrue(try XCTUnwrap(indexed.receipt(requestID: corrected.requestID, projectID: project)).invalidated)
            XCTAssertFalse(try XCTUnwrap(indexed.selectedWork(key)).rows.contains { $0.revision.reference == correction })
            XCTAssertThrowsError(try XCTUnwrap(indexed.work(key)).revision(correction))
        }
    }
    func testIndexedMandateHeadAndDispositionStayExactAcrossIndependentWrites() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let saved = try committed(writer.submit(request(writer, key: key, .saveMandate(.init(purpose: "First"), accept: true, expectedHead: nil))))
            let old = try XCTUnwrap(saved.references.first)
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            XCTAssertEqual(try indexed.selectedWork(key)?.rows.first?.currentDisposition?.decision, .acceptedIntent)
            let next = try committed(writer.submit(request(writer, key: key, .saveMandate(.init(purpose: "Second"), accept: false, expectedHead: old))))
            let ref = try XCTUnwrap(next.references.first), page = try XCTUnwrap(indexed.selectedWork(key))
            XCTAssertEqual(page.mandateHead, ref); XCTAssertEqual(page.version, next.version)
            XCTAssertNil(page.rows.first { $0.revision.reference == old }?.currentDisposition)
            XCTAssertFalse(try XCTUnwrap(page.rows.first { $0.revision.reference == old }).isHead)
            _ = try committed(writer.submit(request(writer, key: key, .review(ref, .rejected))))
            XCTAssertEqual(try indexed.selectedWork(key)?.rows.first { $0.revision.reference == ref }?.currentDisposition?.decision, .rejected)
        }
    }
    func testIndexedMembershipAndUnrelatedChangesInvalidateCursors() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            for i in 0..<2 { _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "\(i)"), designateNext: false)))) }
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let cursor = try XCTUnwrap(indexed.selectedWork(key, maximumRecords: 1)?.next)
            indexed.updateRegisteredProjects([project])
            XCTAssertNotNil(try indexed.selectedWork(key, after: cursor))
            _ = try create(project, store: writer) // Even an unrelated persisted write invalidates continuation.
            XCTAssertThrowsError(try indexed.selectedWork(key, after: cursor)) { XCTAssertEqual($0 as? AuthoredWorkError, .staleContext) }
            let next = try XCTUnwrap(indexed.selectedWork(key, maximumRecords: 1)?.next)
            indexed.updateRegisteredProjects([])
            XCTAssertThrowsError(try indexed.work(key)) { XCTAssertEqual($0 as? AuthoredWorkError, .wrongProject) }
            indexed.updateRegisteredProjects([project])
            XCTAssertThrowsError(try indexed.selectedWork(key, after: next)) { XCTAssertEqual($0 as? AuthoredWorkError, .staleContext) }
            let foreign = AuthoredWorkKey(projectID: UUID(), workID: key.workID)
            XCTAssertThrowsError(try indexed.selectedWork(foreign)) { XCTAssertEqual($0 as? AuthoredWorkError, .wrongProject) }
        }
    }
    func testIndexedUnrelatedCorruptionFailsClosedAndOwnedRestoreRevalidates() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), other = try create(project, store: writer)
            for work in [key, other] { _ = try committed(writer.submit(request(writer, key: work, .saveMandate(.init(purpose: "Body"), accept: false, expectedHead: nil)))) }
            let raw = try backend(candidate, root: root), original = try XCTUnwrap(raw.read())
            let indexed = ContextAuthoredWorkStore(backend: raw, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            XCTAssertNotNil(try indexed.work(key))
            var ledger = try AuthoredWorkCodec.decodeLedger(original)
            let revision = try XCTUnwrap(ledger.works[other.storageKey]?.revisions.values.first)
            ledger.works[other.storageKey]?.revisions[revision.reference.revisionID.uuidString] = .init(reference: revision.reference,
                body: Data("Tampered unrelated body".utf8), previousRevisionID: revision.previousRevisionID, authoredAt: revision.authoredAt)
            let corrupt = try AuthoredWorkCodec.encode(ledger)
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(original), data: corrupt)
            XCTAssertThrowsError(try indexed.work(key))
            XCTAssertThrowsError(try indexed.selectedWork(key))
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(corrupt), data: original)
            XCTAssertEqual(try indexed.work(key), try writer.work(key))
            var malformed = original; malformed[0] = 33 // Same byte count; cached validation must not conceal invalid JSON.
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(original), data: malformed)
            XCTAssertThrowsError(try indexed.work(key))
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(malformed), data: original)
            XCTAssertNotNil(try indexed.selectedWork(key))
        }
    }
    func testIndexedUnavailableCheckpointClearsOldCursorEvenAfterExactRestore() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            for i in 0..<2 { _ = try committed(writer.submit(request(writer, key: key, .retain(.init(kind: .decision, statement: "\(i)"), designateNext: false)))) }
            let gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let indexed = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let cursor = try XCTUnwrap(indexed.selectedWork(key, maximumRecords: 1)?.next)
            gate.setUnavailable(true)
            XCTAssertThrowsError(try indexed.work(key))
            gate.setUnavailable(false)
            XCTAssertThrowsError(try indexed.selectedWork(key, after: cursor)) { XCTAssertEqual($0 as? AuthoredWorkError, .staleContext) }
            XCTAssertNotNil(try indexed.selectedWork(key))
        }
    }
    func testIndexedUnknownCommitReconcilesExactReceiptAndDeletion() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer)
            let indexed = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            XCTAssertNotNil(try indexed.work(key))
            let failing = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { boundary in
                if case .afterCommit = boundary { throw AuthoredCheckpointFailure.unavailable }
            }), registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let command = try request(writer, key: key, .saveMandate(.init(purpose: "Published despite unknown acknowledgment"), accept: false, expectedHead: nil))
            guard case .unknownCommit(let id) = failing.submit(command) else { return XCTFail("Expected unknown commit") }
            XCTAssertEqual(id, command.id)
            let receipt = try XCTUnwrap(indexed.receipt(requestID: command.id, projectID: project))
            XCTAssertEqual(try indexed.selectedWork(key)?.version, receipt.receipt.version)
            XCTAssertEqual(try committed(failing.submit(command)), receipt.receipt)
            let ref = try XCTUnwrap(receipt.receipt.references.first)
            _ = try committed(writer.submit(request(writer, key: key, .deleteRecord(ref))))
            rejected(failing.submit(command), .deletedTarget)
            XCTAssertTrue(try XCTUnwrap(indexed.receipt(requestID: command.id, projectID: project)).invalidated)
        }
    }
    func testIndexedAdmissionCannotReuseRevokedQuarantinedOrForeignScope() throws {
        try each { candidate, root, project, writer in
            let location = root.appendingPathComponent("observations")
            let diagnostics = ContextCheckpointReadDiagnostics()
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, create: true),
                registeredProjectIDs: [project], readDiagnostics: diagnostics, readPolicy: .reuseValidatedBytes)
            let other = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
            let key = try create(project, store: writer), source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source)
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project], observationAdmission: provider, readPolicy: .reuseValidatedBytes)
            _ = try committed(store.submit(request(writer, key: key, .associate(envelope.alias))))
            for _ in 0..<3 { XCTAssertEqual(try store.associatedWork(envelope.alias), key) }
            XCTAssertGreaterThan(try XCTUnwrap(diagnostics.snapshot()["observation"]).cacheHits, 0)
            try other.revoke(id: source.namespace.id, projectID: project)
            XCTAssertThrowsError(try store.associatedWork(envelope.alias))
            let second = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let secondEnvelope = try provider.capture(eventBytes(), source: second)
            _ = try committed(store.submit(request(writer, key: key, .associate(secondEnvelope.alias))))
            XCTAssertEqual(try store.associatedWork(secondEnvelope.alias), key)
            XCTAssertThrowsError(try other.capture(Data("bad".utf8), source: other.source(id: second.namespace.id, projectID: project)))
            XCTAssertThrowsError(try store.associatedWork(secondEnvelope.alias))
            let foreign = AuthoredObservationAlias(projectID: UUID(), nativeAssociationID: second.namespace.id,
                sourceNamespace: secondEnvelope.alias.sourceNamespace, externalWorkID: secondEnvelope.alias.externalWorkID)
            XCTAssertThrowsError(try store.associatedWork(foreign)) { XCTAssertEqual($0 as? AuthoredWorkError, .wrongProject) }
        }
    }
    func testCachedAdmissionSnapshotStillExcludesIndependentRevocationDuringLookup() throws {
        try each { candidate, root, project, writer in
            let key = try create(project, store: writer), location = root.appendingPathComponent("observations")
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, create: true),
                registeredProjectIDs: [project], readPolicy: .reuseValidatedBytes)
            let other = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source)
            let gate = PausingAuthoredReadBackend(try backend(candidate, root: root))
            let store = ContextAuthoredWorkStore(backend: gate, registeredProjectIDs: [project], observationAdmission: provider, readPolicy: .reuseValidatedBytes)
            _ = try committed(store.submit(request(writer, key: key, .associate(envelope.alias))))
            XCTAssertEqual(try store.associatedWork(envelope.alias), key) // Warm both indexes.
            gate.arm()
            let done = DispatchSemaphore(value: 0), attempted = DispatchSemaphore(value: 0), revoked = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                do { let value = try store.associatedWork(envelope.alias); XCTAssertEqual(value, key) } catch { XCTFail("Lookup failed: \(error)") }
                done.signal()
            }
            defer { gate.release.signal() }
            XCTAssertEqual(gate.ready.wait(timeout: .now() + 5), .success)
            DispatchQueue.global().async {
                attempted.signal()
                do { try other.revoke(id: source.namespace.id, projectID: project) } catch { XCTFail("Revocation failed: \(error)") }
                revoked.signal()
            }
            XCTAssertEqual(attempted.wait(timeout: .now() + 5), .success)
            let wait = revoked.wait(timeout: .now() + 0.1)
            XCTAssertEqual(wait, .timedOut)
            gate.release.signal()
            XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
            if wait == .timedOut { XCTAssertEqual(revoked.wait(timeout: .now() + 5), .success) }
            XCTAssertThrowsError(try store.associatedWork(envelope.alias))
        }
    }
    func testCachedRegisteredForeignScopeCannotBorrowAliasOrWorkIdentity() throws {
        try each { candidate, root, project, writer in
            let otherProject = UUID(), registered: Set<UUID> = [project, otherProject]
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: root.appendingPathComponent("observations"), create: true),
                registeredProjectIDs: registered, readPolicy: .reuseValidatedBytes)
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source), key = try create(project, store: writer)
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: registered,
                observationAdmission: provider, readPolicy: .reuseValidatedBytes)
            _ = try committed(store.submit(request(writer, key: key, .associate(envelope.alias))))
            XCTAssertEqual(try store.associatedWork(envelope.alias), key)
            let foreign = AuthoredObservationAlias(projectID: otherProject, nativeAssociationID: source.namespace.id,
                sourceNamespace: envelope.alias.sourceNamespace, externalWorkID: envelope.alias.externalWorkID)
            XCTAssertThrowsError(try store.associatedWork(foreign)) { XCTAssertEqual($0 as? AuthoredWorkError, .observationUnavailable) }
            let foreignKey = AuthoredWorkKey(projectID: otherProject, workID: key.workID)
            XCTAssertNil(try store.work(foreignKey)); XCTAssertNil(try store.selectedWork(foreignKey))
            let receiptID = try XCTUnwrap(AuthoredWorkCodec.decodeLedger(backend(candidate, root: root).read()).receipts.values.first?.receipt.requestID)
            XCTAssertThrowsError(try store.receipt(requestID: receiptID, projectID: otherProject)) { XCTAssertEqual($0 as? AuthoredWorkError, .wrongProject) }
        }
    }
    func testNativeServiceIsSharedAndNeverFallsBackToTemporaryStorage() throws {
        let services = ContextAuthoredWorkServices()
        XCTAssertThrowsError(try services.open(root: nil, registeredProjectIDs: []))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("AuthoredService-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let project = UUID()
        let first = try services.open(root: root, registeredProjectIDs: [project], initializeNew: true)
        let second = try services.open(root: root, registeredProjectIDs: [project])
        XCTAssertTrue(first === second)
        XCTAssertThrowsError(try services.open(root: root.appendingPathComponent("foreign"), registeredProjectIDs: [project]))
        _ = try create(project, store: first)
    }
    func testVersionUsesExactDecimalStrings() throws {
        let version = AuthoredWorkVersion(UInt64.max)
        XCTAssertEqual(String(data: try AuthoredWorkCodec.encode(version), encoding: .utf8), "\"18446744073709551615\"")
        XCTAssertEqual(try JSONDecoder().decode(AuthoredWorkVersion.self, from: AuthoredWorkCodec.encode(version)), version)
        for invalid in ["\"01\"", "\"-1\"", "9007199254740993", "\"18446744073709551616\""] {
            XCTAssertThrowsError(try JSONDecoder().decode(AuthoredWorkVersion.self, from: Data(invalid.utf8)))
        }
        XCTAssertThrowsError(try version.advanced())
    }
    func testMissingStoresAreNotRecreated() throws {
        for candidate in Candidate.allCases {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("AbsentAuthored-\(UUID().uuidString)")
            XCTAssertThrowsError(try backend(candidate, root: root))
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        }
    }
    func testProjectMembershipAndTitleBounds() throws {
        try each { _, _, project, store in
            let foreign = AuthoredWorkKey.minted(projectID: UUID())
            rejected(store.submit(.init(id: UUID(), work: foreign, expectedVersion: .init(0), mutation: .create(title: "X"))), .wrongProject)
            XCTAssertThrowsError(try store.work(foreign))
            let key = AuthoredWorkKey.minted(projectID: project)
            rejected(store.submit(.init(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: String(repeating: "é", count: 257)))), .invalidContent)
            XCTAssertNil(try store.work(key))
        }
    }
    func testAcceptedIntentAndNewDraftDoesNotInheritAcceptance() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let accepted = try committed(store.submit(try request(store, key: key, .saveMandate(.init(purpose: "First"), accept: true, expectedHead: nil))))
            let first = try XCTUnwrap(accepted.references.first)
            var state = try XCTUnwrap(store.work(key))
            XCTAssertEqual(state.currentDisposition(for: first)?.decision, .acceptedIntent)
            let draft = try committed(store.submit(try request(store, key: key, .saveMandate(.init(purpose: "Second"), accept: false, expectedHead: first))))
            state = try XCTUnwrap(store.work(key))
            XCTAssertNil(state.currentDisposition(for: first))
            XCTAssertNil(state.currentDisposition(for: try XCTUnwrap(draft.references.first)))
            XCTAssertEqual(state.dispositions.count, 1)
            rejected(store.submit(try request(store, key: key, .review(first, .acceptedIntent))), .conflict)
        }
    }
    func testExactReplayAndChangedBodyRejection() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let command = try request(store, key: key, .saveMandate(.init(purpose: "Exact"), accept: true, expectedHead: nil))
            let first = try committed(store.submit(command))
            let reopened = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            XCTAssertEqual(try committed(reopened.submit(command)), first)
            rejected(reopened.submit(.init(id: command.id, work: key, expectedVersion: command.expectedVersion, mutation: .archive(true))), .idempotencyConflict)
            XCTAssertEqual(try reopened.work(key)?.version, first.version)
        }
    }
    func testStaleWritesAndWrongTargetKindsReject() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let stale = try request(store, key: key, .archive(true))
            let receipt = try committed(store.submit(try request(store, key: key, .saveMandate(.init(purpose: "Purpose"), accept: true, expectedHead: nil))))
            rejected(store.submit(stale), .conflict)
            let ref = try XCTUnwrap(receipt.references.first)
            rejected(store.submit(try request(store, key: key, .review(ref, .acceptedComparison))), .invalidContent)
            rejected(store.submit(try request(store, key: key, .saveComparison(.init(question: "Mismatch"), recordID: ref.recordID, expectedHead: ref, review: false))), .missingTarget)
            XCTAssertEqual(try store.work(key)?.version, receipt.version)
        }
    }
    func testCorrectionReplacesActiveEntryWithoutInventingNextDecision() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let original = try committed(store.submit(try request(store, key: key, .retain(.init(kind: .decision, statement: "Original"), designateNext: true))))
            let ref = try XCTUnwrap(original.references.first)
            var correction = AuthoredContinuity(kind: .correction, statement: "Corrected")
            correction.supersedes = ref
            let corrected = try committed(store.submit(try request(store, key: key, .retain(correction, designateNext: false))))
            let state = try XCTUnwrap(store.work(key))
            XCTAssertNil(state.nextDecision)
            XCTAssertEqual(state.activeContinuity, [try XCTUnwrap(corrected.references.first).revisionID])
            XCTAssertEqual(state.revisions.count, 2)
            rejected(store.submit(try request(store, key: key, .retain(correction, designateNext: false))), .conflict)
            let other = try create(project, store: store)
            rejected(store.submit(try request(store, key: other, .retain(correction, designateNext: false))), .wrongProject)
        }
    }
    func testComparisonReviewRequiresCompleteExactReferences() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            var comparison = AuthoredComparison(question: "Same task?")
            rejected(store.submit(try request(store, key: key, .saveComparison(comparison, recordID: nil, expectedHead: nil, review: true))), .invalidContent)
            comparison.baseline = .init(projectID: project, nativeSourceID: UUID(), locator: "baseline", digest: nil, digestScope: nil)
            comparison.variant = .init(projectID: project, nativeSourceID: UUID(), locator: "variant", digest: nil, digestScope: nil)
            comparison.result = .notComparable
            comparison.interpretation = "Different tasks; these links do not establish a comparison."
            let saved = try committed(store.submit(try request(store, key: key, .saveComparison(comparison, recordID: nil, expectedHead: nil, review: true))))
            let state = try XCTUnwrap(store.work(key))
            XCTAssertEqual(state.currentDisposition(for: try XCTUnwrap(saved.references.first))?.decision, .acceptedComparison)
            XCTAssertTrue(state.activeContinuity.isEmpty)
            XCTAssertNil(state.nextDecision)
        }
    }
    func testSupportScopeAndUTF8Limits() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            var mandate = AuthoredMandate(purpose: "Valid")
            mandate.support = [.init(projectID: UUID(), nativeSourceID: UUID(), locator: "foreign", digest: nil, digestScope: nil)]
            rejected(store.submit(try request(store, key: key, .saveMandate(mandate, accept: true, expectedHead: nil))), .wrongProject)
            mandate = .init(purpose: String(repeating: "🧠", count: 2049))
            rejected(store.submit(try request(store, key: key, .saveMandate(mandate, accept: true, expectedHead: nil))), .invalidContent)
            XCTAssertEqual(try store.work(key)?.version.value, 1)
        }
    }
    func testSQLiteEffectiveDurabilityConfiguration() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SQLiteConfig-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let backend = try AuthoredSQLiteCheckpoint(root: root, createNew: true)
        XCTAssertEqual(try backend.configuration(), AuthoredSQLiteConfiguration(
            journalMode: "wal", synchronous: 2, fullFSync: true, checkpointFullFSync: true))
    }

    func testSQLitePageQuotaFullRollsBackWithoutReceipt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SQLiteFull-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let project = UUID()
        let backend = try AuthoredSQLiteCheckpoint(root: root, createNew: true, maximumPageCount: 4)
        let store = ContextAuthoredWorkStore(backend: backend, registeredProjectIDs: [project])
        let key = try create(project, store: store)
        let prior = try XCTUnwrap(backend.read())
        XCTAssertThrowsError(try backend.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(prior),
                                                       data: Data(repeating: 0x41, count: 64 * 1024))) { error in
            guard case AuthoredCheckpointFailure.database(let code) = error else {
                return XCTFail("Expected SQLite's real FULL result, got \(error)")
            }
            XCTAssertEqual(code, SQLITE_FULL)
        }
        XCTAssertEqual(try backend.read(), prior)
        var mandate = AuthoredMandate(purpose: String(repeating: "p", count: 8192))
        mandate.inScope = Array(repeating: String(repeating: "s", count: 1024), count: 16)
        let command = try request(store, key: key, .saveMandate(mandate, accept: true, expectedHead: nil))
        rejected(store.submit(command), .storageUnavailable)
        XCTAssertEqual(try store.work(key)?.version.value, 1)
        XCTAssertNil(try store.receipt(requestID: command.id, projectID: project))
    }

    func testBundleRetriesInterruptedAndPartialWrites() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PartialWrite-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let project = UUID()
        let first = ContextAuthoredWorkStore(backend: try AuthoredBundleCheckpoint(root: root, createNew: true), registeredProjectIDs: [project])
        let key = try create(project, store: first)
        var calls = 0
        let backend = try AuthoredBundleCheckpoint(root: root, fileWrite: { fd, bytes, count in
            calls += 1
            if calls == 1 { errno = EINTR; return -1 }
            return Darwin.write(fd, bytes, min(count, 31))
        })
        let writer = ContextAuthoredWorkStore(backend: backend, registeredProjectIDs: [project])
        _ = try committed(writer.submit(try request(first, key: key, .archive(true))))
        XCTAssertGreaterThan(calls, 2)
        XCTAssertEqual(try first.work(key)?.version.value, 2)
        XCTAssertEqual(try first.work(key)?.archived, true)
    }

    func testBundlePartialENOSPCDoesNotPublishReceipt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ENOSPC-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let project = UUID()
        let first = ContextAuthoredWorkStore(backend: try AuthoredBundleCheckpoint(root: root, createNew: true), registeredProjectIDs: [project])
        let key = try create(project, store: first)
        let command = try request(first, key: key, .archive(true))
        var calls = 0
        let backend = try AuthoredBundleCheckpoint(root: root, fileWrite: { fd, bytes, count in
            calls += 1
            if calls == 1 { return Darwin.write(fd, bytes, min(count, 31)) }
            errno = ENOSPC
            return -1
        })
        let writer = ContextAuthoredWorkStore(backend: backend, registeredProjectIDs: [project])
        rejected(writer.submit(command), .storageUnavailable)
        XCTAssertEqual(calls, 2)
        XCTAssertNil(try first.receipt(requestID: command.id, projectID: project))
        XCTAssertEqual(try first.work(key)?.version.value, 1)
        XCTAssertFalse(try XCTUnwrap(first.work(key)).archived)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path).contains { $0.hasPrefix(".prepared-") })
    }

    func testFilesystemPermissionDenialDoesNotAcknowledgeSave() throws {
        XCTAssertNotEqual(geteuid(), 0, "Permission characterization must not run as root")
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let command = try request(store, key: key, .archive(true))
            let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            defer {
                _ = chmod(root.path, 0o700)
                for file in files { _ = chmod(file.path, 0o600) }
            }
            for file in files { XCTAssertEqual(chmod(file.path, 0o400), 0) }
            XCTAssertEqual(chmod(root.path, 0o500), 0)
            do {
                let denied = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
                rejected(denied.submit(command), .storageUnavailable)
            } catch { XCTAssertTrue(error is AuthoredCheckpointFailure) }
            XCTAssertEqual(chmod(root.path, 0o700), 0)
            for file in files { XCTAssertEqual(chmod(file.path, 0o600), 0) }
            XCTAssertEqual(try store.work(key)?.version.value, 1)
            XCTAssertNil(try store.receipt(requestID: command.id, projectID: project))
        }
    }

    func testBundleReopenRemovesOnlyOwnedPreparedPayloads() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PreparedRecovery-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try AuthoredBundleCheckpoint(root: root, createNew: true)
        let orphan = root.appendingPathComponent(".prepared-\(UUID().uuidString)")
        let unrelated = root.appendingPathComponent(".prepared-not-a-native-uuid")
        try Data("PRIVATE-UNCOMMITTED-FIXTURE".utf8).write(to: orphan)
        try Data("unrelated".utf8).write(to: unrelated)
        let reopened = try AuthoredBundleCheckpoint(root: root)
        _ = try reopened.read()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
        XCTAssertNotNil(try reopened.read())
    }

    func testOversizedBundlePayloadFailsBeforeAllocation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OversizedPayload-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let backend = try AuthoredBundleCheckpoint(root: root, createNew: true)
        let file = root.appendingPathComponent("authored-checkpoint.json")
        let fd = open(file.path, O_WRONLY)
        XCTAssertGreaterThanOrEqual(fd, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }
        XCTAssertEqual(ftruncate(fd, off_t(AuthoredWorkCodec.maximumLedgerBytes + 1)), 0)
        XCTAssertThrowsError(try backend.read())
    }

    func testBeforeCommitFailureDoesNotPublishOrCache() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let failing = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { if case .beforeCommit = $0 { throw AuthoredWorkError.storageUnavailable } }), registeredProjectIDs: [project])
            rejected(failing.submit(try request(store, key: key, .archive(true))), .storageUnavailable)
            XCTAssertFalse(try XCTUnwrap(store.work(key)).archived)
            let reopened = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            XCTAssertEqual(try reopened.work(key)?.version.value, 1)
        }
    }
    func testUnknownCommitReconcilesByRequestID() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let command = try request(store, key: key, .saveMandate(.init(purpose: "Persisted"), accept: true, expectedHead: nil))
            let failing = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { if case .afterCommit = $0 { throw AuthoredWorkError.storageUnavailable } }), registeredProjectIDs: [project])
            guard case .unknownCommit(let id) = failing.submit(command) else { return XCTFail("Expected unknown commit") }
            XCTAssertEqual(id, command.id)
            let reopened = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            let stored = try XCTUnwrap(reopened.receipt(requestID: id, projectID: project))
            XCTAssertEqual(try committed(reopened.submit(command)), stored.receipt)
            XCTAssertEqual(try reopened.work(key)?.version.value, 2)
        }
    }
    func testDeletionRemovesPayloadAndInvalidatesOldReplay() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let command = try request(store, key: key, .retain(.init(kind: .decision, statement: "PRIVATE-PAYLOAD"), designateNext: true))
            let receipt = try committed(store.submit(command))
            let ref = try XCTUnwrap(receipt.references.first)
            _ = try committed(store.submit(try request(store, key: key, .deleteRecord(ref))))
            let reopened = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            let state = try XCTUnwrap(reopened.work(key))
            XCTAssertTrue(state.revisions.isEmpty)
            XCTAssertTrue(state.activeContinuity.isEmpty)
            XCTAssertNil(state.nextDecision)
            rejected(reopened.submit(command), .deletedTarget)
            let exported = try AuthoredWorkCodec.decodeLedger(reopened.export(projectID: project))
            XCTAssertTrue(try XCTUnwrap(exported.works[key.storageKey]).revisions.isEmpty)
            XCTAssertEqual(try reopened.receipt(requestID: command.id, projectID: project)?.invalidated, true)
        }
    }
    func testExportIsProjectScopedAndBytesRoundTrip() throws {
        try each { _, _, project, store in
            let other = UUID(); store.updateRegisteredProjects([project, other])
            let key = try create(project, store: store)
            let foreign = try create(other, store: store)
            let ref = try XCTUnwrap(try committed(store.submit(try request(store, key: key, .saveMandate(.init(purpose: "évidence"), accept: true, expectedHead: nil)))).references.first)
            let exported = try AuthoredWorkCodec.decodeLedger(store.export(projectID: project))
            XCTAssertNil(exported.works[foreign.storageKey])
            let original = try XCTUnwrap(store.work(key)).revision(ref)
            let restored = try XCTUnwrap(exported.works[key.storageKey]).revision(ref)
            XCTAssertEqual(restored.body, original.body)
            XCTAssertEqual(ContextWorkHash.sha256Hex(restored.body), ref.digest)
        }
    }
    func testUnknownSchemaAndCorruptPayloadFailClosed() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let raw = try backend(candidate, root: root)
            let previous = try XCTUnwrap(raw.read())
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(previous), data: Data("{\"schema\":\"future\"}".utf8))
            XCTAssertThrowsError(try store.work(key)) { XCTAssertEqual($0 as? AuthoredWorkError, .unsupportedSchema) }
            rejected(store.submit(.init(id: UUID(), work: key, expectedVersion: .init(1), mutation: .archive(true))), .unsupportedSchema)
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(try XCTUnwrap(raw.read())), data: Data("truncated".utf8))
            rejected(store.submit(.init(id: UUID(), work: key, expectedVersion: .init(1), mutation: .archive(true))), .corruptStore)
        }
    }
    func testQualifiedAliasesAcrossTwelveSyntheticSessions() throws {
        try each { candidate, root, first, _ in
            let projects = [first, UUID(), UUID()]
            let catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: Set(projects))
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root),
                registeredProjectIDs: Set(projects), observationAdmission: catalog)
            let keys = try projects.map { try create($0, store: store) }
            var associations: [(AuthoredObservationAlias, AuthoredWorkKey)] = []
            for i in 0..<12 {
                let key = keys[i % 3]
                let source = try catalog.registerSource(projectID: key.projectID, namespace: .liveProducer)
                // Intentionally identical producer/work/run/event IDs across native scopes.
                let bytes = try eventBytes(workID: "reused-work-id", eventID: "reused-event", locator: "/same/cwd")
                let envelope = try catalog.capture(bytes, source: source)
                XCTAssertEqual(envelope.originalEventBytes, bytes)
                let alias = envelope.alias
                _ = try committed(store.submit(try request(store, key: key, .associate(alias))))
                associations.append((alias, key))
            }
            for (alias, key) in associations { XCTAssertEqual(try store.associatedWork(alias), key) }
            let alias = associations[0].0
            let conflicting = try create(first, store: store)
            rejected(store.submit(try request(store, key: conflicting, .associate(alias))), .conflict)
            XCTAssertEqual(try store.associatedWork(alias), keys[0])
        }
    }
    func testMissingCommittedPayloadFailsClosedOnReopen() throws {
        try each { candidate, root, project, store in
            _ = try create(project, store: store)
            let name = candidate == .bundle ? "authored-checkpoint.json" : "authored-checkpoint.sqlite3"
            try FileManager.default.removeItem(at: root.appendingPathComponent(name))
            XCTAssertThrowsError(try backend(candidate, root: root))
        }
    }
    func testTamperedRevisionAndCyclicHistoryReject() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let receipt = try committed(store.submit(try request(store, key: key, .saveMandate(.init(purpose: "Original"), accept: true, expectedHead: nil))))
            let ref = try XCTUnwrap(receipt.references.first)
            let raw = try backend(candidate, root: root)
            let originalBytes = try XCTUnwrap(raw.read())
            var ledger = try AuthoredWorkCodec.decodeLedger(originalBytes)
            let revision = try XCTUnwrap(ledger.works[key.storageKey]?.revisions[ref.revisionID.uuidString])
            ledger.works[key.storageKey]?.revisions[ref.revisionID.uuidString] = AuthoredRevision(reference: ref, body: Data("tampered".utf8), previousRevisionID: nil, authoredAt: revision.authoredAt)
            let damaged = try AuthoredWorkCodec.encode(ledger)
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(originalBytes), data: damaged)
            rejected(store.submit(.init(id: UUID(), work: key, expectedVersion: receipt.version, mutation: .archive(true))), .corruptStore)
            ledger.works[key.storageKey]?.revisions[ref.revisionID.uuidString] = AuthoredRevision(reference: ref, body: revision.body, previousRevisionID: ref.revisionID, authoredAt: revision.authoredAt)
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(damaged), data: AuthoredWorkCodec.encode(ledger))
            rejected(store.submit(.init(id: UUID(), work: key, expectedVersion: receipt.version, mutation: .archive(true))), .corruptStore)
        }
    }
    func testCorruptReceiptCannotAcknowledgeAnotherWork() throws {
        try each { candidate, root, project, store in
            let key = AuthoredWorkKey.minted(projectID: project)
            let command = AuthoredRequest(id: UUID(), work: key, expectedVersion: .init(0), mutation: .create(title: "Receipt scope"))
            let receipt = try committed(store.submit(command))
            let raw = try backend(candidate, root: root)
            let bytes = try XCTUnwrap(raw.read())
            var ledger = try AuthoredWorkCodec.decodeLedger(bytes)
            let original = try XCTUnwrap(ledger.receipts[command.id.uuidString])
            let foreignReceipt = AuthoredReceipt(requestID: receipt.requestID,
                work: .minted(projectID: UUID()), version: receipt.version,
                references: [], committedAt: receipt.committedAt)
            ledger.receipts[command.id.uuidString] = AuthoredStoredReceipt(
                fingerprint: original.fingerprint, receipt: foreignReceipt)
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(bytes),
                                   data: AuthoredWorkCodec.encode(ledger))
            rejected(store.submit(command), .corruptStore)
            XCTAssertThrowsError(try store.receipt(requestID: command.id, projectID: project))
        }
    }

    func testReducerRejectionDoesNotPartiallyPublishAliases() throws {
        let key = AuthoredWorkKey.minted(projectID: UUID())
        var ledger = AuthoredLedger()
        var state = AuthoredWorkState(key: key, title: "Overflow")
        state.version = .init(UInt64.max)
        ledger.works[key.storageKey] = state
        let prior = try AuthoredWorkCodec.encode(ledger)
        let alias = AuthoredObservationAlias(projectID: key.projectID, nativeAssociationID: UUID(), sourceNamespace: "native", externalWorkID: "x")
        XCTAssertThrowsError(try AuthoredWorkReducer.apply(.init(id: UUID(), work: key, expectedVersion: state.version, mutation: .associate(alias)), to: &ledger))
        XCTAssertEqual(try AuthoredWorkCodec.encode(ledger), prior)
        XCTAssertTrue(ledger.aliases.isEmpty)
    }
    func testQualifiedAliasEncodingCannotCollideAtDelimiters() {
        let project = UUID(), association = UUID()
        let a = AuthoredObservationAlias(projectID: project, nativeAssociationID: association, sourceNamespace: "a:b", externalWorkID: "c")
        let b = AuthoredObservationAlias(projectID: project, nativeAssociationID: association, sourceNamespace: "a", externalWorkID: "b:c")
        XCTAssertNotEqual(a.storageKey, b.storageKey)
    }
    private func eventBytes(workID: String = "reused-work-id", eventID: String = "reused-event",
                            locator: String? = nil, label: String? = nil) throws -> Data {
        var event = ContextWorkflowEvent.make(kind: .runStarted, workID: .init(rawValue: workID),
            producerID: "same-producer", producerEpoch: "same-epoch", producerSeq: 1,
            receivedAt: Date(timeIntervalSince1970: 42), runID: .init(rawValue: "same-run"),
            payload: ContextEventPayload(title: label, projectLocator: locator))
        event.eventID = .init(rawValue: eventID)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(event)
    }
    private func decodeEvent(_ bytes: Data) throws -> ContextWorkflowEvent {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ContextWorkflowEvent.self, from: bytes)
    }
    private func identityStore(_ candidate: Candidate, root: URL, projects: Set<UUID>,
                               catalog: ContextObservationAdmissionCatalog) throws -> ContextAuthoredWorkStore {
        ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: projects,
                                observationAdmission: catalog)
    }
    func testCorruptAliasCannotAcknowledgeAnotherProject() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let raw = try backend(candidate, root: root)
            let bytes = try XCTUnwrap(raw.read())
            var ledger = try AuthoredWorkCodec.decodeLedger(bytes)
            let foreign = AuthoredObservationAlias(projectID: UUID(), nativeAssociationID: UUID(),
                sourceNamespace: "liveProducer", externalWorkID: "reused-work-id")
            ledger.aliases[foreign.storageKey] = key
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(bytes), data: AuthoredWorkCodec.encode(ledger))
            XCTAssertThrowsError(try store.work(key)) { XCTAssertEqual($0 as? AuthoredWorkError, .corruptStore) }
            XCTAssertThrowsError(try store.export(projectID: project))
        }
    }
    func testAliasStorageKeyRoundtripAndCorruptionBounds() throws {
        let alias = AuthoredObservationAlias(projectID: UUID(), nativeAssociationID: UUID(),
            sourceNamespace: "native:π", externalWorkID: "reused:工作")
        XCTAssertEqual(try AuthoredObservationAlias.decodeStorageKey(alias.storageKey), alias)
        for invalid in ["", "036:" + String(alias.storageKey.dropFirst(3)), alias.storageKey + "extra",
                        "9999:x", String(repeating: "1", count: 2201), "36:not-a-uuid"] {
            XCTAssertThrowsError(try AuthoredObservationAlias.decodeStorageKey(invalid))
        }
    }
    func testAssociationWithoutNativeAdmissionFailsClosed() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: UUID(),
                sourceNamespace: "liveProducer", externalWorkID: "reused-work-id")
            let command = try request(store, key: key, .associate(alias))
            rejected(store.submit(command), .observationUnavailable)
            XCTAssertThrowsError(try store.associatedWork(alias))
            XCTAssertNil(try store.receipt(requestID: command.id, projectID: project))
            XCTAssertEqual(try store.work(key)?.version.value, 1)
        }
    }
    func testLegacyHistoryCannotBeAdmittedByQualifiedRelabeling() throws {
        try each { candidate, root, project, _ in
            let catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: [project])
            let store = try identityStore(candidate, root: root, projects: [project], catalog: catalog)
            let key = try create(project, store: store)
            let original = [try eventBytes(locator: "/project/a"), try eventBytes(eventID: "other", locator: "/project/b")]
            let events = try original.map { try decodeEvent($0) }
            for mixed in [false, true] {
                let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
                let alias = try catalog.alias(for: "reused-work-id", source: source)
                try catalog.quarantineLegacy(alias, events: mixed ? events : [events[0]])
                let reason: AuthoredWorkError = mixed ? .ambiguousObservation : .observationUnavailable
                let command = try request(store, key: key, .associate(alias))
                rejected(store.submit(command), reason)
                XCTAssertThrowsError(try catalog.capture(original[0], source: source)) { XCTAssertEqual($0 as? AuthoredWorkError, reason) }
                XCTAssertThrowsError(try store.associatedWork(alias))
                XCTAssertNil(try store.receipt(requestID: command.id, projectID: project))
            }
            XCTAssertEqual(events, try original.map { try decodeEvent($0) })
            XCTAssertEqual(try store.work(key)?.version.value, 1)
        }
    }
    func testUnknownForeignAndRevokedSourcesCannotJoinAuthoredWork() throws {
        try each { candidate, root, project, _ in
            let other = UUID(), projects: Set<UUID> = [project, UUID()]
            let catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: projects)
            let foreignCatalog = ContextObservationAdmissionCatalog(registeredProjectIDs: projects)
            let store = try identityStore(candidate, root: root, projects: projects, catalog: catalog)
            let key = try create(project, store: store)
            let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
            let alias = try catalog.alias(for: "reused-work-id", source: source)
            rejected(store.submit(try request(store, key: key, .associate(alias))), .observationUnavailable)
            XCTAssertThrowsError(try catalog.registerSource(projectID: other, namespace: .liveProducer))
            XCTAssertThrowsError(try foreignCatalog.capture(eventBytes(), source: source))
            _ = try catalog.capture(eventBytes(), source: source)
            let forged = AuthoredObservationAlias(projectID: project, nativeAssociationID: alias.nativeAssociationID,
                sourceNamespace: "importedReport", externalWorkID: alias.externalWorkID)
            rejected(store.submit(try request(store, key: key, .associate(forged))), .observationUnavailable)
            let wrongProject = AuthoredObservationAlias(projectID: UUID(), nativeAssociationID: alias.nativeAssociationID,
                sourceNamespace: alias.sourceNamespace, externalWorkID: alias.externalWorkID)
            rejected(store.submit(try request(store, key: key, .associate(wrongProject))), .wrongProject)
            catalog.updateRegisteredProjects([]); catalog.updateRegisteredProjects(projects)
            rejected(store.submit(try request(store, key: key, .associate(alias))), .observationUnavailable)
            XCTAssertThrowsError(try catalog.capture(eventBytes(), source: source))
        }
    }
    func testReceiptReplayDoesNotReadmitUnavailableObservations() throws {
        try each { candidate, root, project, _ in
            let catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: [project])
            let store = try identityStore(candidate, root: root, projects: [project], catalog: catalog)
            let key = try create(project, store: store)
            let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
            let first = try catalog.capture(eventBytes(), source: source)
            XCTAssertEqual(try catalog.capture(eventBytes(), source: source), first)
            let command = try request(store, key: key, .associate(first.alias))
            let receipt = try committed(store.submit(command))
            XCTAssertThrowsError(try catalog.capture(eventBytes(label: "changed"), source: source)) {
                XCTAssertEqual($0 as? AuthoredWorkError, .ambiguousObservation)
            }
            XCTAssertEqual(try committed(store.submit(command)), receipt)
            XCTAssertThrowsError(try store.associatedWork(first.alias))
            rejected(store.submit(try request(store, key: key, .associate(first.alias))), .ambiguousObservation)
            let reopened = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            XCTAssertEqual(try committed(reopened.submit(command)), receipt)
            XCTAssertThrowsError(try reopened.associatedWork(first.alias))
            XCTAssertEqual(try reopened.work(key)?.version, receipt.version)
        }
    }
    func testQualifiedNamespaceNotCwdControlsNewHistoryMembership() throws {
        let project = UUID(), catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: [])
        catalog.updateRegisteredProjects([project])
        let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
        let a = try eventBytes(locator: "/first/cwd"), b = try eventBytes(eventID: "two", locator: "/second/cwd")
        let first = try catalog.capture(a, source: source)
        let second = try catalog.capture(b, source: source)
        XCTAssertEqual(first.alias, second.alias)
        XCTAssertEqual(Set(try catalog.envelopes(first.alias).map { $0.originalEventBytes }), Set([a, b]))
        XCTAssertEqual(first.digest, ContextWorkHash.sha256Hex(a))
        let imported = try catalog.registerSource(projectID: project, namespace: .importedReport)
        XCTAssertNotEqual(try catalog.capture(a, source: imported).alias, first.alias)
    }
    func testInvalidAndOversizedIngressQuarantinesNativeSource() throws {
        let project = UUID(), catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: [])
        catalog.updateRegisteredProjects([project])
        for invalid in [Data("truncated".utf8), Data(repeating: 65, count: ContextObservationAdmissionCatalog.maximumEventBytes + 1)] {
            let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
            let alias = try catalog.capture(eventBytes(), source: source).alias
            XCTAssertThrowsError(try catalog.capture(invalid, source: source))
            XCTAssertThrowsError(try catalog.envelopes(alias))
            XCTAssertThrowsError(try catalog.capture(eventBytes(eventID: "new"), source: source))
        }
    }
    func testTwoWindowSelectionBookmarksStayIndependentAcrossReopen() throws {
        try each { _, root, project, store in
            let otherProject = UUID(); store.updateRegisteredProjects([project, otherProject])
            let first = try create(project, store: store), second = try create(otherProject, store: store)
            let a = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            let b = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            try a.chooseProject(project); try a.selectWork(first); try a.pinSelectedWork()
            try b.chooseProject(otherProject); try b.followSession(work: second)
            let originalA = a.snapshot, originalB = b.snapshot
            XCTAssertNotEqual(originalA.context.work, originalB.context.work)
            XCTAssertThrowsError(try a.selectWork(second)) { XCTAssertEqual($0 as? AuthoredWorkError, .wrongProject) }
            XCTAssertEqual(b.snapshot, originalB)
            XCTAssertFalse(a.accepts(originalB.context))
            let bookmarks = try AuthoredWindowSelectionBookmarks(root: root)
            try bookmarks.save(a.bookmark()); try bookmarks.save(b.bookmark())
            let restoredA = ContextAuthoredWindowSelection(windowID: a.windowID, store: store)
            let restoredB = ContextAuthoredWindowSelection(windowID: b.windowID, store: store)
            let reopened = try AuthoredWindowSelectionBookmarks(root: root)
            try restoredA.restore(XCTUnwrap(reopened.load(windowID: a.windowID)))
            try restoredB.restore(XCTUnwrap(reopened.load(windowID: b.windowID)))
            XCTAssertEqual(restoredA.snapshot.context.work, first); XCTAssertEqual(restoredA.snapshot.mode, .pinned)
            XCTAssertEqual(restoredB.snapshot.context.work, second); XCTAssertEqual(restoredB.snapshot.mode, .followSession)
            XCTAssertFalse(restoredA.accepts(originalA.context)); XCTAssertFalse(restoredB.accepts(originalB.context))
            XCTAssertThrowsError(try restoredA.restore(b.bookmark()))
            XCTAssertEqual(try store.work(first)?.version.value, 1)
            XCTAssertEqual(try store.work(second)?.version.value, 1)
        }
    }
    func testSelectionRequiresNativeMembershipNotAuthoredPrefix() throws {
        try each { _, _, project, store in
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            XCTAssertNil(window.snapshot.context.projectID); XCTAssertNil(window.snapshot.context.work)
            XCTAssertThrowsError(try window.chooseProject(UUID()))
            try window.chooseProject(project)
            let fake = AuthoredWorkKey.minted(projectID: project)
            XCTAssertThrowsError(try window.selectWork(fake)) { XCTAssertEqual($0 as? AuthoredWorkError, .missingTarget) }
            XCTAssertThrowsError(try window.pinSelectedWork())
            XCTAssertNil(window.snapshot.context.work)
        }
    }
    func testDirtyEditorBlocksSelectionUntilExplicitDiscardOrSavedReceipt() throws {
        try each { _, _, project, store in
            let first = try create(project, store: store), second = try create(project, store: store)
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            try window.chooseProject(project); try window.selectWork(first)
            let binding = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            try window.markEditorDirty(binding)
            let original = window.snapshot
            for operation in [{ try window.selectWork(second) }, { try window.chooseProject(nil) },
                              { try window.pinSelectedWork() }, { try window.followSession(work: second) }] {
                XCTAssertThrowsError(try operation()) { XCTAssertEqual($0 as? AuthoredWorkError, .dirtyEditor) }
                XCTAssertEqual(window.snapshot, original); XCTAssertEqual(window.editorContext, binding)
            }
            XCTAssertThrowsError(try window.finishSavedEditor(binding))
            try window.validateEditorForSave(binding)
            _ = try committed(window.submitEditor(binding,
                mutation: .saveMandate(.init(purpose: "Original target"), accept: false, expectedHead: nil)))
            try window.finishSavedEditor(binding)
            try window.selectWork(second)
            XCTAssertEqual(window.snapshot.context.work, second)
            XCTAssertEqual(try store.work(first)?.version.value, 2); XCTAssertEqual(try store.work(second)?.version.value, 1)
            let another = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            try window.markEditorDirty(another); try window.discardEditor(another); try window.selectWork(first)
            XCTAssertThrowsError(try window.markEditorDirty(another))
        }
    }
    func testSharedVersionConflictDoesNotMutateEitherWindowSelection() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let a = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            let b = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            for window in [a, b] { try window.chooseProject(project); try window.selectWork(key) }
            let binding = try a.openEditor(selection: a.snapshot.context, kind: .mandate)
            try a.markEditorDirty(binding)
            let beforeA = a.snapshot, beforeB = b.snapshot
            let update = try request(store, key: key, .saveMandate(.init(purpose: "Other window"), accept: false, expectedHead: nil))
            _ = try committed(store.submit(update))
            XCTAssertThrowsError(try a.validateEditorForSave(binding)) { XCTAssertEqual($0 as? AuthoredWorkError, .conflict) }
            rejected(store.submit(.init(id: binding.requestID, work: key, expectedVersion: binding.expectedVersion,
                mutation: .saveMandate(.init(purpose: "Stale editor"), accept: false, expectedHead: nil))), .conflict)
            XCTAssertEqual(a.snapshot, beforeA); XCTAssertEqual(b.snapshot, beforeB)
            XCTAssertEqual(a.editorContext, binding)
        }
    }
    func testStaleAndForeignWindowEditorBindingsCannotRetarget() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store), other = try create(project, store: store)
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            let foreign = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            for w in [window, foreign] { try w.chooseProject(project); try w.selectWork(key) }
            let old = window.snapshot.context
            let binding = try window.openEditor(selection: old, kind: .mandate)
            XCTAssertThrowsError(try foreign.markEditorDirty(binding))
            try window.selectWork(other)
            XCTAssertFalse(window.accepts(old))
            XCTAssertThrowsError(try window.openEditor(selection: old, kind: .mandate))
            XCTAssertThrowsError(try window.validateEditorForSave(binding))
            XCTAssertThrowsError(try window.finishSavedEditor(binding))
            XCTAssertEqual(binding.selection.work, key); XCTAssertEqual(window.snapshot.context.work, other)
            XCTAssertEqual(try store.work(key)?.version.value, 1)
        }
    }
    func testMembershipLossPreservesDirtyEditorButInvalidatesSelection() throws {
        try each { _, _, project, store in
            let key = try create(project, store: store)
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            try window.chooseProject(project); try window.selectWork(key)
            let binding = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            try window.markEditorDirty(binding)
            store.updateRegisteredProjects([]); try window.reconcileMembership()
            XCTAssertNil(window.snapshot.context.projectID); XCTAssertNil(window.snapshot.context.work)
            XCTAssertEqual(window.editorContext, binding)
            XCTAssertFalse(window.accepts(binding.selection))
            XCTAssertThrowsError(try window.validateEditorForSave(binding))
            XCTAssertThrowsError(try window.restore(.init(schema: "aurelian.window-selection.v1", windowID: window.windowID,
                projectID: nil, work: nil, mode: .followSession))) { XCTAssertEqual($0 as? AuthoredWorkError, .dirtyEditor) }
            try window.discardEditor(binding)
            store.updateRegisteredProjects([project]); try window.chooseProject(project); try window.selectWork(key)
            XCTAssertFalse(window.accepts(binding.selection))
        }
    }
    func testBookmarkCorruptionAndMissingRootFailClosed() throws {
        try each { _, root, project, store in
            let windowID = UUID(), storage = try AuthoredWindowSelectionBookmarks(root: root)
            XCTAssertNil(try storage.load(windowID: windowID))
            let file = root.appendingPathComponent("window-\(windowID.uuidString).json")
            try Data(repeating: 65, count: 16385).write(to: file)
            XCTAssertThrowsError(try storage.load(windowID: windowID))
            try Data("truncated".utf8).write(to: file)
            XCTAssertThrowsError(try storage.load(windowID: windowID))
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createSymbolicLink(at: file, withDestinationURL: root.appendingPathComponent("writer.lock"))
            XCTAssertThrowsError(try storage.load(windowID: windowID))
            let absent = root.appendingPathComponent("missing")
            XCTAssertThrowsError(try AuthoredWindowSelectionBookmarks(root: absent))
            XCTAssertFalse(FileManager.default.fileExists(atPath: absent.path))
            let window = ContextAuthoredWindowSelection(windowID: windowID, store: store)
            let key = try create(project, store: store)
            for bookmark in [
                AuthoredWindowSelectionBookmark(schema: "unknown", windowID: windowID, projectID: project, work: key, mode: .explicit),
                .init(schema: "aurelian.window-selection.v1", windowID: windowID, projectID: UUID(), work: key, mode: .explicit),
                .init(schema: "aurelian.window-selection.v1", windowID: windowID, projectID: nil, work: key, mode: .explicit),
                .init(schema: "aurelian.window-selection.v1", windowID: windowID, projectID: project, work: nil, mode: .pinned)
            ] { XCTAssertThrowsError(try window.restore(bookmark)); XCTAssertNil(window.snapshot.context.work) }
        }
    }
    func testWindowBoundSubmissionRejectsStaleOrWrongKindAndReconcilesUnknownCommit() throws {
        try each { candidate, root, project, base in
            let key = try create(project, store: base)
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { boundary in
                if case .afterCommit = boundary { throw AuthoredCheckpointFailure.unknownCommit }
            }), registeredProjectIDs: [project])
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            try window.chooseProject(project); try window.selectWork(key)
            let binding = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            try window.markEditorDirty(binding)
            rejected(window.submitEditor(binding, mutation: .archive(true)), .invalidContent)
            let mutation = AuthoredMutation.saveMandate(.init(purpose: "Frozen"), accept: false, expectedHead: nil)
            guard case .unknownCommit(let id) = window.submitEditor(binding, mutation: mutation) else { return XCTFail("Expected unknown commit") }
            XCTAssertEqual(id, binding.requestID)
            rejected(window.submitEditor(binding, mutation: .saveMandate(.init(purpose: "Changed"), accept: false, expectedHead: nil)), .idempotencyConflict)
            let receipt = try committed(window.submitEditor(binding, mutation: mutation))
            XCTAssertEqual(receipt.requestID, binding.requestID); XCTAssertEqual(receipt.version.value, 2)
            try window.finishSavedEditor(binding)
            rejected(window.submitEditor(binding, mutation: mutation), .staleContext)
            XCTAssertEqual(try store.work(key)?.version.value, 2)
        }
    }
    func testWindowSelectionCannotChangeDuringEditorPublication() throws {
        try each { candidate, root, project, base in
            let key = try create(project, store: base), other = try create(project, store: base)
            let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let attempted = DispatchSemaphore(value: 0), selectionDone = DispatchSemaphore(value: 0)
            let writeDone = DispatchSemaphore(value: 0), results = LockedAuthoredResults()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { boundary in
                if case .beforeCommit = boundary {
                    ready.signal()
                    guard release.wait(timeout: .now() + 5) == .success else { throw AuthoredCheckpointFailure.unavailable }
                }
            }), registeredProjectIDs: [project])
            let window = ContextAuthoredWindowSelection(windowID: UUID(), store: store)
            try window.chooseProject(project); try window.selectWork(key)
            let binding = try window.openEditor(selection: window.snapshot.context, kind: .mandate)
            DispatchQueue.global().async {
                results.append(window.submitEditor(binding, mutation: .saveMandate(.init(purpose: "Original"), accept: false, expectedHead: nil)))
                writeDone.signal()
            }
            defer { release.signal() }
            XCTAssertEqual(ready.wait(timeout: .now() + 5), .success)
            DispatchQueue.global().async {
                attempted.signal()
                do { try window.selectWork(other) } catch { XCTFail("Selection failed: \(error)") }
                selectionDone.signal()
            }
            XCTAssertEqual(attempted.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(selectionDone.wait(timeout: .now() + 0.1), .timedOut)
            release.signal()
            XCTAssertEqual(writeDone.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(selectionDone.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(results.committedCount, 1)
            XCTAssertEqual(window.snapshot.context.work, other)
            XCTAssertEqual(try base.work(key)?.version.value, 2); XCTAssertEqual(try base.work(other)?.version.value, 1)
        }
    }
    func testAdmissionCannotBeRevokedBetweenCheckAndPublication() throws {
        try each { candidate, root, project, base in
            let key = try create(project, store: base)
            let catalog = ContextObservationAdmissionCatalog(registeredProjectIDs: [project])
            let source = try catalog.registerSource(projectID: project, namespace: .liveProducer)
            let bytes = try eventBytes(), alias = try catalog.capture(bytes, source: source).alias
            let events = [try decodeEvent(bytes)]
            let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let attempted = DispatchSemaphore(value: 0), revoked = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let results = LockedAuthoredResults()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { boundary in
                if case .beforeCommit = boundary {
                    ready.signal()
                    guard release.wait(timeout: .now() + 5) == .success else { throw AuthoredCheckpointFailure.unavailable }
                }
            }), registeredProjectIDs: [project], observationAdmission: catalog)
            let command = try request(store, key: key, .associate(alias))
            DispatchQueue.global().async { results.append(store.submit(command)); done.signal() }
            defer { release.signal() }
            XCTAssertEqual(ready.wait(timeout: .now() + 5), .success)
            DispatchQueue.global().async {
                attempted.signal()
                do { try catalog.quarantineLegacy(alias, events: events) } catch { XCTFail("Quarantine failed: \(error)") }
                revoked.signal()
            }
            XCTAssertEqual(attempted.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(revoked.wait(timeout: .now() + 0.1), .timedOut)
            release.signal()
            XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(revoked.wait(timeout: .now() + 5), .success)
            XCTAssertEqual(results.committedCount, 1)
            XCTAssertThrowsError(try store.associatedWork(alias))
            XCTAssertNotNil(try store.receipt(requestID: command.id, projectID: project))
        }
    }
    private func observationBackend(_ candidate: Candidate, root: URL, create: Bool = false,
                                    fault: AuthoredCheckpointFault? = nil, seed: Data? = nil) throws -> AuthoredCheckpointBackend {
        let initial = try seed ?? AuthoredWorkCodec.encode(ContextQualifiedObservationLedger())
        switch candidate {
        case .bundle: return try AuthoredBundleCheckpoint(root: root, createNew: create, fault: fault, initialData: initial)
        case .sqlite: return try AuthoredSQLiteCheckpoint(root: root, createNew: create, fault: fault, initialData: initial)
        }
    }
    func testDurableNamespacesReopenBeforeAssociationWithExactOriginalBytes() throws {
        try each { candidate, root, project, _ in
            let other = UUID(), projects: Set<UUID> = [project, other]
            let observationRoot = root.appendingPathComponent("observations")
            let raw = try observationBackend(candidate, root: observationRoot, create: true)
            let provider = try ContextDurableObservationAdmission(backend: raw, registeredProjectIDs: projects)
            var saved: [(UUID, UUID, ContextQualifiedObservationEnvelope)] = []
            for i in 0..<12 {
                let p = i % 2 == 0 ? project : other
                let source = try provider.registerFresh(requestID: UUID(), projectID: p, adapter: .liveProducer)
                let bytes = try eventBytes(locator: "/identical/cwd")
                let envelope = try provider.capture(bytes, source: source)
                saved.append((p, source.namespace.id, envelope))
            }
            let reopened = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: observationRoot), registeredProjectIDs: projects)
            let authored = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: projects, observationAdmission: reopened)
            let keys = [project: try create(project, store: authored), other: try create(other, store: authored)]
            for (p, id, envelope) in saved {
                let handle = try reopened.source(id: id, projectID: p)
                XCTAssertEqual(try reopened.capture(envelope.originalEventBytes, source: handle), envelope)
                XCTAssertEqual(try reopened.envelopes(envelope.alias), [envelope])
                let key = try XCTUnwrap(keys[p])
                _ = try committed(authored.submit(try request(authored, key: key, .associate(envelope.alias))))
                XCTAssertEqual(try authored.associatedWork(envelope.alias), key)
                XCTAssertEqual(envelope.originalEventBytes, try eventBytes(locator: "/identical/cwd"))
            }
            let stale = try provider.source(id: saved[0].1, projectID: saved[0].0)
            XCTAssertThrowsError(try reopened.capture(eventBytes(eventID: "new"), source: stale))
            XCTAssertThrowsError(try reopened.source(id: saved[0].1, projectID: UUID()))
        }
    }
    func testDurableLegacyRecordsCannotBecomeFreshNamespaces() throws {
        try each { candidate, root, project, _ in
            let observationRoot = root.appendingPathComponent("observations"), id = UUID()
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: observationRoot, create: true), registeredProjectIDs: [project])
            try provider.recordLegacy(requestID: id, projectID: project, adapter: .liveProducer)
            try provider.recordLegacy(requestID: id, projectID: project, adapter: .liveProducer)
            XCTAssertThrowsError(try provider.registerFresh(requestID: id, projectID: project, adapter: .liveProducer)) {
                XCTAssertEqual($0 as? AuthoredWorkError, .idempotencyConflict)
            }
            let reopened = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: observationRoot), registeredProjectIDs: [project])
            XCTAssertThrowsError(try reopened.source(id: id, projectID: project))
            let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: id, sourceNamespace: "liveProducer", externalWorkID: "reused-work-id")
            XCTAssertThrowsError(try reopened.withAdmittedObservation(alias) { XCTFail("Legacy admitted") })
        }
    }
    func testDurableCaptureBeforeAfterFaultAndUnknownReplay() throws {
        try each { candidate, root, project, _ in
            for after in [false, true] {
                let location = root.appendingPathComponent("observations-\(after)")
                let base = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, create: true), registeredProjectIDs: [project])
                let id = UUID(); _ = try base.registerFresh(requestID: id, projectID: project, adapter: .liveProducer)
                let failing = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, fault: { boundary in
                    switch (after, boundary) {
                    case (false, .beforeCommit): throw AuthoredCheckpointFailure.unavailable
                    case (true, .afterCommit): throw AuthoredCheckpointFailure.unknownCommit
                    default: break
                    }
                }), registeredProjectIDs: [project])
                let handle = try failing.source(id: id, projectID: project), bytes = try eventBytes()
                XCTAssertThrowsError(try failing.capture(bytes, source: handle))
                let reopened = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
                let alias = AuthoredObservationAlias(projectID: project, nativeAssociationID: id, sourceNamespace: "liveProducer", externalWorkID: "reused-work-id")
                if after { XCTAssertEqual(try reopened.envelopes(alias).map { $0.originalEventBytes }, [bytes]) }
                else { XCTAssertThrowsError(try reopened.envelopes(alias)) }
                let fresh = try reopened.source(id: id, projectID: project)
                let first = try reopened.capture(bytes, source: fresh)
                XCTAssertEqual(try reopened.capture(bytes, source: fresh), first)
            }
        }
    }
    func testDurableRevocationAndCorruptIngressSurviveIndependentReopen() throws {
        try each { candidate, root, project, _ in
            let location = root.appendingPathComponent("observations")
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, create: true), registeredProjectIDs: [project])
            let other = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
            let handle = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: handle)
            try other.revoke(id: handle.namespace.id, projectID: project)
            XCTAssertThrowsError(try provider.capture(eventBytes(eventID: "new"), source: handle))
            XCTAssertThrowsError(try provider.envelopes(envelope.alias))
            let broken = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            _ = try provider.capture(eventBytes(), source: broken)
            XCTAssertThrowsError(try provider.capture(Data("malformed".utf8), source: broken))
            XCTAssertThrowsError(try other.source(id: broken.namespace.id, projectID: project))
            let membership = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            try provider.updateRegisteredProjects([]); try provider.updateRegisteredProjects([project])
            XCTAssertThrowsError(try other.source(id: membership.namespace.id, projectID: project))
        }
    }
    func testDurableCorruptEnvelopeFailsClosedAndArchiveIsNotAdmission() throws {
        try each { candidate, root, project, _ in
            let location = root.appendingPathComponent("observations")
            let raw = try observationBackend(candidate, root: location, create: true)
            let provider = try ContextDurableObservationAdmission(backend: raw, registeredProjectIDs: [project])
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source)
            let archive = try provider.export(projectID: project)
            let parsed = try JSONDecoder().decode(ContextQualifiedObservationArchive.self, from: archive)
            XCTAssertEqual(parsed.envelopes, [envelope]); XCTAssertEqual(parsed.projectID, project)
            XCTAssertThrowsError(try ContextQualifiedObservationLedger.decode(archive))
            let prior = try XCTUnwrap(raw.read()); var ledger = try ContextQualifiedObservationLedger.decode(prior)
            let bad = ContextQualifiedObservationEnvelope(alias: envelope.alias, originalEventBytes: envelope.originalEventBytes, digest: String(repeating: "0", count: 64))
            ledger.histories[envelope.alias.storageKey]?["reused-event"] = bad
            try raw.compareAndSwap(expectedDigest: ContextWorkHash.sha256Hex(prior), data: AuthoredWorkCodec.encode(ledger))
            XCTAssertThrowsError(try provider.envelopes(envelope.alias))
            XCTAssertThrowsError(try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project]))
        }
    }
    func testDurableOwnedSnapshotRebuildKeepsScopeButNotOldHandles() throws {
        try each { candidate, root, project, _ in
            let location = root.appendingPathComponent("observations")
            let raw = try observationBackend(candidate, root: location, create: true)
            let provider = try ContextDurableObservationAdmission(backend: raw, registeredProjectIDs: [project])
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .importedReport)
            let envelope = try provider.capture(eventBytes(), source: source)
            // Explicit app-owned fixture backup/rebuild, NOT foreign archive/native import UI.
            let snapshot = try XCTUnwrap(raw.read())
            let rebuilt = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: root.appendingPathComponent("rebuilt"), create: true, seed: snapshot), registeredProjectIDs: [project])
            XCTAssertEqual(try rebuilt.envelopes(envelope.alias), [envelope])
            XCTAssertThrowsError(try rebuilt.capture(eventBytes(eventID: "new"), source: source))
            let handle = try rebuilt.source(id: source.namespace.id, projectID: project)
            XCTAssertEqual(try rebuilt.capture(envelope.originalEventBytes, source: handle), envelope)
            XCTAssertThrowsError(try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: root.appendingPathComponent("missing")), registeredProjectIDs: [project]))
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("missing").path))
        }
    }
    func testIndependentNamespaceWriterCannotRevokeDuringAuthoredPublication() throws {
        try each { candidate, root, project, base in
            let key = try create(project, store: base), location = root.appendingPathComponent("observations")
            let provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, create: true), registeredProjectIDs: [project])
            let other = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
            let source = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let envelope = try provider.capture(eventBytes(), source: source)
            let ready = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let attempted = DispatchSemaphore(value: 0), revoked = DispatchSemaphore(value: 0), results = LockedAuthoredResults()
            let store = ContextAuthoredWorkStore(backend: try backend(candidate, root: root, fault: { boundary in
                if case .beforeCommit = boundary {
                    ready.signal(); guard release.wait(timeout: .now() + 5) == .success else { throw AuthoredCheckpointFailure.unavailable }
                }
            }), registeredProjectIDs: [project], observationAdmission: provider)
            let command = try request(store, key: key, .associate(envelope.alias))
            DispatchQueue.global().async { results.append(store.submit(command)); done.signal() }
            defer { release.signal() }
            XCTAssertEqual(ready.wait(timeout: .now() + 5), .success)
            DispatchQueue.global().async {
                attempted.signal()
                do { try other.revoke(id: source.namespace.id, projectID: project) } catch { XCTFail("Revocation failed: \(error)") }
                revoked.signal()
            }
            XCTAssertEqual(attempted.wait(timeout: .now() + 5), .success)
            let revocationWait = revoked.wait(timeout: .now() + 0.1)
            XCTAssertEqual(revocationWait, .timedOut)
            release.signal()
            XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
            // A failed negative control can consume the signal early; do not manufacture a
            // second timeout assertion from that already-consumed semaphore notification.
            if revocationWait == .timedOut { XCTAssertEqual(revoked.wait(timeout: .now() + 5), .success) }
            XCTAssertEqual(results.committedCount, 1); XCTAssertThrowsError(try store.associatedWork(envelope.alias))
            XCTAssertNotNil(try store.receipt(requestID: command.id, projectID: project))
        }
    }
    func testNamespaceRegistrationUnknownCommitReconcilesFrozenNativeID() throws {
        try each { candidate, root, project, _ in
            let location = root.appendingPathComponent("observations"), id = UUID()
            _ = try observationBackend(candidate, root: location, create: true)
            let failing = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location, fault: { boundary in
                if case .afterCommit = boundary { throw AuthoredCheckpointFailure.unknownCommit }
            }), registeredProjectIDs: [project])
            XCTAssertThrowsError(try failing.registerFresh(requestID: id, projectID: project, adapter: .liveProducer))
            let reopened = try ContextDurableObservationAdmission(backend: observationBackend(candidate, root: location), registeredProjectIDs: [project])
            let restored = try reopened.registerFresh(requestID: id, projectID: project, adapter: .liveProducer)
            XCTAssertEqual(restored.namespace.id, id)
            XCTAssertThrowsError(try reopened.registerFresh(requestID: id, projectID: project, adapter: .importedReport)) {
                XCTAssertEqual($0 as? AuthoredWorkError, .idempotencyConflict)
            }
        }
    }
    func testNamespaceExportIsProjectScopedWithoutAdmittingArchive() throws {
        try each { candidate, root, project, _ in
            let other = UUID(), provider = try ContextDurableObservationAdmission(backend: observationBackend(candidate,
                root: root.appendingPathComponent("observations"), create: true), registeredProjectIDs: [project, UUID()])
            // Supply the full native registry snapshot, then create two distinct namespaces.
            try provider.updateRegisteredProjects([project, other])
            let a = try provider.registerFresh(requestID: UUID(), projectID: project, adapter: .liveProducer)
            let b = try provider.registerFresh(requestID: UUID(), projectID: other, adapter: .liveProducer)
            let first = try provider.capture(eventBytes(), source: a)
            _ = try provider.capture(eventBytes(), source: b)
            let bytes = try provider.export(projectID: project)
            let archive = try JSONDecoder().decode(ContextQualifiedObservationArchive.self, from: bytes)
            XCTAssertEqual(archive.namespaces.map { $0.projectID }, [project]); XCTAssertEqual(archive.envelopes, [first])
            XCTAssertThrowsError(try ContextQualifiedObservationLedger.decode(bytes))
        }
    }
    func testIndependentWritersCannotLoseAnUpdate() throws {
        try each { candidate, root, project, store in
            let key = try create(project, store: store)
            let other = ContextAuthoredWorkStore(backend: try backend(candidate, root: root), registeredProjectIDs: [project])
            let first = try request(store, key: key, .saveMandate(.init(purpose: "One"), accept: true, expectedHead: nil))
            let second = try request(store, key: key, .saveMandate(.init(purpose: "Two"), accept: true, expectedHead: nil))
            let results = LockedAuthoredResults()
            DispatchQueue.concurrentPerform(iterations: 2) { i in results.append((i == 0 ? store : other).submit(i == 0 ? first : second)) }
            XCTAssertEqual(results.committedCount, 1)
            XCTAssertEqual(results.conflictCount, 1)
            XCTAssertEqual(try store.work(key)?.version.value, 2)
            XCTAssertEqual(try store.work(key)?.revisions.count, 1)
        }
    }
}

private final class LockedAuthoredResults {
    private let lock = NSLock()
    private var results: [AuthoredWriteResult] = []
    func append(_ result: AuthoredWriteResult) { lock.lock(); defer { lock.unlock() }; results.append(result) }
    var committedCount: Int { lock.lock(); defer { lock.unlock() }; return results.filter { if case .committed = $0 { return true }; return false }.count }
    var conflictCount: Int { lock.lock(); defer { lock.unlock() }; return results.filter { if case .rejected(.conflict) = $0 { return true }; return false }.count }
}
