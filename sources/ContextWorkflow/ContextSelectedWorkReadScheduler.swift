// Isolated native read scheduling/publication. NOT app wiring, Web authority or an executor.
import Foundation

struct AuthoredSelectedWorkReadBinding {
    let selection: AuthoredSelectionContext
    fileprivate let slot: ContextSelectedWorkReadSlot
    let storeIdentity: UUID
}

// Owned by one native window. Lock order: window -> slot for context replacement;
// store -> persisted snapshot -> ticket -> slot for publication. NEVER slot -> window/store.
// A slot holds at most one bounded page. Consumers may retain copies; no secure erasure claim.
final class ContextSelectedWorkReadSlot {
    private let lock = NSLock()
    private let storeIdentity: UUID
    private var selection: AuthoredSelectionContext
    private var latest: UUID?
    private var page: AuthoredSelectedWorkPage?
    init(store: ContextAuthoredWorkStore, selection: AuthoredSelectionContext) {
        storeIdentity = store.readServiceIdentity; self.selection = selection
    }
    func replaceSelection(_ selection: AuthoredSelectionContext) {
        lock.lock(); defer { lock.unlock() }
        self.selection = selection; latest = nil; page = nil
    }
    func binding(for selection: AuthoredSelectionContext) throws -> AuthoredSelectedWorkReadBinding {
        lock.lock(); defer { lock.unlock() }
        guard self.selection == selection, selection.work != nil else { throw AuthoredWorkError.staleContext }
        return .init(selection: selection, slot: self, storeIdentity: storeIdentity)
    }
    // Trusted native admission only: metadata, no scheduling, I/O or delivery callback.
    // The managed coordinator retains store ownership and the final publication fence.
    func beginNativeRead(for selection: AuthoredSelectionContext, owner: UUID,
                         admittedAt: UInt64, deadline: UInt64) throws -> (AuthoredSelectedWorkReadBinding, AuthoredSelectedReadTicket) {
        lock.lock(); defer { lock.unlock() }
        guard self.selection == selection, let work = selection.work, selection.projectID == work.projectID,
              deadline > admittedAt else { throw AuthoredWorkError.staleContext }
        let ticket = AuthoredSelectedReadTicket(owner: owner, admittedAt: admittedAt, deadline: deadline)
        latest = ticket.id; page = nil
        return (.init(selection: selection, slot: self, storeIdentity: storeIdentity), ticket)
    }
    fileprivate func activate(_ id: UUID, selection: AuthoredSelectionContext) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard self.selection == selection else { return false }
        latest = id; page = nil
        return true
    }
    fileprivate func isCurrent(_ id: UUID, selection: AuthoredSelectionContext) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return self.selection == selection && latest == id
    }
    fileprivate func publish(_ page: AuthoredSelectedWorkPage, id: UUID, selection: AuthoredSelectionContext) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard self.selection == selection, latest == id, selection.work == page.work else { return false }
        self.page = page
        return true
    }
    func snapshot(for selection: AuthoredSelectionContext) -> AuthoredSelectedWorkPage? {
        lock.lock(); defer { lock.unlock() }
        guard self.selection == selection else { return nil }
        return page
    }
    func discard() {
        lock.lock(); defer { lock.unlock() }
        latest = nil; page = nil
    }
    var retainedBodyBytes: Int {
        lock.lock(); defer { lock.unlock() }
        return page?.rows.reduce(0) { $0 + $1.revision.body.count } ?? 0
    }
}

enum AuthoredScheduledReadOutcome: Equatable {
    case published, canceled, superseded, expired, stale, unavailable
    case rejected(AuthoredWorkError)
}
enum AuthoredScheduledReadAdmissionError: Error { case capacity, stopped, invalidRequest, foreignStore }
enum AuthoredSelectedReadBoundary { case beforeRead, afterRead }

// No completion closure/page is retained by a ticket. Cancellation linearizes against its
// publication permit. Completion means published-to-slot or denied, not task verification.
final class AuthoredSelectedReadTicket {
    let id = UUID()
    fileprivate let owner: UUID
    fileprivate let admittedAt: UInt64
    fileprivate let deadline: UInt64
    private let condition = NSCondition()
    private var denial: AuthoredScheduledReadOutcome?
    private var outcome: AuthoredScheduledReadOutcome?
    fileprivate init(owner: UUID, admittedAt: UInt64, deadline: UInt64) {
        self.owner = owner; self.admittedAt = admittedAt; self.deadline = deadline
    }
    var result: AuthoredScheduledReadOutcome? {
        condition.lock(); defer { condition.unlock() }
        return outcome
    }
    fileprivate func deny(_ value: AuthoredScheduledReadOutcome) {
        condition.lock(); defer { condition.unlock() }
        if outcome == nil && denial == nil { denial = value }
    }
    fileprivate func eligibility(now: UInt64) -> AuthoredScheduledReadOutcome? {
        condition.lock(); defer { condition.unlock() }
        if let denial = denial { return denial }
        if now < admittedAt || now >= deadline { return .expired }
        return nil
    }
    fileprivate func finish(_ value: AuthoredScheduledReadOutcome) {
        condition.lock(); defer { condition.unlock() }
        if outcome == nil { outcome = denial ?? value; condition.broadcast() }
    }
    func publish(_ page: AuthoredSelectedWorkPage, binding: AuthoredSelectedWorkReadBinding, clock: () -> UInt64,
                 permit: AuthoredSelectedReadPublicationPermit) -> AuthoredScheduledReadOutcome {
        condition.lock(); defer { condition.unlock() }
        // The trusted native clock must be bounded/non-reentrant. Sample after locking, not
        // before a potentially delayed lock acquisition. This is not a delivery callback.
        let now = clock()
        if let outcome = outcome { return outcome }
        let value: AuthoredScheduledReadOutcome
        if let denial = denial { value = denial }
        else if now < admittedAt || now >= deadline { value = .expired }
        else { value = binding.slot.publish(page, id: id, selection: binding.selection) ? .published : .stale }
        outcome = value; condition.broadcast()
        return value
    }
    // Metadata-only denial helpers cannot manufacture a published result or an effect grant.
    func rejectStalePublication() -> AuthoredScheduledReadOutcome {
        finish(.stale)
        return result ?? .stale
    }
    func cancelNativeRead() {
        deny(.canceled)
        finish(.canceled)
    }
    // Characterization wait only. App/UI integration must observe/pull, never block its main thread.
    func waitForResult(timeout: TimeInterval) -> AuthoredScheduledReadOutcome? {
        condition.lock(); defer { condition.unlock() }
        let end = Date(timeIntervalSinceNow: timeout)
        while outcome == nil { if !condition.wait(until: end) { return outcome } }
        return outcome
    }
}

struct ContextSelectedReadSchedulerStatistics: Codable {
    var admitted = 0
    var capacityRejected = 0
    var queued = 0
    var active = 0
    var maximumOutstanding = 0
    var completed = 0
    var published = 0
    var canceled = 0
    var superseded = 0
    var expired = 0
    var stale = 0
    var failed = 0
}

final class ContextSelectedWorkReadScheduler {
    private struct Job {
        let ticket: AuthoredSelectedReadTicket
        let binding: AuthoredSelectedWorkReadBinding
        let cursor: AuthoredSelectedWorkCursor?
        let maximumRecords: Int
        let maximumBodyBytes: Int
    }
    private let owner = UUID()
    private let store: ContextAuthoredWorkStore
    private let maximumOutstanding: Int
    private let maximumQueueNanoseconds: UInt64
    private let lifetimeNanoseconds: UInt64
    private let clock: () -> UInt64
    private let boundary: ((AuthoredSelectedReadBoundary) -> Void)?
    private let worker = DispatchQueue(label: "aurelian.selected-work-read", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: [Job] = []
    private var active: Job?
    private var draining = false
    private var stopped = false
    private var purgePending = false
    private var statistics = ContextSelectedReadSchedulerStatistics()

    init(store: ContextAuthoredWorkStore, maximumOutstanding: Int = 8,
         maximumQueueMilliseconds: Int = 250, lifetimeMilliseconds: Int = 1000,
         clock: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds },
         boundary: ((AuthoredSelectedReadBoundary) -> Void)? = nil) throws {
        guard (1...16).contains(maximumOutstanding), (1...5000).contains(maximumQueueMilliseconds),
              (1...5000).contains(lifetimeMilliseconds), maximumQueueMilliseconds <= lifetimeMilliseconds else {
            throw AuthoredScheduledReadAdmissionError.invalidRequest
        }
        self.store = store; self.maximumOutstanding = maximumOutstanding
        self.maximumQueueNanoseconds = UInt64(maximumQueueMilliseconds) * 1_000_000
        self.lifetimeNanoseconds = UInt64(lifetimeMilliseconds) * 1_000_000
        self.clock = clock; self.boundary = boundary
    }
    func submit(_ binding: AuthoredSelectedWorkReadBinding, after cursor: AuthoredSelectedWorkCursor? = nil,
                maximumRecords: Int = 32, maximumBodyBytes: Int = 524288) throws -> AuthoredSelectedReadTicket {
        guard binding.storeIdentity == store.readServiceIdentity else { throw AuthoredScheduledReadAdmissionError.foreignStore }
        guard binding.selection.work != nil, (1...32).contains(maximumRecords), (131072...524288).contains(maximumBodyBytes) else {
            throw AuthoredScheduledReadAdmissionError.invalidRequest
        }
        let now = clock(), end = now.addingReportingOverflow(lifetimeNanoseconds)
        guard !end.overflow else { throw AuthoredScheduledReadAdmissionError.invalidRequest }
        lock.lock(); defer { lock.unlock() }
        guard !stopped else { throw AuthoredScheduledReadAdmissionError.stopped }
        let replaceable = pending.filter { $0.binding.selection.windowID == binding.selection.windowID }
        guard pending.count + (active == nil ? 0 : 1) - replaceable.count < maximumOutstanding else {
            statistics.capacityRejected += 1; throw AuthoredScheduledReadAdmissionError.capacity
        }
        let ticket = AuthoredSelectedReadTicket(owner: owner, admittedAt: now, deadline: end.partialValue)
        guard binding.slot.activate(ticket.id, selection: binding.selection) else { throw AuthoredWorkError.staleContext }
        pending.removeAll { $0.binding.selection.windowID == binding.selection.windowID }
        for job in replaceable { job.ticket.deny(.superseded); complete(job.ticket, .superseded) }
        if let active = active, active.binding.selection.windowID == binding.selection.windowID { active.ticket.deny(.superseded) }
        pending.append(Job(ticket: ticket, binding: binding, cursor: cursor, maximumRecords: maximumRecords, maximumBodyBytes: maximumBodyBytes))
        statistics.admitted += 1
        updateOccupancy()
        startDrain()
        return ticket
    }
    func cancel(_ ticket: AuthoredSelectedReadTicket) {
        lock.lock(); defer { lock.unlock() }
        guard ticket.owner == owner, ticket.result == nil else { return }
        ticket.deny(.canceled)
        if let index = pending.firstIndex(where: { $0.ticket === ticket }) {
            let job = pending.remove(at: index); complete(job.ticket, .canceled); updateOccupancy()
        }
    }
    // Native host lifecycle cancellation. Never acquires store/window locks or waits for I/O.
    func cancel(windowID: UUID) {
        lock.lock(); defer { lock.unlock() }
        let removed = pending.filter { $0.binding.selection.windowID == windowID }
        pending.removeAll { $0.binding.selection.windowID == windowID }
        for job in removed { job.binding.slot.discard(); job.ticket.deny(.canceled); complete(job.ticket, .canceled) }
        if let active = active, active.binding.selection.windowID == windowID {
            active.binding.slot.discard(); active.ticket.deny(.canceled)
        }
        updateOccupancy()
    }
    func memoryPressure() {
        lock.lock(); defer { lock.unlock() }
        for job in pending { job.binding.slot.discard(); job.ticket.deny(.canceled); complete(job.ticket, .canceled) }
        pending.removeAll()
        if let active = active { active.binding.slot.discard(); active.ticket.deny(.canceled) }
        purgePending = true; updateOccupancy(); startDrain()
        // Previously completed slots are window-owned, not globally retained by this service.
        // Native host must also call discardSelectedRead on those windows; borrower copies survive.
    }
    func stop() {
        lock.lock(); defer { lock.unlock() }
        stopped = true
        for job in pending { job.binding.slot.discard(); job.ticket.deny(.canceled); complete(job.ticket, .canceled) }
        pending.removeAll()
        if let active = active { active.binding.slot.discard(); active.ticket.deny(.canceled) }
        purgePending = true; updateOccupancy(); startDrain()
    }
    var snapshot: ContextSelectedReadSchedulerStatistics {
        lock.lock(); defer { lock.unlock() }
        return statistics
    }
    private func updateOccupancy() {
        statistics.queued = pending.count; statistics.active = active == nil ? 0 : 1
        statistics.maximumOutstanding = max(statistics.maximumOutstanding, statistics.queued + statistics.active)
    }
    private func complete(_ ticket: AuthoredSelectedReadTicket, _ outcome: AuthoredScheduledReadOutcome) {
        ticket.finish(outcome)
        statistics.completed += 1
        switch ticket.result ?? outcome {
        case .published: statistics.published += 1
        case .canceled: statistics.canceled += 1
        case .superseded: statistics.superseded += 1
        case .expired: statistics.expired += 1
        case .stale: statistics.stale += 1
        case .unavailable, .rejected: statistics.failed += 1
        }
    }
    private func startDrain() {
        guard !draining else { return }
        draining = true
        worker.async { self.drain() } // Exactly one draining block, not one unbounded callback per job.
    }
    private func drain() {
        while true {
            lock.lock()
            if purgePending {
                purgePending = false; lock.unlock()
                autoreleasepool { store.discardReadReuse() }
                continue
            }
            guard !pending.isEmpty else { draining = false; lock.unlock(); return }
            let job = pending.removeFirst(); active = job; updateOccupancy(); lock.unlock()
            let result = autoreleasepool { execute(job) }
            lock.lock(); active = nil; complete(job.ticket, result); updateOccupancy(); lock.unlock()
        }
    }
    private func execute(_ job: Job) -> AuthoredScheduledReadOutcome {
        guard !Thread.isMainThread else { return .unavailable }
        let now = clock()
        if let denial = job.ticket.eligibility(now: now) { return denial }
        guard now >= job.ticket.admittedAt, now - job.ticket.admittedAt <= maximumQueueNanoseconds else { return .expired }
        boundary?(.beforeRead) // Optional owned fixture hook, outside all locks; no app/Web callbacks.
        if let denial = job.ticket.eligibility(now: clock()) { return denial }
        guard job.binding.slot.isCurrent(job.ticket.id, selection: job.binding.selection) else { return .stale }
        do {
            guard let key = job.binding.selection.work,
                  let page = try store.selectedWork(key, after: job.cursor, maximumRecords: job.maximumRecords, maximumBodyBytes: job.maximumBodyBytes) else {
                return .rejected(.missingTarget)
            }
            boundary?(.afterRead)
            if let denial = job.ticket.eligibility(now: clock()) { return denial }
            return try store.publishSelectedRead(page, binding: job.binding, ticket: job.ticket, clock: clock)
        } catch let error as AuthoredWorkError { return error == .staleContext ? .stale : .rejected(error) }
        catch { return .unavailable }
    }
}
