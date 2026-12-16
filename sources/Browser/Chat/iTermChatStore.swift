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
    /// Continue `resume` as a copy (the in-use guard): it was being written
    /// elsewhere when the chat was made. Cleared once the copy has its own
    /// `resume`; nil otherwise.
    var fork: Bool?
    /// The model the chat asks for; nil for the agent's own default.
    var model: String?
    /// The effort it runs at (the model card); nil for the model's default.
    var effort: String?
    /// What the sidebar calls it: the first request, on one line.
    var title: String?
    /// When it last did something: a request, or a turn's end.
    var updated: Date?
}

@objc(iTermChatStore)
final class iTermChatStore: NSObject {
    static let agents: Set<String> = ["twin-sparrow", "claude", "codex"]
    /// Posted on the main queue when a chat's title or time changes.
    @objc static let didChangeNotification = Notification.Name("iTermChatStoreDidChange")
    static let maximumTitleLength = 80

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
              record.cwd.hasPrefix("/"),
              record.model.map(isModelName) ?? true,
              record.effort.map(efforts.contains) ?? true else {
            return nil
        }
        return record
    }

    /// A model's name as agents write them ("gpt-6.1-terra", "claude-opus-5-5",
    /// Twin-Sparrow's "openai-codex/gpt-6.3-astra").
    static func isModelName(_ name: String) -> Bool {
        return name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,159}\z"#, options: .regularExpression) != nil
    }

    /// Every effort an agent names, lowest first (agent-host/src/models.ts).
    static let efforts: Set<String> = ["off", "minimal", "low", "medium", "high", "xhigh", "max"]

    /// The models last chosen for chats with `agent`, latest first, at most four.
    static func recentModels(agent: String) -> [String] {
        let list = iTermUserDefaults.userDefaults().stringArray(forKey: "AurelianRecentModels.\(agent)") ?? []
        return Array(list.filter(isModelName).prefix(4))
    }

    // MARK: - Drafts: words another surface puts in a chat's message box

    /// Held until the chat's page takes them (plan 2026-12-15 §1, Ask about
    /// this document); never saved.
    private static var drafts: [String: String] = [:]
    /// Posted with the chat's id (userInfo "chat") when one is put.
    @objc static let draftDidChangeNotification = Notification.Name("iTermChatDraftDidChange")

    @objc(setDraft:forChatID:)
    static func setDraft(_ text: String, forChatID chatID: String) {
        drafts[chatID] = text
        NotificationCenter.default.post(name: draftDidChangeNotification, object: nil, userInfo: ["chat": chatID])
    }

    static func takeDraft(forChatID chatID: String) -> String? {
        return drafts.removeValue(forKey: chatID)
    }

    /// Where Ask about this document asks, and what it writes: the newest of
    /// `openChatIDs` whose folder holds the document ("chat"), else a new chat
    /// in the deepest of `projectPaths` that holds it, else in the document's
    /// own folder ("folder"); and "draft", the document as an @mention relative
    /// to that chat's folder, quoted when it has a space.
    @objc(askAboutDocument:openChatIDs:projectPaths:)
    static func askAboutDocument(_ path: String, openChatIDs: [String], projectPaths: [String]) -> [String: String] {
        let document = (path as NSString).standardizingPath
        let holds = { (folder: String) -> Bool in
            let standardized = (folder as NSString).standardizingPath
            return document.hasPrefix(standardized == "/" ? "/" : standardized + "/")
        }
        let chats = openChatIDs.compactMap { load($0) }.filter { holds($0.cwd) }
        let chat = chats.max { ($0.updated ?? $0.created) < ($1.updated ?? $1.created) }
        let folder: String
        if let chat {
            folder = (chat.cwd as NSString).standardizingPath
        } else if let project = projectPaths.map({ ($0 as NSString).standardizingPath }).filter(holds).max(by: { $0.count < $1.count }) {
            folder = project
        } else {
            folder = (document as NSString).deletingLastPathComponent
        }
        let relative = document.hasPrefix(folder + "/") ? String(document.dropFirst(folder.count + 1)) : document
        let mention = relative.contains(where: \.isWhitespace) ? "@\"\(relative)\"" : "@\(relative)"
        var result = ["folder": folder, "draft": mention + " "]
        if let chat {
            result["chat"] = chat.id
        }
        return result
    }

    // MARK: - The chat's paper (Settings › Appearance › Background)

    /// The papers a chat is drawn on (papers.css), none first.
    static let papers = ["none", "stipple", "felt", "washi", "inkstone"]
    static let paperDefaultsKey = "NoSyncSumiChatPaper"
    /// Posted when the paper changes, so open chats and Settings redraw.
    @objc static let paperDidChangeNotification = Notification.Name("iTermSumiChatPaperDidChange")

    /// The chosen paper: Stipple until one is chosen (Chief asked for grain).
    @objc static func chatPaper() -> String {
        let stored = iTermUserDefaults.userDefaults().string(forKey: paperDefaultsKey) ?? ""
        return papers.contains(stored) ? stored : "stipple"
    }

    @objc static func setChatPaper(_ paper: String) {
        guard papers.contains(paper) else {
            return
        }
        iTermUserDefaults.userDefaults().set(paper, forKey: paperDefaultsKey)
        NotificationCenter.default.post(name: paperDidChangeNotification, object: nil)
    }

    static func paperTitle(_ paper: String) -> String {
        return paper == "none" ? "None" : paper.prefix(1).uppercased() + paper.dropFirst()
    }

    static func noteRecentModel(_ model: String, agent: String) {
        let list = [model] + recentModels(agent: agent).filter { $0 != model }
        iTermUserDefaults.userDefaults().set(Array(list.prefix(4)), forKey: "AurelianRecentModels.\(agent)")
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
    /// it from agent-host/node_modules); Codex when codex is installed
    /// (docs/plans/2026-12-15-chat-mode.md, Phase 4).
    @objc static func availableAgents() -> [String] {
        var agents = ["twin-sparrow"]
        if let resources = Bundle.main.resourceURL {
            let sdk = resources.appendingPathComponent("agent-host/node_modules/@anthropic-ai/claude-agent-sdk/sdk.mjs")
            if FileManager.default.fileExists(atPath: sdk.path) {
                agents.append("claude")
            }
        }
        if iTermChatAgents.isInstalled("codex") {
            agents.append("codex")
        }
        return agents
    }

    /// The folder a chat runs in, or nil when there's no such chat.
    @objc(directoryForChatID:)
    static func directory(forChatID id: String) -> String? {
        return load(id)?.cwd
    }

    /// A request was sent: the chat is active now, and its first request
    /// becomes its title (plan 2026-12-15-chat-mode, Phase 5b).
    static func noteRequest(_ id: String, text: String, at now: Date = Date()) {
        guard var record = load(id) else {
            return
        }
        if record.title == nil {
            record.title = title(from: text)
        }
        record.updated = now
        if save(record) {
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// A turn ended: the chat was active now.
    static func noteActivity(_ id: String, at now: Date = Date()) {
        guard var record = load(id) else {
            return
        }
        record.updated = now
        if save(record) {
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// A request as a title: its first line with words, spaces collapsed, at
    /// most `maximumTitleLength` characters; nil when it says nothing.
    static func title(from text: String) -> String? {
        let line = text.split(whereSeparator: { $0.isNewline }).map { $0.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }
            .first { !$0.isEmpty } ?? ""
        guard !line.isEmpty else {
            return nil
        }
        let printable = String(String.UnicodeScalarView(line.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
        return printable.count > maximumTitleLength ? String(printable.prefix(maximumTitleLength - 1)) + "…" : printable
    }

    /// The chats on this Mac, most recently active first, at most `limit`.
    static func recentRecords(limit: Int = 200) -> [iTermChatRecord] {
        guard let directory = directory(),
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        let records = names.compactMap { name -> iTermChatRecord? in
            guard name.hasSuffix(".json") else {
                return nil
            }
            return load(String(name.dropLast(5)))
        }
        return Array(records.sorted { ($0.updated ?? $0.created) > ($1.updated ?? $1.created) }.prefix(limit))
    }

    /// The same, as the sidebar takes them: id, title, cwd, and when it was
    /// last active in milliseconds since 1970; with its agent and, once it has
    /// one, the session it resumes (so a session continued here isn't listed
    /// again as an outside thread).
    @objc static func recentThreads() -> [[String: Any]] {
        return recentRecords().map { record in
            var thread: [String: Any] = [
                "id": record.id,
                "title": record.title.map { String($0.prefix(maximumTitleLength)) } ?? "New chat",
                "cwd": record.cwd,
                "updated": ((record.updated ?? record.created).timeIntervalSince1970 * 1000).rounded(),
                "agent": record.agent,
            ]
            if let resume = record.resume {
                thread["resume"] = resume
            }
            return thread
        }
    }

    /// A new chat in `directory`, saved; its id, or nil when it couldn't be.
    @objc(createChatInDirectory:agent:)
    static func createChat(inDirectory directory: String, agent: String) -> String? {
        return createChat(inDirectory: directory, agent: agent, resume: nil, title: nil, updated: nil)
    }

    /// A new chat that continues an agent's own session (Phase 5c): it resumes
    /// `resume`, and keeps the session's title and time until it does more.
    static func createChat(inDirectory directory: String, agent: String, resume: String?, title: String?, updated: Date?,
                           fork: Bool = false) -> String? {
        guard directory.hasPrefix("/"), agents.contains(agent) else {
            return nil
        }
        // Twin-Sparrow can't fork, and only a session that is continued can be.
        if fork && (resume == nil || agent == "twin-sparrow") {
            return nil
        }
        var record = iTermChatRecord(id: UUID().uuidString, agent: agent, cwd: directory, created: Date(), resume: resume)
        record.fork = fork ? true : nil
        record.title = title
        record.updated = updated
        return save(record) ? record.id : nil
    }
}
