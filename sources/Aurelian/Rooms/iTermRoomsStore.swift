//
//  iTermRoomsStore.swift
//  2041
//
//  The rooms (plan 2026-12-15, Phase 2). A room is a copy of a folder (a git
//  worktree on a room/ branch, or an APFS clone of a plain folder) where an
//  agent works apart from the original, leaving its finding in the room's
//  .context folder. This registry is the list the sidebar shows: its order,
//  each room's facts and whether it is finished. It holds no sessions; which
//  tabs are in a room is decided by their working folder, so it survives a
//  relaunch without anything new stored on tabs.
//
//  Stored as Rooms/rooms.json in 2041's Application Support, written
//  atomically. Main thread only.
//

import Foundation

struct iTermRoom: Codable, Equatable {
    enum Kind: String, Codable {
        case worktree
        case clone
    }

    let id: String
    let title: String
    let template: String
    /// The finding's file in the work folder's .context, or nil.
    let resultFile: String?
    let kind: Kind
    /// The room's own folder: the worktree or the clone.
    let path: String
    /// Where the agent runs: `path`, or the part of it matching the folder
    /// the brief was written for (a subfolder of a repository).
    let workPath: String
    /// The folder the brief was written for.
    let sourcePath: String
    /// Worktree: the repository it was added to (its top level).
    let repositoryPath: String?
    /// Worktree: its branch (room/<slug>).
    let branch: String?
    /// What it started from: a branch name, or a short commit.
    let base: String?
    let projectTitle: String
    let createdAt: Date
    var finishedAt: Date?
    /// Who made it, when an agent asked for it (Phase 4): the agent and its
    /// project. Nil when Chief made it. Older rooms.json files have no such key.
    var madeBy: String?

    var contextPath: String {
        return (workPath as NSString).appendingPathComponent(".context")
    }

    var resultPath: String? {
        return resultFile.map { (contextPath as NSString).appendingPathComponent($0) }
    }

    /// The finding exists and was written after the room was made, so a copy
    /// that came with a cloned folder does not count.
    func hasFinding(fileManager: FileManager = .default) -> Bool {
        guard let resultPath,
              let attributes = try? fileManager.attributesOfItem(atPath: resultPath),
              let modified = attributes[.modificationDate] as? Date else {
            return false
        }
        return modified >= createdAt.addingTimeInterval(-1)
    }

    func contains(path candidate: String) -> Bool {
        let standardized = (candidate as NSString).standardizingPath
        return standardized == path || standardized.hasPrefix(path + "/")
    }
}

@objc(iTermRoomsStore)
final class iTermRoomsStore: NSObject {
    static let version = 1
    /// Posted after every change, so each window's sidebar draws it (an agent
    /// can make a room while no window is acting).
    @objc static let didChangeNotification = Notification.Name("iTermRoomsStoreDidChange")

    let fileURL: URL
    private(set) var rooms: [iTermRoom] = []

    init(folder: URL) {
        fileURL = folder.appendingPathComponent("rooms.json")
        super.init()
        load()
    }

    // MARK: - Reading

    func room(id: String) -> iTermRoom? {
        return rooms.first { $0.id == id }
    }

    /// The room whose folder holds `path`, for filing a tab under it.
    @objc(roomIdentifierContainingPath:)
    func roomIdentifier(containingPath path: String?) -> String? {
        guard let path, path.hasPrefix("/") else { return nil }
        return rooms.first { $0.contains(path: path) }?.id
    }

    /// The sidebar's rows, in order. `sessionStates` maps a room's id to what
    /// its tabs say: {"live": count, "waiting": the reason one needs you ("" for none)}.
    @objc(sidebarRowsWithSessionStates:)
    func sidebarRows(sessionStates: [String: [String: Any]]) -> [[String: Any]] {
        return rooms.map { room in
            let state = sessionStates[room.id] ?? [:]
            let live = (state["live"] as? NSNumber)?.intValue ?? 0
            let waiting = state["waiting"] as? String
            let finding = room.hasFinding()
            let phase: String
            if let waiting, !waiting.isEmpty {
                phase = "waiting"
            } else if live > 0 {
                phase = "working"
            } else if finding || room.finishedAt != nil {
                phase = "finished"
            } else {
                phase = "idle"
            }
            var row: [String: Any] = [
                "id": room.id,
                "title": room.title,
                "subtitle": "\(room.projectTitle) · \(room.branch ?? "copy")" + (room.madeBy == nil ? "" : " · by an agent"),
                "state": phase,
                "finding": finding,
            ]
            if let waiting, !waiting.isEmpty {
                row["reason"] = waiting
            }
            return row
        }
    }

    /// What a row's menu needs to know about a room; nil when it is gone.
    @objc(detailsForRoom:)
    func details(forRoom id: String) -> [String: Any]? {
        guard let room = room(id: id) else { return nil }
        var details: [String: Any] = [
            "title": room.title,
            "path": room.path,
            "workPath": room.workPath,
            "kind": room.kind.rawValue,
            "finished": room.finishedAt != nil,
            "hasFinding": room.hasFinding(),
        ]
        details["branch"] = room.branch
        details["resultPath"] = room.resultPath
        details["madeBy"] = room.madeBy
        return details
    }

    // MARK: - Writing

    func add(_ room: iTermRoom) {
        rooms.removeAll { $0.id == room.id }
        rooms.insert(room, at: 0)
        save()
    }

    @discardableResult
    func remove(id: String) -> iTermRoom? {
        guard let index = rooms.firstIndex(where: { $0.id == id }) else { return nil }
        let room = rooms.remove(at: index)
        save()
        return room
    }

    @objc(setFinished:forRoom:)
    func setFinished(_ finished: Bool, forRoom id: String) {
        guard let index = rooms.firstIndex(where: { $0.id == id }) else { return }
        rooms[index].finishedAt = finished ? Date() : nil
        save()
    }

    /// The sidebar's drag: rooms it names go in that order, the rest follow.
    @objc(reorderRoomsWithIdentifiers:)
    func reorder(_ ids: [String]) {
        var rank: [String: Int] = [:]
        for (index, id) in ids.enumerated() where rank[id] == nil {
            rank[id] = index
        }
        let named = rooms.filter { rank[$0.id] != nil }.sorted { rank[$0.id]! < rank[$1.id]! }
        let rest = rooms.filter { rank[$0.id] == nil }
        let next = named + rest
        guard next != rooms else { return }
        rooms = next
        save()
    }

    // MARK: - Storage

    private struct File: Codable {
        let version: Int
        let rooms: [iTermRoom]
    }

    private static func coder() -> (JSONEncoder, JSONDecoder) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (encoder, decoder)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let file = try? Self.coder().1.decode(File.self, from: data), file.version <= Self.version else {
            // Unreadable or newer: keep it as it is and start empty, never overwrite it blind.
            let aside = fileURL.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            return
        }
        rooms = file.rooms
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try Self.coder().0.encode(File(version: Self.version, rooms: rooms))
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            XLog("Rooms: could not save the registry: \(error)")
        }
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
