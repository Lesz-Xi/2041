// Standalone storage behavior tests. Uses only temporary folders, never real artifacts or preferences.
import Foundation
import Darwin

@main
struct ArtifactStoreTests {
    static var failures = 0
    static var checks = 0
    static func check(_ condition: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do {
            if try condition() { print("ok - \(label)") }
            else { failures += 1; print("FAIL - \(label)") }
        } catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func rejects(_ label: String, _ operation: () throws -> Void) {
        checks += 1
        do { try operation(); failures += 1; print("FAIL - \(label): accepted") }
        catch { print("ok - \(label)") }
    }
    static func main() throws {
        let fm = FileManager.default
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("2041-artifacts-test-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let work = root.appendingPathComponent("workspace")
        let other = root.appendingPathComponent("other")
        let base = root.appendingPathComponent("app-support")
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        try fm.createDirectory(at: other, withIntermediateDirectories: false)
        let source = work.appendingPathComponent("reading notes.md")
        let bytes = Data("# Test\nOriginal source\n".utf8)
        try bytes.write(to: source)
        let store = try ArtifactStore(workspace: work, base: base)
        check(try store.allEntries().isEmpty, "empty workspace starts empty")
        check(!fm.fileExists(atPath: base.path), "opening the shelf does not create storage")
        let folder = try store.createFolder(name: "Research", parent: nil, favorite: true)
        let nested = try store.createFolder(name: "Notes", parent: folder.id, favorite: false)
        check(try store.allEntries().first { $0.id == folder.id }?.favorite == true, "folder favorite persists")
        let imported = try store.importFiles([source], parent: nested.id)[0]
        let payload = try store.fileURL(for: imported.id)
        check(payload.lastPathComponent == source.lastPathComponent, "file URL keeps the real filename and extension")
        check(try Data(contentsOf: payload) == bytes, "managed copy is byte-for-byte equal")
        check(imported.digest?.count == 64 && imported.byteCount == Int64(bytes.count), "import records byte count and SHA-256")
        check((try fm.attributesOfItem(atPath: payload.path)[.posixPermissions] as? NSNumber)?.intValue == 0o400, "managed payload is read only")
        check(try Data(contentsOf: source) == bytes, "import does not change the source")
        try Data("Changed original".utf8).write(to: source)
        check(try Data(contentsOf: payload) == bytes, "later original edits do not change the stored version")
        let second = try store.importFiles([source], parent: nested.id)[0]
        check(second.name == "reading notes (2).md", "duplicate import gets an explicit non-overwriting name")
        check(try Data(contentsOf: payload) == bytes, "duplicate import does not overwrite the first copy")
        rejects("case-insensitive sibling collision is refused") { _ = try store.createFolder(name: "research", parent: nil, favorite: false) }
        for name in ["../escape", "/tmp/x", ".", "..", "", "bad\u{1B}name", "one\ntwo", "a:b"] {
            rejects("unsafe name \(name.debugDescription) is refused") { _ = try store.createFolder(name: name, parent: nil, favorite: false) }
        }
        rejects("missing parent is refused") { _ = try store.createFolder(name: "A", parent: UUID(), favorite: false) }
        rejects("files cannot be favorited") { try store.setFavorite(imported.id, to: true) }
        rejects("self-nesting folder move is refused") { try store.move([folder.id], to: nested.id) }
        check(try store.allEntries().first { $0.id == folder.id }?.parentID == nil, "failed move leaves the hierarchy unchanged")
        try store.rename(imported.id, to: "manuscript.md")
        check(try store.fileURL(for: imported.id) == payload, "rename preserves reference path identity")
        check(try store.referenceURLs(for: [imported.id]) == [payload], "explicit reference is a stable managed file URL")
        rejects("folder is not a file reference") { _ = try store.referenceURLs(for: [folder.id]) }
        try store.move([imported.id], to: folder.id)
        check(try store.allEntries().first { $0.id == imported.id }?.parentID == folder.id, "file moves by identity, not by destructive payload move")
        let anotherWindow = try ArtifactStore(workspace: work, base: base)
        _ = try anotherWindow.createFolder(name: "Other window", parent: nil, favorite: false)
        try store.setFavorite(folder.id, to: false)
        check(try store.allEntries().contains { $0.name == "Other window" }, "transactions reload before write; another window's changes survive")
        check(try ArtifactStore(workspace: other, base: base).allEntries().isEmpty, "workspaces are isolated")
        check(try ArtifactStore(workspace: work, base: base).allEntries() == store.allEntries(), "reopening recovers the persisted index")
        let removal = try store.remove([folder.id])
        check(!(try store.allEntries()).contains { [folder.id,nested.id,imported.id,second.id].contains($0.id) }, "folder removal includes descendants")
        check(fm.fileExists(atPath: payload.path), "removal retains existing draft reference payloads")
        check(try String(contentsOf: source, encoding: .utf8) == "Changed original", "removal leaves original file untouched")
        try store.restore(removal)
        check(try store.allEntries().contains { $0.id == nested.id }, "undo restores descendants")
        check(try store.fileURL(for: imported.id) == payload, "undo preserves payload identity")
        let conflictBatch = try store.remove([folder.id])
        _ = try store.createFolder(name: "Research", parent: nil, favorite: false)
        rejects("undo never overwrites a conflicting name") { try store.restore(conflictBatch) }
        let symlink = work.appendingPathComponent("linked.md")
        try fm.createSymbolicLink(at: symlink, withDestinationURL: source)
        let before = try store.allEntries()
        rejects("symlink import is refused") { _ = try store.importFiles([symlink], parent: nil) }
        rejects("directory import is refused") { _ = try store.importFiles([work], parent: nil) }
        rejects("non-file URL is refused") { _ = try store.importFiles([URL(string: "https://example.invalid/a.md")!], parent: nil) }
        rejects("partially invalid batch rolls back") { _ = try store.importFiles([source, symlink], parent: nil) }
        check(try store.allEntries() == before, "failed batch leaves no visible partial import")
        let fifo = work.appendingPathComponent("pipe")
        check(mkfifo(fifo.path, 0o600) == 0, "FIFO fixture created")
        rejects("FIFO import cannot block the reader") { _ = try store.importFiles([fifo], parent: nil) }
        let large = work.appendingPathComponent("large.bin")
        let largeData = Data(repeating: 0xA5, count: 2_500_123)
        try largeData.write(to: large)
        let blob = try store.importFiles([large], parent: nil)[0]
        check(try Data(contentsOf: store.fileURL(for: blob.id)) == largeData, "streaming import handles multiple chunks and final short write")
        let storage = store.root
        let index = storage.appendingPathComponent("manifest.json")
        let saved = try Data(contentsOf: index)
        try Data("not JSON".utf8).write(to: index)
        rejects("corrupt index fails closed instead of being replaced") { _ = try store.createFolder(name: "Must not overwrite", parent: nil, favorite: false) }
        check(try String(contentsOf: index, encoding: .utf8) == "not JSON", "corrupt index remains available for recovery")
        try saved.write(to: index)
        let hostile = String(decoding: saved, as: UTF8.self).replacingOccurrences(of: "\"name\":\"Research\"", with: "\"name\":\"../escape\"")
        check(hostile != String(decoding: saved, as: UTF8.self), "hostile fixture changed a manifest name")
        try Data(hostile.utf8).write(to: index)
        rejects("hostile manifest names fail validation") { _ = try store.allEntries() }
        try saved.write(to: index)
        try fm.removeItem(at: index)
        try fm.createSymbolicLink(at: index, withDestinationURL: source)
        rejects("manifest symlink cannot write outside the store") { _ = try store.createFolder(name: "No escape", parent: nil, favorite: false) }
        check(try String(contentsOf: source, encoding: .utf8) == "Changed original", "outside target survives attempted manifest write")
        try fm.removeItem(at: index); try saved.write(to: index)
        let objects = storage.appendingPathComponent("objects")
        let heldObjects = storage.appendingPathComponent("held-objects")
        try fm.moveItem(at: objects, to: heldObjects)
        try fm.createSymbolicLink(at: objects, withDestinationURL: other)
        rejects("objects directory symlink is refused") { _ = try store.importFiles([source], parent: nil) }
        check(try fm.contentsOfDirectory(atPath: other.path).isEmpty, "linked destination gets no artifact writes")
        try fm.removeItem(at: objects); try fm.moveItem(at: heldObjects, to: objects)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: storage.path)
        rejects("non-private workspace storage cannot be read") { _ = try store.allEntries() }
        rejects("non-private workspace storage cannot be mutated") { _ = try store.createFolder(name: "Not private", parent: nil, favorite: false) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: storage.path)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: objects.path)
        rejects("non-private object storage cannot accept imports") { _ = try store.importFiles([source], parent: nil) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: objects.path)
        check(try Data(contentsOf: index) == saved, "permission rejection preserves the committed manifest")
        print("\(checks) checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
