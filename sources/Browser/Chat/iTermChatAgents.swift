//
//  iTermChatAgents.swift
//  iTerm2
//
//  What Settings › Agents says about the agents a chat can use
//  (docs/plans/2026-12-15-chat-mode.md, Phase 4): whether each is installed,
//  where, and for Claude whether it is signed in. Sumi asks each CLI, the way
//  a person would in a terminal, and keeps only the answer it shows; it never
//  reads an agent's own files (~/.claude, Twin-Sparrow's auth.json).
//

import Foundation

/// Used from the main thread only; its checks run off it and answer on the main queue.
@objc(iTermChatAgents)
final class iTermChatAgents: NSObject {
    @objc static let shared = iTermChatAgents()
    /// Posted on the main queue when a check has an answer.
    @objc static let didChangeNotification = Notification.Name("iTermChatAgentsDidChange")

    struct Claude: Equatable {
        var path: String?
        var signedIn: Bool
        /// "claude.ai" or "API key", and the plan, when the CLI says.
        var how: String?
    }

    enum State<Value: Equatable>: Equatable {
        case unknown
        case checking
        case known(Value)
    }

    private(set) var twinSparrow: State<String?> = .unknown
    private(set) var claude: State<Claude> = .unknown
    private var checkedAt: Date?

    /// Checks again if the last answer is more than `age` seconds old.
    func refresh(olderThan age: TimeInterval = 10) {
        if let checkedAt, Date().timeIntervalSince(checkedAt) < age {
            return
        }
        checkedAt = Date()
        twinSparrow = .checking
        claude = .checking
        DispatchQueue.global(qos: .utility).async {
            let tws = Self.run("command -v tws")
            let claudePath = Self.run("command -v claude")
            let status = claudePath.flatMap { _ in Self.run("claude auth status --json") }
            let claude = Self.claude(path: claudePath, statusJSON: status)
            DispatchQueue.main.async {
                iTermChatAgents.shared.twinSparrow = .known(tws)
                iTermChatAgents.shared.claude = .known(claude)
                NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
            }
        }
    }

    /// The parts of `claude auth status --json` Settings shows. The rest (the
    /// account's email, organisation, directories) is not kept.
    static func claude(path: String?, statusJSON: String?) -> Claude {
        guard let path else {
            return Claude(path: nil, signedIn: false, how: nil)
        }
        guard let data = statusJSON?.data(using: .utf8),
              let status = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return Claude(path: path, signedIn: false, how: nil)
        }
        let signedIn = status["loggedIn"] as? Bool ?? false
        let method = (status["authMethod"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let plan = (status["subscriptionType"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let how = [method, plan].compactMap { $0 }.joined(separator: " · ")
        return Claude(path: path, signedIn: signedIn, how: how.isEmpty ? nil : how)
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
