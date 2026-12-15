// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   tests/aurelian_rooms_native_stubs.swift \
//   sources/Browser/Create/iTermCreateBriefStore.swift \
//   sources/Aurelian/Rooms/iTermRoomTemplates.swift \
//   sources/Aurelian/Rooms/iTermRoomsStore.swift \
//   sources/Aurelian/Rooms/iTermRoomFactory.swift \
//   tests/aurelian_rooms_native.swift -o /tmp/aurelian-rooms-test && /tmp/aurelian-rooms-test
//
// Rooms (plan 2026-12-15, Phase 2): what a room is made of, what it never
// touches, and how it goes away. Real git repositories in a temporary folder;
// nothing is written outside it, and nothing goes to the Trash.
import Foundation

@main
struct RoomsTest {
    static var passes = 0
    static var failures = 0

    /// A condition that throws counts as a failure, with the error.
    static func check(_ condition: @autoclosure () throws -> Bool, _ label: String, line: Int = #line) {
        do {
            if try condition() {
                passes += 1
                return
            }
            print("FAIL \(label) (line \(line))")
        } catch {
            print("FAIL \(label) (line \(line)): \(error)")
        }
        failures += 1
    }

    static func main() throws {
        let fm = FileManager.default
        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("aurelian-rooms-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)

        try templates(temp)
        names()
        try store(temp)
        try factory(temp)

        // exit() skips defer: the folder is removed here, before it.
        try? fm.removeItem(at: temp)
        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Templates

    static func templates(_ temp: URL) throws {
        let folder = temp.appendingPathComponent("RoomTemplates")
        let loaded = iTermRoomTemplates.load(from: folder)
        check(loaded.map(\.name) == ["Cold review", "Audit", "Research", "Blank"], "seeded four, in order")
        check(loaded[0].resultFile == "review.md" && loaded[3].resultFile == nil, "results as shipped")
        check(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Cold review.md").path), "seeded as files")
        try Data("<!-- result: verdict.md -->\nMy own instruction.\n".utf8).write(to: folder.appendingPathComponent("Cold review.md"))
        try Data("Look closely.".utf8).write(to: folder.appendingPathComponent("Another.md"))
        try Data("<!-- result: ../escape.md -->\nNo.".utf8).write(to: folder.appendingPathComponent("Bad.md"))
        let edited = iTermRoomTemplates.load(from: folder)
        check(edited.map(\.name) == ["Cold review", "Audit", "Research", "Blank", "Another", "Bad"], "edited kept; others after, by name")
        check(edited[0].resultFile == "verdict.md" && edited[0].instruction == "My own instruction.", "Chief's edit is read")
        check(edited[5].resultFile == nil && edited[5].instruction == "No.", "a result outside .context is ignored")
        iTermRoomTemplates.seedIfMissing(folder)
        check(iTermRoomTemplates.load(from: folder)[0].resultFile == "verdict.md", "seeding never overwrites")
    }

    static func names() {
        check(iTermRoomFactory.slug("Cold review · Schematic! Über", fallback: "room") == "cold-review-schematic-uber", "slug")
        check(iTermRoomFactory.slug("···", fallback: "room") == "room", "slug fallback")
        check(iTermRoomFactory.slug(String(repeating: "ab-", count: 30), fallback: "x").count <= 40, "slug length")
        check(iTermRoomFactory.roomTitle(template: "Cold review", brief: "Review the sidebar plan, then\nmore") == "Cold review · Review the sidebar plan, then",
              "title: template and first words")
        check(iTermRoomFactory.roomTitle(template: "Blank", brief: "") == "Room", "blank, empty brief")
    }

    // MARK: - Registry

    static func store(_ temp: URL) throws {
        let folder = temp.appendingPathComponent("Rooms-registry")
        let roomPath = temp.appendingPathComponent("r1").path
        func room(_ id: String, path: String) -> iTermRoom {
            return iTermRoom(id: id, title: "Room \(id)", template: "Audit", resultFile: "audit.md", kind: .clone,
                             path: path, workPath: path, sourcePath: "/src", repositoryPath: nil, branch: nil,
                             base: nil, projectTitle: "P", createdAt: Date())
        }
        let store = iTermRoomsStore(folder: folder)
        store.add(room("a", path: roomPath))
        store.add(room("b", path: temp.appendingPathComponent("r2").path))
        check(store.rooms.map(\.id) == ["b", "a"], "newest first")
        store.reorder(["a", "b"])
        check(store.rooms.map(\.id) == ["a", "b"], "reorder")
        check(store.roomIdentifier(containingPath: roomPath + "/sub/dir") == "a", "a tab inside a room belongs to it")
        check(store.roomIdentifier(containingPath: roomPath + "-other") == nil, "a sibling folder does not")
        let reopened = iTermRoomsStore(folder: folder)
        check(reopened.rooms.map(\.id) == ["a", "b"], "persisted in order")

        try FileManager.default.createDirectory(atPath: roomPath + "/.context", withIntermediateDirectories: true)
        let rows = store.sidebarRows(sessionStates: ["a": ["live": 1, "waiting": "Asks which plan"], "b": ["live": 1, "waiting": ""]])
        check(rows[0]["state"] as? String == "waiting" && rows[0]["reason"] as? String == "Asks which plan", "waiting wins")
        check(rows[1]["state"] as? String == "working", "a live tab is working")
        check(rows[0]["subtitle"] as? String == "P · copy", "subtitle: project and branch")
        try Data("done".utf8).write(to: URL(fileURLWithPath: roomPath + "/.context/audit.md"))
        let after = store.sidebarRows(sessionStates: [:])
        check(after[0]["state"] as? String == "finished" && after[0]["finding"] as? Bool == true, "a finding finishes it")
        check(after[1]["state"] as? String == "idle", "no tab, no finding: idle")
        store.setFinished(true, forRoom: "b")
        check(store.sidebarRows(sessionStates: [:])[1]["state"] as? String == "finished", "marked finished")
        check(store.details(forRoom: "a")?["resultPath"] as? String == roomPath + "/.context/audit.md", "details name the finding")
        check(store.remove(id: "a")?.id == "a" && iTermRoomsStore(folder: folder).rooms.map(\.id) == ["b"], "removed and saved")

        try Data("{not json".utf8).write(to: folder.appendingPathComponent("rooms.json"))
        let damaged = iTermRoomsStore(folder: folder)
        check(damaged.rooms.isEmpty, "an unreadable registry starts empty")
        let kept = (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.contains { $0.hasPrefix("rooms.unreadable-") } ?? false
        check(kept, "and is kept aside, not overwritten")
    }

    // MARK: - Factory

    @discardableResult
    static func run(_ arguments: [String], in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "init.defaultBranch=main", "-c", "core.hooksPath=/dev/null"] + arguments
        process.currentDirectoryURL = directory
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func factory(_ temp: URL) throws {
        let fm = FileManager.default
        let home = temp.appendingPathComponent("home", isDirectory: true)
        let roomsRoot = home.appendingPathComponent("2041/Rooms", isDirectory: true)
        let archive = temp.appendingPathComponent("archive", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)

        // A repository with a commit, a tracked subfolder, and later an uncommitted change.
        let repo = home.appendingPathComponent("Developer/Project One", isDirectory: true)
        try fm.createDirectory(at: repo.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try Data("committed\n".utf8).write(to: repo.appendingPathComponent("README.md"))
        try Data("spec\n".utf8).write(to: repo.appendingPathComponent("docs/spec.md"))
        try run(["init", "-q"], in: repo)
        try run(["add", "."], in: repo)
        try run(["commit", "-q", "-m", "first"], in: repo)
        try Data("uncommitted\n".utf8).write(to: repo.appendingPathComponent("README.md"))
        let empty = home.appendingPathComponent("Developer/Empty", isDirectory: true)
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        try run(["init", "-q"], in: empty)
        let plain = home.appendingPathComponent("Notes", isDirectory: true)
        try fm.createDirectory(at: plain.appendingPathComponent(".context"), withIntermediateDirectories: true)
        try Data("plain\n".utf8).write(to: plain.appendingPathComponent("a.txt"))
        let stale = plain.appendingPathComponent(".context/notes.md")
        try Data("old finding".utf8).write(to: stale)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: stale.path)

        let factory = iTermRoomFactory(roomsRoot: roomsRoot, homePath: home.path)
        factory.trashItem = { try FileManager.default.removeItem(at: $0) }

        // Probe.
        let probe = factory.probe(folder: repo.path)
        check(probe.kind == .worktree && probe.repository == repo.path && probe.base == "main", "a repository makes a worktree from its branch")
        check(factory.probe(folder: empty.path).kind == .unavailable, "an unborn repository cannot")
        check(factory.probe(folder: plain.path).kind == .clone, "a plain folder makes a clone")
        check(factory.probe(folder: home.path).reason?.contains("home folder") == true, "not the home folder")
        check(factory.probe(folder: "/").kind == .unavailable, "not the disk")
        check(factory.probe(folder: temp.appendingPathComponent("gone").path).kind == .unavailable, "not a missing folder")
        let small = iTermRoomFactory(roomsRoot: roomsRoot, homePath: home.path)
        small.maxCloneEntries = 1
        check(small.probe(folder: plain.path).reason?.contains("too many") == true, "a folder too large to copy")

        // A worktree room.
        let audit = iTermRoomTemplate(name: "Cold review", resultFile: "review.md", instruction: "x")
        let room = try factory.makeRoom(folder: repo.path, projectTitle: "Project One", title: "Cold review · plan", template: audit)
        check(room.path == roomsRoot.appendingPathComponent("project-one/cold-review-plan").path, "lives in ~/2041/Rooms/<project>/<room>")
        check(room.kind == .worktree && room.branch == "room/cold-review-plan" && room.base == "main", "on its own branch")
        check((try? String(contentsOfFile: room.path + "/README.md", encoding: .utf8)) == "committed\n", "from the last commit: uncommitted changes stay out")
        check((try? String(contentsOf: repo.appendingPathComponent("README.md"), encoding: .utf8)) == "uncommitted\n", "the original is untouched")
        check(try run(["rev-parse", "--abbrev-ref", "HEAD"], in: repo) == "main", "the original stays on its branch")
        check(fm.fileExists(atPath: room.contextPath + "/.gitignore"), ".context ignores itself")
        try Data("verdict".utf8).write(to: URL(fileURLWithPath: room.contextPath + "/review.md"))
        check(try run(["status", "--porcelain"], in: URL(fileURLWithPath: room.path)).isEmpty, "a finding never shows in git")
        check(room.hasFinding(), "the finding is seen")
        let inside = try factory.makeRoom(folder: repo.appendingPathComponent("docs").path, projectTitle: "Project One",
                                          title: "Cold review · plan", template: audit)
        check(inside.path.hasSuffix("/cold-review-plan-2") && inside.branch == "room/cold-review-plan-2", "a second room of the same name")
        check(inside.workPath == inside.path + "/docs", "the agent starts where the brief was written for")

        // Attachments go into the room.
        let file = temp.appendingPathComponent("shot.png")
        try Data([1, 2, 3]).write(to: file)
        let given = [iTermCreateBriefAttachment(id: "A1", name: "shot.png", kind: .image, path: file.path, source: file.path, byteCount: 3),
                     iTermCreateBriefAttachment(id: "F1", name: "docs", kind: .folder, path: repo.path, source: repo.path, byteCount: 0)]
        let copied = try factory.copyAttachments(given, into: room)
        check(copied[0].path == room.contextPath + "/attachments/A1/shot.png" && fm.contentsEqual(atPath: copied[0].path, andPath: file.path),
              "a file is copied into the room's .context")
        check(copied[1].path == repo.path, "a folder stays named by path")

        // Archive: clean, then dirty.
        check(try factory.archive(room, archiveRoot: archive, force: false) == .archived, "a clean worktree archives")
        check(!fm.fileExists(atPath: room.path), "its folder is gone")
        check((try? String(contentsOfFile: archive.path + "/\(room.id)/context/review.md", encoding: .utf8)) == "verdict", "its finding is kept")
        check(try run(["branch", "--list", "room/cold-review-plan"], in: repo).contains("room/cold-review-plan"), "its branch stays")
        check(!(try run(["worktree", "list"], in: repo)).contains("cold-review-plan\n"), "git no longer lists it")
        try Data("changed by the agent\n".utf8).write(to: URL(fileURLWithPath: inside.path + "/docs/spec.md"))
        check(try factory.archive(inside, archiveRoot: archive, force: false) == .needsConfirmation(changed: ["docs/spec.md"], ignored: []),
              "uncommitted changes stop an archive, by name")
        check(fm.fileExists(atPath: inside.contextPath + "/.gitignore") && fm.fileExists(atPath: inside.path), "and nothing moved")
        check(try factory.archive(inside, archiveRoot: archive, force: true) == .archived && !fm.fileExists(atPath: inside.path), "unless forced")

        // A clone room.
        let research = iTermRoomTemplate(name: "Research", resultFile: "notes.md", instruction: "y")
        let clone = try factory.makeRoom(folder: plain.path, projectTitle: "Notes", title: "Research · sources", template: research)
        check(clone.kind == .clone && clone.branch == nil, "a clone has no branch")
        check(fm.contentsEqual(atPath: clone.path + "/a.txt", andPath: plain.appendingPathComponent("a.txt").path), "a clone holds the folder")
        check(!clone.hasFinding(), "a finding copied from the original does not count")
        try Data("fresh".utf8).write(to: URL(fileURLWithPath: clone.contextPath + "/notes.md"))
        check(clone.hasFinding(), "a finding written in the room does")
        check(try factory.archive(clone, archiveRoot: archive, force: false) == .archived && !fm.fileExists(atPath: clone.path), "a clone archives")
        check(fm.fileExists(atPath: plain.appendingPathComponent("a.txt").path), "and its original stays")
        check(throwsUnavailable { _ = try factory.makeRoom(folder: empty.path, projectTitle: "E", title: "t", template: research) },
              "an unborn repository refuses at creation too")

        // Audit 2026-12-15. Another window's room of the same name, made a
        // moment earlier, is skipped and never touched.
        let taken = roomsRoot.appendingPathComponent("notes/research-race", isDirectory: true)
        try fm.createDirectory(at: taken, withIntermediateDirectories: true)
        try Data("theirs".utf8).write(to: taken.appendingPathComponent("keep.txt"))
        let raced = try factory.makeRoom(folder: plain.path, projectTitle: "Notes", title: "Research · race", template: research)
        check(raced.path.hasSuffix("/notes/research-race-2"), "a taken name is skipped")
        check((try? String(contentsOf: taken.appendingPathComponent("keep.txt"), encoding: .utf8)) == "theirs", "and the other room is untouched")
        check(fm.contentsEqual(atPath: raced.path + "/a.txt", andPath: plain.appendingPathComponent("a.txt").path), "the copy is whole")
        let staged = (try? fm.contentsOfDirectory(atPath: roomsRoot.appendingPathComponent("notes").path)) ?? []
        check(!staged.contains { $0.hasPrefix(".") }, "no staging copy is left beside it")

        // A hook that fails after the checkout (git-lfs not found, say): the
        // attempt fails and takes back all it made, and only that.
        let hooks = temp.appendingPathComponent("hooks", isDirectory: true)
        try fm.createDirectory(at: hooks, withIntermediateDirectories: true)
        let hook = hooks.appendingPathComponent("post-checkout")
        try Data("#!/bin/sh\nexit 2\n".utf8).write(to: hook)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
        try run(["config", "core.hooksPath", hooks.path], in: repo)
        var hookFailed = false
        do {
            _ = try factory.makeRoom(folder: repo.path, projectTitle: "Project One", title: "Hooked", template: audit)
        } catch iTermRoomFailure.gitFailed {
            hookFailed = true
        }
        try run(["config", "--unset", "core.hooksPath"], in: repo)
        check(hookFailed, "a failing hook fails the room")
        check(!fm.fileExists(atPath: roomsRoot.appendingPathComponent("project-one/hooked").path), "its folder is taken back")
        check(!(try run(["branch", "--list", "room/hooked"], in: repo)).contains("room/hooked"), "the branch it made is deleted")
        check(!(try run(["worktree", "list"], in: repo)).contains("/hooked"), "git no longer lists it")
        check(try run(["rev-parse", "--abbrev-ref", "HEAD"], in: repo) == "main", "the original is still on its branch")

        // git and its hooks find tools where the user keeps them.
        let search = iTermRoomFactory.gitSearchPath(inherited: "/custom/bin:relative:/usr/bin")
        check(search.hasPrefix("/custom/bin:/usr/bin:"), "the app's own PATH comes first")
        check(search.contains("/opt/homebrew/bin") && search.contains("/usr/local/bin"), "then the usual package folders")
        check(!search.contains("relative"), "a relative folder is left out")
        check(search.components(separatedBy: ":").count == Set(search.components(separatedBy: ":")).count, "each folder once")
        check(iTermRoomFactory.gitSearchPath(inherited: nil).hasPrefix("/opt/homebrew/bin"), "with no PATH, the usual folders")

        // Audit 2026-12-15. Files git ignores are named before archiving would
        // delete them; .context is kept and .DS_Store is not worth asking about.
        try Data("dist/\n.env\n".utf8).write(to: repo.appendingPathComponent(".gitignore"))
        try run(["add", ".gitignore"], in: repo)
        try run(["commit", "-q", "-m", "ignore build output"], in: repo)
        let built = try factory.makeRoom(folder: repo.path, projectTitle: "Project One", title: "Build", template: audit)
        try fm.createDirectory(at: URL(fileURLWithPath: built.path + "/dist"), withIntermediateDirectories: true)
        try Data("bundle".utf8).write(to: URL(fileURLWithPath: built.path + "/dist/out.js"))
        try Data("SECRET=1".utf8).write(to: URL(fileURLWithPath: built.path + "/.env"))
        try Data("x".utf8).write(to: URL(fileURLWithPath: built.path + "/.DS_Store"))
        try Data("verdict".utf8).write(to: URL(fileURLWithPath: built.contextPath + "/review.md"))
        let risky = try factory.archive(built, archiveRoot: archive, force: false)
        check(risky == .needsConfirmation(changed: [], ignored: [".env", "dist/"]), "files git ignores are named first")
        check(fm.fileExists(atPath: built.path + "/.env") && fm.fileExists(atPath: built.contextPath + "/review.md"), "and nothing is touched")
        try Data("notes".utf8).write(to: URL(fileURLWithPath: built.path + "/notes.txt"))
        check(try factory.archive(built, archiveRoot: archive, force: false) == .needsConfirmation(changed: ["notes.txt"], ignored: [".env", "dist/"]),
              "an untracked file is a change, named with the ignored ones")
        check(try factory.archive(built, archiveRoot: archive, force: true) == .archived && !fm.fileExists(atPath: built.path), "confirmed, it archives")
        check((try? String(contentsOfFile: archive.path + "/\(built.id)/context/review.md", encoding: .utf8)) == "verdict", "with its finding kept")

        let parsed = iTermRoomFactory.archiveRisks(statusZ: " M a.txt\0R  new.txt\0old.txt\0?? b c.txt\0!! dist/\0!! .context/\0?? sub/.DS_Store\0")
        check(parsed.changed == ["a.txt", "new.txt", "b c.txt"] && parsed.ignored == ["dist/"],
              "status: a rename's origin skipped, spaces kept, .context and .DS_Store left out")
        let sub = iTermRoomFactory.archiveRisks(statusZ: "!! docs/.context/\0!! .context-notes\0", context: "docs/.context")
        check(sub.ignored == [".context-notes"], "a subfolder room's own .context is left out, and only it")

        // Archiving only ever removes a folder inside the rooms folder:
        // rooms.json can be edited, and a room's folder can be a link.
        let outside = temp.appendingPathComponent("not a room", isDirectory: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: outside.appendingPathComponent("keep.txt"))
        let forged = { (path: String, kind: iTermRoom.Kind) in
            iTermRoom(id: UUID().uuidString, title: "Forged", template: "Blank", resultFile: nil, kind: kind,
                      path: path, workPath: path, sourcePath: path, repositoryPath: repo.path,
                      branch: nil, base: nil, projectTitle: "X", createdAt: Date())
        }
        let link = roomsRoot.appendingPathComponent("notes/linked", isDirectory: true)
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        for (path, label) in [(outside.path, "a folder outside"),
                              (roomsRoot.path + "/notes/../../../not a room", "a path that climbs out"),
                              (link.path, "a link inside pointing out"),
                              (roomsRoot.path, "the rooms folder itself")] {
            var refused = false
            do {
                _ = try factory.archive(forged(path, .clone), archiveRoot: archive, force: true)
            } catch iTermRoomFailure.unavailable {
                refused = true
            }
            check(refused, "\(label) is not archived")
        }
        check((try? String(contentsOf: outside.appendingPathComponent("keep.txt"), encoding: .utf8)) == "mine", "and what it pointed at is untouched")
        check(factory.isInsideRoomsRoot(roomsRoot.path + "/notes/research-race-2"), "a room's own folder is inside")
    }

    static func throwsUnavailable(_ body: () throws -> Void) -> Bool {
        do {
            try body()
            return false
        } catch iTermRoomFailure.unavailable {
            return true
        } catch {
            return false
        }
    }
}
