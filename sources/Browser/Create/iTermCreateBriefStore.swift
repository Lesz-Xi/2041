//
//  iTermCreateBriefStore.swift
//  2041
//
//  A brief's files (plan 2026-12-15, Phase 1). A draft is a folder under
//  Briefs/ in 2041's Application Support. Each attached file is copied into it,
//  never moved or linked, so the agent reads a copy that cannot change under it
//  and the original is never touched. A dropped folder is not copied: the agent
//  is given its path. Sealing a draft writes the prompt the agent starts with
//  and a record of the brief, and starts the next draft. Drafts never sealed
//  are removed after a week; sealed briefs stay, because a resumed agent may
//  still read them.
//
//  Confinement: one store is used from one serial queue (its view's). It does
//  no locking of its own.
//

import Foundation
import UniformTypeIdentifiers

struct iTermCreateBriefAttachment: Equatable {
    enum Kind: String {
        case image
        case file
        case folder
    }

    let id: String
    /// The name Chief sees: the original's own name.
    let name: String
    let kind: Kind
    /// The copy in the draft folder, or the folder itself for a folder.
    let path: String
    /// What was attached (symlinks resolved), so the same thing is not attached twice.
    let source: String
    /// Zero for a folder.
    let byteCount: Int64
}

struct iTermCreateBriefLimits: Equatable {
    var maxFileBytes: Int64 = 50 * 1024 * 1024
    var maxTotalBytes: Int64 = 200 * 1024 * 1024
    var maxItems = 20
    var maxTextCharacters = 32_000

    static let standard = iTermCreateBriefLimits()
}

enum iTermCreateBriefRefusal: Error, Equatable {
    case tooMany(limit: Int)
    case fileTooLarge(name: String, limitBytes: Int64)
    case totalTooLarge(limitBytes: Int64)
    case alreadyAttached(name: String)
    case unreadable(name: String)
    case notFileOrFolder(name: String)
    case emptyText
    case textTooLong(limit: Int)
    case writeFailed(reason: String)

    /// What Chief is told, in plain words.
    var message: String {
        switch self {
        case .tooMany(let limit):
            return "A brief holds \(limit) attachments at most."
        case .fileTooLarge(let name, let limit):
            return "“\(name)” is larger than \(Self.megabytes(limit)), the most one attachment can be."
        case .totalTooLarge(let limit):
            return "Together the attachments would pass \(Self.megabytes(limit)), the most a brief can hold."
        case .alreadyAttached(let name):
            return "“\(name)” is already attached."
        case .unreadable(let name):
            return "“\(name)” could not be read."
        case .notFileOrFolder(let name):
            return "“\(name)” is not a file or a folder."
        case .emptyText:
            return "Write the brief first."
        case .textTooLong(let limit):
            return "A brief is \(limit) characters at most."
        case .writeFailed(let reason):
            return "The brief could not be saved: \(reason)"
        }
    }

    private static func megabytes(_ bytes: Int64) -> String {
        return "\(bytes / (1024 * 1024)) MB"
    }
}

final class iTermCreateBriefStore {
    static let promptFileName = "prompt.md"
    static let recordFileName = "brief.json"
    static let attachmentsFolderName = "attachments"
    /// Drafts left unsealed this long are removed when a store opens.
    static let abandonedDraftAge: TimeInterval = 7 * 24 * 60 * 60

    let root: URL
    let limits: iTermCreateBriefLimits
    private let fileManager: FileManager
    /// The draft this store is writing. It is open (`openDrafts`) for as long
    /// as the store holds it, whichever window the store belongs to.
    private(set) var draftID: String {
        didSet {
            Self.openDrafts.replace(oldValue, with: draftID)
        }
    }
    private(set) var attachments: [iTermCreateBriefAttachment] = []

    /// Every draft a store in this process holds now. Pruning never removes
    /// one, however old: a brief can stay open in one window for days while
    /// another window opens Create.
    static let openDrafts = iTermCreateOpenDrafts()

    init(root: URL,
         limits: iTermCreateBriefLimits = .standard,
         fileManager: FileManager = .default,
         now: Date = Date()) {
        self.root = root.standardizedFileURL
        self.limits = limits
        self.fileManager = fileManager
        draftID = UUID().uuidString
        Self.openDrafts.insert(draftID)
        Self.pruneAbandonedDrafts(in: self.root, olderThan: Self.abandonedDraftAge, now: now, fileManager: fileManager)
    }

    deinit {
        Self.openDrafts.remove(draftID)
    }

    var draftFolder: URL {
        return root.appendingPathComponent(draftID, isDirectory: true)
    }

    var totalBytes: Int64 {
        return attachments.reduce(0) { $0 + $1.byteCount }
    }

    // MARK: - Attaching

    /// Attaches a file (copied) or a folder (by path). Symlinks are followed;
    /// anything that is neither a regular file nor a folder is refused.
    @discardableResult
    func addItem(at url: URL) throws -> iTermCreateBriefAttachment {
        let shownName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        guard attachments.count < limits.maxItems else {
            throw iTermCreateBriefRefusal.tooMany(limit: limits.maxItems)
        }
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        guard let values = try? resolved.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey]) else {
            throw iTermCreateBriefRefusal.unreadable(name: shownName)
        }
        guard !attachments.contains(where: { $0.source == resolved.path }) else {
            throw iTermCreateBriefRefusal.alreadyAttached(name: shownName)
        }
        if values.isDirectory == true {
            let attachment = iTermCreateBriefAttachment(id: UUID().uuidString,
                                                        name: shownName,
                                                        kind: .folder,
                                                        path: resolved.path,
                                                        source: resolved.path,
                                                        byteCount: 0)
            attachments.append(attachment)
            return attachment
        }
        guard values.isRegularFile == true else {
            throw iTermCreateBriefRefusal.notFileOrFolder(name: shownName)
        }
        try checkRoom(forBytes: Int64(values.fileSize ?? 0), name: shownName)
        let id = UUID().uuidString
        let destination = try attachmentFolder(id).appendingPathComponent(Self.safeName(shownName))
        do {
            // On APFS this is a clone: instant, and no space until either side changes.
            try fileManager.copyItem(at: resolved, to: destination)
        } catch {
            removeAttachmentFolder(id)
            throw iTermCreateBriefRefusal.unreadable(name: shownName)
        }
        // The original may have grown between the check and the copy: hold the copy to the limits too.
        let copied = Int64((try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        do {
            try checkRoom(forBytes: copied, name: shownName)
        } catch {
            removeAttachmentFolder(id)
            throw error
        }
        let attachment = iTermCreateBriefAttachment(id: id,
                                                    name: shownName,
                                                    kind: Self.kind(of: destination),
                                                    path: destination.path,
                                                    source: resolved.path,
                                                    byteCount: copied)
        attachments.append(attachment)
        return attachment
    }

    /// Attaches a picture that exists only on the clipboard, as a PNG.
    @discardableResult
    func addImage(pngData: Data, name: String) throws -> iTermCreateBriefAttachment {
        guard attachments.count < limits.maxItems else {
            throw iTermCreateBriefRefusal.tooMany(limit: limits.maxItems)
        }
        let shownName = Self.safeName(name)
        try checkRoom(forBytes: Int64(pngData.count), name: shownName)
        let id = UUID().uuidString
        let destination = try attachmentFolder(id).appendingPathComponent(shownName)
        do {
            // A fresh folder per attachment: refuse to replace, rather than write atomically
            // (Foundation traps when the two are combined).
            try pngData.write(to: destination, options: [.withoutOverwriting])
        } catch {
            removeAttachmentFolder(id)
            throw iTermCreateBriefRefusal.writeFailed(reason: error.localizedDescription)
        }
        let attachment = iTermCreateBriefAttachment(id: id,
                                                    name: shownName,
                                                    kind: .image,
                                                    path: destination.path,
                                                    source: destination.path,
                                                    byteCount: Int64(pngData.count))
        attachments.append(attachment)
        return attachment
    }

    /// A name for the next pasted picture that no attachment has yet.
    func nextPastedImageName() -> String {
        let taken = Set(attachments.map(\.name))
        if !taken.contains("Pasted image.png") {
            return "Pasted image.png"
        }
        var n = 2
        while taken.contains("Pasted image \(n).png") {
            n += 1
        }
        return "Pasted image \(n).png"
    }

    @discardableResult
    func removeAttachment(id: String) -> Bool {
        guard let index = attachments.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let attachment = attachments.remove(at: index)
        if attachment.kind != .folder {
            removeAttachmentFolder(attachment.id)
        }
        return true
    }

    // MARK: - Sealing

    /// Checks a brief's text against the limits; returns it trimmed.
    func validatedText(_ raw: String) throws -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw iTermCreateBriefRefusal.emptyText
        }
        guard text.count <= limits.maxTextCharacters else {
            throw iTermCreateBriefRefusal.textTooLong(limit: limits.maxTextCharacters)
        }
        return text
    }

    /// Writes the prompt the agent is started with and the brief's record,
    /// then starts the next draft. Returns the prompt file.
    func seal(prompt: String, record: [String: String]) throws -> URL {
        let folder = draftFolder
        let promptURL = folder.appendingPathComponent(Self.promptFileName)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try Data(prompt.utf8).write(to: promptURL, options: [.atomic])
            var json: [String: Any] = record
            json["version"] = 1
            json["sealedAt"] = ISO8601DateFormatter().string(from: Date())
            json["attachments"] = attachments.map { ["name": $0.name, "kind": $0.kind.rawValue, "path": $0.path] }
            let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: folder.appendingPathComponent(Self.recordFileName), options: [.atomic])
        } catch {
            throw iTermCreateBriefRefusal.writeFailed(reason: error.localizedDescription)
        }
        startNextDraft()
        return promptURL
    }

    /// Forgets the draft and removes its copies.
    func discardDraft() {
        try? fileManager.removeItem(at: draftFolder)
        startNextDraft()
    }

    private func startNextDraft() {
        attachments = []
        draftID = UUID().uuidString
    }

    // MARK: - Helpers

    private func checkRoom(forBytes bytes: Int64, name: String) throws {
        guard bytes <= limits.maxFileBytes else {
            throw iTermCreateBriefRefusal.fileTooLarge(name: name, limitBytes: limits.maxFileBytes)
        }
        guard totalBytes + bytes <= limits.maxTotalBytes else {
            throw iTermCreateBriefRefusal.totalTooLarge(limitBytes: limits.maxTotalBytes)
        }
    }

    private func attachmentFolder(_ id: String) throws -> URL {
        let folder = draftFolder
            .appendingPathComponent(Self.attachmentsFolderName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw iTermCreateBriefRefusal.writeFailed(reason: error.localizedDescription)
        }
        return folder
    }

    private func removeAttachmentFolder(_ id: String) {
        let folder = draftFolder
            .appendingPathComponent(Self.attachmentsFolderName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        try? fileManager.removeItem(at: folder)
    }

    static func kind(of url: URL) -> iTermCreateBriefAttachment.Kind {
        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) {
            return .image
        }
        return .file
    }

    /// A leaf name that is safe to create: no separators, no control
    /// characters, no leading dots, at most 120 characters (its extension kept).
    static func safeName(_ raw: String) -> String {
        var cleaned = String(raw.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar) && scalar != "/" && scalar != ":"
        })
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        if cleaned.isEmpty {
            return "attachment"
        }
        let limit = 120
        if cleaned.count <= limit {
            return cleaned
        }
        let ext = (cleaned as NSString).pathExtension
        if !ext.isEmpty && ext.count < 16 {
            return String(cleaned.prefix(limit - ext.count - 1)) + "." + ext
        }
        return String(cleaned.prefix(limit))
    }

    /// Removes drafts (folders named by a UUID, with no record) older than
    /// `age`. Sealed briefs and anything else in the folder are left alone.
    /// Removes drafts (folders named by a UUID, with no record) left alone
    /// longer than `age`: not open in any store of this process, and nothing in
    /// them changed since. A folder's own date moves only when an entry is
    /// added to it directly, so the newest date anywhere inside it is used.
    static func pruneAbandonedDrafts(in root: URL, olderThan age: TimeInterval, now: Date, fileManager: FileManager) {
        guard let entries = try? fileManager.contentsOfDirectory(at: root,
                                                                 includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                                                                 options: [.skipsHiddenFiles]) else {
            return
        }
        for entry in entries {
            guard UUID(uuidString: entry.lastPathComponent) != nil,
                  !openDrafts.contains(entry.lastPathComponent),
                  let values = try? entry.resourceValues(forKeys: [.isDirectoryKey]),
                  values.isDirectory == true,
                  !fileManager.fileExists(atPath: entry.appendingPathComponent(recordFileName).path),
                  let modified = newestModification(in: entry, fileManager: fileManager),
                  now.timeIntervalSince(modified) > age else {
                continue
            }
            try? fileManager.removeItem(at: entry)
        }
    }

    /// The newest modification date of a folder and everything in it. A draft
    /// holds at most a few copied files, so the walk is short.
    static func newestModification(in folder: URL, fileManager: FileManager) -> Date? {
        var newest = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let walk = fileManager.enumerator(at: folder, includingPropertiesForKeys: keys, options: []) else {
            return newest
        }
        for case let item as URL in walk {
            if let date = (try? item.resourceValues(forKeys: Set(keys)))?.contentModificationDate,
               newest.map({ date > $0 }) ?? true {
                newest = date
            }
        }
        return newest
    }
}

/// The drafts open now, across every window's store; thread-safe.
final class iTermCreateOpenDrafts {
    private let lock = NSLock()
    private var ids = Set<String>()

    func insert(_ id: String) {
        lock.lock()
        ids.insert(id)
        lock.unlock()
    }

    func remove(_ id: String) {
        lock.lock()
        ids.remove(id)
        lock.unlock()
    }

    func replace(_ old: String, with new: String) {
        lock.lock()
        ids.remove(old)
        ids.insert(new)
        lock.unlock()
    }

    func contains(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return ids.contains(id)
    }
}
