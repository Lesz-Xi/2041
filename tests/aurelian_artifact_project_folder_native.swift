// Two process fixture, not two model/harness seats. No real project, app or mailbox is touched.
import Foundation
import Darwin

@main struct ProjectFolderTests {
    static var checks = 0, failures = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func rejects(_ label: String, _ operation: () throws -> Void) {
        checks += 1
        do { try operation(); failures += 1; print("FAIL - \(label): accepted") }
        catch { print("ok - \(label)") }
    }
    static func main() throws {
        let args = CommandLine.arguments
        if args.count == 6 && args[1] == "post" {
            let store = try ArtifactProjectFolderBindings(workspace: URL(fileURLWithPath: args[2]), registryBase: URL(fileURLWithPath: args[3]))
            guard let binding = try store.current() else { exit(2) }
            let result = try store.access.create(.init(name: args[4], kind: .markdown, content: args[5]), binding: binding)
            print(result.digest); return
        }
        setbuf(stdout, nil)
        let fm = FileManager.default
        let temp = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temp.resolvingSymlinksInPath().appendingPathComponent("project folder tests \(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let project = root.appendingPathComponent("project with spaces"), registry = root.appendingPathComponent("link registry")
        let outside = root.appendingPathComponent("outside"), other = root.appendingPathComponent("other project")
        for dir in [project, outside, other] { try fm.createDirectory(at: dir, withIntermediateDirectories: false) }
        let store = try ArtifactProjectFolderBindings(workspace: project, registryBase: registry)
        check(try store.current() == nil && !fm.fileExists(atPath: registry.path), "read-only opening creates no registry")
        let binding = try store.setup()
        check(binding.workspace == store.access.workspace.path && binding.mailbox.path == store.access.workspace.appendingPathComponent("Coms").path, "setup retains exact project root and mailbox")
        check(try store.setup() == binding, "repeated setup is idempotent")
        check(try ArtifactProjectFolderBindings(workspace: project, registryBase: registry).current() == binding, "separate store reopens persisted binding")
        check(!fm.fileExists(atPath: binding.mailbox.appendingPathComponent("Coms").path), "setup does not create Coms/Coms")
        check(!fm.fileExists(atPath: project.appendingPathComponent("AGENTS.md").path) && !fm.fileExists(atPath: project.appendingPathComponent("CLAUDE.md").path), "setup does not edit project instructions")
        let reference = try store.access.validatedReference(binding)
        check(reference.contains("Project root: \(store.access.workspace.path)") && reference.contains("Mailbox: \(binding.mailbox.path)") && reference.contains("--root") && reference.contains("wait for instruction"), "copied handoff distinguishes root, mailbox, access and wait")
        let created = try store.access.create(.init(name: "reading notes", kind: .markdown, content: "# Exact\nλ\r\n"), binding: binding)
        check(created.file.name == "reading notes.md" && created.digest == ArtifactFileBytes.digest(Data("# Exact\nλ\r\n".utf8)), "creation preserves UTF-8 content and selected extension")
        check(try store.access.read(created.file, binding: binding, limit: 524_288) == Data("# Exact\nλ\r\n".utf8), "confined preview reads the exact new file")
        let empty = try store.access.create(.init(name: "empty.txt", kind: .text, content: ""), binding: binding)
        check(try store.access.read(empty.file, binding: binding, limit: 512) == Data(), "empty text creation and reads succeed")
        check((try fm.attributesOfItem(atPath: created.url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600, "project file remains owner-writable, not a managed snapshot")
        rejects("existing file is never overwritten") { _ = try store.access.create(.init(name: "reading notes", kind: .markdown, content: "overwrite"), binding: binding) }
        rejects("case-fold collision refused") { _ = try store.access.create(.init(name: "READING NOTES", kind: .markdown, content: "overwrite"), binding: binding) }
        for name in ["../escape", "a/b", "bad\nname", "a:b", "note.txt", " padded", "note."] {
            rejects("unsafe or conflicting filename \(name.debugDescription)") { _ = try ArtifactTextDocument(name: name, kind: .markdown, content: "") }
        }
        rejects("creation byte limit is enforced") { _ = try ArtifactTextDocument(name: "big", kind: .text, content: String(repeating: "λ", count: 262_145)) }
        let capped = try ArtifactTextDocument(name: "boundary", kind: .text, content: String(repeating: "a", count: 524_288))
        check(capped.data.count == 524_288, "512 KiB UTF-8 boundary accepted")
        let link = binding.mailbox.appendingPathComponent("foreign.md")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        let fifo = binding.mailbox.appendingPathComponent("pipe")
        guard mkfifo(fifo.path, 0o600) == 0 else { exit(3) }
        let listing = try store.access.listing(binding)
        check(listing.files.count == 2 && listing.omitted == 2 && !listing.truncated, "listing omits links and special files explicitly")
        rejects("source leaf replacement rejected before reading") {
            try fm.removeItem(at: created.url); try fm.createSymbolicLink(at: created.url, withDestinationURL: outside)
            _ = try store.access.read(created.file, binding: binding, limit: 512)
        }
        try fm.removeItem(at: created.url)
        rejects("binding cannot retarget another workspace") { _ = try ArtifactProjectFolderAccess(workspace: other).listing(binding) }
        rejects("mailbox cannot be used as a project root") { _ = try ArtifactProjectFolderAccess(workspace: binding.mailbox) }
        rejects("managed storage cannot become a writable project link") { _ = try ArtifactProjectFolderAccess(workspace: project, managedBase: root) }
        let held = project.appendingPathComponent("held mailbox")
        try fm.moveItem(at: binding.mailbox, to: held)
        try fm.createSymbolicLink(at: binding.mailbox, withDestinationURL: outside)
        rejects("mailbox symlink substitution blocks reads") { _ = try store.access.listing(binding) }
        rejects("mailbox symlink substitution blocks writes") { _ = try store.access.create(.init(name: "escape", kind: .text, content: "no"), binding: binding) }
        check(try fm.contentsOfDirectory(atPath: outside.path).isEmpty, "outside symlink target has no writes")
        try fm.removeItem(at: binding.mailbox)
        rejects("missing mailbox is unavailable, never recreated") { _ = try store.access.validatedReference(binding) }
        check(!fm.fileExists(atPath: binding.mailbox.path), "read/copy does not recreate missing directory")
        try fm.createDirectory(at: binding.mailbox, withIntermediateDirectories: false)
        rejects("same-name replacement directory is not silently adopted") { _ = try store.access.listing(binding) }
        try fm.removeItem(at: binding.mailbox); try fm.moveItem(at: held, to: binding.mailbox)
        // Two independent command processes use the persisted same binding, with native atomic no-replace publication.
        let processes = try ["01-request", "02-reply"].map { name -> Process in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: args[0])
            process.arguments = ["post", project.path, registry.path, name, "# \(name)\nComplete message\n"]
            process.standardOutput = FileHandle.nullDevice
            try process.run(); return process
        }
        for process in processes { process.waitUntilExit() }
        check(processes.allSatisfy { $0.terminationStatus == 0 }, "two independent processes publish complete messages")
        let messages = try store.access.listing(binding).files.filter { $0.name.hasPrefix("0") }
        check(try messages.count == 2 && messages.allSatisfy { try String(decoding: store.access.read($0, binding: binding, limit: 1024), as: UTF8.self).hasSuffix("Complete message\n") }, "reader sees complete request and reply in the same mailbox")
        check(try store.access.listing(binding).files.count == 3, "filesystem enumeration observes external publications without managed import")
        let beforeUnlink = try fm.contentsOfDirectory(atPath: binding.mailbox.path)
        try store.remove(binding)
        check(try store.current() == nil && fm.contentsOfDirectory(atPath: binding.mailbox.path) == beforeUnlink, "removing link leaves all real files intact")
        let rebound = try store.setup()
        check(rebound.id != binding.id && rebound.mailboxIdentity == binding.mailboxIdentity, "explicit relink can adopt the retained exact directory")
        rejects("stale UI cannot remove a newer binding") { try store.remove(binding) }
        let metadata = store.directory.appendingPathComponent("binding.json")
        let saved = try Data(contentsOf: metadata)
        try Data("corrupt".utf8).write(to: metadata)
        rejects("corrupt binding metadata fails closed") { _ = try store.current() }
        rejects("setup cannot overwrite corrupt metadata") { _ = try store.setup() }
        check(try Data(contentsOf: metadata) == Data("corrupt".utf8), "corrupt metadata retained for recovery")
        try saved.write(to: metadata)
        // Exhaustion is visible, never an apparently empty/synchronized folder.
        for i in 0..<1025 { _ = fm.createFile(atPath: binding.mailbox.appendingPathComponent("extra-\(i).txt").path, contents: Data()) }
        check(try store.access.listing(rebound).truncated && store.access.listing(rebound).files.count == 1024, "oversized listing reports its 1024-entry limit")
        print("\(checks) project-folder checks, \(failures) failures")
        try? ArtifactMaterializer.removeOwnedTree(root)
        exit(failures == 0 ? 0 : 1)
    }
}
