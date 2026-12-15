//
//  iTermRoomFactory.swift
//  2041
//
//  Makes and archives rooms (plan 2026-12-15, Phase 2). Blocking: run it off
//  the main thread.
//
//  - A folder in a git repository becomes a worktree of that repository on a
//    new branch, room/<slug>, from the last commit. Uncommitted changes stay
//    out, and the original checkout is never touched.
//  - A plain folder becomes an APFS clone: instant, and taking no space until
//    either side changes. Only on the home disk, and only up to a size.
//
//  Rooms live in ~/2041/Rooms/<project>/<room>/. Each gets a .context folder
//  that ignores itself (.context/.gitignore holds "*"), so findings and
//  attachments never show in git and no repository setting is changed.
//  git runs by argv, never through a shell, with a timeout. Archiving keeps
//  the branch, moves .context to 2041's archive first, and refuses a worktree
//  with uncommitted changes unless told otherwise.
//

import Darwin
import Foundation

struct iTermRoomProbe: Equatable {
    enum Kind: Equatable {
        case worktree
        case clone
        case unavailable
    }

    let kind: Kind
    /// Worktree: the repository's top level, and the commit a room starts from.
    var repository: String?
    var commit: String?
    /// Worktree: the branch it starts from, or a short commit when detached.
    var base: String?
    /// Unavailable: why, in plain words.
    var reason: String?

    static func unavailable(_ reason: String) -> iTermRoomProbe {
        return iTermRoomProbe(kind: .unavailable, reason: reason)
    }
}

enum iTermRoomFailure: Error, Equatable {
    case unavailable(String)
    case gitFailed(String)
    case cloneFailed(String)
    case writeFailed(String)

    var message: String {
        switch self {
        case .unavailable(let reason):
            return reason
        case .gitFailed(let detail):
            return "git could not make the room: \(detail)"
        case .cloneFailed(let detail):
            return "The folder could not be copied: \(detail)"
        case .writeFailed(let detail):
            return "The room could not be set up: \(detail)"
        }
    }
}

final class iTermRoomFactory {
    enum ArchiveResult: Equatable {
        case archived
        /// A worktree left as it was, because removing it would lose these:
        /// `changed`, what git status reports (uncommitted or untracked), and
        /// `ignored`, what git ignores (removing a worktree deletes those too,
        /// silently). The room's .context is kept either way, and .DS_Store is
        /// not worth asking about. Paths are relative to the room.
        case needsConfirmation(changed: [String], ignored: [String])
    }

    let roomsRoot: URL
    let homePath: String
    var gitURL = URL(fileURLWithPath: "/usr/bin/git")
    var maxCloneEntries = 100_000
    var gitTimeout: TimeInterval = 300
    /// How an archived clone leaves: to the Trash, where Chief can still take it back.
    var trashItem: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    private let fileManager: FileManager

    init(roomsRoot: URL, homePath: String = NSHomeDirectory(), fileManager: FileManager = .default) {
        self.roomsRoot = roomsRoot.standardizedFileURL
        self.homePath = (homePath as NSString).standardizingPath
        self.fileManager = fileManager
    }

    // MARK: - Probe

    /// What a room of `folder` would be.
    func probe(folder raw: String) -> iTermRoomProbe {
        let folder = (raw as NSString).standardizingPath
        let name = (folder as NSString).lastPathComponent
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .unavailable("“\(name)” is no longer there.")
        }
        if folder == "/" || folder == homePath {
            return .unavailable("A room is a copy of one project, not of the whole \(folder == "/" ? "disk" : "home folder").")
        }
        if folder == roomsRoot.path || folder.hasPrefix(roomsRoot.path + "/") {
            return .unavailable("“\(name)” is already a room.")
        }
        guard let topLevel = git(["-C", folder, "rev-parse", "--show-toplevel"], timeout: 30) else {
            return .unavailable("git could not be run.")
        }
        if topLevel.status == 0 {
            let top = (topLevel.text as NSString).standardizingPath
            guard let head = git(["-C", top, "rev-parse", "--verify", "--quiet", "HEAD^{commit}"], timeout: 30),
                  head.status == 0, !head.text.isEmpty else {
                return .unavailable("“\(name)” has no commits yet, so a room has nothing to start from.")
            }
            var base = head.text.prefix(7).description
            if let branch = git(["-C", top, "symbolic-ref", "--quiet", "--short", "HEAD"], timeout: 30),
               branch.status == 0, !branch.text.isEmpty {
                base = branch.text
            }
            return iTermRoomProbe(kind: .worktree, repository: top, commit: head.text, base: base)
        }
        // Not a repository: an APFS clone, on the home disk only, and bounded.
        guard sameVolume(folder, homePath) else {
            return .unavailable("“\(name)” is on another disk. A room of a plain folder is an instant copy, which works only on the home disk.")
        }
        if exceedsEntries(folder, limit: maxCloneEntries) {
            return .unavailable("“\(name)” holds more than \(maxCloneEntries.formatted()) files, too many to copy as a room. Run the brief here instead.")
        }
        return iTermRoomProbe(kind: .clone)
    }

    // MARK: - Make

    func makeRoom(folder raw: String,
                  projectTitle: String,
                  title: String,
                  template: iTermRoomTemplate,
                  now: Date = Date()) throws -> iTermRoom {
        let folder = (raw as NSString).standardizingPath
        let probe = self.probe(folder: folder)
        guard probe.kind != .unavailable else {
            throw iTermRoomFailure.unavailable(probe.reason ?? "This folder cannot be a room.")
        }
        let parent = roomsRoot.appendingPathComponent(Self.slug(projectTitle, fallback: "project"), isDirectory: true)
        do {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        } catch {
            throw iTermRoomFailure.writeFailed(error.localizedDescription)
        }
        // The room's folder is reserved first, by an mkdir that fails if it is
        // there: two windows making rooms of one name at once never share one,
        // and a failed attempt removes only what it made itself.
        let (slug, destination) = try reserveDestination(Self.slug(title, fallback: "room"), in: parent, repository: probe.repository)

        var workPath = destination.path
        var branch: String?
        switch probe.kind {
        case .worktree:
            guard let repository = probe.repository, let commit = probe.commit else {
                try? fileManager.removeItem(at: destination)
                throw iTermRoomFailure.unavailable("The repository could not be read.")
            }
            let name = "room/\(slug)"
            let branchWasThere = branchExists(name, repository: repository)
            // git accepts an empty folder for a new worktree.
            let result = git(["-C", repository, "worktree", "add", "-b", name, destination.path, commit], timeout: gitTimeout)
            guard let result, result.status == 0 else {
                // A hook can fail after the checkout: take back the folder, its
                // registration, and the branch if this attempt made it.
                try? fileManager.removeItem(at: destination)
                _ = git(["-C", repository, "worktree", "prune"], timeout: 30)
                if !branchWasThere && branchExists(name, repository: repository) {
                    _ = git(["-C", repository, "branch", "-D", name], timeout: 30)
                }
                guard let result else {
                    throw iTermRoomFailure.gitFailed("git could not be run.")
                }
                throw iTermRoomFailure.gitFailed(Self.firstLine(result.errorText) ?? "exit \(result.status)")
            }
            branch = name
            if folder != repository, folder.hasPrefix(repository + "/") {
                let inside = destination.appendingPathComponent(String(folder.dropFirst(repository.count + 1))).path
                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: inside, isDirectory: &isDirectory), isDirectory.boolValue {
                    workPath = inside
                }
            }
        case .clone:
            // clonefile needs a new name: copy beside the reserved folder, then
            // rename the copy over it (rename replaces an empty folder atomically).
            let staging = parent.appendingPathComponent(".\(slug).\(UUID().uuidString)", isDirectory: true)
            if clonefile(folder, staging.path, UInt32(CLONE_NOOWNERCOPY)) != 0 {
                let reason = String(cString: strerror(errno))
                try? fileManager.removeItem(at: destination)
                throw iTermRoomFailure.cloneFailed(reason)
            }
            if rename(staging.path, destination.path) != 0 {
                let reason = String(cString: strerror(errno))
                try? fileManager.removeItem(at: staging)
                try? fileManager.removeItem(at: destination)
                throw iTermRoomFailure.cloneFailed(reason)
            }
        case .unavailable:
            throw iTermRoomFailure.unavailable(probe.reason ?? "This folder cannot be a room.")
        }

        let room = iTermRoom(id: UUID().uuidString,
                             title: title,
                             template: template.name,
                             resultFile: template.resultFile,
                             kind: probe.kind == .worktree ? .worktree : .clone,
                             path: destination.path,
                             workPath: workPath,
                             sourcePath: folder,
                             repositoryPath: probe.repository,
                             branch: branch,
                             base: probe.base,
                             projectTitle: projectTitle,
                             createdAt: now)
        do {
            try prepareContext(room)
        } catch {
            throw iTermRoomFailure.writeFailed(error.localizedDescription)
        }
        return room
    }

    /// A .context folder that git ignores from the inside: no repository setting changes.
    private func prepareContext(_ room: iTermRoom) throws {
        let context = URL(fileURLWithPath: room.contextPath, isDirectory: true)
        try fileManager.createDirectory(at: context, withIntermediateDirectories: true)
        let ignore = context.appendingPathComponent(".gitignore")
        if !fileManager.fileExists(atPath: ignore.path) {
            try Data("*\n".utf8).write(to: ignore, options: [.atomic])
        }
    }

    /// Copies the brief's files into the room's .context/attachments, so the
    /// room holds everything it was given. Folders stay named by path.
    func copyAttachments(_ attachments: [iTermCreateBriefAttachment], into room: iTermRoom) throws -> [iTermCreateBriefAttachment] {
        let root = URL(fileURLWithPath: room.contextPath, isDirectory: true).appendingPathComponent("attachments", isDirectory: true)
        return try attachments.map { attachment in
            guard attachment.kind != .folder else { return attachment }
            let folder = root.appendingPathComponent(attachment.id, isDirectory: true)
            let destination = folder.appendingPathComponent((attachment.path as NSString).lastPathComponent)
            do {
                try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
                try fileManager.copyItem(at: URL(fileURLWithPath: attachment.path), to: destination)
            } catch {
                throw iTermRoomFailure.writeFailed(error.localizedDescription)
            }
            return iTermCreateBriefAttachment(id: attachment.id,
                                              name: attachment.name,
                                              kind: attachment.kind,
                                              path: destination.path,
                                              source: attachment.source,
                                              byteCount: attachment.byteCount)
        }
    }

    // MARK: - Archive

    /// Takes a room away. Its .context goes to `archiveRoot/<id>/context`
    /// first; then a worktree is removed (its branch stays) or a clone goes to
    /// the Trash. A worktree with uncommitted changes is left as it is and
    /// reported, unless `force`. Any failure puts .context back.
    func archive(_ room: iTermRoom, archiveRoot: URL, force: Bool) throws -> ArchiveResult {
        // rooms.json is a file anyone can edit, and archiving removes and
        // trashes folders: only a folder inside the rooms folder is touched.
        guard isInsideRoomsRoot(room.path) else {
            throw iTermRoomFailure.unavailable("This room’s folder is not in 2041’s rooms folder, so 2041 will not remove it.")
        }
        if room.kind == .worktree, !force, fileManager.fileExists(atPath: room.path) {
            guard let status = git(["-C", room.path, "status", "--porcelain=v1", "-z", "--ignored"], timeout: 60,
                                   extraEnvironment: ["GIT_OPTIONAL_LOCKS": "0"]) else {
                throw iTermRoomFailure.gitFailed("git could not be run.")
            }
            guard status.status == 0 else {
                throw iTermRoomFailure.gitFailed(Self.firstLine(status.errorText) ?? "exit \(status.status)")
            }
            // A room made for a subfolder keeps its .context there.
            let context = room.contextPath.hasPrefix(room.path + "/") ? String(room.contextPath.dropFirst(room.path.count + 1)) : ".context"
            let (changed, ignored) = Self.archiveRisks(statusZ: status.raw, context: context)
            if !changed.isEmpty || !ignored.isEmpty {
                return .needsConfirmation(changed: changed, ignored: ignored)
            }
        }
        let context = URL(fileURLWithPath: room.contextPath, isDirectory: true)
        var kept = archiveRoot.appendingPathComponent(room.id, isDirectory: true).appendingPathComponent("context", isDirectory: true)
        var moved = false
        if fileManager.fileExists(atPath: context.path) {
            do {
                try fileManager.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fileManager.fileExists(atPath: kept.path) {
                    kept = kept.deletingLastPathComponent().appendingPathComponent("context-\(Int(Date().timeIntervalSince1970))", isDirectory: true)
                }
                try fileManager.moveItem(at: context, to: kept)
                moved = true
            } catch {
                throw iTermRoomFailure.writeFailed(error.localizedDescription)
            }
        }
        func putBack() {
            if moved {
                try? fileManager.moveItem(at: kept, to: context)
            }
        }
        switch room.kind {
        case .worktree:
            guard fileManager.fileExists(atPath: room.path) else { break }
            guard let repository = room.repositoryPath else {
                putBack()
                throw iTermRoomFailure.gitFailed("The room does not say which repository it came from.")
            }
            var arguments = ["-C", repository, "worktree", "remove"]
            if force {
                arguments.append("--force")
            }
            arguments.append(room.path)
            guard let result = git(arguments, timeout: gitTimeout), result.status == 0 else {
                putBack()
                throw iTermRoomFailure.gitFailed("the worktree could not be removed")
            }
        case .clone:
            guard fileManager.fileExists(atPath: room.path) else { break }
            do {
                try trashItem(URL(fileURLWithPath: room.path))
            } catch {
                putBack()
                throw iTermRoomFailure.writeFailed(error.localizedDescription)
            }
        }
        return .archived
    }

    /// What `git status --porcelain=v1 -z --ignored` says archiving would
    /// lose: changed or untracked paths, and ignored ones. A rename's or
    /// copy's second path (its origin) is skipped; the room's `context` folder
    /// (relative to the room) and .DS_Store files are not listed.
    static func archiveRisks(statusZ: String, context: String = ".context") -> (changed: [String], ignored: [String]) {
        var changed: [String] = []
        var ignored: [String] = []
        var entries = statusZ.split(separator: "\0", omittingEmptySubsequences: true).map(String.init).makeIterator()
        while let entry = entries.next() {
            guard entry.count > 3 else { continue }
            let code = entry.prefix(2)
            let path = String(entry.dropFirst(3))
            if code.first == "R" || code.first == "C" {
                _ = entries.next()
            }
            if path == context || path.hasPrefix(context + "/") || (path as NSString).lastPathComponent == ".DS_Store" {
                continue
            }
            if code == "!!" {
                ignored.append(path)
            } else {
                changed.append(path)
            }
        }
        return (changed, ignored)
    }

    /// Whether `path` is strictly inside the rooms folder, as written and with
    /// symlinks resolved (a room's folder could be a link to anywhere).
    func isInsideRoomsRoot(_ path: String) -> Bool {
        func inside(_ candidate: String, _ root: String) -> Bool {
            return candidate.hasPrefix(root + "/") && candidate.count > root.count + 1
        }
        let rootAsWritten = roomsRoot.standardizedFileURL.path
        let rootResolved = roomsRoot.standardizedFileURL.resolvingSymlinksInPath().path
        let asWritten = URL(fileURLWithPath: path).standardizedFileURL.path
        guard path.hasPrefix("/"), inside(asWritten, rootAsWritten) || inside(asWritten, rootResolved) else {
            return false
        }
        guard fileManager.fileExists(atPath: asWritten) else {
            return true
        }
        return inside(URL(fileURLWithPath: asWritten).resolvingSymlinksInPath().path, rootResolved)
    }

    // MARK: - Names

    /// A room's title: the template's name, then the brief's first words.
    static func roomTitle(template: String, brief: String) -> String {
        let firstLine = brief.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        var subject = ""
        for word in firstLine.split(separator: " ") {
            let next = subject.isEmpty ? String(word) : subject + " " + word
            if next.count > 36 { break }
            subject = next
        }
        subject = subject.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!?"))
        if template == "Blank" || template.isEmpty {
            return subject.isEmpty ? "Room" : subject
        }
        return subject.isEmpty ? template : "\(template) · \(subject)"
    }

    /// Lowercase letters, digits and single dashes, at most 40; `fallback` when nothing is left.
    static func slug(_ text: String, fallback: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        var dash = false
        for scalar in folded.unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                out.unicodeScalars.append(scalar)
                dash = false
            } else if !dash && !out.isEmpty {
                out.append("-")
                dash = true
            }
        }
        while out.hasSuffix("-") {
            out.removeLast()
        }
        if out.count > 40 {
            out = String(out.prefix(40))
            while out.hasSuffix("-") {
                out.removeLast()
            }
        }
        return out.isEmpty ? fallback : out
    }

    /// The first free name, its folder made by this call: mkdir fails if the
    /// folder is there, so a name another window took a moment ago is skipped.
    private func reserveDestination(_ base: String, in parent: URL, repository: String?) throws -> (String, URL) {
        var n = 1
        while n <= 1000 {
            let candidate = n == 1 ? base : "\(base)-\(n)"
            n += 1
            if branchExists("room/\(candidate)", repository: repository) {
                continue
            }
            let destination = parent.appendingPathComponent(candidate, isDirectory: true)
            if mkdir(destination.path, 0o755) == 0 {
                return (candidate, destination)
            }
            if errno != EEXIST {
                throw iTermRoomFailure.writeFailed(String(cString: strerror(errno)))
            }
        }
        throw iTermRoomFailure.writeFailed("No free name for the room.")
    }

    private func branchExists(_ name: String, repository: String?) -> Bool {
        guard let repository else { return false }
        return git(["-C", repository, "show-ref", "--verify", "--quiet", "refs/heads/\(name)"], timeout: 30)?.status == 0
    }

    private func sameVolume(_ a: String, _ b: String) -> Bool {
        let key: URLResourceKey = .volumeIdentifierKey
        guard let va = try? URL(fileURLWithPath: a).resourceValues(forKeys: [key]).volumeIdentifier as? NSObject,
              let vb = try? URL(fileURLWithPath: b).resourceValues(forKeys: [key]).volumeIdentifier as? NSObject else {
            return false
        }
        return va.isEqual(vb)
    }

    private func exceedsEntries(_ folder: String, limit: Int) -> Bool {
        guard let enumerator = fileManager.enumerator(atPath: folder) else { return true }
        var count = 0
        while enumerator.nextObject() != nil {
            count += 1
            if count > limit {
                return true
            }
        }
        return false
    }

    static func firstLine(_ text: String) -> String? {
        return text.split(whereSeparator: \.isNewline).first.map { String($0).trimmingCharacters(in: .whitespaces) }
    }

    // MARK: - git

    struct GitResult {
        let status: Int32
        /// Standard output, trimmed.
        let text: String
        /// Standard output as git wrote it: what -z and porcelain formats need,
        /// whose first field can begin with a space.
        let raw: String
        let errorText: String
    }

    /// Where git and its hooks find their tools (git-lfs, node, python…): the
    /// app's own PATH, then the usual package folders, then the system's. A
    /// hook that cannot find its tool fails, and with it the room.
    static func gitSearchPath(inherited: String?) -> String {
        let usual = ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/opt/local/bin",
                     "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var seen = Set<String>()
        var out: [String] = []
        for folder in (inherited ?? "").split(separator: ":").map(String.init) + usual
        where folder.hasPrefix("/") && seen.insert(folder).inserted {
            out.append(folder)
        }
        return out.joined(separator: ":")
    }

    /// Runs git by argv (never a shell), both pipes drained, stopped after `timeout`.
    func git(_ arguments: [String], timeout: TimeInterval, extraEnvironment: [String: String] = [:]) -> GitResult? {
        let process = Process()
        process.executableURL = gitURL
        process.arguments = arguments
        var environment = ["PATH": Self.gitSearchPath(inherited: ProcessInfo.processInfo.environment["PATH"]),
                           "HOME": NSHomeDirectory(),
                           "LC_ALL": "C",
                           "GIT_TERMINAL_PROMPT": "0"]
        environment.merge(extraEnvironment) { _, new in new }
        process.environment = environment
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let lock = NSLock()
        var stdout = Data()
        var stderr = Data()
        let group = DispatchGroup()
        for (pipe, isOut) in [(out, true), (err, false)] {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let handle = pipe.fileHandleForReading
                while case let chunk = handle.availableData, !chunk.isEmpty {
                    lock.lock()
                    if isOut { stdout.append(chunk) } else { stderr.append(chunk) }
                    lock.unlock()
                }
                group.leave()
            }
        }
        if group.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if group.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.waitUntilExit()
        lock.lock()
        defer { lock.unlock() }
        let output = String(decoding: stdout, as: UTF8.self)
        return GitResult(status: process.terminationStatus,
                         text: output.trimmingCharacters(in: .whitespacesAndNewlines),
                         raw: output,
                         errorText: String(decoding: stderr, as: UTF8.self))
    }
}
