// Real project files. These never enter ArtifactStore's index or its generated folder views.
import Foundation
import Darwin

struct ArtifactFileIdentity: Codable, Equatable {
    let device: UInt64
    let inode: UInt64
    init(_ info: stat) { device = UInt64(UInt32(bitPattern: info.st_dev)); inode = UInt64(info.st_ino) }
    static func read(_ descriptor: Int32) throws -> Self {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw ArtifactStoreError(message: "Could not identify the selected directory.") }
        return Self(info)
    }
}
struct ArtifactProjectFolderBinding: Codable, Equatable {
    let id: UUID
    let workspace: String
    let projectIdentity: ArtifactFileIdentity
    let mailboxIdentity: ArtifactFileIdentity
    var mailbox: URL { URL(fileURLWithPath: workspace).appendingPathComponent("Coms", isDirectory: true) }
    var reference: String {
        "2041 collaboration reference v1\nBacking: project directory (not an Artifacts snapshot)\nProject root: \(workspace)\nMailbox: \(mailbox.path)\nUse Project root for the collaboration tools' --root argument.\nVerify access in this agent session before posting. Prepare setup only; wait for instruction."
    }
}
struct ArtifactProjectFile: Equatable {
    let name: String
    let identity: ArtifactFileIdentity
    let byteCount: Int64
}
struct ArtifactProjectListing {
    let files: [ArtifactProjectFile]
    let omitted: Int
    let truncated: Bool
}
struct ArtifactProjectCreation {
    let file: ArtifactProjectFile
    let digest: String
    let url: URL
}

final class ArtifactProjectFolderAccess {
    let workspace: URL
    private let selectedIdentity: ArtifactFileIdentity
    private let forbidden: URL
    private static func fail(_ text: String) -> ArtifactStoreError { .init(message: text) }

    init(workspace: URL, managedBase: URL? = nil) throws {
        guard workspace.isFileURL, workspace.path.hasPrefix("/"),
              !workspace.path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw Self.fail("Choose an available local project root.")
        }
        self.workspace = try Self.canonicalLocation(workspace)
        forbidden = try Self.canonicalLocation(managedBase ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("2041/Artifacts"))
        let parts = self.workspace.pathComponents
        guard !parts.starts(with: forbidden.pathComponents),
              !zip(parts, parts.dropFirst()).contains(where: { $0 == "live-folders" && ["current", "generations"].contains($1) }),
              self.workspace.lastPathComponent != "Coms" else {
            throw Self.fail("Choose the project root, not Coms or managed Artifacts storage. No nested mailbox was created.")
        }
        let descriptor = try Self.openDirectory(self.workspace)
        defer { close(descriptor) }
        selectedIdentity = try .read(descriptor)
    }

    /// Foundation can preserve Darwin's /var and /tmp aliases. Resolve an existing ancestor with
    /// realpath once at selection, then hold that physical path/identity on subsequent operations.
    static func canonicalLocation(_ url: URL) throws -> URL {
        guard url.isFileURL, url.path.hasPrefix("/") else { throw fail("Choose an absolute local directory.") }
        var ancestor = url.standardizedFileURL, tail: [String] = []
        var info = stat()
        while lstat(ancestor.path, &info) != 0 {
            guard errno == ENOENT, ancestor.path != "/" else { throw fail("Directory path is unavailable.") }
            tail.insert(ancestor.lastPathComponent, at: 0); ancestor.deleteLastPathComponent()
        }
        guard let resolved = realpath(ancestor.path, nil) else { throw fail("Could not resolve the selected directory.") }
        defer { free(resolved) }
        var result = URL(fileURLWithPath: String(cString: resolved))
        for part in tail { result.appendPathComponent(part) }
        return result
    }

    /// Open each canonical path component relative to an already-open directory; no ancestor symlink traversal.
    static func openDirectory(_ url: URL, createPrivate: Bool = false) throws -> Int32 {
        guard url.isFileURL, url.path.hasPrefix("/"),
              !url.pathComponents.contains(where: { $0 == "." || $0 == ".." }),
              !url.path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw fail("Invalid directory path.")
        }
        var descriptor = open("/", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw fail("Could not open the directory root.") }
        for component in url.pathComponents.dropFirst() {
            var next = openat(descriptor, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if next < 0 && errno == ENOENT && createPrivate {
                if mkdirat(descriptor, component, 0o700) == 0 || errno == EEXIST {
                    next = openat(descriptor, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                }
            }
            close(descriptor)
            guard next >= 0 else { throw fail("Directory unavailable or replaced by a link: \(url.path)") }
            descriptor = next
        }
        return descriptor
    }
    func prepareBinding() throws -> (binding: ArtifactProjectFolderBinding, createdDirectory: Bool) {
        let root = try Self.openDirectory(workspace); defer { close(root) }
        guard try ArtifactFileIdentity.read(root) == selectedIdentity else { throw Self.fail("The project changed after selection. Refresh before setup.") }
        let created = mkdirat(root, "Coms", 0o700) == 0
        guard created || errno == EEXIST else { throw Self.fail("Could not create \(workspace.path)/Coms. Check this session's project access; permissions were not changed.") }
        let mailbox = openat(root, "Coms", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard mailbox >= 0 else { throw Self.fail("Coms is not an available real directory. Files and links were not replaced.") }
        defer { close(mailbox) }
        return (ArtifactProjectFolderBinding(id: UUID(), workspace: workspace.path,
            projectIdentity: try .read(root), mailboxIdentity: try .read(mailbox)), created)
    }
    func withMailbox<T>(_ binding: ArtifactProjectFolderBinding, _ operation: (Int32) throws -> T) throws -> T {
        guard binding.workspace == workspace.path else { throw Self.fail("The shared folder belongs to a different workspace.") }
        let root = try Self.openDirectory(workspace); defer { close(root) }
        guard try ArtifactFileIdentity.read(root) == selectedIdentity, selectedIdentity == binding.projectIdentity else { throw Self.fail("The project directory was replaced. Remove the stale link and confirm setup again.") }
        let mailbox = openat(root, "Coms", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard mailbox >= 0 else { throw Self.fail("Unavailable project folder. Coms is missing, inaccessible or a link; it was not recreated.") }
        defer { close(mailbox) }
        guard try ArtifactFileIdentity.read(mailbox) == binding.mailboxIdentity else { throw Self.fail("Coms was replaced. Remove the stale link and confirm setup again.") }
        return try operation(mailbox)
    }
    func validatedReference(_ binding: ArtifactProjectFolderBinding) throws -> String {
        try withMailbox(binding) { _ in binding.reference }
    }
    private func names(_ descriptor: Int32, limit: Int) throws -> (names: [String], truncated: Bool) {
        let copy = dup(descriptor)
        guard copy >= 0 else { throw Self.fail("Could not enumerate the shared folder.") }
        guard let stream = fdopendir(copy) else { close(copy); throw Self.fail("Could not enumerate the shared folder.") }
        defer { closedir(stream) }
        rewinddir(stream)
        var names: [String] = []
        while true {
            errno = 0
            guard let entry = readdir(stream) else {
                guard errno == 0 else { throw Self.fail("Shared-folder enumeration failed; refresh before continuing.") }
                return (names, false)
            }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) { String(cString: $0) }
            }
            if name == "." || name == ".." { continue }
            if names.count == limit { return (names, true) }
            names.append(name)
        }
    }
    func listing(_ binding: ArtifactProjectFolderBinding) throws -> ArtifactProjectListing {
        try withMailbox(binding) { descriptor in
            let inventory = try names(descriptor, limit: 2048)
            var files: [ArtifactProjectFile] = [], omitted = 0, truncated = inventory.truncated
            for name in inventory.names {
                var info = stat()
                guard !name.hasPrefix("."), !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                      fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0,
                      info.st_mode & S_IFMT == S_IFREG else { omitted += 1; continue }
                if files.count == 1024 { truncated = true; break }
                files.append(.init(name: name, identity: .init(info), byteCount: info.st_size))
            }
            return .init(files: files.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }, omitted: omitted, truncated: truncated)
        }
    }
    func read(_ file: ArtifactProjectFile, binding: ArtifactProjectFolderBinding, limit: Int) throws -> Data {
        guard limit > 0, limit <= 32 * 1024 * 1024, file.name == (file.name as NSString).lastPathComponent,
              file.name != ".", file.name != ".." else { throw Self.fail("Invalid project file selection.") }
        return try withMailbox(binding) { mailbox in
            let input = openat(mailbox, file.name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard input >= 0 else { throw Self.fail("Project file unavailable. Refresh the shared folder.") }
            defer { close(input) }
            var before = stat(), after = stat()
            guard fstat(input, &before) == 0, before.st_mode & S_IFMT == S_IFREG,
                  ArtifactFileIdentity(before) == file.identity, before.st_size == file.byteCount else {
                throw Self.fail("Project file changed or was replaced. Refresh before reading it.")
            }
            var bytes = Data(), buffer = [UInt8](repeating: 0, count: min(65_536, limit))
            while bytes.count < limit {
                let count = Darwin.read(input, &buffer, min(buffer.count, limit - bytes.count))
                if count < 0 && errno == EINTR { continue }
                guard count >= 0 else { throw Self.fail("Project file read failed.") }
                if count == 0 { break }
                bytes.append(contentsOf: buffer.prefix(count))
            }
            guard fstat(input, &after) == 0, before.st_size == after.st_size,
                  before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec, before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
                  before.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec, before.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec else {
                throw Self.fail("Project file changed during reading. Refresh before continuing.")
            }
            return bytes
        }
    }
    func create(_ document: ArtifactTextDocument, binding: ArtifactProjectFolderBinding) throws -> ArtifactProjectCreation {
        try withMailbox(binding) { mailbox in
            guard flock(mailbox, LOCK_EX) == 0 else { throw Self.fail("Could not lock the shared directory for native creation.") }
            defer { _ = flock(mailbox, LOCK_UN) }
            let inventory = try names(mailbox, limit: 2048)
            guard !inventory.truncated else { throw Self.fail("The shared folder is too large to check names safely. No file was created.") }
            guard !inventory.names.contains(where: { $0.compare(document.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
                throw Self.fail("A file or folder named \(document.name) already exists. Nothing was overwritten.")
            }
            let temporary = ".2041-create-\(UUID().uuidString)"
            let output = openat(mailbox, temporary, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard output >= 0 else { throw Self.fail("Cannot create a file in this project folder. Permissions were not changed.") }
            defer { close(output); _ = unlinkat(mailbox, temporary, 0) }
            try ArtifactFileBytes.writeVerified(document.data, to: output)
            let identity = try ArtifactFileIdentity.read(output)
            // Reopen and compare the current path immediately before the no-replace publication.
            try withMailbox(binding) { _ in }
            guard renameatx_np(mailbox, temporary, mailbox, document.name, UInt32(RENAME_EXCL)) == 0 else {
                throw Self.fail("Could not publish \(document.name); it may already exist. No existing file was overwritten.")
            }
            // No fallible work follows publication. External filesystem writes are not mediated by the app.
            return .init(file: .init(name: document.name, identity: identity, byteCount: Int64(document.data.count)),
                         digest: document.digest, url: binding.mailbox.appendingPathComponent(document.name))
        }
    }
}
