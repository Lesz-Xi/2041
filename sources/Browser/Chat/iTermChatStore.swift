//
//  iTermChatStore.swift
//  iTerm2
//
//  A chat's record: what Sumi needs to show it and to continue it
//  (docs/plans/2026-12-15-chat-mode.md, Phase 3). One JSON file per chat in
//  Application Support/Chats/<id>.json. It holds where the chat runs, which
//  agent runs it, and the agent's own token for resuming it; never a
//  credential, and never the conversation itself, which stays with the agent.
//

import Foundation

struct iTermChatRecord: Codable, Equatable {
    var id: String
    /// "twin-sparrow" or "claude".
    var agent: String
    /// The folder the agent works in.
    var cwd: String
    var created: Date
    /// session.started's `resume`: the agent's token for continuing.
    var resume: String?
}

@objc(iTermChatStore)
final class iTermChatStore: NSObject {
    static let agents: Set<String> = ["twin-sparrow", "claude"]

    /// Overridden by tests; Application Support/Chats otherwise.
    static var directoryOverride: URL?

    static func directory() -> URL? {
        if let directoryOverride {
            return directoryOverride
        }
        guard let support = FileManager.default.applicationSupportDirectory(), !support.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: support).appendingPathComponent("Chats", isDirectory: true)
    }

    private static func file(for id: String) -> URL? {
        guard UUID(uuidString: id)?.uuidString == id else {
            return nil
        }
        return directory()?.appendingPathComponent("\(id).json")
    }

    static func load(_ id: String) -> iTermChatRecord? {
        guard let url = file(for: id),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let record = try? decoder.decode(iTermChatRecord.self, from: data),
              record.id == id,
              agents.contains(record.agent),
              record.cwd.hasPrefix("/") else {
            return nil
        }
        return record
    }

    @discardableResult
    static func save(_ record: iTermChatRecord) -> Bool {
        guard let url = file(for: record.id), let directory = directory() else {
            return false
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoder.encode(record).write(to: url, options: .atomic)
            return true
        } catch {
            DLog("Chat store: couldn't save \(record.id): \(error)")
            return false
        }
    }

    /// The agents a new chat can use in this build, in menu order: Twin-Sparrow
    /// always; Claude when the app carries its Agent SDK (a build step copies
    /// it from agent-host/node_modules; docs/plans/2026-12-15-chat-mode.md, Phase 4).
    @objc static func availableAgents() -> [String] {
        var agents = ["twin-sparrow"]
        if let resources = Bundle.main.resourceURL {
            let sdk = resources.appendingPathComponent("agent-host/node_modules/@anthropic-ai/claude-agent-sdk/sdk.mjs")
            if FileManager.default.fileExists(atPath: sdk.path) {
                agents.append("claude")
            }
        }
        return agents
    }

    /// The folder a chat runs in, or nil when there's no such chat.
    @objc(directoryForChatID:)
    static func directory(forChatID id: String) -> String? {
        return load(id)?.cwd
    }

    /// A new chat in `directory`, saved; its id, or nil when it couldn't be.
    @objc(createChatInDirectory:agent:)
    static func createChat(inDirectory directory: String, agent: String) -> String? {
        guard directory.hasPrefix("/"), agents.contains(agent) else {
            return nil
        }
        let record = iTermChatRecord(id: UUID().uuidString, agent: agent, cwd: directory, created: Date(), resume: nil)
        return save(record) ? record.id : nil
    }
}
