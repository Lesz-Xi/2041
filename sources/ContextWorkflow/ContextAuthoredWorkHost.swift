// Isolated native ownership/lifecycle boundary. NOT running-app/Sidebar wiring or an executor.
import Foundation

enum AuthoredHostAdmissionError: Error { case capacity, stopped, foreignWindow, invalidRequest, windowLimit }
enum AuthoredHostOutcome {
    case selected(AuthoredWindowSelectionSnapshot)
    case openedEditor(AuthoredEditorContext)
    case saved(AuthoredWriteResult)
    case finishedEditor
    case reconciled(AuthoredWindowSelectionSnapshot)
    case rejected(AuthoredWorkError)
    case canceled, superseded, expired
}

// Status only: no callback/page/draft retention. Active cancellation is cooperative. Once a
// write reserves its exact binding, the actual store outcome wins over cancellation/expiry.
final class AuthoredHostTicket {
    fileprivate let owner: UUID
    fileprivate let admittedAt: UInt64
    fileprivate let deadline: UInt64
    private let condition = NSCondition()
    private var denial: AuthoredHostOutcome?
    private var outcome: AuthoredHostOutcome?
    private var writing = false
    fileprivate init(owner: UUID, now: UInt64, deadline: UInt64) {
        self.owner = owner; admittedAt = now; self.deadline = deadline
    }
    var result: AuthoredHostOutcome? { condition.lock(); defer { condition.unlock() }; return outcome }
    fileprivate func deny(_ value: AuthoredHostOutcome) {
        condition.lock(); defer { condition.unlock() }
        if outcome == nil && !writing && denial == nil { denial = value }
    }
    func eligibility(now: UInt64) -> AuthoredHostOutcome? {
        condition.lock(); defer { condition.unlock() }
        return eligibilityLocked(now: now)
    }
    private func eligibilityLocked(now: UInt64) -> AuthoredHostOutcome? {
        if let denial = denial { return denial }
        return now < admittedAt || now >= deadline ? .expired : nil
    }
    // Called under a short window metadata lock; never contains store/backend I/O.
    func apply(clock: () -> UInt64, _ operation: () throws -> AuthoredHostOutcome) -> AuthoredHostOutcome {
        condition.lock(); defer { condition.unlock() }
        if let outcome = outcome { return outcome }
        let value: AuthoredHostOutcome
        if let denied = eligibilityLocked(now: clock()) { value = denied }
        else {
            do { value = try operation() }
            catch let error as AuthoredWorkError { value = .rejected(error) }
            catch { value = .rejected(.storageUnavailable) }
        }
        outcome = value; condition.broadcast(); return value
    }
    func reserveWrite(clock: () -> UInt64) -> AuthoredHostOutcome? {
        condition.lock(); defer { condition.unlock() }
        if let outcome = outcome { return outcome }
        if let denied = eligibilityLocked(now: clock()) { return denied }
        writing = true; return nil
    }
    fileprivate func finish(_ value: AuthoredHostOutcome) {
        condition.lock(); defer { condition.unlock() }
        if outcome == nil { outcome = writing ? value : (denial ?? value); condition.broadcast() }
    }
    // Fixture-only wait. A UI polls result instead of blocking its main thread.
    func waitForResult(timeout: TimeInterval) -> AuthoredHostOutcome? {
        condition.lock(); defer { condition.unlock() }
        let end = Date(timeIntervalSinceNow: timeout)
        while outcome == nil { if !condition.wait(until: end) { return outcome } }
        return outcome
    }
}

// Opaque native registration. A closed retained handle exposes its original editor for explicit
// recovery, but cannot be used to address a newly registered window with the same UUID.
final class ContextAuthoredHostWindow {
    fileprivate let owner: UUID
    fileprivate let selection: ContextAuthoredWindowSelection
    fileprivate init(owner: UUID, store: ContextAuthoredWorkStore, id: UUID) {
        self.owner = owner; selection = ContextAuthoredWindowSelection(windowID: id, store: store)
    }
    var windowID: UUID { selection.windowID }
    var snapshot: AuthoredWindowSelectionSnapshot { selection.snapshot }
    var editorContext: AuthoredEditorContext? { selection.editorContext }
    var selectedReadPage: AuthoredSelectedWorkPage? { selection.selectedReadPage }
    var retainedSelectedReadBodyBytes: Int { selection.retainedSelectedReadBodyBytes }
}

struct AuthoredHostCommandStatistics: Codable {
    var admitted = 0
    var capacityRejected = 0
    var active = 0
    var queued = 0
    var maximumOutstanding = 0
    var completed = 0
}

final class ContextAuthoredWorkHost {
    private enum Command {
        case select(UUID?, AuthoredWorkKey?, AuthoredSelectionMode)
        case openEditor(AuthoredRecordKind, AuthoredRevisionReference?)
        case save(AuthoredEditorContext, AuthoredMutation)
        case finishEditor(AuthoredEditorContext)
        case reconcile
        var isSelection: Bool { if case .select = self { return true }; return false }
    }
    private struct Job {
        let window: ContextAuthoredHostWindow
        let expected: AuthoredSelectionContext
        let ticket: AuthoredHostTicket
        let command: Command
    }
    private let identity = UUID()
    private let store: ContextAuthoredWorkStore
    private let reads: ContextSelectedWorkReadScheduler
    private let worker = DispatchQueue(label: "aurelian.authored-host-command", qos: .userInitiated)
    private let lock = NSLock()
    private let maximumCommands: Int
    private let maximumWindows: Int
    private let queueNanoseconds: UInt64
    private let lifetimeNanoseconds: UInt64
    private let clock: () -> UInt64
    private var windows: [UUID: ContextAuthoredHostWindow] = [:]
    private var pending: [Job] = []
    private var active: Job?
    private var stopped = false
    private var draining = false
    private var purgePending = false
    private var statistics = AuthoredHostCommandStatistics()

    init(store: ContextAuthoredWorkStore, maximumCommands: Int = 8, maximumReads: Int = 8,
         maximumWindows: Int = 32, maximumQueueMilliseconds: Int = 250, lifetimeMilliseconds: Int = 1000,
         clock: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds }) throws {
        guard (1...16).contains(maximumCommands), (1...64).contains(maximumWindows),
              (1...5000).contains(maximumQueueMilliseconds), (1...5000).contains(lifetimeMilliseconds),
              maximumQueueMilliseconds <= lifetimeMilliseconds else { throw AuthoredHostAdmissionError.invalidRequest }
        self.store = store; self.maximumCommands = maximumCommands; self.maximumWindows = maximumWindows
        queueNanoseconds = UInt64(maximumQueueMilliseconds) * 1_000_000
        lifetimeNanoseconds = UInt64(lifetimeMilliseconds) * 1_000_000
        self.clock = clock
        reads = try ContextSelectedWorkReadScheduler(store: store, maximumOutstanding: maximumReads,
            maximumQueueMilliseconds: maximumQueueMilliseconds, lifetimeMilliseconds: lifetimeMilliseconds, clock: clock)
    }
    var registeredWindowCount: Int { lock.lock(); defer { lock.unlock() }; return windows.count }
    var commandStatistics: AuthoredHostCommandStatistics { lock.lock(); defer { lock.unlock() }; return statistics }
    var readStatistics: ContextSelectedReadSchedulerStatistics { reads.snapshot }
    var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    func registerWindow(id: UUID = UUID()) throws -> ContextAuthoredHostWindow {
        lock.lock(); defer { lock.unlock() }
        guard !stopped else { throw AuthoredHostAdmissionError.stopped }
        if let existing = windows[id] { return existing }
        guard windows.count < maximumWindows else { throw AuthoredHostAdmissionError.windowLimit }
        let window = ContextAuthoredHostWindow(owner: identity, store: store, id: id)
        windows[id] = window; return window
    }
    private func requireWindow(_ window: ContextAuthoredHostWindow) throws {
        guard !stopped else { throw AuthoredHostAdmissionError.stopped }
        guard window.owner == identity, windows[window.windowID] === window else { throw AuthoredHostAdmissionError.foreignWindow }
    }
    func select(_ window: ContextAuthoredHostWindow, projectID: UUID?, work: AuthoredWorkKey?,
                mode: AuthoredSelectionMode = .explicit) throws -> AuthoredHostTicket {
        if let work = work { try AuthoredWorkCodec.text(work.workID.rawValue, maximum: 1024, required: true) }
        return try admit(window, .select(projectID, work, mode))
    }
    func openEditor(_ window: ContextAuthoredHostWindow, kind: AuthoredRecordKind,
                    expectedHead: AuthoredRevisionReference? = nil) throws -> AuthoredHostTicket {
        if let head = expectedHead {
            guard try AuthoredWorkCodec.encode(head).count <= 16384 else { throw AuthoredHostAdmissionError.invalidRequest }
        }
        return try admit(window, .openEditor(kind, expectedHead))
    }
    func save(_ window: ContextAuthoredHostWindow, binding: AuthoredEditorContext,
              mutation: AuthoredMutation) throws -> AuthoredHostTicket {
        // Native inputs only. CPU validation/encoding occurs before retention and outside the
        // host lock; no backend I/O. The bounded encoded mutation is NOT a bridge authorization.
        guard try AuthoredWorkCodec.encode(mutation).count <= 131072 else { throw AuthoredHostAdmissionError.invalidRequest }
        return try admit(window, .save(binding, mutation))
    }
    func finishEditor(_ window: ContextAuthoredHostWindow, binding: AuthoredEditorContext) throws -> AuthoredHostTicket {
        try admit(window, .finishEditor(binding))
    }
    func reconcileMembership(_ window: ContextAuthoredHostWindow) throws -> AuthoredHostTicket { try admit(window, .reconcile) }
    func markEditorDirty(_ window: ContextAuthoredHostWindow, binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }; try requireWindow(window)
        try window.selection.hostMarkEditorDirty(binding)
    }
    func discardEditor(_ window: ContextAuthoredHostWindow, binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }; try requireWindow(window)
        try window.selection.hostDiscardEditor(binding)
    }
    func requestRead(_ window: ContextAuthoredHostWindow, after cursor: AuthoredSelectedWorkCursor? = nil,
                     maximumRecords: Int = 32, maximumBodyBytes: Int = 524288) throws -> AuthoredSelectedReadTicket {
        lock.lock(); defer { lock.unlock() }; try requireWindow(window)
        return try reads.submit(window.selection.selectedReadBinding(), after: cursor,
                                maximumRecords: maximumRecords, maximumBodyBytes: maximumBodyBytes)
    }
    func cancelRead(_ ticket: AuthoredSelectedReadTicket) { reads.cancel(ticket) }
    private func admit(_ window: ContextAuthoredHostWindow, _ command: Command) throws -> AuthoredHostTicket {
        let now = clock(), end = now.addingReportingOverflow(lifetimeNanoseconds)
        guard !end.overflow else { throw AuthoredHostAdmissionError.invalidRequest }
        lock.lock(); defer { lock.unlock() }; try requireWindow(window)
        switch command {
        case .save(let binding, _), .finishEditor(let binding):
            guard window.editorContext == binding, window.snapshot.context == binding.selection else { throw AuthoredWorkError.staleContext }
        default: break
        }
        let replaced = pending.filter { command.isSelection && $0.command.isSelection && $0.window === window }
        guard pending.count + (active == nil ? 0 : 1) - replaced.count < maximumCommands else {
            statistics.capacityRejected += 1; throw AuthoredHostAdmissionError.capacity
        }
        let ticket = AuthoredHostTicket(owner: identity, now: now, deadline: end.partialValue)
        pending.removeAll { command.isSelection && $0.command.isSelection && $0.window === window }
        for job in replaced { job.ticket.deny(.superseded); complete(job.ticket, .superseded) }
        if command.isSelection {
            if let active = active, active.command.isSelection && active.window === window { active.ticket.deny(.superseded) }
            reads.cancel(windowID: window.windowID); window.selection.discardSelectedRead()
        }
        pending.append(.init(window: window, expected: window.snapshot.context, ticket: ticket, command: command))
        statistics.admitted += 1; updateOccupancy(); startDrain(); return ticket
    }
    func cancel(_ ticket: AuthoredHostTicket) {
        lock.lock(); defer { lock.unlock() }
        guard ticket.owner == identity else { return }
        ticket.deny(.canceled)
        if let index = pending.firstIndex(where: { $0.ticket === ticket }) {
            let job = pending.remove(at: index); complete(job.ticket, .canceled); updateOccupancy()
        }
    }
    func close(_ window: ContextAuthoredHostWindow) throws {
        lock.lock(); defer { lock.unlock() }; try requireWindow(window)
        window.selection.hostClose()
        reads.cancel(windowID: window.windowID)
        let removed = pending.filter { $0.window === window }
        pending.removeAll { $0.window === window }
        for job in removed { job.ticket.deny(.canceled); complete(job.ticket, .canceled) }
        if let active = active, active.window === window { active.ticket.deny(.canceled) }
        windows.removeValue(forKey: window.windowID)
        purgePending = true; updateOccupancy(); startDrain()
    }
    func memoryPressure() {
        lock.lock(); defer { lock.unlock() }
        cancelCommands(); reads.memoryPressure()
        for window in windows.values { window.selection.discardSelectedRead() }
        purgePending = true; startDrain()
    }
    func stop() {
        lock.lock(); defer { lock.unlock() }
        stopped = true; cancelCommands(); reads.stop()
        for window in windows.values { window.selection.hostClose() }
        purgePending = true; startDrain()
    }
    private func cancelCommands() {
        for job in pending { job.ticket.deny(.canceled); complete(job.ticket, .canceled) }
        pending.removeAll(); active?.ticket.deny(.canceled); updateOccupancy()
    }
    private func complete(_ ticket: AuthoredHostTicket, _ value: AuthoredHostOutcome) { ticket.finish(value); statistics.completed += 1 }
    private func updateOccupancy() {
        statistics.active = active == nil ? 0 : 1; statistics.queued = pending.count
        statistics.maximumOutstanding = max(statistics.maximumOutstanding, statistics.active + statistics.queued)
    }
    private func startDrain() {
        guard !draining else { return }; draining = true
        worker.async { self.drain() }
    }
    private func drain() {
        while true {
            lock.lock()
            if purgePending {
                purgePending = false; lock.unlock(); autoreleasepool { store.discardReadReuse() }; continue
            }
            guard !pending.isEmpty else { draining = false; lock.unlock(); return }
            let job = pending.removeFirst(); active = job; updateOccupancy(); lock.unlock()
            let value = autoreleasepool { execute(job) }
            lock.lock(); active = nil; complete(job.ticket, value); updateOccupancy(); lock.unlock()
        }
    }
    private func execute(_ job: Job) -> AuthoredHostOutcome {
        guard !Thread.isMainThread else { return .rejected(.storageUnavailable) }
        let now = clock()
        if let denial = job.ticket.eligibility(now: now) { return denial }
        guard now >= job.ticket.admittedAt, now - job.ticket.admittedAt <= queueNanoseconds else { return .expired }
        let selection = job.window.selection
        do {
            switch job.command {
            case .select(let project, let work, let mode):
                return try store.withHostState(projectID: project, work: work) { _ in
                    selection.hostSelect(projectID: project, work: work, mode: mode, expected: job.expected,
                                         ticket: job.ticket, clock: clock)
                }
            case .openEditor(let kind, let head):
                return try store.withHostState(projectID: job.expected.projectID, work: job.expected.work) { state in
                    selection.hostOpenEditor(expected: job.expected, kind: kind, head: head, state: state,
                                             ticket: job.ticket, clock: clock)
                }
            case .save(let binding, let mutation):
                return selection.hostSave(binding, mutation: mutation, ticket: job.ticket, clock: clock)
            case .finishEditor(let binding):
                guard let work = binding.selection.work else { return .rejected(.missingTarget) }
                let receipt = try store.receipt(requestID: binding.requestID, projectID: work.projectID)
                return selection.hostFinishEditor(binding, receipt: receipt, ticket: job.ticket, clock: clock)
            case .reconcile:
                do {
                    return try store.withHostState(projectID: job.expected.projectID, work: job.expected.work) { _ in
                        selection.hostReconcile(expected: job.expected, invalid: false, ticket: job.ticket, clock: clock)
                    }
                } catch AuthoredWorkError.wrongProject {
                    return selection.hostReconcile(expected: job.expected, invalid: true, ticket: job.ticket, clock: clock)
                } catch AuthoredWorkError.missingTarget {
                    return selection.hostReconcile(expected: job.expected, invalid: true, ticket: job.ticket, clock: clock)
                }
            }
        } catch let error as AuthoredWorkError { return .rejected(error) }
        catch { return .rejected(.storageUnavailable) }
    }
}
