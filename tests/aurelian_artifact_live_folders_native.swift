// Synthetic stores only. No user documents, compilation, app launch, network or system clipboard.
import Foundation
import Darwin

@main
struct ArtifactLiveFolderTests {
    static var checks = 0, failures = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func rejects(_ label: String, _ body: () throws -> Void) {
        checks += 1
        do { try body(); failures += 1; print("FAIL - \(label): accepted") } catch { print("ok - \(label)") }
    }
    struct Index: Codable { let version: Int; let entries: [ArtifactEntry]; var liveFolderIDs: [UUID]? }
    static func main() throws {
        let fm = FileManager.default
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("2041-live-folders-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let work = root.appendingPathComponent("work"), otherWork = root.appendingPathComponent("other-work")
        for dir in [work, otherWork] { try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        let base = root.appendingPathComponent("support"), store = try ArtifactStore(workspace: work, base: base)
        let folder = try store.createFolder(name: "Manuscript", parent: nil, favorite: false)
        let nested = try store.createFolder(name: "Sections", parent: folder.id, favorite: false)
        _ = try store.createFolder(name: "empty", parent: nested.id, favorite: false)
        let other = try store.createFolder(name: "Other", parent: nil, favorite: false)
        let source = work.appendingPathComponent("note.txt"), bytes = Data("Managed bytes, not a linked original.\n".utf8)
        try bytes.write(to: source)
        let note = try store.importFiles([source], parent: nested.id)[0], payload = try store.fileURL(for: note.id)
        let tex = work.appendingPathComponent("main.tex"), bib = work.appendingPathComponent("references.bib")
        try Data("\\documentclass{article}\n\\addbibresource{references.bib}".utf8).write(to: tex)
        try Data("@book{fixture,title={Fixture}}".utf8).write(to: bib)
        let paper = try store.importFiles([tex, bib], parent: folder.id)
        try store.setCompanions(for: paper[0].id, ids: [paper[1].id], replacing: [])
        let indexURL = store.root.appendingPathComponent("manifest.json")
        check(try JSONDecoder().decode(Index.self, from: Data(contentsOf: indexURL)).version == 2, "ordinary source-set workspace remains format 2 before a live handle is requested")
        let live = try store.liveFolderURL(for: folder.id)
        let originalPath = live.path, firstPhysical = live.resolvingSymlinksInPath()
        let nestedNote = live.appendingPathComponent("Sections/note.txt")
        check(live.path.contains("/current/folders/\(folder.id.uuidString)"), "copied path is the stable current handle, never a frozen generation path")
        check(try Data(contentsOf: nestedNote) == bytes, "live handle opens real descendant file contents")
        check(fm.fileExists(atPath: live.appendingPathComponent("Sections/empty").path), "nested empty directories are represented")
        check(try Set(fm.contentsOfDirectory(atPath: live.path)) == ["Sections", "main.tex", "references.bib"], "folder view contains its members, not the object store or manifest")
        check(try JSONDecoder().decode(Index.self, from: Data(contentsOf: indexURL)).version == 3, "first live handle enables a version-3 marker which older binaries refuse")
        check(try Data(contentsOf: payload) == bytes && store.fileURL(for: note.id) == payload, "live view preserves managed source paths and bytes")
        let physicalNote = nestedNote.resolvingSymlinksInPath()
        var originalInfo = stat(), liveInfo = stat()
        _ = lstat(payload.path, &originalInfo); _ = lstat(physicalNote.path, &liveInfo)
        check(originalInfo.st_ino != liveInfo.st_ino, "view files are independent copies, never hard links to canonical payloads")
        check(liveInfo.st_mode & 0o777 == 0o400, "view files are owner-read-only")
        check((try fm.attributesOfItem(atPath: firstPhysical.path)[.posixPermissions] as? NSNumber)?.intValue == 0o500, "view directories are owner-read-and-search only")
        try Data("Edited original, intentionally not imported".utf8).write(to: source)
        check(try Data(contentsOf: nestedNote) == bytes, "external original edits do not silently change managed artifacts or live views")
        try store.rename(note.id, to: "observations.txt")
        check(live.path == originalPath && live.resolvingSymlinksInPath() != firstPhysical, "one unchanged live path advances to a new physical generation")
        check(try !fm.fileExists(atPath: nestedNote.path) && Data(contentsOf: live.appendingPathComponent("Sections/observations.txt")) == bytes, "artifact rename updates view filenames without stale duplicates")
        check(try store.fileURL(for: note.id) == payload && Data(contentsOf: payload) == bytes, "rename still preserves canonical file references")
        let addition = work.appendingPathComponent("追加.txt"); try Data("second".utf8).write(to: addition)
        let added = try store.importFiles([addition], parent: folder.id)[0]
        check(try Data(contentsOf: live.appendingPathComponent(added.name)) == Data("second".utf8), "later imports appear through the already-copied path, including Unicode names")
        try store.move([note.id], to: other.id)
        check(!fm.fileExists(atPath: live.appendingPathComponent("Sections/observations.txt").path), "moving a file out removes it from the existing view")
        let otherLive = try store.liveFolderURL(for: other.id)
        check(try Data(contentsOf: otherLive.appendingPathComponent("observations.txt")) == bytes, "a second requested folder has its own synchronized view")
        try store.move([note.id], to: folder.id)
        check(try Data(contentsOf: live.appendingPathComponent("observations.txt")) == bytes && fm.contentsOfDirectory(atPath: otherLive.path).isEmpty, "move commits both source and destination views together")
        try store.rename(folder.id, to: "Research renamed")
        try store.move([folder.id], to: other.id)
        check(try store.liveFolderURL(for: folder.id).path == originalPath, "renaming and moving a folder does not invalidate its own copied handle")
        check(try Data(contentsOf: otherLive.appendingPathComponent("Research renamed/observations.txt")) == bytes, "parent view uses the current logical folder name and hierarchy")
        try store.move([folder.id], to: nil)
        let nestedLive = try store.liveFolderURL(for: nested.id)
        let nestedBatch = try store.remove([nested.id])
        check(!fm.fileExists(atPath: nestedLive.path) && !fm.fileExists(atPath: live.appendingPathComponent("Sections").path), "removing a folder removes it from both live handles and ancestor views")
        try store.restore(nestedBatch)
        check(fm.fileExists(atPath: nestedLive.appendingPathComponent("empty").path), "Undo restores a removed folder at the same live handle")
        let batch = try store.remove([folder.id])
        check(!fm.fileExists(atPath: live.path), "removed root folder does not continue exposing stale live contents")
        check(try Data(contentsOf: payload) == bytes, "removal retains canonical payloads for existing file references and Undo")
        try store.restore(batch)
        check(try Data(contentsOf: live.appendingPathComponent("observations.txt")) == bytes, "Undo restores the same copied root path and current contents")
        let reopened = try ArtifactStore(workspace: work, base: base)
        let reopenedFile = work.appendingPathComponent("after-reopen.txt"); try Data("reopened".utf8).write(to: reopenedFile)
        _ = try reopened.importFiles([reopenedFile], parent: folder.id)
        check(try Data(contentsOf: live.appendingPathComponent("after-reopen.txt")) == Data("reopened".utf8), "requested live folders persist across store instances without a watcher or refresh click")
        check(try reopened.sourceSet(for: paper[0].id).urls?.count == 2, "version 3 preserves explicit source-set references")
        try reopened.setCompanions(for: paper[0].id, ids: [], replacing: [paper[1].id])
        check(try JSONDecoder().decode(Index.self, from: Data(contentsOf: indexURL)).version == 3, "clearing companions cannot downgrade or silently disable live tracking")
        rejects("logical folder prompt reference stays separate from Copy path") { _ = try store.referenceURLs(for: [folder.id]) }
        let foreign = try ArtifactStore(workspace: otherWork, base: base)
        rejects("foreign workspace cannot create a handle for another workspace identity") { _ = try foreign.liveFolderURL(for: folder.id) }
        rejects("file identity cannot be used as a live folder") { _ = try store.liveFolderURL(for: note.id) }

        // A bad source must fail before either index or live views change, including import rollback.
        let current = store.root.appendingPathComponent("live-folders/current")
        let beforeTarget = try fm.destinationOfSymbolicLink(atPath: current.path), beforeEntries = try store.allEntries()
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: payload.path)
        try Data(repeating: 0x58, count: bytes.count).write(to: payload)
        rejects("digest mismatch rejects rename before publication") { try store.rename(note.id, to: "not-committed.txt") }
        check(try store.allEntries().first(where: { $0.id == note.id })?.name == "observations.txt", "failed generation leaves authoritative names unchanged")
        check(try fm.destinationOfSymbolicLink(atPath: current.path) == beforeTarget && Data(contentsOf: live.appendingPathComponent("observations.txt")) == bytes, "failed generation leaves the prior live contents and pointer intact")
        let objects = store.root.appendingPathComponent("objects"), oldObjects = try Set(fm.contentsOfDirectory(atPath: objects.path))
        let failedImport = work.appendingPathComponent("failed-import.txt"); try Data("intact original".utf8).write(to: failedImport)
        rejects("import fails transactionally when a requested view cannot be prepared") { _ = try store.importFiles([failedImport], parent: folder.id) }
        check(try store.allEntries().map(\.id) == beforeEntries.map(\.id) && Set(fm.contentsOfDirectory(atPath: objects.path)) == oldObjects, "failed import rolls back only its new payload, not committed state")
        check(try Data(contentsOf: failedImport) == Data("intact original".utf8), "failed generation never modifies an imported original")
        try bytes.write(to: payload); try fm.setAttributes([.posixPermissions: 0o400], ofItemAtPath: payload.path)
        _ = try store.liveFolderURL(for: folder.id)
        let generations = store.root.appendingPathComponent("live-folders/generations")
        check(try fm.contentsOfDirectory(atPath: generations.path).count == 2, "successful updates retain only current and prior generations")

        // Preparation is invisible, and a changed pointer cannot be overwritten by a stale preparation.
        let raw = try ArtifactLiveFolders.currentData(root: store.root)
        let staged = try ArtifactLiveFolders.prepare(root: store.root, data: raw, plans: [])
        check(try ArtifactLiveFolders.currentData(root: store.root) == raw && fm.fileExists(atPath: live.appendingPathComponent("observations.txt").path), "unpublished preparation does not change metadata or exposed folder contents")
        let originalTarget = try fm.destinationOfSymbolicLink(atPath: current.path)
        try fm.removeItem(at: current)
        try fm.createSymbolicLink(atPath: current.path, withDestinationPath: "generations/\(UUID().uuidString)")
        rejects("stale preparation refuses to clobber a changed generation pointer") { try staged.publish() }
        try fm.removeItem(at: current); try fm.createSymbolicLink(atPath: current.path, withDestinationPath: originalTarget)
        staged.discard()
        check(try ArtifactLiveFolders.currentData(root: store.root) == raw, "discarding a stale preparation preserves restored committed state")
        try fm.removeItem(at: current); try fm.createSymbolicLink(atPath: current.path, withDestinationPath: "../../work")
        rejects("out-of-store current-pointer target is rejected") { _ = try store.allEntries() }
        try fm.removeItem(at: current); try fm.createSymbolicLink(atPath: current.path, withDestinationPath: originalTarget)
        let generationManifest = store.root.appendingPathComponent("live-folders/\(originalTarget)/manifest.json")
        var invalid = try JSONDecoder().decode(Index.self, from: raw); invalid.liveFolderIDs = [note.id]
        try JSONEncoder().encode(invalid).write(to: generationManifest)
        rejects("generation cannot associate a live handle with a file identity") { _ = try store.allEntries() }
        try raw.write(to: generationManifest)
        let marker = try Data(contentsOf: indexURL); try fm.removeItem(at: indexURL)
        rejects("missing version-3 marker fails closed rather than creating an empty index") { _ = try store.createFolder(name: "must-not-reset", parent: nil, favorite: false) }
        try marker.write(to: indexURL)
        check(try store.allEntries().count == beforeEntries.count, "marker recovery retains all prior artifact identities")

        // The kernel directory lease spans canonical publication and notifications, then releases.
        var leaseHeldDuringCommit = false
        let observer = NotificationCenter.default.addObserver(forName: ArtifactStore.didChange, object: nil, queue: nil) { note in
            guard note.object as? String == store.root.path else { return }
            let fd = open(store.root.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard fd >= 0 else { return }; defer { close(fd) }
            let result = flock(fd, LOCK_EX | LOCK_NB)
            leaseHeldDuringCommit = result != 0 && errno == EWOULDBLOCK
            if result == 0 { _ = flock(fd, LOCK_UN) }
        }
        try store.rename(folder.id, to: "Lock checked")
        NotificationCenter.default.removeObserver(observer)
        check(leaseHeldDuringCommit, "workspace advisory lock is held through durable publication and its notification")
        let fd = open(store.root.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        check(fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0, "workspace advisory lock releases after the transaction")
        if fd >= 0 { _ = flock(fd, LOCK_UN); close(fd) }

        // Direct materializer boundary fixtures: no traversal, name ambiguity, links or unbounded copying.
        let fixture = ArtifactTreeFile(path: "safe.txt", source: payload, digest: note.digest!, byteCount: note.byteCount)
        for path in ["../escape", "/absolute", "a//b", "a/./b", "a/../b", "bad\nname", String(repeating: "d/", count: 33)+"f"] {
            rejects("materializer rejects unsafe relative path \(path.debugDescription)") { try ArtifactMaterializer.validatePath(path) }
        }
        rejects("materializer rejects case-folded filename collisions") {
            try ArtifactMaterializer.validate(.init(name: "fixture", directories: [], files: [fixture, .init(path: "SAFE.TXT", source: payload, digest: note.digest!, byteCount: note.byteCount)]))
        }
        rejects("materializer requires every nested parent directory") {
            try ArtifactMaterializer.validate(.init(name: "fixture", directories: [], files: [.init(path: "missing/file", source: payload, digest: note.digest!, byteCount: note.byteCount)]))
        }
        rejects("oversized metadata is rejected without reading or allocating the claimed payload") {
            try ArtifactMaterializer.validate(.init(name: "fixture", directories: [], files: [.init(path: "huge", source: payload, digest: note.digest!, byteCount: ArtifactMaterializer.maximumBytes+1)]))
        }
        rejects("more than 64 live views fail before preparation") {
            _ = try ArtifactLiveFolders.prepare(root: store.root, data: raw, plans: (0..<65).map { _ in (UUID(), .init(name: "empty", directories: [], files: [])) })
        }
        let link = root.appendingPathComponent("source-link")
        try fm.createSymbolicLink(at: link, withDestinationURL: payload)
        let destination = root.appendingPathComponent("link-test")
        rejects("materializer never follows a source leaf symlink") {
            try ArtifactMaterializer.materialize(.init(name: "fixture", directories: [], files: [.init(path: "file", source: link, digest: note.digest!, byteCount: note.byteCount)]), at: destination)
        }
        check(try !fm.fileExists(atPath: destination.path) && Data(contentsOf: payload) == bytes, "failed linked-source copy removes its scratch tree and preserves source bytes")
        let scratch = root.appendingPathComponent("cleanup-test"), outside = root.appendingPathComponent("outside")
        for dir in [scratch, outside] { try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        let sentinel = outside.appendingPathComponent("keep"); try bytes.write(to: sentinel)
        try fm.createSymbolicLink(at: scratch.appendingPathComponent("outside-link"), withDestinationURL: outside)
        try ArtifactMaterializer.removeOwnedTree(scratch)
        check(try Data(contentsOf: sentinel) == bytes && (fm.attributesOfItem(atPath: outside.path)[.posixPermissions] as? NSNumber)?.intValue == 0o700, "scratch cleanup never follows a directory symlink or changes its target permissions")
        print("\(checks) live-folder checks, \(failures) failures")
        struct Failed: Error {}
        if failures != 0 { throw Failed() }
    }
}
