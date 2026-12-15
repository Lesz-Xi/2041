//
//  iTermRoomAgentRoomsBackend.swift
//  2041
//
//  Phase 4, agent control: the service's rooms are 2041's rooms. A room an
//  agent asks for is made as Create's Room makes one (iTermRoomFactory), with
//  the brief written to its .context, recorded in the store with who made it.
//  The store belongs to the main thread; `onMain` takes each touch of it there.
//
//  No AppKit: tested on its own (tests/aurelian_room_agent_native.swift).
//

import Foundation

final class iTermRoomAgentRoomsBackend: iTermRoomAgentBackend {
    static let briefFileName = "brief.md"

    private let factory: iTermRoomFactory
    private let store: iTermRoomsStore
    private let templatesFolder: URL
    private let archiveRoot: URL
    private let onMain: (() -> Void) -> Void

    init(factory: iTermRoomFactory, store: iTermRoomsStore, templatesFolder: URL, archiveRoot: URL,
         onMain: @escaping (() -> Void) -> Void) {
        self.factory = factory
        self.store = store
        self.templatesFolder = templatesFolder
        self.archiveRoot = archiveRoot
        self.onMain = onMain
    }

    func templateNames() -> [String] {
        return templates().map(\.name)
    }

    func rooms() -> [iTermRoom] {
        var rooms: [iTermRoom] = []
        onMain { rooms = self.store.rooms }
        return rooms
    }

    func makeRoom(folder: String, projectTitle: String, title: String, template: String,
                  brief: String?, madeBy: String) throws -> iTermRoom {
        guard let chosen = templates().first(where: { $0.name == template }) else {
            throw iTermRoomFailure.unavailable("No template named \(template).")
        }
        var room = try factory.makeRoom(folder: folder, projectTitle: projectTitle, title: title, template: chosen)
        room.madeBy = madeBy
        if let brief {
            // The template's instruction first, as Create's Room writes a prompt.
            let text = [chosen.instruction, brief].filter { !$0.isEmpty }.joined(separator: "\n\n")
            let file = URL(fileURLWithPath: room.contextPath).appendingPathComponent(Self.briefFileName)
            do {
                try Data(text.utf8).write(to: file, options: [.withoutOverwriting])
            } catch {
                // Take back the half-made room, as Create's Room does.
                _ = try? factory.archive(room, archiveRoot: archiveRoot, force: true)
                throw iTermRoomFailure.writeFailed(error.localizedDescription)
            }
        }
        onMain { self.store.add(room) }
        return room
    }

    func finish(roomID: String) {
        onMain { self.store.setFinished(true, forRoom: roomID) }
    }

    private func templates() -> [iTermRoomTemplate] {
        iTermRoomTemplates.seedIfMissing(templatesFolder)
        return iTermRoomTemplates.load(from: templatesFolder)
    }
}
