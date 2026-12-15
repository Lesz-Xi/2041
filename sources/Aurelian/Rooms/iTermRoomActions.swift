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
    static var supportFolder: URL {
        let path = FileManager.default.applicationSupportDirectory() ?? NSTemporaryDirectory()
        return URL(fileURLWithPath: path, isDirectory: true)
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
                case .success(.dirty):
                    present(message: "“\(room.title)” has changes that were never committed.",
                            detail: "Archiving removes them. The branch \(room.branch ?? "") keeps only what was committed.",
                            buttons: ["Archive Anyway", "Cancel"],
                            window: window) { choice in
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
