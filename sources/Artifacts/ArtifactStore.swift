// 2041's workspace-local imported files. No execution, cloud upload, or implicit AI admission.
import Foundation
import CryptoKit
import Darwin
import PDFKit

/// Stable shelf identity, immutable payload revision. Only the latest revision is indexed;
/// older payloads remain valid for paths already handed out and count toward the storage budget.
struct ArtifactPDFRevision: Codable, Equatable {
    let id: UUID
    let mainID: UUID
    let sourceIDs: [UUID]
    let fingerprint: String
    let pdfDigest: String
    let byteCount: Int64
    let compiledAt: Date
    let warnings: Bool
    let diagnostics: String
}
struct ArtifactSavedPDF {
    let entry: ArtifactEntry
    let revision: ArtifactPDFRevision
    let data: Data
    // Selected-source identity only, not a complete engine/font/cache reproducibility claim.
    let isCurrent: Bool
}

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
    // One-level, explicit associations to existing managed files; never inferred by version/name.
    var companionIDs: [UUID]? = nil
    var generatedPDF: ArtifactPDFRevision? = nil
    var isTeXSource: Bool { !isFolder && (storedName as NSString?)?.pathExtension.lowercased() == "tex" }
}

struct ArtifactSourceSet {
    let main: ArtifactEntry
    let members: [ArtifactEntry]
    let urls: [URL]?
    let bibliography: ArtifactBibliographyCheck
    let issues: [String]
    var summary: String { "\(members.count) \(members.count == 1 ? "file" : "files") · " + (issues.isEmpty ? "Literal bibliography names matched" : "Check sources") }
    var explanation: String {
        ([summary, "This checks literal filenames in the main document only, not TeX expansion, citation keys, conditionals or compilation.",
          "Companions keep their managed paths; they are not physical siblings of the main document.",
          "Selected files:\n" + members.map { ($0.id == main.id ? "Main: " : "Companion: ") + ($0.storedName ?? $0.name) }.joined(separator: "\n"),
          "Declared bibliography names: " + (bibliography.declaredNames.isEmpty ? "none found" : bibliography.declaredNames.joined(separator: ", "))] + issues).joined(separator: "\n\n")
    }
}

/// A small lexical check, not a TeX interpreter. No filesystem resolution or execution occurs here.
struct ArtifactBibliographyCheck {
    let declaredNames: [String]
    let missingNames: [String]
    let issues: [String]

    static func inspect(_ source: String, companionNames: [String], truncated: Bool = false) -> Self {
        let chars = Array(source.prefix(524_288))
        var index = 0, declarations = 0
        var names: [String] = [], issues: [String] = []
        func skipSpace() {
            while index < chars.count {
                if chars[index].isWhitespace { index += 1 }
                else if chars[index] == "%" { while index < chars.count && chars[index] != "\n" { index += 1 } }
                else { break }
            }
        }
        func group(_ open: Character, _ close: Character) -> String? {
            skipSpace()
            guard index < chars.count, chars[index] == open else { return nil }
            index += 1
            var result = "", depth = 1, count = 0
            while index < chars.count && count < 4096 {
                let char = chars[index]; index += 1; count += 1
                if char == "%" { while index < chars.count && chars[index] != "\n" { index += 1 }; continue }
                if char == "\\", index < chars.count {
                    result.append(char); result.append(chars[index]); index += 1; count += 1; continue
                }
                if char == open { depth += 1 }
                if char == close { depth -= 1; if depth == 0 { return result } }
                result.append(char)
            }
            return nil
        }
        while index < chars.count && declarations < 256 && names.count + issues.count < 256 {
            if chars[index] == "%" { while index < chars.count && chars[index] != "\n" { index += 1 }; continue }
            guard chars[index] == "\\" else { index += 1; continue }
            index += 1
            let start = index
            while index < chars.count && chars[index].isLetter { index += 1 }
            let command = String(chars[start..<index])
            if command.isEmpty { if index < chars.count { index += 1 }; continue }
            if command == "verb" {
                if index < chars.count && chars[index] == "*" { index += 1 }
                if index < chars.count {
                    let delimiter = chars[index]; index += 1
                    while index < chars.count && chars[index] != delimiter && chars[index] != "\n" { index += 1 }
                    if index < chars.count { index += 1 }
                }
                continue
            }
            if command == "begin" {
                let saved = index
                if let environment = group("{", "}"), ["verbatim", "verbatim*", "Verbatim", "lstlisting", "minted"].contains(environment) {
                    let end = Array("\\end{\(environment)}")
                    while index < chars.count && !chars[index...].starts(with: end) { index += 1 }
                    if index < chars.count { index += end.count }
                    else { issues.append("Unclosed \(environment) block; dependency inspection is incomplete.") }
                } else { index = saved }
                continue
            }
            guard command == "addbibresource" || command == "bibliography" else { continue }
            declarations += 1; skipSpace()
            if index < chars.count && chars[index] == "[" {
                guard group("[", "]") != nil else { issues.append("Unresolved \\\(command) options."); continue }
                issues.append("\\\(command) options were not evaluated; only its literal filename is checked.")
            }
            guard let argument = group("{", "}") else { issues.append("Unresolved \\\(command) argument."); continue }
            let values = command == "bibliography" ? argument.components(separatedBy: ",") : [argument]
            for value in values {
                guard names.count + issues.count < 256 else { break }
                var name = value.trimmingCharacters(in: .whitespacesAndNewlines)
                while name.hasPrefix("./") { name.removeFirst(2) }
                let literal = !name.isEmpty && name.unicodeScalars.allSatisfy {
                    CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) || "-_. ".unicodeScalars.contains($0)
                }
                guard literal, name != ".", name != ".." else {
                    issues.append("Unresolved bibliography path: \(value.prefix(160)). Macros, URLs and directory layouts are not resolved."); continue
                }
                if command == "bibliography" && !name.lowercased().hasSuffix(".bib") { name += ".bib" }
                if !names.contains(name) { names.append(name) }
            }
        }
        if truncated || source.count > 524_288 { issues.append("Inspection limited to the first 512 KB; later dependencies are unknown.") }
        if declarations == 256 || names.count + issues.count >= 256 { issues.append("Inspection limit reached; remaining dependencies are unknown.") }
        if declarations == 0 { issues.append("No literal external bibliography declaration found. Embedded bibliographies need no .bib; macro-generated dependencies remain unknown.") }
        let missing = names.filter { !companionNames.contains($0) }
        issues += missing.map { "Missing bibliography in the selected source set: \($0). No version was substituted." }
        let counts = Dictionary(grouping: companionNames, by: { $0 }).mapValues(\.count)
        issues += names.filter { (counts[$0] ?? 0) > 1 }.map { "Ambiguous bibliography filename: \($0). Select one intended version explicitly." }
        return Self(declaredNames: names, missingNames: missing, issues: issues)
    }
}

struct ArtifactStoreError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// All callers perform I/O on a worker queue. A recursive process mutex permits nested reads;
/// an advisory workspace-directory lock serializes compatible writers across app instances.
/// Each transaction reloads metadata while holding both locks.
final class ArtifactStore {
    static let didChange = Notification.Name("2041.Artifacts.didChange")
    private static let lock = NSRecursiveLock()
    // Accessed only while `lock` is held; nested fileURL/reference calls share the outer lease.
    private static var heldRoots: [String: Int32] = [:]
    private let fm = FileManager.default
    let root: URL
    private struct Manifest: Codable {
        let version: Int
        let entries: [ArtifactEntry]
        var liveFolderIDs: [UUID]? = nil
        var state: String? = nil
    }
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
    private var generated: URL { root.appendingPathComponent("generated-pdfs", isDirectory: true) }
    static let maximumGeneratedBytes: Int64 = 256 * 1024 * 1024
    static let maximumGeneratedRevisions = 1024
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

    private func read() throws -> [ArtifactEntry] { try readManifest().entries }

    private func readManifest() throws -> Manifest {
        guard fm.fileExists(atPath: root.path) else { return Manifest(version: 1, entries: []) }
        try checked(root, directory: true)
        guard fm.fileExists(atPath: manifestURL.path) else {
            guard !fm.fileExists(atPath: root.appendingPathComponent("live-folders").path) else { throw fail("Live artifact index marker is missing. Existing state was not replaced.") }
            return Manifest(version: 1, entries: [])
        }
        try checked(manifestURL, directory: false)
        let size = (try fm.attributesOfItem(atPath: manifestURL.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size <= 8 * 1024 * 1024 else { throw fail("Artifact index is too large to open safely.") }
        var manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        if manifest.version == 3 || (manifest.version == 4 && manifest.state != nil) {
            let version = manifest.version
            guard manifest.state == (version == 4 ? "live-folders-v2" : "live-folders-v1"), manifest.entries.isEmpty, manifest.liveFolderIDs == nil else { throw fail("Invalid live artifact index marker.") }
            manifest = try JSONDecoder().decode(Manifest.self, from: ArtifactLiveFolders.currentData(root: root))
            guard manifest.version == version, manifest.state == nil, manifest.liveFolderIDs?.isEmpty == false else { throw fail("Invalid live artifact generation.") }
        } else {
            guard [1, 2, 4].contains(manifest.version), manifest.state == nil, manifest.liveFolderIDs == nil else { throw fail("Unsupported artifact index.") }
        }
        guard manifest.entries.count <= maximumEntries,
              manifest.version == 4 || manifest.entries.allSatisfy({ $0.generatedPDF == nil }) else { throw fail("Unsupported artifact index.") }
        guard manifest.version >= 2 || manifest.entries.allSatisfy({ $0.companionIDs == nil }) else { throw fail("Invalid source-set index version.") }
        let entries = manifest.entries
        guard Set(entries.map(\.id)).count == entries.count else { throw fail("Duplicate artifact identity in the index.") }
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        if let live = manifest.liveFolderIDs {
            guard live.count <= 64, Set(live).count == live.count, live.allSatisfy({ byID[$0]?.isFolder == true }) else { throw fail("Invalid live folder identities.") }
        }
        let outputs = entries.compactMap(\.generatedPDF)
        guard Set(outputs.map(\.mainID)).count == outputs.count,
              Set(outputs.map(\.id)).count == outputs.count else { throw fail("Duplicate generated PDF identity.") }
        for entry in entries {
            _ = try validName(entry.name)
            if let revision = entry.generatedPDF {
                guard !entry.isFolder, entry.companionIDs == nil, entry.storedName?.hasSuffix(".pdf") == true,
                      let main = byID[revision.mainID], main.isTeXSource,
                      entry.removal != nil || (main.removal == nil && entry.parentID == main.parentID),
                      revision.sourceIDs.first == main.id, revision.sourceIDs.count <= 65,
                      Set(revision.sourceIDs).count == revision.sourceIDs.count,
                      revision.sourceIDs.allSatisfy({ byID[$0]?.isFolder == false }),
                      revision.fingerprint.count == 64, revision.fingerprint.allSatisfy({ $0.isHexDigit }),
                      revision.pdfDigest == entry.digest, revision.byteCount == entry.byteCount,
                      revision.compiledAt.timeIntervalSince1970.isFinite,
                      revision.diagnostics.utf8.count <= 262_144,
                      entry.byteCount > 0, entry.byteCount <= 32 * 1024 * 1024 else { throw fail("Invalid generated PDF metadata.") }
            }
            if entry.isFolder {
                guard entry.digest == nil, entry.storedName == nil else { throw fail("Invalid folder metadata.") }
            } else {
                guard let storedName = entry.storedName, (try? validName(storedName)) == storedName,
                      let digest = entry.digest, digest.count == 64,
                      digest.allSatisfy({ $0.isHexDigit }), !entry.favorite, entry.byteCount >= 0 else {
                    throw fail("Invalid file metadata.")
                }
            }
            if let companions = entry.companionIDs {
                guard entry.isTeXSource, !companions.isEmpty, companions.count <= 64,
                      Set(companions).count == companions.count, !companions.contains(entry.id),
                      companions.allSatisfy({ byID[$0]?.isFolder == false }) else {
                    throw fail("Invalid source-set association.")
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
        return manifest
    }

    private func save(_ entries: [ArtifactEntry], liveFolderIDs: [UUID]? = nil, origin: UUID? = nil,
                      commitPermission: ((() throws -> Void) throws -> Void)? = nil) throws {
        guard entries.count <= maximumEntries else { throw fail("This workspace has reached its artifact limit.") }
        let previous = try readManifest()
        let live = liveFolderIDs ?? previous.liveFolderIDs ?? []
        let version4 = previous.version == 4 || entries.contains { $0.generatedPDF != nil }
        guard previous.liveFolderIDs?.isEmpty != false || !live.isEmpty else { throw fail("Live folder tracking cannot be silently disabled.") }
        func commit(_ operation: () throws -> Void) throws {
            if let commitPermission { try commitPermission(operation) } else { try operation() }
        }
        try prepare()
        if fm.fileExists(atPath: manifestURL.path) { try checked(manifestURL, directory: false) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        if live.isEmpty {
            let version = version4 ? 4 : (entries.contains { $0.companionIDs != nil } ? 2 : 1)
            let data = try encoder.encode(Manifest(version: version, entries: entries))
            guard data.count <= 8 * 1024 * 1024 else { throw fail("Artifact index is too large to save safely.") }
            // Explicit same-directory staging avoids Foundation's implicit replacement directory,
            // and gives imports an unambiguous commit point before rollback becomes unsafe.
            let next = root.appendingPathComponent(".next-index-\(UUID().uuidString)")
            defer { try? fm.removeItem(at: next) }
            try data.write(to: next, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: next.path)
            try commit {
                guard Darwin.rename(next.path, manifestURL.path) == 0 else { throw fail("Could not atomically save the artifact index. Nothing was committed.") }
            }
        } else {
            guard live.count <= 64, Set(live).count == live.count, live.allSatisfy({ id in entries.contains { $0.id == id && $0.isFolder } }) else { throw fail("At most 64 valid live folder handles are supported per workspace.") }
            let plans = try live.compactMap { id -> (UUID, ArtifactTreePlan)? in
                guard entries.contains(where: { $0.id == id && $0.removal == nil }) else { return nil }
                return (id, try folderPlan(id, entries: entries))
            }
            let version = version4 ? 4 : 3
            let data = try encoder.encode(Manifest(version: version, entries: entries, liveFolderIDs: live))
            let marker = previous.version == version && previous.liveFolderIDs?.isEmpty == false ? nil : root.appendingPathComponent(".next-index-\(UUID().uuidString)")
            defer { if let marker { try? fm.removeItem(at: marker) } }
            if let marker {
                try encoder.encode(Manifest(version: version, entries: [], state: version4 ? "live-folders-v2" : "live-folders-v1")).write(to: marker, options: .withoutOverwriting)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: marker.path)
            }
            let prepared = try ArtifactLiveFolders.prepare(root: root, data: data, plans: plans)
            do {
                try commit {
                    try prepared.publish()
                    if let marker {
                        // Format upgrades share the same rollback boundary as first-use live folders.
                        guard Darwin.rename(marker.path, manifestURL.path) == 0 else {
                            prepared.restorePointer()
                            throw fail("Could not enable the newer artifact format. The previous index remains authoritative.")
                        }
                    }
                }
            } catch { prepared.discard(); throw error }
            prepared.finish()
        }
        // No fallible operation follows the canonical commit; failed imports may safely roll back payloads.
        NotificationCenter.default.post(name: Self.didChange, object: root.path,
                                        userInfo: origin.map { ["publicationOrigin": $0] })
    }

    private func folderPlan(_ id: UUID, entries: [ArtifactEntry]) throws -> ArtifactTreePlan {
        guard let folder = entries.first(where: { $0.id == id && $0.isFolder && $0.removal == nil }) else { throw fail("The folder is no longer available.") }
        let children = Dictionary(grouping: entries.filter { $0.removal == nil }, by: \.parentID)
        var pending: [(UUID, String)] = [(id, "")], directories: [String] = [], files: [ArtifactTreeFile] = []
        while let (parent, prefix) = pending.popLast() {
            for entry in children[parent] ?? [] {
                let path = prefix.isEmpty ? entry.name : "\(prefix)/\(entry.name)"
                try ArtifactMaterializer.validatePath(path)
                if entry.isFolder { directories.append(path); pending.append((entry.id, path)) }
                else {
                    guard let digest = entry.digest else { throw fail("A selected file has no verified digest.") }
                    files.append(ArtifactTreeFile(path: path, source: try managedURL(for: entry), digest: digest, byteCount: entry.byteCount))
                }
                guard directories.count <= 1024, files.count <= 1024 else { throw fail("A live folder exceeds its 1024-file/folder limit. No artifact change was committed.") }
            }
        }
        return ArtifactTreePlan(name: folder.name, directories: directories, files: files)
    }

    /// Stable live handle, not an original location or an immutable snapshot directory.
    /// Re-publication on Copy also repairs a view modified outside Artifacts without importing those edits.
    func liveFolderURL(for id: UUID) throws -> URL {
        try locked(write: true) {
            let manifest = try readManifest()
            guard manifest.entries.contains(where: { $0.id == id && $0.isFolder && $0.removal == nil }) else { throw fail("The folder is no longer available.") }
            var ids = manifest.liveFolderIDs ?? []
            if !ids.contains(id) { ids.append(id) }
            try save(manifest.entries, liveFolderIDs: ids)
            return ArtifactLiveFolders.publicURL(root: root, id: id)
        }
    }

    private func locked<T>(write: Bool = false, _ operation: () throws -> T) throws -> T {
        Self.lock.lock(); defer { Self.lock.unlock() }
        if Self.heldRoots[root.path] != nil { return try operation() }
        if !fm.fileExists(atPath: root.path) {
            guard write else { return try operation() } // Opening an empty shelf remains read-only.
            try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try checked(root, directory: true)
        let descriptor = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw fail("Could not open artifact storage for a transaction.") }
        defer { close(descriptor) }
        var result: Int32
        repeat { result = flock(descriptor, LOCK_EX) } while result != 0 && errno == EINTR
        guard result == 0 else { throw fail("This filesystem could not lock artifact storage. Nothing was changed.") }
        Self.heldRoots[root.path] = descriptor
        defer { Self.heldRoots.removeValue(forKey: root.path); _ = flock(descriptor, LOCK_UN) }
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
        try locked(write: true) {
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
        try locked(write: true) {
            var entries = try read()
            guard let index = entries.firstIndex(where: { $0.id == id && $0.removal == nil }) else { throw fail("Artifact not found.") }
            let name = try validName(name)
            guard !nameExists(name, parent: entries[index].parentID, entries: entries, excluding: id) else { throw fail("That name is already in use.") }
            entries[index].name = name
            try save(entries)
        }
    }

    func setFavorite(_ id: UUID, to favorite: Bool) throws {
        try locked(write: true) {
            var entries = try read()
            guard let index = entries.firstIndex(where: { $0.id == id && $0.isFolder && $0.removal == nil }) else { throw fail("Folder not found.") }
            entries[index].favorite = favorite
            try save(entries)
        }
    }

    func move(_ ids: Set<UUID>, to parent: UUID?) throws {
        try locked(write: true) {
            var entries = try read()
            try validateParent(parent, entries: entries)
            guard ids.allSatisfy({ id in entries.contains { $0.id == id && $0.removal == nil } }) else { throw fail("An artifact is no longer available.") }
            guard entries.filter({ ids.contains($0.id) }).allSatisfy({ $0.generatedPDF.map { ids.contains($0.mainID) } ?? true }) else {
                throw fail("Move the main TeX document to move its generated PDF alongside it.")
            }
            let movingIDs = ids.union(entries.filter { $0.removal == nil && $0.generatedPDF.map { ids.contains($0.mainID) } == true }.map(\.id))
            let moving = entries.filter { movingIDs.contains($0.id) && $0.removal == nil }
            var ancestor = parent
            while let id = ancestor {
                guard !movingIDs.contains(id) else { throw fail("A folder cannot be moved inside itself.") }
                ancestor = entries.first { $0.id == id }?.parentID
            }
            var destinations = entries.filter { !movingIDs.contains($0.id) }
            for entry in moving {
                guard !nameExists(entry.name, parent: parent, entries: destinations) else { throw fail("A destination already contains \(entry.name).") }
                var candidate = entry; candidate.parentID = parent
                destinations.append(candidate)
            }
            for index in entries.indices where movingIDs.contains(entries[index].id) { entries[index].parentID = parent }
            try save(entries)
        }
    }

    @discardableResult func remove(_ ids: Set<UUID>) throws -> UUID {
        try locked(write: true) {
            var entries = try read()
            let batch = UUID()
            var removed = ids
            var changed = true
            while changed {
                let count = removed.count
                for entry in entries where entry.removal == nil && (entry.parentID.map({ removed.contains($0) }) == true || entry.generatedPDF.map({ removed.contains($0.mainID) }) == true) { removed.insert(entry.id) }
                changed = count != removed.count
            }
            guard !ids.isEmpty, ids.allSatisfy({ id in entries.contains { $0.id == id && $0.removal == nil } }) else { throw fail("Artifact not found.") }
            for index in entries.indices where removed.contains(entries[index].id) && entries[index].removal == nil { entries[index].removal = batch }
            try save(entries) // Payloads are retained; removal never deletes a source file.
            return batch
        }
    }

    func restore(_ batch: UUID) throws {
        try locked(write: true) {
            var entries = try read()
            // A separately removed output follows its main's current folder when restored.
            for index in entries.indices where entries[index].removal == batch {
                if let revision = entries[index].generatedPDF {
                    guard let main = entries.first(where: { $0.id == revision.mainID && ($0.removal == nil || $0.removal == batch) }) else { throw fail("Restore the main TeX document first.") }
                    entries[index].parentID = main.parentID
                }
            }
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

    /// Automation accepts only the stable, copied live-folder handle in this workspace's store.
    /// Do not resolve `current` to a physical generation: it is a read view, not a write target.
    /// Identity validation and import share the transaction lease, including the latest parent check.
    func importFiles(_ urls: [URL], destinationReference: String) throws -> [ArtifactEntry] {
        let prefix = root.path + "/live-folders/current/folders/"
        guard destinationReference.hasPrefix(prefix),
              !destinationReference.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw fail("Destination must be a copied live-folder path from the explicitly selected workspace and storage base.")
        }
        var identity = String(destinationReference.dropFirst(prefix.count))
        if identity.hasSuffix("/") { identity.removeLast() }
        guard let id = UUID(uuidString: identity), identity == id.uuidString else {
            throw fail("Destination must end at a canonical folder UUID, not a file, traversal or frozen generation path.")
        }
        // Read-only acquisition does not create a store for an invalid or stale reference.
        return try locked {
            let manifest = try readManifest()
            try validateParent(id, entries: manifest.entries)
            guard manifest.liveFolderIDs?.contains(id) == true else {
                throw fail("This folder has no copied live-folder handle. Copy its path in 2041 first.")
            }
            return try importFiles(urls, parent: id, collisionPolicy: .rejectBatch)
        }
    }

    enum ImportCollisionPolicy { case rename, rejectBatch }

    private enum FileInput {
        case source(URL)
        case text(ArtifactTextDocument)
        var name: String {
            switch self { case .source(let url): return url.lastPathComponent; case .text(let document): return document.name }
        }
    }

    /// Native authoring uses the same payload/index transaction as file import, not an editable snapshot.
    func createText(_ document: ArtifactTextDocument, parent: UUID?) throws -> ArtifactEntry {
        let created = try publishFiles([.text(document)], parent: parent, collisionPolicy: .rejectBatch)
        guard let entry = created.first else { throw fail("Text publication returned no file.") }
        return entry
    }

    @discardableResult func importFiles(_ urls: [URL], parent: UUID?,
                                        collisionPolicy: ImportCollisionPolicy = .rename) throws -> [ArtifactEntry] {
        try publishFiles(urls.map { .source($0) }, parent: parent, collisionPolicy: collisionPolicy)
    }

    private func publishFiles(_ inputs: [FileInput], parent: UUID?, collisionPolicy: ImportCollisionPolicy) throws -> [ArtifactEntry] {
        try locked(write: true) {
            var entries = try read()
            try validateParent(parent, entries: entries)
            guard !inputs.isEmpty, inputs.count <= 256, entries.count + inputs.count <= maximumEntries else { throw fail("Import up to 256 files at once.") }
            try prepare()
            var created: [URL] = []
            var imported: [ArtifactEntry] = []
            do {
                for input in inputs {
                    if case .source(let source) = input, !source.isFileURL { throw fail("Only local files can be imported.") }
                    let name = try validName(input.name)
                    guard collisionPolicy != .rejectBatch || name.utf8.elementsEqual(input.name.utf8) else {
                        throw fail("Filename would be normalized: \(input.name). Rename the source explicitly before importing this batch.")
                    }
                    if collisionPolicy == .rejectBatch && nameExists(name, parent: parent, entries: entries) {
                        throw fail("Name collision: \(name). The entire batch was rejected; no existing artifact was overwritten or renamed.")
                    }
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
                    let result: (bytes: Int64, digest: String)
                    switch input {
                    case .source(let source):
                        do { result = try copyRegularFile(source, to: folder.appendingPathComponent(name)) }
                        catch { throw fail("Cannot import \(source.path): \(error.localizedDescription)") }
                    case .text(let document):
                        let output = open(folder.appendingPathComponent(name).path, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
                        guard output >= 0 else { throw fail("Could not create the managed text payload.") }
                        defer { close(output) }
                        try ArtifactFileBytes.writeVerified(document.data, to: output)
                        guard fchmod(output, 0o400) == 0 else { throw fail("Could not protect the new managed payload.") }
                        result = (Int64(document.data.count), document.digest)
                    }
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
            return try managedURL(for: entry)
        }
    }

    /// Caller holds the store lock and has validated this entry from the current manifest.
    private func managedURL(for entry: ArtifactEntry) throws -> URL {
        guard !entry.isFolder, entry.removal == nil else { throw fail("File not found.") }
        let folder: URL
        if let revision = entry.generatedPDF {
            try checked(generated, directory: true)
            folder = generated.appendingPathComponent(revision.id.uuidString, isDirectory: true)
        } else {
            try checked(objects, directory: true)
            folder = objects.appendingPathComponent(entry.id.uuidString, isDirectory: true)
        }
        try checked(folder, directory: true)
        guard let name = entry.storedName else { throw fail("Missing stored filename.") }
        let url = folder.appendingPathComponent(name)
        try checked(url, directory: false)
        return url
    }

    /// Optimistic check prevents an open chooser from overwriting another window's association edits.
    func setCompanions(for mainID: UUID, ids: [UUID], replacing expected: [UUID]) throws {
        try locked(write: true) {
            var entries = try read()
            guard let index = entries.firstIndex(where: { $0.id == mainID && $0.removal == nil }),
                  entries[index].isTeXSource else { throw fail("Choose an available TeX main document.") }
            guard (entries[index].companionIDs ?? []) == expected else { throw fail("This source set changed in another window. Reopen Sources before saving.") }
            let activeFiles = Set(entries.filter { !$0.isFolder && $0.removal == nil }.map(\.id))
            guard ids.count <= 64, Set(ids).count == ids.count, !ids.contains(mainID),
                  ids.allSatisfy({ activeFiles.contains($0) }) else { throw fail("Choose up to 64 other available files in this workspace.") }
            entries[index].companionIDs = ids.isEmpty ? nil : ids
            try save(entries)
        }
    }

    /// Bounded, local-only inspection. A source set is not a directory or a compile-ready bundle.
    func sourceSet(for mainID: UUID) throws -> ArtifactSourceSet {
        try locked {
            let entries = try read()
            guard let main = entries.first(where: { $0.id == mainID && $0.removal == nil }), main.isTeXSource else {
                throw fail("Choose an available TeX main document.")
            }
            let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
            let members = [main] + (main.companionIDs ?? []).compactMap { byID[$0] }
            var urls: [URL] = [], availableNames: [String] = [], issues: [String] = []
            for member in members {
                do {
                    let url = try managedURL(for: member)
                    urls.append(url)
                    if member.id != mainID, let name = member.storedName { availableNames.append(name) }
                } catch { issues.append("Unavailable source: \(member.storedName ?? member.name). Re-select it or restore the removed file.") }
            }
            var source = "", truncated = false
            do {
                let handle = try FileHandle(forReadingFrom: managedURL(for: main))
                defer { try? handle.close() }
                let data = try handle.read(upToCount: 524_289) ?? Data()
                truncated = data.count > 524_288
                let prefix = data.prefix(524_288)
                if truncated { source = String(decoding: prefix, as: UTF8.self) }
                else {
                    guard let text = String(data: prefix, encoding: .utf8) else { throw fail("TeX source is not readable UTF-8.") }
                    source = text
                }
            } catch { issues.append("Could not inspect the main document: \(error.localizedDescription)") }
            let bibliography = ArtifactBibliographyCheck.inspect(source, companionNames: availableNames, truncated: truncated)
            issues += bibliography.issues
            return ArtifactSourceSet(main: main, members: members, urls: urls.count == members.count ? urls : nil,
                                     bibliography: bibliography, issues: issues)
        }
    }

    func needsGeneratedPDFConsent() throws -> Bool { try locked { try readManifest().version < 4 } }

    /// Compile on a separate worker first. This transaction verifies source identity again,
    /// stages an immutable payload, and publishes metadata and requested folder views together.
    /// The cancellation guard encloses only the final pointer/marker swaps, never preparation I/O.
    @discardableResult
    func publishPDF(_ output: ArtifactTeXResult, for mainID: UUID, allowMigration: Bool = false,
                    origin: UUID? = nil, commitPermission: ((() throws -> Void) throws -> Void)? = nil) throws -> ArtifactSavedPDF {
        try locked(write: true) {
            let manifest = try readManifest()
            guard manifest.version == 4 || allowMigration else { throw fail("Saving generated PDFs needs consent to upgrade this workspace. Older builds cannot open it; no downgrade is available.") }
            let sources = try sourceSet(for: mainID)
            guard try ArtifactTeXInputs(sources).fingerprint == output.fingerprint else { throw fail("Paper sources changed during compilation. The previous saved PDF was kept. Recompile the current source set.") }
            guard !output.pdf.isEmpty, output.pdf.count <= 32 * 1024 * 1024,
                  let document = PDFDocument(data: output.pdf), document.pageCount > 0, document.pageCount <= 500 else { throw fail("Compiler output is not a readable PDF within the 32 MiB / 500-page limit.") }
            var entries = manifest.entries
            let old = entries.first { $0.generatedPDF?.mainID == mainID }
            guard let sourceName = sources.main.storedName else { throw fail("The main document has no stored filename.") }
            let storedName = old?.storedName ?? (sourceName as NSString).deletingPathExtension + ".pdf"
            let name = try validName(old?.name ?? storedName)
            guard !nameExists(name, parent: sources.main.parentID, entries: entries, excluding: old?.id) else {
                throw fail("A different artifact named \(name) already exists here. Rename or move that item first; it was not overwritten.")
            }
            let digest = Self.hash(output.pdf)
            let revision = ArtifactPDFRevision(id: UUID(), mainID: mainID, sourceIDs: sources.members.map(\.id),
                fingerprint: output.fingerprint, pdfDigest: digest, byteCount: Int64(output.pdf.count),
                compiledAt: output.compiledAt, warnings: output.warnings,
                diagnostics: String(decoding: Data(output.diagnostics.utf8.prefix(262_140)), as: UTF8.self))
            let metadata = try JSONEncoder().encode(revision)
            try prepare()
            if !fm.fileExists(atPath: generated.path) {
                try fm.createDirectory(at: generated, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            }
            try checked(generated, directory: true)
            let retained = try fm.contentsOfDirectory(at: generated, includingPropertiesForKeys: nil)
            guard retained.count < Self.maximumGeneratedRevisions else { throw fail("Generated PDF retention has reached 1024 revisions. No saved output or existing path was deleted.") }
            var bytes = Int64(output.pdf.count + metadata.count)
            for directory in retained {
                guard UUID(uuidString: directory.lastPathComponent) != nil else { throw fail("Unexpected generated PDF storage. Nothing was replaced.") }
                try checked(directory, directory: true)
                let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                guard files.count <= 2 else { throw fail("Unexpected generated PDF revision contents.") }
                for file in files {
                    try checked(file, directory: false)
                    let size = (try fm.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value ?? Int64.max
                    guard size >= 0, size <= Self.maximumGeneratedBytes - bytes else { throw fail("Generated PDF retention would exceed 256 MiB. The previous PDF and existing paths were kept; no automatic deletion occurred.") }
                    bytes += size
                }
            }
            guard bytes <= Self.maximumGeneratedBytes else { throw fail("Generated PDF storage limit exceeded.") }
            let directory = generated.appendingPathComponent(revision.id.uuidString, isDirectory: true)
            try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            do {
                try writeGeneratedFile(output.pdf, to: directory.appendingPathComponent(storedName))
                try writeGeneratedFile(metadata, to: directory.appendingPathComponent("revision.json"))
                var entry = ArtifactEntry(id: old?.id ?? UUID(), name: name, parentID: sources.main.parentID,
                    isFolder: false, favorite: false, added: old?.added ?? revision.compiledAt,
                    byteCount: Int64(output.pdf.count), digest: digest, storedName: storedName)
                entry.generatedPDF = revision
                // Read-back verification is before the commit; failed publication can remove only this new tree.
                _ = try verifiedPDFData(entry)
                if let index = entries.firstIndex(where: { $0.id == entry.id }) { entries[index] = entry }
                else { entries.append(entry) }
                try save(entries, origin: origin, commitPermission: commitPermission)
                return ArtifactSavedPDF(entry: entry, revision: revision, data: output.pdf, isCurrent: true)
            } catch {
                // Compensation can itself fail. Keep bytes if either authority may still
                // reference this revision; fail closed rather than leave a dangling PDF path.
                if mayDiscardGeneratedRevision(revision.id) { try? ArtifactMaterializer.removeOwnedTree(directory) }
                throw error
            }
        }
    }

    private func mayDiscardGeneratedRevision(_ id: UUID) -> Bool {
        guard let manifest = try? readManifest(),
              !manifest.entries.contains(where: { $0.generatedPDF?.id == id }) else { return false }
        let pointer = root.appendingPathComponent("live-folders/current")
        var info = stat()
        if lstat(pointer.path, &info) != 0 { return errno == ENOENT }
        guard let data = try? ArtifactLiveFolders.currentData(root: root),
              let live = try? JSONDecoder().decode(Manifest.self, from: data) else { return false }
        return !live.entries.contains { $0.generatedPDF?.id == id }
    }

    private func writeGeneratedFile(_ data: Data, to url: URL) throws {
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw fail("Could not create a generated PDF revision.") }
        defer { close(descriptor) }
        try data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let count = Darwin.write(descriptor, raw.baseAddress!.advanced(by: offset), raw.count - offset)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw fail("Could not save the PDF revision. Check available disk space.") }
                offset += count
            }
        }
        guard fsync(descriptor) == 0, fchmod(descriptor, 0o400) == 0 else { throw fail("Could not finish the PDF revision. The previous result was kept.") }
    }

    private func verifiedPDFData(_ entry: ArtifactEntry) throws -> Data {
        guard entry.generatedPDF != nil, entry.byteCount > 0, entry.byteCount <= 32 * 1024 * 1024 else { throw fail("Invalid saved PDF.") }
        let url = try managedURL(for: entry)
        let size = (try fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
        guard size == entry.byteCount else { throw fail("The saved PDF size changed outside Artifacts.") }
        let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
        let data = try handle.read(upToCount: 32 * 1024 * 1024 + 1) ?? Data()
        guard data.count == entry.byteCount, Self.hash(data) == entry.digest else { throw fail("The saved PDF changed outside Artifacts. Recompile to create a verified result.") }
        return data
    }

    /// Takes either a main-document UUID or a generated-output UUID. Returned bytes pin one revision.
    func savedPDF(for id: UUID) throws -> ArtifactSavedPDF? {
        try locked {
            let entries = try read()
            guard let entry = entries.first(where: { $0.removal == nil && ($0.id == id || $0.generatedPDF?.mainID == id) && $0.generatedPDF != nil }),
                  let revision = entry.generatedPDF else { return nil }
            let current = (try? ArtifactTeXInputs(sourceSet(for: revision.mainID)).fingerprint) == revision.fingerprint
            return ArtifactSavedPDF(entry: entry, revision: revision, data: try verifiedPDFData(entry), isCurrent: current)
        }
    }

    /// Explicit export of the pinned revision, never a recompile, latest-pointer lookup or shelf write.
    func exportPDF(_ saved: ArtifactSavedPDF, to destination: URL) throws {
        let base = root.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let target = destination.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        guard destination.isFileURL, !target.starts(with: base), saved.data.count == saved.entry.byteCount,
              Self.hash(saved.data) == saved.entry.digest else { throw fail("Choose a PDF destination outside managed Artifacts storage. No managed source or output was overwritten.") }
        let scoped = destination.startAccessingSecurityScopedResource()
        defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
        try saved.data.write(to: destination, options: .atomic)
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
