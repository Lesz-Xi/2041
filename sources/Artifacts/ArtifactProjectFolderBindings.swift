// Workspace-scoped link metadata only. Project files are neither indexed nor copied here.
import Foundation
import Darwin

final class ArtifactProjectFolderBindings {
    private struct Record: Codable {
        let version: Int
        let workspace: String
        let binding: ArtifactProjectFolderBinding?
    }
    private static let mutex = NSLock()
    let access: ArtifactProjectFolderAccess
    let directory: URL

    init(workspace: URL, registryBase: URL? = nil, managedBase: URL? = nil) throws {
        access = try ArtifactProjectFolderAccess(workspace: workspace, managedBase: managedBase)
        let support = registryBase ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("2041/ArtifactProjectFolders", isDirectory: true)
        directory = try ArtifactProjectFolderAccess.canonicalLocation(support)
            .appendingPathComponent(ArtifactFileBytes.digest(Data(access.workspace.path.utf8)), isDirectory: true)
    }
    private func fail(_ text: String) -> ArtifactStoreError { .init(message: text) }
    private func transaction<T>(write: Bool = false, _ operation: (Int32?) throws -> T) throws -> T {
        Self.mutex.lock(); defer { Self.mutex.unlock() }
        var existing = stat()
        if lstat(directory.path, &existing) != 0 && errno == ENOENT && !write { return try operation(nil) }
        let descriptor = try ArtifactProjectFolderAccess.openDirectory(directory, createPrivate: write)
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_uid == getuid(), info.st_mode & 0o077 == 0,
              flock(descriptor, LOCK_EX) == 0 else { throw fail("Shared-folder link storage must be private, owned and lockable. Nothing was changed.") }
        defer { _ = flock(descriptor, LOCK_UN) }
        return try operation(descriptor)
    }
    private func load(_ directory: Int32?) throws -> ArtifactProjectFolderBinding? {
        guard let directory else { return nil }
        let input = openat(directory, "binding.json", O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else {
            if errno == ENOENT { return nil }
            throw fail("Cannot read shared-folder link metadata. It was not replaced.")
        }
        defer { close(input) }
        var info = stat()
        guard fstat(input, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0, info.st_size <= 16_384 else {
            throw fail("Invalid or oversized shared-folder link metadata.")
        }
        let handle = FileHandle(fileDescriptor: input, closeOnDealloc: false)
        let bytes = try handle.read(upToCount: 16_385) ?? Data()
        guard bytes.count == info.st_size else { throw fail("Shared-folder metadata changed during reading.") }
        let record = try JSONDecoder().decode(Record.self, from: bytes)
        guard record.version == 1, record.workspace == access.workspace.path,
              record.binding == nil || record.binding?.workspace == record.workspace else {
            throw fail("Unsupported or wrong-workspace shared-folder link metadata.")
        }
        return record.binding
    }
    private func save(_ binding: ArtifactProjectFolderBinding?, directory: Int32) throws {
        let data = try JSONEncoder().encode(Record(version: 1, workspace: access.workspace.path, binding: binding))
        guard data.count <= 16_384 else { throw fail("Shared-folder link metadata is too large.") }
        let name = ".next-\(UUID().uuidString)"
        let output = openat(directory, name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard output >= 0 else { throw fail("Could not stage shared-folder metadata.") }
        defer { close(output); _ = unlinkat(directory, name, 0) }
        try ArtifactFileBytes.writeVerified(data, to: output)
        // Refuse unexpected current metadata; do not follow or replace a foreign link/file type.
        _ = try load(directory)
        guard renameat(directory, name, directory, "binding.json") == 0 else { throw fail("Could not publish shared-folder metadata.") }
    }
    func current() throws -> ArtifactProjectFolderBinding? { try transaction { try load($0) } }

    @discardableResult func setup() throws -> ArtifactProjectFolderBinding {
        try transaction(write: true) { descriptor in
            guard let descriptor else { throw fail("Link storage unavailable.") }
            if let existing = try load(descriptor) {
                _ = try access.validatedReference(existing)
                return existing
            }
            let prepared = try access.prepareBinding()
            do { try save(prepared.binding, directory: descriptor) }
            catch {
                throw fail("\(prepared.createdDirectory ? "Created" : "Kept") \(prepared.binding.mailbox.path), but its Artifacts link was not saved: \(error.localizedDescription) No project files were deleted. Retry setup to link the retained directory.")
            }
            return prepared.binding
        }
    }
    func remove(_ expected: ArtifactProjectFolderBinding) throws {
        try transaction { descriptor in
            guard let descriptor, let current = try load(descriptor), current.id == expected.id else {
                throw fail("The shared-folder link changed. Refresh before removing it.")
            }
            try save(nil, directory: descriptor) // Unlink is metadata-only, even if the project directory is missing.
        }
    }
}
