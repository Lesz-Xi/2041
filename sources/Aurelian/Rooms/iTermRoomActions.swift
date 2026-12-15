//
//  iTermRoomActions.swift
//  2041
//
//  Where rooms live and what asking about them looks like (plan 2026-12-15,
//  Phase 2). Rooms are in ~/2041/Rooms; the registry, the archive of their
//  .context folders and Chief's templates are in 2041's Application Support.
//  Archiving asks first, says what stays and what goes, and asks again
//  before anything uncommitted would be lost.
//

import AppKit

enum iTermRooms {
    /// 2041's folder in Application Support. When it can't be found or made
    /// (the app has warned already), a folder of 2041's own in the user's
    /// temporary folder, so nothing that writes here is ever handed nil.
    static var supportFolder: URL {
        if let path = FileManager.default.applicationSupportDirectory(), !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("2041-support", isDirectory: true)
    }

    /// Where briefs are drafted and sealed.
    static var briefsFolder: URL {
        return supportFolder.appendingPathComponent("Briefs", isDirectory: true)
    }

    static var roomsRoot: URL {
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("2041/Rooms", isDirectory: true)
    }

    static var archiveRoot: URL {
        return supportFolder.appendingPathComponent("Rooms/Archive", isDirectory: true)
    }

    static var templatesFolder: URL {
        return supportFolder.appendingPathComponent(iTermRoomTemplates.folderName, isDirectory: true)
    }

    static func factory() -> iTermRoomFactory {
        return iTermRoomFactory(roomsRoot: roomsRoot)
    }
}

/// 2041's folders for Objective-C, never nil (iTermRooms.supportFolder).
@objc(iTermAurelianFolders)
final class iTermAurelianFolders: NSObject {
    @objc static var briefs: String {
        return iTermRooms.briefsFolder.path
    }
}

extension iTermRoomsStore {
    /// The app's rooms.
    @objc static let shared = iTermRoomsStore(folder: iTermRooms.supportFolder.appendingPathComponent("Rooms", isDirectory: true))
}

@objc(iTermRoomActions)
final class iTermRoomActions: NSObject {
    private static let queue = DispatchQueue(label: "com.aurelian.rooms.archive", qos: .userInitiated)

    /// Archives a room after asking. A room with a tab still open is not
    /// archived: Chief is told to close it first. `completion` runs on main
    /// once the room is gone from the registry.
    @objc(archiveRoom:window:liveTabs:completion:)
    static func archiveRoom(_ id: String, window: NSWindow?, liveTabs: Bool, completion: @escaping () -> Void) {
        guard let room = iTermRoomsStore.shared.room(id: id) else { return }
        if liveTabs {
            present(message: "Close “\(room.title)” first.",
                    detail: "A tab is still open in this room. Close it, then archive the room.",
                    buttons: ["OK"],
                    window: window) { _ in }
            return
        }
        let detail: String
        switch room.kind {
        case .worktree:
            detail = "Its worktree is removed. The branch \(room.branch ?? "") stays, and its .context folder (its finding and attachments) is kept in 2041’s archive."
        case .clone:
            detail = "The copy goes to the Trash. Its .context folder (its finding and attachments) is kept in 2041’s archive. The original folder is not touched."
        }
        present(message: "Archive “\(room.title)”?", detail: detail, buttons: ["Archive", "Cancel"], window: window) { choice in
            guard choice == 0 else { return }
            run(room, force: false, window: window, completion: completion)
        }
    }

    private static func run(_ room: iTermRoom, force: Bool, window: NSWindow?, completion: @escaping () -> Void) {
        queue.async {
            let outcome: Result<iTermRoomFactory.ArchiveResult, iTermRoomFailure>
            do {
                outcome = .success(try iTermRooms.factory().archive(room, archiveRoot: iTermRooms.archiveRoot, force: force))
            } catch let failure as iTermRoomFailure {
                outcome = .failure(failure)
            } catch {
                outcome = .failure(.writeFailed(error.localizedDescription))
            }
            DispatchQueue.main.async {
                switch outcome {
                case .success(.archived):
                    iTermRoomsStore.shared.remove(id: room.id)
                    completion()
                case .success(.needsConfirmation(let changed, let ignored)):
                    let (message, detail) = confirmation(for: room, changed: changed, ignored: ignored)
                    present(message: message, detail: detail, buttons: ["Archive Anyway", "Cancel"], window: window) { choice in
                        if choice == 0 {
                            run(room, force: true, window: window, completion: completion)
                        }
                    }
                case .failure(let failure):
                    present(message: "“\(room.title)” was not archived.",
                            detail: failure.message,
                            buttons: ["OK"],
                            window: window) { _ in }
                }
            }
        }
    }

    /// What archiving would lose, said before it is lost: uncommitted changes,
    /// and files git ignores (a worktree's removal deletes those silently).
    static func confirmation(for room: iTermRoom, changed: [String], ignored: [String]) -> (String, String) {
        let kept = "Its .context folder (its finding and attachments) is kept in 2041’s archive."
        let branch = room.branch ?? ""
        switch (changed.isEmpty, ignored.isEmpty) {
        case (false, true):
            return ("“\(room.title)” has changes that were never committed.",
                    "Archiving removes them: \(listed(changed)). The branch \(branch) keeps only what was committed. \(kept)")
        case (true, false):
            return ("“\(room.title)” has files git ignores.",
                    "Archiving deletes them with the worktree: \(listed(ignored)). They are in no branch. \(kept)")
        default:
            return ("“\(room.title)” has uncommitted changes and files git ignores.",
                    "Archiving removes the changes (\(listed(changed))) and deletes the ignored files (\(listed(ignored))). The branch \(branch) keeps only what was committed. \(kept)")
        }
    }

    /// The first few paths, then how many more.
    static func listed(_ paths: [String], showing limit: Int = 5) -> String {
        let shown = paths.prefix(limit).joined(separator: ", ")
        let more = paths.count - min(paths.count, limit)
        return more > 0 ? "\(shown) and \(more) more" : shown
    }

    /// Opens Chief's templates folder in the Finder, seeding it the first time.
    @objc static func revealTemplatesFolder() {
        let folder = iTermRooms.templatesFolder
        iTermRoomTemplates.seedIfMissing(folder)
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }

    private static func present(message: String,
                                detail: String,
                                buttons: [String],
                                window: NSWindow?,
                                handler: @escaping (Int) -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        for title in buttons {
            alert.addButton(withTitle: title)
        }
        if buttons.first?.hasPrefix("Archive") == true, buttons.count > 1 {
            alert.buttons.first?.hasDestructiveAction = true
        }
        let respond: (NSApplication.ModalResponse) -> Void = { response in
            handler(response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue)
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: respond)
        } else {
            respond(alert.runModal())
        }
    }
}
