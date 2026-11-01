// Validated read-only directory generations. No links to source payloads; public live handles are owned separately.
import Foundation
import CryptoKit
import Darwin

struct ArtifactTreeFile {
    let path: String
    let source: URL
    let digest: String
    let byteCount: Int64
}
struct ArtifactTreePlan {
    let name: String
    let directories: [String]
    let files: [ArtifactTreeFile]
}

enum ArtifactMaterializer {
    static let maximumBytes: Int64 = 256 * 1024 * 1024
    private static func fail(_ message: String) -> ArtifactStoreError { .init(message: message) }
    private static func key(_ path: String) -> String {
        path.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    static func validatePath(_ path: String) throws {
        let parts = path.components(separatedBy: "/")
        guard !path.isEmpty, path.utf8.count <= 2048, parts.count <= 32,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains(":") && $0.utf8.count <= 240 }),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw fail("Folder view names must be relative paths without traversal, control characters or excessive depth.")
        }
    }
    static func validate(_ plan: ArtifactTreePlan) throws {
        try validatePath(plan.name)
        guard !plan.name.contains("/"), plan.files.count <= 1024, plan.directories.count <= 1024 else { throw fail("Folder view exceeds its 1024-file/folder limit.") }
        var all: Set<String> = [], directories: Set<String> = [], total: Int64 = 0
        for path in plan.directories {
            try validatePath(path)
            guard all.insert(key(path)).inserted else { throw fail("Folder view contains colliding filenames.") }
            directories.insert(key(path))
        }
        for file in plan.files {
            try validatePath(file.path)
            guard file.source.isFileURL, file.byteCount >= 0, file.byteCount <= maximumBytes-total,
                  file.digest.count == 64, file.digest.allSatisfy({ $0.isHexDigit }),
                  all.insert(key(file.path)).inserted else { throw fail("Folder view contains colliding names or exceeds 256 MB.") }
            total += file.byteCount
        }
        for path in plan.directories + plan.files.map(\.path) {
            let parent = (path as NSString).deletingLastPathComponent
            guard parent.isEmpty || directories.contains(key(parent)) else { throw fail("Folder view has a missing parent directory.") }
        }
    }
    static func checked(_ url: URL, directory: Bool, privateDirectory: Bool = false) throws {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == (directory ? .typeDirectory : .typeRegular),
              url.standardizedFileURL == url.resolvingSymlinksInPath().standardizedFileURL else { throw fail("Materialization contains a link or unexpected file type.") }
        if privateDirectory {
            let mode = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0o777
            guard (attrs[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(), mode & 0o077 == 0 else { throw fail("Materialization storage must be private and owned by your account.") }
        }
    }
    /// Destination must be absent and inside a caller-owned private directory.
    static func materialize(_ plan: ArtifactTreePlan, at destination: URL) throws {
        try validate(plan)
        let fm = FileManager.default
        try checked(destination.deletingLastPathComponent(), directory: true, privateDirectory: true)
        guard !fm.fileExists(atPath: destination.path) else { throw fail("Materialization would overwrite an existing directory.") }
        try fm.createDirectory(at: destination, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            for path in plan.directories.sorted(by: { $0.components(separatedBy: "/").count < $1.components(separatedBy: "/").count }) {
                try fm.createDirectory(at: destination.appendingPathComponent(path), withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            }
            for file in plan.files { try copy(file, to: destination.appendingPathComponent(file.path)) }
            for path in plan.directories { try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: destination.appendingPathComponent(path).path) }
            try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: destination.path)
        } catch { try? removeOwnedTree(destination); throw error }
    }
    private static func copy(_ file: ArtifactTreeFile, to destination: URL) throws {
        let input = open(file.source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else { throw fail("A selected source is unavailable.") }
        defer { close(input) }
        var before = stat(); guard fstat(input, &before) == 0, before.st_mode & S_IFMT == S_IFREG, before.st_size == file.byteCount else { throw fail("Source metadata changed; refresh before copying.") }
        let output = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard output >= 0 else { throw fail("Could not create the folder view file.") }
        defer { close(output) }
        var hash = SHA256(), total: Int64 = 0
        var buffer = [UInt8](repeating: 0, count: 1_048_576)
        while true {
            let count = Darwin.read(input, &buffer, buffer.count)
            if count < 0 { if errno == EINTR { continue }; throw fail("Folder view source read failed.") }
            if count == 0 { break }
            total += Int64(count); guard total <= file.byteCount else { throw fail("Source grew during copying.") }
            hash.update(data: Data(buffer.prefix(count)))
            try buffer.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { throw fail("Folder view copy buffer is unavailable.") }
                var offset = 0
                while offset < count {
                    let written = Darwin.write(output, base.advanced(by: offset), count-offset)
                    if written < 0 && errno == EINTR { continue }
                    guard written > 0 else { throw fail("Folder view write failed. Check available disk space.") }
                    offset += written
                }
            }
        }
        var after = stat()
        let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard fstat(input, &after) == 0, before.st_size == after.st_size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec, before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
              total == file.byteCount, actual == file.digest.lowercased(), fsync(output) == 0, fchmod(output, 0o400) == 0 else { throw fail("Source bytes changed or folder view could not be saved; nothing was published.") }
    }
    /// Only for the caller's newly-created scratch trees. Never follows symlinks during cleanup.
    static func removeOwnedTree(_ root: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return }
        try checked(root, directory: true, privateDirectory: true)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        if let enumeration = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: []) {
            for case let item as URL in enumeration {
                let values = try item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values.isSymbolicLink == true { enumeration.skipDescendants(); continue }
                if values.isDirectory == true { try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: item.path) }
            }
        }
        try fm.removeItem(at: root)
    }
}
