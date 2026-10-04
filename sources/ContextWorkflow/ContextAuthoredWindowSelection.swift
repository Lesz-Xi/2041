// Window-local preference/context state, deliberately separate from authored workVersion.
// No app wiring, execution grants, editor bodies, or producer identity live here.
import Darwin
import Foundation

struct AuthoredSelectionContext: Equatable {
    let windowID: UUID
    let generation: UUID
    let projectID: UUID?
    let work: AuthoredWorkKey?
}
enum AuthoredSelectionMode: String, Codable { case explicit, pinned, followSession }
struct AuthoredWindowSelectionSnapshot: Equatable {
    let context: AuthoredSelectionContext
    let mode: AuthoredSelectionMode
}
struct AuthoredEditorContext: Equatable {
    let selection: AuthoredSelectionContext
    let requestID: UUID
    let kind: AuthoredRecordKind
    let expectedVersion: AuthoredWorkVersion
    let expectedHead: AuthoredRevisionReference?
}
struct AuthoredWindowSelectionBookmark: Codable {
    let schema: String
    let windowID: UUID
    let projectID: UUID?
    let work: AuthoredWorkKey?
    let mode: AuthoredSelectionMode
}

final class ContextAuthoredWindowSelection {
    let windowID: UUID
    private let store: ContextAuthoredWorkStore
    private let lock = NSLock()
    private let selectedReadSlot: ContextSelectedWorkReadSlot
    private var context: AuthoredSelectionContext
    private var mode: AuthoredSelectionMode = .followSession
    private var editor: AuthoredEditorContext?
    private var dirty = false
    private var hostClosed = false
    private var hostSaveReservation: UUID?
    private var hostDraftGeneration = UUID()
    private var hostSavedDraftGeneration: UUID?
    init(windowID: UUID, store: ContextAuthoredWorkStore) {
        self.windowID = windowID
        self.store = store
        let initial = AuthoredSelectionContext(windowID: windowID, generation: UUID(), projectID: nil, work: nil)
        context = initial
        selectedReadSlot = ContextSelectedWorkReadSlot(store: store, selection: initial)
    }
    // Metadata-only main-thread boundary; no store lookup/I/O. Membership, persisted bytes,
    // selection and latest request are rechecked by the background read/publication path.
    func selectedReadBinding() throws -> AuthoredSelectedWorkReadBinding {
        lock.lock(); defer { lock.unlock() }
        guard let work = context.work, context.projectID == work.projectID else { throw AuthoredWorkError.missingTarget }
        return try selectedReadSlot.binding(for: context)
    }
    var selectedReadPage: AuthoredSelectedWorkPage? {
        lock.lock(); defer { lock.unlock() }
        return selectedReadSlot.snapshot(for: context)
    }
    func discardSelectedRead() { selectedReadSlot.discard() }
    var retainedSelectedReadBodyBytes: Int { selectedReadSlot.retainedBodyBytes }
    var snapshot: AuthoredWindowSelectionSnapshot {
        lock.lock(); defer { lock.unlock() }
        return AuthoredWindowSelectionSnapshot(context: context, mode: mode)
    }
    var editorContext: AuthoredEditorContext? {
        lock.lock(); defer { lock.unlock() }
        return editor
    }
    func accepts(_ candidate: AuthoredSelectionContext) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return candidate == context
    }
    func chooseProject(_ projectID: UUID?) throws {
        lock.lock(); defer { lock.unlock() }
        if let projectID = projectID, !store.isRegisteredProject(projectID) { throw AuthoredWorkError.wrongProject }
        guard projectID != context.projectID else { return }
        try requireCleanSelectionChange()
        replace(projectID: projectID, work: nil, mode: .followSession)
    }
    func selectWork(_ work: AuthoredWorkKey?) throws {
        lock.lock(); defer { lock.unlock() }
        try validateWork(work, projectID: context.projectID)
        guard work != context.work || mode != .explicit else { return }
        try requireCleanSelectionChange()
        replace(projectID: context.projectID, work: work, mode: .explicit)
    }
    func pinSelectedWork() throws {
        lock.lock(); defer { lock.unlock() }
        guard let work = context.work else { throw AuthoredWorkError.missingTarget }
        try validateWork(work, projectID: context.projectID)
        guard mode != .pinned else { return }
        try requireCleanSelectionChange()
        replace(projectID: context.projectID, work: work, mode: .pinned)
    }
    // The coordinator supplies a native-resolved association, not a cwd/producer work ID.
    func followSession(work: AuthoredWorkKey?) throws {
        lock.lock(); defer { lock.unlock() }
        try validateWork(work, projectID: context.projectID)
        guard work != context.work || mode != .followSession else { return }
        try requireCleanSelectionChange()
        replace(projectID: context.projectID, work: work, mode: .followSession)
    }
    func updateFollowedWork(_ work: AuthoredWorkKey?) throws {
        lock.lock(); defer { lock.unlock() }
        guard mode == .followSession else { throw AuthoredWorkError.staleContext }
        try validateWork(work, projectID: context.projectID)
        guard work != context.work else { return }
        try requireCleanSelectionChange()
        replace(projectID: context.projectID, work: work, mode: .followSession)
    }
    // Membership loss cannot discard a dirty editor. Its immutable original binding remains
    // inspectable; save rejects, and the native editor must offer explicit recovery/discard.
    func reconcileMembership() throws {
        lock.lock(); defer { lock.unlock() }
        if let projectID = context.projectID, !store.isRegisteredProject(projectID) {
            replace(projectID: nil, work: nil, mode: .followSession, preserveEditor: true)
        } else if let work = context.work, try store.work(work) == nil {
            replace(projectID: context.projectID, work: nil, mode: .followSession, preserveEditor: true)
        }
    }
    func openEditor(selection: AuthoredSelectionContext, kind: AuthoredRecordKind,
                    expectedHead: AuthoredRevisionReference? = nil) throws -> AuthoredEditorContext {
        lock.lock(); defer { lock.unlock() }
        guard selection == context else { throw AuthoredWorkError.staleContext }
        guard editor == nil else { throw AuthoredWorkError.dirtyEditor }
        guard let work = context.work, let state = try store.work(work) else { throw AuthoredWorkError.missingTarget }
        if let head = expectedHead {
            guard head.work == work, head.kind == kind,
                  state.heads[head.recordID.uuidString] == head.revisionID else { throw AuthoredWorkError.conflict }
            _ = try state.revision(head)
        }
        if kind == .mandate {
            guard state.mandateRecordID == expectedHead?.recordID else { throw AuthoredWorkError.conflict }
        }
        let binding = AuthoredEditorContext(selection: context, requestID: UUID(), kind: kind,
                                            expectedVersion: state.version, expectedHead: expectedHead)
        editor = binding
        dirty = false
        return binding
    }
    func markEditorDirty(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }
        guard editor == binding else { throw AuthoredWorkError.staleContext }
        dirty = true
    }
    // Diagnostic preflight only. Consequential saves MUST use submitEditor, not a separate
    // validate-then-store call, so selection cannot change between context check and publication.
    func validateEditorForSave(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }
        try validateEditorVersion(binding)
    }
    private func validateEditorVersion(_ binding: AuthoredEditorContext) throws {
        try validateEditor(binding)
        guard let work = binding.selection.work, let state = try store.work(work) else { throw AuthoredWorkError.missingTarget }
        guard state.version == binding.expectedVersion else { throw AuthoredWorkError.conflict }
        if let head = binding.expectedHead {
            guard state.heads[head.recordID.uuidString] == head.revisionID else { throw AuthoredWorkError.conflict }
            _ = try state.revision(head)
        }
        // The authoring request still uses exact expectedVersion/head at atomic store CAS.
        // This preflight is not a substitute for the write boundary's concurrency checks.
    }
    func submitEditor(_ binding: AuthoredEditorContext, mutation: AuthoredMutation) -> AuthoredWriteResult {
        lock.lock(); defer { lock.unlock() }
        do {
            try validateEditor(binding)
            guard let work = binding.selection.work else { return .rejected(.missingTarget) }
            try validateEditorMutation(binding, mutation: mutation)
            // A committed unknown-ack request reconciles via the store's exact fingerprint
            // before checking a now-advanced workVersion. Changed-body reuse still rejects.
            if try store.receipt(requestID: binding.requestID, projectID: work.projectID) == nil {
                try validateEditorVersion(binding)
            }
            return store.submit(.init(id: binding.requestID, work: work,
                                      expectedVersion: binding.expectedVersion, mutation: mutation))
        } catch let error as AuthoredWorkError { return .rejected(error) }
        catch { return .rejected(.storageUnavailable) }
    }
    func finishSavedEditor(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }
        try validateEditor(binding)
        guard let work = binding.selection.work,
              let stored = try store.receipt(requestID: binding.requestID, projectID: work.projectID),
              !stored.invalidated, stored.receipt.work == work,
              stored.receipt.version == (try binding.expectedVersion.advanced()),
              !stored.receipt.references.isEmpty,
              stored.receipt.references.allSatisfy({ $0.kind == binding.kind }) else { throw AuthoredWorkError.conflict }
        editor = nil
        dirty = false
    }
    // Explicit native discard. There is no setDirty(false), silent retarget, or save-by-boolean.
    func discardEditor(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }
        guard editor == binding else { throw AuthoredWorkError.staleContext }
        editor = nil
        dirty = false
    }
    func bookmark() -> AuthoredWindowSelectionBookmark {
        lock.lock(); defer { lock.unlock() }
        return AuthoredWindowSelectionBookmark(schema: "aurelian.window-selection.v1", windowID: windowID,
                                               projectID: context.projectID, work: context.work, mode: mode)
    }
    func restore(_ bookmark: AuthoredWindowSelectionBookmark) throws {
        lock.lock(); defer { lock.unlock() }
        guard bookmark.schema == "aurelian.window-selection.v1" else { throw AuthoredWorkError.unsupportedSchema }
        guard bookmark.windowID == windowID else { throw AuthoredWorkError.staleContext }
        if let project = bookmark.projectID, !store.isRegisteredProject(project) { throw AuthoredWorkError.wrongProject }
        try validateWork(bookmark.work, projectID: bookmark.projectID)
        guard bookmark.mode != .pinned || bookmark.work != nil else { throw AuthoredWorkError.invalidContent }
        try requireCleanSelectionChange()
        // Rotate even on equal targets: a prior process/surface context must never revive.
        replace(projectID: bookmark.projectID, work: bookmark.work, mode: bookmark.mode)
    }
    // Host-only split-phase path. Host handles never expose this selection's legacy window ->
    // store APIs. Validation holds store -> window -> ticket -> slot only for short application;
    // backend I/O has completed before acquiring the window lock.
    func hostSelect(projectID: UUID?, work: AuthoredWorkKey?, mode: AuthoredSelectionMode,
                    expected: AuthoredSelectionContext, ticket: AuthoredHostTicket, clock: () -> UInt64) -> AuthoredHostOutcome {
        lock.lock(); defer { lock.unlock() }
        return ticket.apply(clock: clock) {
            guard !hostClosed, context == expected, hostSaveReservation == nil else { throw AuthoredWorkError.staleContext }
            guard mode != .pinned || work != nil else { throw AuthoredWorkError.invalidContent }
            try requireCleanSelectionChange()
            replace(projectID: projectID, work: work, mode: mode)
            return .selected(.init(context: context, mode: self.mode))
        }
    }
    func hostOpenEditor(expected: AuthoredSelectionContext, kind: AuthoredRecordKind,
                        head: AuthoredRevisionReference?, state: AuthoredWorkState?,
                        ticket: AuthoredHostTicket, clock: () -> UInt64) -> AuthoredHostOutcome {
        lock.lock(); defer { lock.unlock() }
        return ticket.apply(clock: clock) {
            guard !hostClosed, context == expected, hostSaveReservation == nil else { throw AuthoredWorkError.staleContext }
            guard editor == nil else { throw AuthoredWorkError.dirtyEditor }
            guard let work = context.work, let state = state, state.key == work else { throw AuthoredWorkError.missingTarget }
            if let head = head {
                guard head.work == work, head.kind == kind,
                      state.heads[head.recordID.uuidString] == head.revisionID else { throw AuthoredWorkError.conflict }
                _ = try state.revision(head)
            }
            if kind == .mandate {
                guard state.mandateRecordID == head?.recordID else { throw AuthoredWorkError.conflict }
            }
            let binding = AuthoredEditorContext(selection: context, requestID: UUID(), kind: kind,
                                                expectedVersion: state.version, expectedHead: head)
            editor = binding; dirty = false
            hostDraftGeneration = UUID(); hostSavedDraftGeneration = nil
            return .openedEditor(binding)
        }
    }
    func hostSave(_ binding: AuthoredEditorContext, mutation: AuthoredMutation,
                  ticket: AuthoredHostTicket, clock: () -> UInt64) -> AuthoredHostOutcome {
        lock.lock()
        do {
            try validateHostEditor(binding)
            try validateEditorMutation(binding, mutation: mutation)
            guard let work = binding.selection.work else { throw AuthoredWorkError.missingTarget }
            if let denied = ticket.reserveWrite(clock: clock) { lock.unlock(); return denied }
            let reservation = UUID(), draftGeneration = hostDraftGeneration
            hostSaveReservation = reservation
            lock.unlock()
            // Persisted CAS, exact request replay and unknown-ack reconciliation remain owned
            // by the store. Close may rotate selection now, but cannot retarget this request.
            let result = store.submit(.init(id: binding.requestID, work: work,
                expectedVersion: binding.expectedVersion, mutation: mutation))
            lock.lock()
            if hostSaveReservation == reservation {
                hostSaveReservation = nil
                if case .committed = result { hostSavedDraftGeneration = draftGeneration }
            }
            lock.unlock()
            return .saved(result)
        } catch let error as AuthoredWorkError { lock.unlock(); return .rejected(error) }
        catch { lock.unlock(); return .rejected(.storageUnavailable) }
    }
    func hostFinishEditor(_ binding: AuthoredEditorContext, receipt: AuthoredStoredReceipt?,
                          ticket: AuthoredHostTicket, clock: () -> UInt64) -> AuthoredHostOutcome {
        lock.lock(); defer { lock.unlock() }
        return ticket.apply(clock: clock) {
            try validateHostEditor(binding)
            guard hostSavedDraftGeneration == hostDraftGeneration else { throw AuthoredWorkError.dirtyEditor }
            guard let work = binding.selection.work, let stored = receipt, !stored.invalidated,
                  stored.receipt.work == work, stored.receipt.requestID == binding.requestID,
                  stored.receipt.version == (try binding.expectedVersion.advanced()),
                  !stored.receipt.references.isEmpty,
                  stored.receipt.references.allSatisfy({ $0.kind == binding.kind }) else { throw AuthoredWorkError.conflict }
            editor = nil; dirty = false; hostSavedDraftGeneration = nil; return .finishedEditor
        }
    }
    func hostReconcile(expected: AuthoredSelectionContext, invalid: Bool,
                       ticket: AuthoredHostTicket, clock: () -> UInt64) -> AuthoredHostOutcome {
        lock.lock(); defer { lock.unlock() }
        return ticket.apply(clock: clock) {
            guard !hostClosed, context == expected, hostSaveReservation == nil else { throw AuthoredWorkError.staleContext }
            if invalid { replace(projectID: nil, work: nil, mode: .followSession, preserveEditor: true) }
            return .reconciled(.init(context: context, mode: mode))
        }
    }
    func hostMarkEditorDirty(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }; try validateHostEditor(binding)
        dirty = true; hostDraftGeneration = UUID(); hostSavedDraftGeneration = nil
    }
    func hostDiscardEditor(_ binding: AuthoredEditorContext) throws {
        lock.lock(); defer { lock.unlock() }; try validateHostEditor(binding)
        editor = nil; dirty = false; hostSavedDraftGeneration = nil
    }
    func hostClose() {
        lock.lock(); defer { lock.unlock() }
        hostClosed = true
        replace(projectID: nil, work: nil, mode: .followSession, preserveEditor: true)
    }
    private func validateHostEditor(_ binding: AuthoredEditorContext) throws {
        guard !hostClosed, hostSaveReservation == nil, editor == binding,
              context == binding.selection else { throw AuthoredWorkError.staleContext }
    }
    private func validateEditorMutation(_ binding: AuthoredEditorContext, mutation: AuthoredMutation) throws {
        switch (binding.kind, mutation) {
        case (.mandate, .saveMandate(_, _, let head)):
            guard head == binding.expectedHead else { throw AuthoredWorkError.conflict }
        case (.comparison, .saveComparison(_, let recordID, let head, _)):
            guard head == binding.expectedHead,
                  head == nil || recordID == head?.recordID else { throw AuthoredWorkError.conflict }
        case (.continuity, .retain(let content, _)):
            guard binding.expectedHead == nil || content.supersedes == binding.expectedHead ||
                  content.resolves == binding.expectedHead else { throw AuthoredWorkError.conflict }
        default: throw AuthoredWorkError.invalidContent
        }
    }
    private func validateWork(_ work: AuthoredWorkKey?, projectID: UUID?) throws {
        if let projectID = projectID, !store.isRegisteredProject(projectID) { throw AuthoredWorkError.wrongProject }
        guard let work = work else { return }
        guard work.projectID == projectID else { throw AuthoredWorkError.wrongProject }
        guard try store.work(work) != nil else { throw AuthoredWorkError.missingTarget }
    }
    private func validateEditor(_ binding: AuthoredEditorContext) throws {
        guard editor == binding, binding.selection == context else { throw AuthoredWorkError.staleContext }
        guard let project = binding.selection.projectID, store.isRegisteredProject(project) else { throw AuthoredWorkError.wrongProject }
    }
    private func requireCleanSelectionChange() throws {
        guard !dirty else { throw AuthoredWorkError.dirtyEditor }
    }
    private func replace(projectID: UUID?, work: AuthoredWorkKey?, mode: AuthoredSelectionMode, preserveEditor: Bool = false) {
        context = AuthoredSelectionContext(windowID: windowID, generation: UUID(), projectID: projectID, work: work)
        selectedReadSlot.replaceSelection(context)
        self.mode = mode
        if !preserveEditor { editor = nil; dirty = false }
    }
}

// Preference persistence only. Atomic replacement is not an AuthoringReceipt or power-loss
// durability promise. The native host supplies an existing app-owned root/window ID; no fallback.
final class AuthoredWindowSelectionBookmarks {
    private let root: URL
    init(root: URL) throws {
        guard root.isFileURL,
              (try? FileManager.default.attributesOfItem(atPath: root.path)[.type] as? FileAttributeType) == .typeDirectory else {
            throw AuthoredWorkError.storageUnavailable
        }
        self.root = root
    }
    func save(_ bookmark: AuthoredWindowSelectionBookmark) throws {
        let data = try AuthoredWorkCodec.encode(bookmark)
        guard data.count <= 16 * 1024 else { throw AuthoredWorkError.invalidContent }
        let url = location(bookmark.windowID)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    func load(windowID: UUID) throws -> AuthoredWindowSelectionBookmark? {
        let url = location(windowID)
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW)
        if fd < 0 {
            guard errno == ENOENT else { throw AuthoredWorkError.storageUnavailable }
            return nil
        }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0,
              info.st_size <= 16 * 1024 else { throw AuthoredWorkError.corruptStore }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { throw AuthoredWorkError.storageUnavailable }
            if count == 0 { break }
            guard data.count <= 16 * 1024 - count else { throw AuthoredWorkError.corruptStore }
            data.append(contentsOf: buffer.prefix(count))
        }
        let bookmark = try JSONDecoder().decode(AuthoredWindowSelectionBookmark.self, from: data)
        guard bookmark.windowID == windowID else { throw AuthoredWorkError.staleContext }
        return bookmark
    }
    private func location(_ windowID: UUID) -> URL { root.appendingPathComponent("window-\(windowID.uuidString).json") }
}
