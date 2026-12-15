//
//  iTermChatAgents.swift
//  iTerm2
//
//  What Settings › Agents says about the agents a chat can use
//  (docs/plans/2026-12-15-chat-mode.md, Phase 4): whether each is installed,
//  where, and for Claude and Codex whether it is signed in. Sumi asks each
//  CLI, the way a person would in a terminal, and keeps only the answer it
//  shows; it never reads an agent's own files (~/.claude, ~/.codex,
//  Twin-Sparrow's auth.json).
//

import Foundation

/// Used from the main thread only; its checks run off it and answer on the main queue.
@objc(iTermChatAgents)
final class iTermChatAgents: NSObject {
    @objc static let shared = iTermChatAgents()
    /// Posted on the main queue when a check has an answer.
    @objc static let didChangeNotification = Notification.Name("iTermChatAgentsDidChange")

    /// An agent that signs in: where it is, and whether it is signed in.
    struct Agent: Equatable {
        var path: String?
        var signedIn: Bool
        /// How, when the CLI says: "claude.ai · max", "ChatGPT".
        var how: String?
    }

    enum State<Value: Equatable>: Equatable {
        case unknown
        case checking
        case known(Value)
    }

    private(set) var twinSparrow: State<String?> = .unknown
    private(set) var claude: State<Agent> = .unknown
    private(set) var codex: State<Agent> = .unknown
    private var checkedAt: Date?

    /// Checks again if the last answer is more than `age` seconds old.
    func refresh(olderThan age: TimeInterval = 10) {
        if let checkedAt, Date().timeIntervalSince(checkedAt) < age {
            return
        }
        checkedAt = Date()
        twinSparrow = .checking
        claude = .checking
        codex = .checking
        DispatchQueue.global(qos: .utility).async {
            let tws = Self.run("command -v tws")
            let claudePath = Self.run("command -v claude")
            let status = claudePath.flatMap { _ in Self.run("claude auth status --json") }
            let claude = Self.claude(path: claudePath, statusJSON: status)
            let codexPath = Self.run("command -v codex")
            let codex = Self.codex(path: codexPath, statusText: codexPath.flatMap { _ in Self.run("codex login status 2>&1") })
            DispatchQueue.main.async {
                iTermChatAgents.shared.twinSparrow = .known(tws)
                iTermChatAgents.shared.claude = .known(claude)
                iTermChatAgents.shared.codex = .known(codex)
                NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
            }
        }
    }

    /// The parts of `claude auth status --json` Settings shows. The rest (the
    /// account's email, organisation, directories) is not kept.
    static func claude(path: String?, statusJSON: String?) -> Agent {
        guard let path else {
            return Agent(path: nil, signedIn: false, how: nil)
        }
        guard let data = statusJSON?.data(using: .utf8),
              let status = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return Agent(path: path, signedIn: false, how: nil)
        }
        let signedIn = status["loggedIn"] as? Bool ?? false
        let method = (status["authMethod"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let plan = (status["subscriptionType"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let how = [method, plan].compactMap { $0 }.joined(separator: " · ")
        return Agent(path: path, signedIn: signedIn, how: how.isEmpty ? nil : how)
    }

    /// What `codex login status` says on stderr ("Logged in using ChatGPT"),
    /// kept as signed in and how; a line with an address in it says nothing.
    static func codex(path: String?, statusText: String?) -> Agent {
        guard let path else {
            return Agent(path: nil, signedIn: false, how: nil)
        }
        let lines = statusText?.split(separator: "\n").map(String.init) ?? []
        guard let line = lines.first(where: { $0.hasPrefix("Logged in") }), !line.contains("@") else {
            return Agent(path: path, signedIn: false, how: nil)
        }
        let how = line.components(separatedBy: " using ").dropFirst().first?.trimmingCharacters(in: .whitespaces)
        return Agent(path: path, signedIn: true, how: how.flatMap { $0.isEmpty ? nil : $0 })
    }

    /// Whether `command` is installed where agents usually are, without a
    /// shell: quick enough for a menu. Settings' check asks a login shell.
    static func isInstalled(_ command: String) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let folders = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.npm-global/bin",
                       "\(home)/.bun/bin", "\(home)/.volta/bin", "\(home)/.cargo/bin"]
        return folders.contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(command)") }
    }

    /// One line from a login shell (the PATH a terminal has), or nil on failure.
    private static func run(_ command: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", command]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        // Set before it starts, so a quick exit can't be missed. Answers are a
        // line or two, well inside a pipe's buffer, so reading after is safe.
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        if finished.wait(timeout: .now() + 10) == .timedOut {
            process.terminate()
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return nil
        }
        return text
    }
}
