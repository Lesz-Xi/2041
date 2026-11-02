// Real command-process -> shared ArtifactStore -> persisted index/live generation. Private fixtures only.
import Foundation
import CryptoKit
import Darwin

@main
struct ArtifactImportTests {
    struct Destination: Decodable { let reference: String?; let expectedStore: String?; let requestedFolderID: UUID? }
    struct Item: Decodable {
        let source: String; let status: String
        let artifactID: UUID?; let parentID: UUID?; let name: String?; let sha256: String?; let reason: String?
    }
    struct Receipt: Decodable {
        let schemaVersion: Int; let ok: Bool; let collisionPolicy: String; let atomicity: String
        let destination: Destination; let results: [Item]; let error: String?
    }
    struct Index: Decodable { let entries: [ArtifactEntry]; let liveFolderIDs: [UUID]? }
    struct State: Equatable { let entries: [ArtifactEntry]; let pointer: String; let objects: Set<String> }
    static var checks = 0, failures = 0
    static func check(_ value: @autoclosure () throws -> Bool, _ label: String) {
        checks += 1
        do { if try value() { print("ok - \(label)") } else { failures += 1; print("FAIL - \(label)") } }
        catch { failures += 1; print("FAIL - \(label): \(error)") }
    }
    static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func main() throws {
        let fm = FileManager.default
        let args = CommandLine.arguments
        guard args.count == 3 else { throw ArtifactStoreError(message: "Pass command binary and repository root.") }
        let executable = URL(fileURLWithPath: args[1]), repo = URL(fileURLWithPath: args[2])
        let temporary = ProcessInfo.processInfo.environment["ARTIFACT_TEST_TEMP_ROOT"].map { URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
        let root = temporary.resolvingSymlinksInPath().appendingPathComponent("import fixture \(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? ArtifactMaterializer.removeOwnedTree(root) }
        let workspace = root.appendingPathComponent("project with spaces"), base = root.appendingPathComponent("storage with spaces")
        let sourceRoot = root.appendingPathComponent("learning kit with spaces"), other = root.appendingPathComponent("other workspace")
        for directory in [workspace, sourceRoot, other] { try fm.createDirectory(at: directory, withIntermediateDirectories: false) }
        let store = try ArtifactStore(workspace: workspace, base: base)
        let folder = try store.createFolder(name: "Critical Thinking 2041", parent: nil, favorite: false)
        let reference = try store.liveFolderURL(for: folder.id)
        let unrelatedSource = sourceRoot.appendingPathComponent("unrelated.txt")
        try Data("untouched".utf8).write(to: unrelatedSource)
        let unrelated = try store.importFiles([unrelatedSource], parent: nil)[0]
        let unrelatedPayload = try store.fileURL(for: unrelated.id)
        let names = ["README.md", "curriculum.md", "workbook.md", "notebook.md", "first-decision.md", "reviews.md"]
        let sources = names.map { sourceRoot.appendingPathComponent($0) }
        let links = names.map { "[\($0)](\($0)#section)" }.joined(separator: "\n")
        for source in sources { try Data("# Section\n\n\(links)\n".utf8).write(to: source) }
        let originalHashes = try sources.map { hash(try Data(contentsOf: $0)) }
        func arguments(_ paths: [String], ref: String? = nil, work: URL? = nil) -> [String] {
            ["--workspace", (work ?? workspace).path, "--destination", ref ?? reference.path, "--storage-base", base.path, "--"] + paths
        }
        func invoke(_ arguments: [String], wrapper: Bool = false) throws -> (Int32, Receipt) {
            let process = Process(), out = Pipe()
            process.executableURL = wrapper ? URL(fileURLWithPath: "/bin/bash") : executable
            process.arguments = wrapper ? [repo.appendingPathComponent("tools/artifacts-import").path] + arguments : arguments
            process.currentDirectoryURL = root
            process.standardOutput = out
            try process.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, try JSONDecoder().decode(Receipt.self, from: data))
        }
        func state() throws -> State {
            State(entries: try store.allEntries(), pointer: try fm.destinationOfSymbolicLink(atPath: store.root.appendingPathComponent("live-folders/current").path),
                  objects: Set(try fm.contentsOfDirectory(atPath: store.root.appendingPathComponent("objects").path)))
        }
        func rejected(_ paths: [String], _ label: String, ref: String? = nil, work: URL? = nil, reason: String? = nil) throws {
            let before = try state()
            let (status, receipt) = try invoke(arguments(paths, ref: ref, work: work))
            check(status != 0 && !receipt.ok, "\(label): nonzero exit and failed receipt")
            check(receipt.results.map(\.source) == paths && receipt.results.allSatisfy { $0.status == "failed" && $0.artifactID == nil && $0.reason?.contains("No file in this batch was committed") == true }, "\(label): every input accounted for, no claimed partial success")
            if let reason { check(receipt.error?.contains(reason) == true, "\(label): actionable cause") }
            check(try state() == before, "\(label): canonical entries, object set and generation unchanged")
        }
        let oldGeneration = try state().pointer
        // The successful six-file import exercises the public shell launcher from a different cwd.
        let (status, receipt) = try invoke(arguments(sources.map(\.path)), wrapper: true)
        check(status == 0 && receipt.ok && receipt.schemaVersion == 1, "launcher imports the six-file kit and returns JSON success")
        check(receipt.collisionPolicy == "reject-batch" && receipt.atomicity == "all-or-nothing-batch", "receipt declares collision and transaction contracts")
        check(receipt.destination.reference == reference.path && receipt.destination.expectedStore == store.root.path && receipt.destination.requestedFolderID == folder.id, "receipt binds copied reference to explicit workspace/store/folder")
        check(receipt.results.count == 6 && receipt.results.allSatisfy { $0.status == "imported" && $0.parentID == folder.id && $0.artifactID != nil }, "all six receipts identify canonical parent and artifact IDs")
        check(receipt.results.map(\.source) == sources.map(\.path) && receipt.results.compactMap(\.name) == names, "source ordering, spaces and exact filenames survive")
        let entries = try store.allEntries().filter { $0.parentID == folder.id }
        check(entries.count == 6 && Set(entries.map(\.name)) == Set(names), "canonical membership contains exactly the kit in the selected folder")
        for (index, name) in names.enumerated() {
            check(try hash(Data(contentsOf: reference.appendingPathComponent(name))) == originalHashes[index] && receipt.results[index].sha256 == originalHashes[index], "\(name): snapshot SHA-256 equals source and receipt")
        }
        let index = try JSONDecoder().decode(Index.self, from: ArtifactLiveFolders.currentData(root: store.root))
        check(index.liveFolderIDs == [folder.id] && index.entries.filter { $0.parentID == folder.id }.count == 6, "published generation indexes exact folder identity and all six files")
        check(try state().pointer != oldGeneration, "import atomically switches to a new generation")
        check((try fm.attributesOfItem(atPath: reference.path)[.posixPermissions] as? NSNumber)?.intValue == 0o500, "snapshot directory remains read/search-only")
        check((try fm.attributesOfItem(atPath: reference.appendingPathComponent("README.md").path)[.posixPermissions] as? NSNumber)?.intValue == 0o400, "snapshot files remain read-only")
        var resolved = 0
        for name in names {
            let body = try String(contentsOf: reference.appendingPathComponent(name), encoding: .utf8)
            for target in names where body.contains("](\(target)#section)") {
                if try String(contentsOf: reference.appendingPathComponent(target), encoding: .utf8).hasPrefix("# Section\n") { resolved += 1 }
            }
        }
        check(resolved == 36, "36 fixture relative Markdown links/anchors resolve on disk (not a rendering test)")
        check(try ArtifactStore(workspace: workspace, base: base).allEntries() == store.allEntries(), "separate store reopens complete persisted state")
        try rejected(sources.map(\.path), "duplicate kit", reason: "Name collision")
        let newFile = sourceRoot.appendingPathComponent("new notes.md"); try Data("new".utf8).write(to: newFile)
        try rejected([newFile.path, sources[0].path], "late collision rolls back earlier staged file", reason: "Name collision")
        try rejected([newFile.path, newFile.path], "duplicate name within batch", reason: "Name collision")
        let missing = sourceRoot.appendingPathComponent("missing file.md")
        try rejected([newFile.path, missing.path], "late missing source rolls back earlier staged file", reason: "missing file.md")
        let directory = sourceRoot.appendingPathComponent("nested folder"); try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        try rejected([newFile.path, directory.path], "directory import rejected without flattening", reason: "regular files only")
        let symlink = sourceRoot.appendingPathComponent("linked.md"); try fm.createSymbolicLink(at: symlink, withDestinationURL: newFile)
        try rejected([newFile.path, symlink.path], "source symlink rejected", reason: "Links are not imported")
        let fifo = sourceRoot.appendingPathComponent("pipe"); guard mkfifo(fifo.path, 0o600) == 0 else { throw ArtifactStoreError(message: "Could not create FIFO fixture") }
        try rejected([fifo.path], "FIFO rejected without blocking", reason: "regular files only")
        for path in ["relative.md", "https://example.invalid/file.md", sourceRoot.path + "/../new notes.md", sourceRoot.path + "/bad\nname.md"] {
            try rejected([path], "unsafe/non-local source path", reason: "absolute local paths")
        }
        let normalized = sourceRoot.appendingPathComponent("needs trimming.md "); try Data("not silently renamed".utf8).write(to: normalized)
        try rejected([normalized.path], "filename normalization rejected", reason: "Filename would be normalized")
        try rejected([newFile.path], "foreign workspace reference", work: other, reason: "explicitly selected workspace")
        check(!fm.fileExists(atPath: try ArtifactStore(workspace: other, base: base).root.path), "invalid destination does not create another workspace store")
        for ref in ["/unrelated/folders/\(folder.id)", reference.path + "/README.md", reference.path + "/../\(folder.id)", reference.path.replacingOccurrences(of: "current", with: oldGeneration), reference.deletingLastPathComponent().appendingPathComponent(UUID().uuidString).path] {
            try rejected([newFile.path], "invalid/frozen/stale destination", ref: ref)
        }
        let uncopied = try store.createFolder(name: "Uncopied", parent: nil, favorite: false)
        try rejected([newFile.path], "unregistered handle rejected", ref: ArtifactLiveFolders.publicURL(root: store.root, id: uncopied.id).path, reason: "Copy its path")
        let removal = try store.remove([folder.id])
        try rejected([newFile.path], "deleted folder reference", reason: "no longer available")
        try store.restore(removal)
        try store.rename(folder.id, to: "Renamed folder")
        let (renamedStatus, renamedReceipt) = try invoke(arguments([newFile.path], ref: reference.path + "/"))
        check(renamedStatus == 0 && renamedReceipt.results.first?.parentID == folder.id, "original copied handle works after many generations, removal/Undo and folder rename")
        // A separate directory prevents this fixture from replacing README.md on case-insensitive APFS.
        let caseDirectory = sourceRoot.appendingPathComponent("case fixture")
        try fm.createDirectory(at: caseDirectory, withIntermediateDirectories: false)
        let caseSource = caseDirectory.appendingPathComponent("readme.MD"); try Data("case collision".utf8).write(to: caseSource)
        try rejected([caseSource.path], "case-insensitive collision", reason: "Name collision")
        let foreignCurrent = store.root.appendingPathComponent("live-folders/current")
        let savedPointer = try fm.destinationOfSymbolicLink(atPath: foreignCurrent.path)
        try fm.removeItem(at: foreignCurrent); try fm.createSymbolicLink(at: foreignCurrent, withDestinationURL: other)
        let (foreignStatus, foreignReceipt) = try invoke(arguments([caseSource.path]))
        check(foreignStatus != 0 && !foreignReceipt.ok && foreignReceipt.error?.contains("managed generations") == true, "foreign current symlink fails closed")
        check(try fm.contentsOfDirectory(atPath: other.path).isEmpty, "foreign current target receives no writes")
        try fm.removeItem(at: foreignCurrent); try fm.createSymbolicLink(atPath: foreignCurrent.path, withDestinationPath: savedPointer)
        // A publication failure after payload staging must not leave unindexed objects or change the pointer.
        let savedPayload = try store.fileURL(for: entries[0].id)
        let payloadBytes = try Data(contentsOf: savedPayload)
        let heldPayload = savedPayload.deletingLastPathComponent().appendingPathComponent("held-payload")
        try fm.moveItem(at: savedPayload, to: heldPayload)
        let publishSource = sourceRoot.appendingPathComponent("publish failure.md"); try Data("staged".utf8).write(to: publishSource)
        try rejected([publishSource.path], "snapshot preparation failure rolls back", reason: "file")
        try fm.moveItem(at: heldPayload, to: savedPayload)
        check(try Data(contentsOf: savedPayload) == payloadBytes, "publication failure preserves original managed payload")
        // Two real command processes race on one filename: the shared transaction lease must admit only one.
        let concurrent = sourceRoot.appendingPathComponent("concurrent.md"); try Data("one winner".utf8).write(to: concurrent)
        let beforeConcurrent = try store.allEntries()
        let racers = try (0..<2).map { _ -> (Process, Pipe) in
            let process = Process(), output = Pipe()
            process.executableURL = executable; process.arguments = arguments([concurrent.path])
            process.standardOutput = output
            try process.run()
            return (process, output)
        }
        let raceResults = try racers.map { process, output -> (Int32, Receipt) in
            let data = output.fileHandleForReading.readDataToEndOfFile(); process.waitUntilExit()
            return (process.terminationStatus, try JSONDecoder().decode(Receipt.self, from: data))
        }
        check(raceResults.filter { $0.0 == 0 && $0.1.ok }.count == 1 && raceResults.filter { $0.0 == 1 && !$0.1.ok }.count == 1, "concurrent processes return one success and one collision failure")
        check(try store.allEntries().count == beforeConcurrent.count + 1 && store.allEntries().filter { $0.name == "concurrent.md" && $0.parentID == folder.id }.count == 1, "concurrent import commits once without losing other entries")
        // Native Import keeps its historical explicit suffix policy; automation does not change it.
        let native = try store.importFiles([sources[0]], parent: folder.id)[0]
        check(native.name == "README (2).md" && native.storedName == "README.md", "native importer retains suffix-on-collision behavior")
        let shellName = sourceRoot.appendingPathComponent("quote ' $(touch SHOULD_NOT_EXIST).md")
        try Data("literal argv".utf8).write(to: shellName)
        let (shellStatus, shellReceipt) = try invoke(arguments([shellName.path]))
        check(shellStatus == 0 && shellReceipt.results.first?.name == shellName.lastPathComponent && !fm.fileExists(atPath: root.appendingPathComponent("SHOULD_NOT_EXIST").path), "shell metacharacters are literal path bytes, never executed")
        check(try sources.map { hash(try Data(contentsOf: $0)) } == originalHashes, "all source files remain unchanged")
        check(try store.allEntries().first { $0.id == unrelated.id } == unrelated && Data(contentsOf: unrelatedPayload) == Data("untouched".utf8), "unrelated artifact metadata and bytes remain unchanged")
        let (usageStatus, usageReceipt) = try invoke(["--workspace", workspace.path, "--bogus", "x", "--", newFile.path])
        check(usageStatus == 2 && !usageReceipt.ok && usageReceipt.results.count == 1, "usage failures return JSON with nonzero exit and per-input result")
        check(try ArtifactStore(workspace: workspace, base: base).allEntries() == store.allEntries(), "final committed store persists after command processes exit")
        print("\(checks) import checks, \(failures) failures")
        // exit does not unwind Swift defers. Retire our own read-only fixture via the canonical scratch cleanup.
        try? ArtifactMaterializer.removeOwnedTree(root)
        exit(failures == 0 ? 0 : 1)
    }
}
