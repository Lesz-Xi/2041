// 2041's workspace-local imported files. No execution, cloud upload, or implicit AI admission.
import Foundation
import CryptoKit
import Darwin

struct ArtifactEntry: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var parentID: UUID?
    let isFolder: Bool
    var favorite: Bool
    let added: Date
    let byteCount: Int64
    let digest: String?
    let storedName: String?
    var removal: UUID?
}

struct ArtifactStoreError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// All callers perform I/O on a worker queue. The lock serializes windows in this process;
/// each transaction reloads the manifest, so a second window cannot overwrite a stale snapshot.
final class ArtifactStore {
    static let didChange = Notification.Name("2041.Artifacts.didChange")
    private static let lock = NSRecursiveLock()
    private let fm = FileManager.default
    let root: URL
    private struct Manifest: Codable { let version: Int; let entries: [ArtifactEntry] }
    private let maximumEntries = 10_000

    init(workspace: URL, base: URL? = nil) throws {
        let workspace = workspace.standardizedFileURL.resolvingSymlinksInPath()
        var directory: ObjCBool = false
        guard workspace.isFileURL, fm.fileExists(atPath: workspace.path, isDirectory: &directory), directory.boolValue else {
            throw ArtifactStoreError(message: "Choose an available local workspace first.")
        }
        let support = base ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("2041/Artifacts", isDirectory: true)
        let key = Self.hash(Data(workspace.path.utf8))
        root = support.standardizedFileURL.resolvingSymlinksInPath().appendingPathComponent(key, isDirectory: true)
    }

    private static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private var manifestURL: URL { root.appendingPathComponent("manifest.json") }
    private var objects: URL { root.appendingPathComponent("objects", isDirectory: true) }
    private func fail(_ message: String) -> ArtifactStoreError { ArtifactStoreError(message: message) }

    private func checked(_ url: URL, directory: Bool) throws {
        let attributes = try fm.attributesOfItem(atPath: url.path)
        if directory {
            let owner = (attributes[.ownerAccountID] as? NSNumber)?.uint32Value
            let mode = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0o777
            guard owner == getuid(), mode & 0o077 == 0 else {
                throw fail("Artifact storage must be owned by your account and private (0700). Nothing was changed.")
            }
        }
        guard attributes[.type] as? FileAttributeType == (directory ? .typeDirectory : .typeRegular),
              url.standardizedFileURL == url.resolvingSymlinksInPath().standardizedFileURL else {
            throw fail("Artifact storage contains a link or unexpected file type. Nothing was changed.")
        }
    }

    private func prepare() throws {
        if !fm.fileExists(atPath: root.path) {
            try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try checked(root, directory: true)
        if !fm.fileExists(atPath: objects.path) {
            try fm.createDirectory(at: objects, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        try checked(objects, directory: true)
    }

    private func read() throws -> [ArtifactEntry] {
        guard fm.fileExists(atPath: root.path) else { return [] }
        try checked(root, directory: true)
        guard fm.fileExists(atPath: manifestURL.path) else { return [] }
        try checked(manifestURL, directory: false)
        let size = (try fm.attributesOfItem(atPath: manifestURL.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size <= 8 * 1024 * 1024 else { throw fail("Artifact index is too large to open safely.") }
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        guard manifest.version == 1, manifest.entries.count <= maximumEntries else { throw fail("Unsupported artifact index.") }
        let entries = manifest.entries
        guard Set(entries.map(\.id)).count == entries.count else { throw fail("Duplicate artifact identity in the index.") }
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        for entry in entries {
            _ = try validName(entry.name)
            if entry.isFolder {
                guard entry.digest == nil, entry.storedName == nil else { throw fail("Invalid folder metadata.") }
            } else {
                guard let storedName = entry.storedName, (try? validName(storedName)) == storedName,
                      let digest = entry.digest, digest.count == 64,
                      digest.allSatisfy({ $0.isHexDigit }), !entry.favorite, entry.byteCount >= 0 else {
                    throw fail("Invalid file metadata.")
                }
            }
            var seen: Set<UUID> = [entry.id]
            var parent = entry.parentID
            while let id = parent {
                guard seen.insert(id).inserted, let folder = byID[id], folder.isFolder,
                      entry.removal != nil || folder.removal == nil else { throw fail("Invalid artifact folder hierarchy.") }
                parent = folder.parentID
            }
        }
        let active = entries.filter { $0.removal == nil }
        let siblingKeys = active.map { "\($0.parentID?.uuidString ?? "root")/\($0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")))" }
        guard Set(siblingKeys).count == siblingKeys.count else { throw fail("Conflicting artifact names in the index.") }
        return entries
    }

    private func save(_ entries: [ArtifactEntry]) throws {
        guard entries.count <= maximumEntries else { throw fail("This workspace has reached its artifact limit.") }
        try prepare()
        if fm.fileExists(atPath: manifestURL.path) { try checked(manifestURL, directory: false) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(Manifest(version: 1, entries: entries)).write(to: manifestURL, options: .atomic)
        // The containing directory is private (0700). No fallible operation follows the commit.
        NotificationCenter.default.post(name: Self.didChange, object: root.path)
    }

    private func locked<T>(_ operation: () throws -> T) rethrows -> T {
        Self.lock.lock(); defer { Self.lock.unlock() }
        return try operation()
    }

    func allEntries() throws -> [ArtifactEntry] { try locked { try read().filter { $0.removal == nil } } }

    private func validName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains(":"),
              name.utf8.count <= 240, !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw fail("Use a name without slashes or control characters (up to 240 bytes).")
        }
        return name
    }

    private func validateParent(_ id: UUID?, entries: [ArtifactEntry]) throws {
        if let id, !entries.contains(where: { $0.id == id && $0.isFolder && $0.removal == nil }) {
            throw fail("The destination folder is no longer available.")
        }
    }

    private func nameExists(_ name: String, parent: UUID?, entries: [ArtifactEntry], excluding: UUID? = nil) -> Bool {
        entries.contains { $0.id != excluding && $0.removal == nil && $0.parentID == parent &&
            $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    @discardableResult func createFolder(name: String, parent: UUID?, favorite: Bool) throws -> ArtifactEntry {
        try locked {
            var entries = try read()
            try validateParent(parent, entries: entries)
            let name = try validName(name)
            guard !nameExists(name, parent: parent, entries: entries) else { throw fail("A file or folder with that name already exists.") }
            let entry = ArtifactEntry(id: UUID(), name: name, parentID: parent, isFolder: true,
                                      favorite: favorite, added: Date(), byteCount: 0, digest: nil, storedName: nil)
            entries.append(entry)
            try save(entries)
            return entry
        }
    }

    func rename(_ id: UUID, to name: String) throws {
        try locked {
            var entries = try read()
            guard let index = entries.firstIndex(where: { $0.id == id && $0.removal == nil }) else { throw fail("Artifact not found.") }
            let name = try validName(name)
            guard !nameExists(name, parent: entries[index].parentID, entries: entries, excluding: id) else { throw fail("That name is already in use.") }
            entries[index].name = name
            try save(entries)
        }
    }

    func setFavorite(_ id: UUID, to favorite: Bool) throws {
        try locked {
            var entries = try read()
            guard let index = entries.firstIndex(where: { $0.id == id && $0.isFolder && $0.removal == nil }) else { throw fail("Folder not found.") }
            entries[index].favorite = favorite
            try save(entries)
        }
    }

    func move(_ ids: Set<UUID>, to parent: UUID?) throws {
        try locked {
            var entries = try read()
            try validateParent(parent, entries: entries)
            let moving = entries.filter { ids.contains($0.id) && $0.removal == nil }
            guard moving.count == ids.count else { throw fail("An artifact is no longer available.") }
            var ancestor = parent
            while let id = ancestor {
                guard !ids.contains(id) else { throw fail("A folder cannot be moved inside itself.") }
                ancestor = entries.first { $0.id == id }?.parentID
            }
            var destinations = entries.filter { !ids.contains($0.id) }
            for entry in moving {
                guard !nameExists(entry.name, parent: parent, entries: destinations) else { throw fail("A destination already contains \(entry.name).") }
                var candidate = entry; candidate.parentID = parent
                destinations.append(candidate)
            }
            for index in entries.indices where ids.contains(entries[index].id) { entries[index].parentID = parent }
            try save(entries)
        }
    }

    @discardableResult func remove(_ ids: Set<UUID>) throws -> UUID {
        try locked {
            var entries = try read()
            let batch = UUID()
            var removed = ids
            var changed = true
            while changed {
                let count = removed.count
                for entry in entries where entry.parentID.map({ removed.contains($0) }) == true && entry.removal == nil { removed.insert(entry.id) }
                changed = count != removed.count
            }
            guard !ids.isEmpty, ids.allSatisfy({ id in entries.contains { $0.id == id && $0.removal == nil } }) else { throw fail("Artifact not found.") }
            for index in entries.indices where removed.contains(entries[index].id) && entries[index].removal == nil { entries[index].removal = batch }
            try save(entries) // Payloads are retained; removal never deletes a source file.
            return batch
        }
    }

    func restore(_ batch: UUID) throws {
        try locked {
            var entries = try read()
            let restored = entries.filter { $0.removal == batch }
            guard !restored.isEmpty else { throw fail("Nothing to undo.") }
            for entry in restored {
                guard !nameExists(entry.name, parent: entry.parentID, entries: entries) else { throw fail("Undo would overwrite \(entry.name). Rename the conflicting item first.") }
                if let parent = entry.parentID {
                    guard entries.contains(where: { $0.id == parent && ($0.removal == nil || $0.removal == batch) }) else { throw fail("Restore the parent folder first.") }
                }
            }
            for index in entries.indices where entries[index].removal == batch { entries[index].removal = nil }
            try save(entries)
        }
    }

    @discardableResult func importFiles(_ urls: [URL], parent: UUID?) throws -> [ArtifactEntry] {
        try locked {
            var entries = try read()
            try validateParent(parent, entries: entries)
            guard !urls.isEmpty, urls.count <= 256, entries.count + urls.count <= maximumEntries else { throw fail("Import up to 256 files at once.") }
            try prepare()
            var created: [URL] = []
            var imported: [ArtifactEntry] = []
            do {
                for source in urls {
                    guard source.isFileURL else { throw fail("Only local files can be imported.") }
                    let name = try validName(source.lastPathComponent)
                    var unique = name
                    var suffix = 2
                    while nameExists(unique, parent: parent, entries: entries) {
                        let ext = (name as NSString).pathExtension
                        let stem = (name as NSString).deletingPathExtension
                        unique = try validName("\(stem) (\(suffix))\(ext.isEmpty ? "" : "." + ext)")
                        suffix += 1
                    }
                    let id = UUID()
                    let folder = objects.appendingPathComponent(id.uuidString, isDirectory: true)
                    try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                    created.append(folder)
                    let result = try copyRegularFile(source, to: folder.appendingPathComponent(name))
                    let entry = ArtifactEntry(id: id, name: unique, parentID: parent, isFolder: false, favorite: false,
                                              added: Date(), byteCount: result.bytes, digest: result.digest, storedName: name)
                    entries.append(entry); imported.append(entry)
                }
                try save(entries)
                return imported
            } catch {
                for url in created { try? fm.removeItem(at: url) } // Only newly-created private objects, never imported sources.
                throw error
            }
        }
    }

    private func copyRegularFile(_ source: URL, to destination: URL) throws -> (bytes: Int64, digest: String) {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        // Refuse symlinks, directories, devices and FIFOs before reading. O_NONBLOCK prevents a FIFO open from hanging.
        let input = open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else { throw fail("Cannot read \(source.lastPathComponent). Links are not imported.") }
        defer { close(input) }
        var before = stat()
        guard fstat(input, &before) == 0, (before.st_mode & S_IFMT) == S_IFREG else { throw fail("Import regular files only; create folders inside Artifacts.") }
        let output = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard output >= 0 else { throw fail("Could not create the local artifact copy.") }
        defer { close(output) }
        var hash = SHA256()
        var bytes: Int64 = 0
        var buffer = [UInt8](repeating: 0, count: 1_048_576)
        while true {
            let count = Darwin.read(input, &buffer, buffer.count)
            if count < 0 { if errno == EINTR { continue }; throw fail("File import failed while reading.") }
            if count == 0 { break }
            hash.update(data: Data(buffer.prefix(count)))
            try buffer.withUnsafeBytes { raw in
                var offset = 0
                while offset < count {
                    let written = Darwin.write(output, raw.baseAddress!.advanced(by: offset), count - offset)
                    if written < 0 && errno == EINTR { continue }
                    guard written > 0 else { throw fail("File import failed while writing. Check available disk space.") }
                    offset += written
                }
            }
            bytes += Int64(count)
        }
        var after = stat()
        guard fstat(input, &after) == 0, before.st_size == after.st_size, before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec, bytes == after.st_size,
              fsync(output) == 0, fchmod(output, 0o400) == 0 else { throw fail("The source changed during import, or the copy could not be saved. Retry.") }
        return (bytes, hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    func fileURL(for id: UUID) throws -> URL {
        try locked {
            guard let entry = try read().first(where: { $0.id == id && !$0.isFolder && $0.removal == nil }) else { throw fail("File not found.") }
            try checked(objects, directory: true)
            let folder = objects.appendingPathComponent(entry.id.uuidString, isDirectory: true)
            try checked(folder, directory: true)
            guard let name = entry.storedName else { throw fail("Missing stored filename.") }
            let url = folder.appendingPathComponent(name)
            try checked(url, directory: false)
            return url
        }
    }

    /// Stable managed paths retain the imported name and bytes even when the shelf label changes.
    /// This prepares paths, not model admission. Callers must never infer that a receiver read a file.
    func referenceURLs(for ids: [UUID]) throws -> [URL] {
        try locked {
            guard !ids.isEmpty else { throw fail("Choose files to reference.") }
            return try ids.map { try fileURL(for: $0) }
        }
    }
}
