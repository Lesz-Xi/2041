// Canonical text authoring, isolated stores only.
import Foundation
import Darwin

@main struct TextCreationTests {
    static var checks = 0, failures = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func rejects(_ label: String, _ operation: () throws -> Void) {
        checks += 1
        do { try operation(); failures += 1; print("FAIL - \(label): accepted") } catch { print("ok - \(label)") }
    }
    final class Results {
        private let lock = NSLock()
        private(set) var accepted = 0
        func add() { lock.lock(); accepted += 1; lock.unlock() }
    }
    static func main() throws {
        let fm = FileManager.default
        let root = (ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory).appendingPathComponent("text tests \(UUID())")
        let workspace = root.appendingPathComponent("project"), base = root.appendingPathComponent("support")
        try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let store = try ArtifactStore(workspace: workspace, base: base)
        let top = try store.createText(.init(name: "Root notes", kind: .markdown, content: "# Exact\nλ\r\n"), parent: nil)
        let url = try store.fileURL(for: top.id)
        check(try Data(contentsOf: url) == Data("# Exact\nλ\r\n".utf8) && top.parentID == nil && top.name == "Root notes.md", "root creation keeps exact bytes and filename")
        check(top.digest == ArtifactFileBytes.digest(Data("# Exact\nλ\r\n".utf8)) && top.byteCount == Int64(Data("# Exact\nλ\r\n".utf8).count), "authored digest and byte count agree")
        check((try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o400, "managed authored payload is immutable")
        struct Header: Decodable { let version: Int }
        let index = store.root.appendingPathComponent("manifest.json")
        check(try JSONDecoder().decode(Header.self, from: Data(contentsOf: index)).version == 1, "ordinary creation does not expand the managed schema")
        let folder = try store.createFolder(name: "Coms", parent: nil, favorite: false)
        let nested = try store.createFolder(name: "Nested", parent: folder.id, favorite: false)
        let blank = try store.createText(.init(name: "空白.TXT", kind: .text, content: ""), parent: nested.id)
        check(try Data(contentsOf: store.fileURL(for: blank.id)).isEmpty && blank.parentID == nested.id, "empty Unicode text is created in exact nested parent")
        let handle = try store.liveFolderURL(for: folder.id)
        let oldTarget = try fm.destinationOfSymbolicLink(atPath: store.root.appendingPathComponent("live-folders/current").path)
        let authored = try store.createText(.init(name: "published", kind: .markdown, content: "published"), parent: folder.id)
        check(try String(contentsOf: handle.appendingPathComponent("published.md"), encoding: .utf8) == "published", "text creation publishes requested live read views")
        check(try fm.destinationOfSymbolicLink(atPath: store.root.appendingPathComponent("live-folders/current").path) != oldTarget, "canonical generation advances with authored text")
        check((try fm.attributesOfItem(atPath: handle.appendingPathComponent("published.md").path)[.posixPermissions] as? NSNumber)?.intValue == 0o400, "published read-view file remains protected")
        let committed = try store.allEntries()
        let objects = store.root.appendingPathComponent("objects")
        let beforeObjects = Set(try fm.contentsOfDirectory(atPath: objects.path))
        rejects("managed file collision never overwrites or suffixes") { _ = try store.createText(.init(name: "published.md", kind: .markdown, content: "changed"), parent: folder.id) }
        _ = try store.createFolder(name: "occupied.txt", parent: folder.id, favorite: false)
        rejects("managed folder collision is refused") { _ = try store.createText(.init(name: "OCCUPIED.txt", kind: .text, content: ""), parent: folder.id) }
        rejects("missing managed parent cannot fall back to root") { _ = try store.createText(.init(name: "orphan", kind: .text, content: ""), parent: UUID()) }
        rejects("a file cannot be used as managed parent") { _ = try store.createText(.init(name: "orphan", kind: .text, content: ""), parent: top.id) }
        check(try Set(fm.contentsOfDirectory(atPath: objects.path)) == beforeObjects, "rejections leave no orphan payload directories")
        let removal = try store.remove([folder.id])
        rejects("removed parent rejects an already-open draft") { _ = try store.createText(.init(name: "stale", kind: .text, content: ""), parent: folder.id) }
        try store.restore(removal)
        check(try store.fileURL(for: top.id) == url && Data(contentsOf: url) == Data("# Exact\nλ\r\n".utf8), "authoring and Undo preserve prior exposed payload paths")
        let reopen = try ArtifactStore(workspace: workspace, base: base)
        check(try reopen.allEntries().filter { committed.map(\.id).contains($0.id) }.count == committed.count, "reopened store retains authored identities")
        check(try Data(contentsOf: reopen.fileURL(for: authored.id)) == Data("published".utf8), "reopened authored payload bytes persist")
        let race = Results(), group = DispatchGroup()
        for _ in 0..<2 {
            group.enter(); DispatchQueue.global().async {
                defer { group.leave() }
                do {
                    let peer = try ArtifactStore(workspace: workspace, base: base)
                    _ = try peer.createText(.init(name: "simultaneous", kind: .text, content: "complete"), parent: folder.id)
                    race.add()
                } catch { /* Only one complete no-replace publication may win. */ }
            }
        }
        group.wait()
        check(try race.accepted == 1 && store.allEntries().filter { $0.name == "simultaneous.txt" }.count == 1, "concurrent canonical creates admit exactly one publisher")
        let large = try store.createText(.init(name: "boundary", kind: .text, content: String(repeating: "λ", count: 262_144)), parent: nil)
        check(large.byteCount == 524_288, "512 KiB Unicode content is counted as UTF-8 bytes")
        // Corrupt publication state is rejected without deleting previously committed objects.
        let current = store.root.appendingPathComponent("live-folders/current")
        let target = try fm.destinationOfSymbolicLink(atPath: current.path)
        try fm.removeItem(at: current)
        try fm.createSymbolicLink(atPath: current.path, withDestinationPath: "generations/\(UUID().uuidString)")
        let inventory = Set(try fm.contentsOfDirectory(atPath: objects.path))
        rejects("publication-state failure returns an error instead of claiming creation") { _ = try store.createText(.init(name: "uncommitted", kind: .text, content: "no"), parent: nil) }
        check(try Set(fm.contentsOfDirectory(atPath: objects.path)) == inventory, "failed transaction retains committed payload inventory")
        try fm.removeItem(at: current)
        try fm.createSymbolicLink(atPath: current.path, withDestinationPath: target)
        print("\(checks) managed authoring checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
