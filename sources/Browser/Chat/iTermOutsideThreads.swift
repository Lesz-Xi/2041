//
//  iTermOutsideThreads.swift
//  iTerm2
//
//  Threads started outside Sumi (docs/plans/2026-12-15-chat-mode.md, Phase
//  5c): each agent's own recent sessions, as the agent host lists them
//  (threads.list), shown in the sidebar for the folders kept as projects, and
//  continued in a chat by giving a new chat record the session to resume.
//  Sumi never reads Claude's or Codex's stores; the host asks their own code.
//

import Foundation

@MainActor
@objc(iTermOutsideThreads)
final class iTermOutsideThreads: NSObject {
    @objc static let shared = iTermOutsideThreads()
    /// Posted on the main queue when an agent's list has come in.
    @objc static let didChangeNotification = Notification.Name("iTermOutsideThreadsDidChange")
    /// The host channel the lists come back on: not a conversation.
    static let channel = "sumi.threads"
    /// How long a list is good for before it is asked for again.
    static let maximumAge: TimeInterval = 60
    static let limit = 50
    /// A session written to this recently may be open in its agent right now
    /// (a terminal, another app): the in-use guard. A guess from its time: the
    /// agents say nothing about who has a session open.
    nonisolated static let inUseWindow: TimeInterval = 5 * 60

    struct Entry: Equatable {
        var agent: String
        /// What session.start's resume takes: Claude's session id, Codex's thread id, Twin-Sparrow's session file.
        var resume: String
        var title: String
        var cwd: String
        /// Last active, in milliseconds since 1970.
        var updated: Double

        /// The sidebar's id for it: never a chat's (a chat's is a UUID).
        var threadID: String { "\(agent)|\(resume)" }

        func isInUse(at now: Date) -> Bool {
            return now.timeIntervalSince1970 * 1000 - updated < iTermOutsideThreads.inUseWindow * 1000
        }

        /// In use, Claude's and Codex's continue as a copy; Twin-Sparrow's
        /// can't be copied, so it waits until its agent is done with it.
        func canOpen(at now: Date) -> Bool {
            return agent != "twin-sparrow" || !isInUse(at: now)
        }
    }

    private(set) var entries: [String: [Entry]] = [:]
    private var askedAt: Date?
    private var listening = false

    /// Asks each agent this build can run for its sessions, at most once a minute.
    @objc func refreshIfStale() {
        if let askedAt, Date().timeIntervalSince(askedAt) < Self.maximumAge {
            return
        }
        askedAt = Date()
        if !listening {
            listening = true
            iTermAgentHost.shared.attach(Self.channel, page: ObjectIdentifier(self)) { [weak self] event in
                self?.receive(event)
            }
        }
        for agent in iTermChatStore.availableAgents() {
            _ = iTermAgentHost.shared.send(["type": "threads.list", "session": Self.channel, "agent": agent, "limit": Self.limit])
        }
    }

    func receive(_ event: [String: Any]) {
        guard event["type"] as? String == "threads",
              let agent = event["agent"] as? String, iTermChatStore.agents.contains(agent),
              let raw = event["entries"] as? [Any] else {
            return
        }
        let parsed = Array(raw.compactMap { Self.entry(agent: agent, from: $0) }.prefix(Self.limit))
        if entries[agent] != parsed {
            entries[agent] = parsed
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }

    /// One of the host's entries, held to its shape.
    static func entry(agent: String, from value: Any) -> Entry? {
        guard let dict = value as? [String: Any],
              let resume = dict["resume"] as? String, isResume(resume, agent: agent),
              let cwd = dict["cwd"] as? String, cwd.hasPrefix("/"), cwd.count <= 4096,
              let updated = (dict["updated"] as? NSNumber)?.doubleValue, updated.isFinite, updated > 0 else {
            return nil
        }
        let title = iTermChatStore.title(from: dict["title"] as? String ?? "") ?? "Untitled"
        return Entry(agent: agent, resume: resume, title: title, cwd: cwd, updated: updated)
    }

    /// What each agent's resume looks like: a Twin-Sparrow session file, or an id.
    static func isResume(_ resume: String, agent: String) -> Bool {
        switch agent {
        case "twin-sparrow":
            return resume.hasPrefix("/") && resume.hasSuffix(".jsonl") && !resume.contains("/../") && resume.count <= 4096
        default:
            return resume.range(of: #"^[A-Za-z0-9][A-Za-z0-9_-]{0,127}\z"#, options: .regularExpression) != nil
        }
    }

    /// The sessions not already continued as one of Sumi's chats (`chats`, as
    /// iTermChatStore.recentThreads gives them), newest first, as the sidebar
    /// takes them, with the agent, `outside`, and whether each is in use and
    /// can be opened.
    @objc(threadRowsExcludingChats:)
    func threadRows(excludingChats chats: [[String: Any]]) -> [[String: Any]] {
        return threadRows(excludingChats: chats, now: Date())
    }

    func threadRows(excludingChats chats: [[String: Any]], now: Date) -> [[String: Any]] {
        let continued = Set(chats.compactMap { chat -> String? in
            guard let agent = chat["agent"] as? String, let resume = chat["resume"] as? String else {
                return nil
            }
            return "\(agent)|\(resume)"
        })
        return entries.values.joined()
            .filter { !continued.contains($0.threadID) }
            .sorted { $0.updated > $1.updated }
            .map { entry in
                [
                    "id": entry.threadID,
                    "title": entry.title,
                    "cwd": entry.cwd,
                    "updated": entry.updated.rounded(),
                    "agent": entry.agent,
                    "outside": true,
                    "inUse": entry.isInUse(at: now),
                    "canOpen": entry.canOpen(at: now),
                ]
            }
    }

    /// Continues a session in a new chat: its record resumes it, or, while
    /// the session is in use elsewhere, a copy of it, so the original is never
    /// written by two at once. The chat's id, or nil when there's no such
    /// session or it can't be opened yet (Twin-Sparrow's, in use).
    @objc(chatIDForThreadID:)
    func chatID(forThreadID threadID: String) -> String? {
        return chatID(forThreadID: threadID, now: Date())
    }

    func chatID(forThreadID threadID: String, now: Date) -> String? {
        guard let entry = entries.values.joined().first(where: { $0.threadID == threadID }) else {
            return nil
        }
        // Already continued (opened in another window since the last list): that chat.
        if let record = iTermChatStore.recentRecords(limit: Int.max).first(where: { $0.agent == entry.agent && $0.resume == entry.resume }) {
            return record.id
        }
        guard entry.canOpen(at: now) else {
            return nil
        }
        return iTermChatStore.createChat(inDirectory: entry.cwd, agent: entry.agent, resume: entry.resume, title: entry.title,
                                         updated: Date(timeIntervalSince1970: entry.updated / 1000),
                                         fork: entry.isInUse(at: now))
    }
}
