//
//  iTermAgentHost.swift
//  iTerm2
//
//  The app's side of the agent host (agent-host/, Phase 2): one process for
//  the app, started when the first chat needs it, through a login shell so
//  that `node` and the agents' launchers are on the PATH a terminal would
//  have. Commands go to it as JSON lines; its events come back by chat id to
//  whichever chat page is listening (docs/plans/2026-12-15-chat-mode.md, §3).
//
//  A chat page attaches while it shows a chat and detaches when it goes. A
//  conversation stops only once nothing has attached to it for a moment, so
//  reloading a page doesn't end the conversation it shows.
//

import Foundation

/// The bytes of a line not yet ended, between reads of the host's stdout.
private final class iTermAgentHostLineBuffer: @unchecked Sendable {
    private var data = Data()

    /// Appends a chunk and returns the whole lines it completed.
    func lines(adding chunk: Data) -> [Data] {
        data.append(chunk)
        var lines: [Data] = []
        while let newline = data.firstIndex(of: 0x0A) {
            lines.append(data[data.startIndex..<newline])
            data.removeSubrange(data.startIndex...newline)
        }
        return lines
    }
}

@objc(iTermAgentHost)
@MainActor
final class iTermAgentHost: NSObject {
    @objc static let shared = iTermAgentHost()

    typealias Listener = ([String: Any]) -> Void

    private var process: Process?
    private var input: FileHandle?
    private let readQueue = DispatchQueue(label: "com.aurelian.agent-host.read")
    /// Every page showing a conversation hears it, keyed by the page.
    private var listeners: [String: [ObjectIdentifier: Listener]] = [:]
    /// Conversations the current process has started and not ended.
    private var running: Set<String> = []
    /// Each running conversation's session.started, for a page that opens
    /// after it (a reopened tab, a reload): the agent says it only once.
    private var started: [String: [String: Any]] = [:]

    /// The host as bundled: Resources/agent-host/src/main.ts.
    static var mainScript: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("agent-host/src/main.ts")
    }

    func isRunning(_ session: String) -> Bool {
        running.contains(session)
    }

    /// The running conversation's session.started, if it has said it.
    func startedEvent(_ session: String) -> [String: Any]? {
        started[session]
    }

    /// `page` starts hearing `session`; a second page on the same chat hears it too.
    func attach(_ session: String, page: ObjectIdentifier, listener: @escaping Listener) {
        listeners[session, default: [:]][page] = listener
    }

    /// `page` stops hearing `session`. The conversation stops once no page has
    /// shown it for a moment, so a reload or a reopened tab doesn't end it.
    func detach(_ session: String, page: ObjectIdentifier) {
        listeners[session]?.removeValue(forKey: page)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.listeners[session]?.isEmpty ?? true else {
                    return
                }
                self.listeners.removeValue(forKey: session)
                if self.running.contains(session) {
                    _ = self.send(["type": "session.stop", "session": session])
                }
            }
        }
    }

    /// Sends one command, starting the host first if it isn't running.
    /// False when the host couldn't be started or written to.
    @discardableResult
    func send(_ command: [String: Any]) -> Bool {
        guard startIfNeeded(),
              let input,
              JSONSerialization.isValidJSONObject(command),
              var data = try? JSONSerialization.data(withJSONObject: command) else {
            return false
        }
        data.append(0x0A)
        do {
            try input.write(contentsOf: data)
        } catch {
            DLog("Agent host: write failed: \(error)")
            return false
        }
        if let session = command["session"] as? String {
            switch command["type"] as? String {
            case "session.start":
                running.insert(session)
            case "session.stop":
                running.remove(session)
                started.removeValue(forKey: session)
            default:
                break
            }
        }
        return true
    }

    private func startIfNeeded() -> Bool {
        if let process, process.isRunning {
            return true
        }
        guard let script = Self.mainScript, FileManager.default.fileExists(atPath: script.path) else {
            DLog("Agent host: not bundled")
            return false
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // A login shell gives the PATH a terminal has (Homebrew's node, ~/.local/bin).
        process.arguments = ["-lc", "exec node \"$0\"", script.path]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        let buffer = iTermAgentHostLineBuffer()
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let events = buffer.lines(adding: chunk).compactMap { line -> [String: Any]? in
                (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
            }
            guard !events.isEmpty else {
                return
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    for event in events {
                        self?.dispatch(event)
                    }
                }
            }
        }
        stderr.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            } else if let text = String(data: chunk, encoding: .utf8) {
                DLog("Agent host: \(text)")
            }
        }
        process.terminationHandler = { [weak self] process in
            let reason = "exit \(process.terminationStatus)"
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.hostDidExit(process, reason: reason)
                }
            }
        }
        do {
            try process.run()
        } catch {
            DLog("Agent host: couldn't start: \(error)")
            return false
        }
        self.process = process
        self.input = stdin.fileHandleForWriting
        return true
    }

    private func dispatch(_ event: [String: Any]) {
        guard let session = event["session"] as? String else {
            // An error about no conversation in particular: everyone hears it.
            for pages in listeners.values {
                for listener in pages.values {
                    listener(event)
                }
            }
            return
        }
        switch event["type"] as? String {
        case "session.started":
            started[session] = event
        case "session.ended":
            running.remove(session)
            started.removeValue(forKey: session)
        default:
            break
        }
        for listener in (listeners[session] ?? [:]).values {
            listener(event)
        }
    }

    private func hostDidExit(_ exited: Process, reason: String) {
        guard exited === process else {
            return
        }
        process = nil
        input = nil
        let stopped = running
        running.removeAll()
        started.removeAll()
        for session in stopped {
            for listener in (listeners[session] ?? [:]).values {
                listener(["type": "host.stopped", "session": session, "reason": reason])
            }
        }
    }
}
