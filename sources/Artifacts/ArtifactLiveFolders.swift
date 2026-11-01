// One authoritative generation contains both metadata and all requested live folder views.
// Public paths traverse our controlled `current` link; imported sources never gain symlink support.
import Foundation
import Darwin

enum ArtifactLiveFolders {
    private static let fm = FileManager.default
    private static func fail(_ text: String) -> ArtifactStoreError { .init(message: text) }
    private static func base(_ root: URL) -> URL { root.appendingPathComponent("live-folders", isDirectory: true) }
    static func publicURL(root: URL, id: UUID) -> URL { base(root).appendingPathComponent("current/folders/\(id.uuidString)", isDirectory: true) }

    private static func target(in base: URL) throws -> String? {
        let current = base.appendingPathComponent("current")
        var info = stat()
        guard lstat(current.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw fail("Live folder state could not read its current pointer.")
        }
        guard info.st_mode & S_IFMT == S_IFLNK, info.st_uid == getuid() else { throw fail("Live folder state has an unexpected current pointer.") }
        let value = try fm.destinationOfSymbolicLink(atPath: current.path)
        let parts = value.components(separatedBy: "/")
        guard parts.count == 2, parts[0] == "generations", UUID(uuidString: parts[1]) != nil else { throw fail("Live folder pointer leaves its managed generations.") }
        return value
    }
    static func currentData(root: URL) throws -> Data {
        let directory = base(root)
        try ArtifactMaterializer.checked(directory, directory: true, privateDirectory: true)
        let generations = directory.appendingPathComponent("generations")
        try ArtifactMaterializer.checked(generations, directory: true, privateDirectory: true)
        guard let target = try target(in: directory) else { throw fail("Live folder state has no committed generation.") }
        let generation = directory.appendingPathComponent(target)
        try ArtifactMaterializer.checked(generation, directory: true, privateDirectory: true)
        let manifest = generation.appendingPathComponent("manifest.json")
        try ArtifactMaterializer.checked(manifest, directory: false)
        let size = (try fm.attributesOfItem(atPath: manifest.path)[.size] as? NSNumber)?.intValue ?? Int.max
        guard size <= 8 * 1024 * 1024 else { throw fail("Live artifact index is too large.") }
        return try Data(contentsOf: manifest)
    }
    struct Prepared {
        let directory: URL
        let generation: URL
        let next: URL
        let oldTarget: String?
        var newTarget: String { "generations/\(generation.lastPathComponent)" }
        func publish() throws {
            guard try ArtifactLiveFolders.target(in: directory) == oldTarget else { throw fail("Live state changed while preparing a generation. Retry.") }
            guard Darwin.rename(next.path, directory.appendingPathComponent("current").path) == 0 else { throw fail("Could not atomically publish live folders. Nothing was committed.") }
        }
        /// Used only if the first format-3 marker could not be written; legacy metadata remains authoritative.
        func restorePointer() {
            guard (try? ArtifactLiveFolders.target(in: directory)) == newTarget else { return }
            let current = directory.appendingPathComponent("current")
            if let oldTarget {
                let restore = directory.appendingPathComponent(".restore-\(UUID().uuidString)")
                do {
                    try fm.createSymbolicLink(atPath: restore.path, withDestinationPath: oldTarget)
                    _ = Darwin.rename(restore.path, current.path)
                } catch { /* Legacy metadata is still authoritative; no new live handle was returned. */ }
            } else { try? fm.removeItem(at: current) }
        }
        func discard() {
            try? fm.removeItem(at: next)
            // A failed first-migration compensation must not delete a still-referenced generation.
            guard (try? ArtifactLiveFolders.target(in: directory)) != newTarget else { return }
            try? ArtifactMaterializer.removeOwnedTree(generation)
        }
        func finish() {
            // Cleanup is after the commit and deliberately non-failing. Keep the prior generation too.
            let keep = Set([newTarget, oldTarget].compactMap { $0 })
            let generations = directory.appendingPathComponent("generations")
            guard let entries = try? fm.contentsOfDirectory(at: generations, includingPropertiesForKeys: nil) else { return }
            for entry in entries where UUID(uuidString: entry.lastPathComponent) != nil && !keep.contains("generations/\(entry.lastPathComponent)") {
                try? ArtifactMaterializer.removeOwnedTree(entry)
            }
        }
    }
    /// All fallible preparation happens before publication. The store holds its workspace transaction lock.
    static func prepare(root: URL, data: Data, plans: [(UUID, ArtifactTreePlan)]) throws -> Prepared {
        guard data.count <= 8 * 1024 * 1024 else { throw fail("Live artifact index is too large.") }
        guard plans.count <= 64 else { throw fail("At most 64 live folders are supported per workspace.") }
        var bytes: Int64 = 0
        for (_, plan) in plans {
            for file in plan.files {
                guard file.byteCount >= 0, file.byteCount <= ArtifactMaterializer.maximumBytes-bytes else { throw fail("Live folder views exceed their combined 256 MB limit. No artifact change was committed.") }
                bytes += file.byteCount
            }
        }
        let directory = base(root)
        if !fm.fileExists(atPath: directory.path) { try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        try ArtifactMaterializer.checked(directory, directory: true, privateDirectory: true)
        let generations = directory.appendingPathComponent("generations")
        if !fm.fileExists(atPath: generations.path) { try fm.createDirectory(at: generations, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        try ArtifactMaterializer.checked(generations, directory: true, privateDirectory: true)
        let old = try target(in: directory)
        if let old { try ArtifactMaterializer.checked(directory.appendingPathComponent(old), directory: true, privateDirectory: true) }
        let generation = generations.appendingPathComponent(UUID().uuidString)
        let next = directory.appendingPathComponent(".next-\(UUID().uuidString)")
        let prepared = Prepared(directory: directory, generation: generation, next: next, oldTarget: old)
        try fm.createDirectory(at: generation, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let folders = generation.appendingPathComponent("folders")
            try fm.createDirectory(at: folders, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            for (id, plan) in plans { try ArtifactMaterializer.materialize(plan, at: folders.appendingPathComponent(id.uuidString)) }
            try data.write(to: generation.appendingPathComponent("manifest.json"), options: .withoutOverwriting)
            try fm.createSymbolicLink(atPath: next.path, withDestinationPath: prepared.newTarget)
            return prepared
        } catch { prepared.discard(); throw error }
    }
}
