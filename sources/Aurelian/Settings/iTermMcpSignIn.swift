//
//  iTermMcpSignIn.swift
//  2041
//
//  Settings › Plugins & MCP signs in to MCP servers, so a sign-in is a
//  setting and not something an agent improvises mid-conversation. It runs
//  Twin-Sparrow's own CLI, found as the Library finds it:
//
//    twin-sparrow mcp status --probe --json   each server's state
//    twin-sparrow mcp login <server> --json   prints the link (2041 opens it),
//                                             waits for the browser's callback
//    twin-sparrow mcp logout <server> --json
//
//  Twin-Sparrow keeps the tokens (auth.json); nothing here reads or holds one.
//  Main thread only.
//

import AppKit

final class iTermMcpSignIn {
    static let shared = iTermMcpSignIn()
    /// A state changed: Settings draws again.
    static let didChangeNotification = Notification.Name("iTermMcpSignInDidChange")

    /// Probes connect to each signed-out server for at most 8 s, in parallel.
    static let statusTimeout: TimeInterval = 30
    static let staleAfter: TimeInterval = 60

    private(set) var states: [String: iTermMcpSignInState] = [:]
    /// Why the states could not be read (the CLI is missing, say), or nil.
    private(set) var problem: String?
    /// A status has come back at least once, so `states` says what there is.
    private(set) var statusKnown = false

    /// Whether an empty chat offers Connect your tools; nil while unknown.
    var showsConnectYourTools: Bool? {
        return iTermMcpShowsConnectYourTools(states, statusKnown: statusKnown)
    }
    private var lastRefresh: Date?
    private var refreshing = false
    private var logins: [String: Process] = [:]
    private var loginOutput: [String: Data] = [:]
    private var loginErrors: [String: Data] = [:]

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            // A login left running would hold the callback port for 10 minutes.
            self?.logins.values.forEach { $0.terminate() }
        }
    }

    // MARK: - Status

    func refreshIfStale(directory: String?) {
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < Self.staleAfter {
            return
        }
        refresh(directory: directory)
    }

    func refresh(directory: String?) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !refreshing else { return }
        refreshing = true
        lastRefresh = Date()
        iTermSessionLibraryActions.shared.findTwinSparrowCLI { [weak self] found in
            switch found {
            case .failure(let error):
                self?.finishRefresh(nil, problem: error.localizedDescription)
            case .success(let cli):
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = Self.run(cli.cli, ["mcp", "status", "--probe", "--json"],
                                          environment: cli.environment, directory: directory,
                                          timeout: Self.statusTimeout)
                    DispatchQueue.main.async {
                        guard let result else {
                            self?.finishRefresh(nil, problem: "Twin-Sparrow's CLI could not be started.")
                            return
                        }
                        if let states = iTermMcpSignInModel.states(fromStatus: result.stdout) {
                            self?.finishRefresh(states, problem: nil)
                        } else {
                            let why = iTermMcpSignInModel.clipped(String(decoding: result.stderr, as: UTF8.self))
                            self?.finishRefresh(nil, problem: why.isEmpty
                                                ? "twin-sparrow mcp status said nothing readable (it may predate sign-in in Settings)."
                                                : why)
                        }
                    }
                }
            }
        }
    }

    private func finishRefresh(_ fresh: [String: iTermMcpSignInState]?, problem: String?) {
        refreshing = false
        statusKnown = true
        self.problem = problem
        if let fresh {
            // A sign-in under way keeps its state until it ends.
            var next = fresh
            for name in logins.keys {
                next[name] = .signingIn
            }
            states = next
        }
        changed()
    }

    // MARK: - Signing in and out

    func signIn(_ name: String, directory: String?) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard iTermMcpSignInModel.isServerName(name), logins[name] == nil else { return }
        states[name] = .signingIn
        changed()
        iTermSessionLibraryActions.shared.findTwinSparrowCLI { [weak self] found in
            guard let self else { return }
            switch found {
            case .failure(let error):
                self.states[name] = .failed(iTermMcpSignInModel.clipped(error.localizedDescription))
                self.changed()
            case .success(let cli):
                self.startLogin(name, cli: cli.cli, environment: cli.environment, directory: directory)
            }
        }
    }

    /// Stops a sign-in waiting for the browser.
    func cancelSignIn(_ name: String) {
        logins[name]?.terminate()
    }

    func signOut(_ name: String, directory: String?) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard iTermMcpSignInModel.isServerName(name) else { return }
        states[name] = .checking
        changed()
        iTermSessionLibraryActions.shared.findTwinSparrowCLI { [weak self] found in
            guard case .success(let cli) = found else {
                self?.lastRefresh = nil
                self?.refresh(directory: directory)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                _ = Self.run(cli.cli, ["mcp", "logout", name, "--json"], environment: cli.environment,
                             directory: directory, timeout: 15)
                DispatchQueue.main.async {
                    self?.refresh(directory: directory)
                }
            }
        }
    }

    private func startLogin(_ name: String, cli: URL, environment: [String: String], directory: String?) {
        let process = Process()
        process.executableURL = cli
        process.arguments = ["mcp", "login", name, "--json"]
        process.environment = environment
        process.currentDirectoryURL = Self.workingDirectory(directory)
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async {
                self?.receive(data, from: name)
            }
        }
        err.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async {
                guard let self, self.logins[name] != nil else { return }
                if (self.loginErrors[name]?.count ?? 0) < 4096 {
                    self.loginErrors[name, default: Data()].append(data.prefix(4096))
                }
            }
        }
        process.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            let cancelled = finished.terminationReason == .uncaughtSignal
            DispatchQueue.main.async {
                self?.loginEnded(name, status: status, cancelled: cancelled)
            }
        }
        do {
            try process.run()
        } catch {
            states[name] = .failed("Twin-Sparrow's CLI could not be started: \(error.localizedDescription)")
            changed()
            return
        }
        logins[name] = process
        loginOutput[name] = Data()
        loginErrors[name] = Data()
    }

    /// Lines of `login --json`, each an event.
    private func receive(_ data: Data, from name: String) {
        guard logins[name] != nil, !data.isEmpty else { return }
        var buffer = (loginOutput[name] ?? Data()) + data
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self)
            buffer = Data(buffer[buffer.index(after: newline)...])
            if let event = iTermMcpSignInModel.event(fromLine: Substring(line)) {
                handle(event, for: name)
            }
        }
        loginOutput[name] = buffer.count > 64 * 1024 ? Data() : buffer
    }

    private func handle(_ event: iTermMcpSignInEvent, for name: String) {
        switch event {
        case .authorize(let url):
            NSWorkspace.shared.open(url)
        case .signedIn:
            states[name] = .signedIn
        case .ready:
            states[name] = .open
        case .signedOut:
            states[name] = .signedOut
        case .timedOut:
            states[name] = .failed("No sign-in arrived within 10 minutes.")
        case .failed(let message):
            states[name] = .failed(message)
        }
        changed()
    }

    private func loginEnded(_ name: String, status: Int32, cancelled: Bool) {
        logins[name] = nil
        loginOutput[name] = nil
        let errors = iTermMcpSignInModel.clipped(String(decoding: loginErrors.removeValue(forKey: name) ?? Data(), as: UTF8.self))
        if states[name] == .signingIn {
            // Ended without saying how: cancelled, or the CLI failed.
            states[name] = cancelled || status == 0
                ? .signedOut
                : .failed(errors.isEmpty ? "twin-sparrow mcp login exited with status \(status)." : errors)
            changed()
        }
    }

    // MARK: - Running the CLI

    private static func workingDirectory(_ directory: String?) -> URL {
        var isDirectory: ObjCBool = false
        if let directory, directory.hasPrefix("/"),
           FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue {
            return URL(fileURLWithPath: directory, isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    /// Runs the CLI to completion, both pipes drained, stopped after `timeout`.
    private static func run(_ cli: URL, _ arguments: [String], environment: [String: String],
                            directory: String?, timeout: TimeInterval) -> (status: Int32, stdout: Data, stderr: Data)? {
        let process = Process()
        process.executableURL = cli
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingDirectory(directory)
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let stdout = Collected()
        let stderr = Collected()
        let group = DispatchGroup()
        for (pipe, sink) in [(out, stdout), (err, stderr)] {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                let handle = pipe.fileHandleForReading
                while case let chunk = handle.availableData, !chunk.isEmpty {
                    sink.append(chunk)
                }
                group.leave()
            }
        }
        if group.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if group.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.waitUntilExit()
        return (process.terminationStatus, stdout.get(), stderr.get())
    }

    /// Bytes one pipe's reader appends and the caller reads, under a lock.
    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()

        func append(_ chunk: Data) {
            lock.lock()
            data.append(chunk)
            lock.unlock()
        }

        func get() -> Data {
            lock.lock()
            defer { lock.unlock() }
            return data
        }
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
