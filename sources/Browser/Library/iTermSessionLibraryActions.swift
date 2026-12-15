//
//  iTermSessionLibraryActions.swift
//  2041
//
//  The Library's actions on arcs, carried out by Twin-Sparrow's own CLI
//  (`twin-sparrow library rename|note|remove|restore|purge`), which owns the
//  session files and refuses one open in a running TUI. Each runs off the
//  main thread as a plain process: the CLI and its arguments go in argv,
//  never through a shell. Nothing the page sends is used before it is
//  checked here.
//

import Foundation

/// A pipe's bytes so far, read on another thread and handed back under a lock.
private final class iTermSessionLibraryCollected: @unchecked Sendable {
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

@objc(iTermSessionLibraryActions)
final class iTermSessionLibraryActions: NSObject {
    @objc static let shared = iTermSessionLibraryActions()

    static let nameLimit = 200
    static let noteLimit = 2000
    /// Tidy removes in one request; more than this is not a tidy.
    static let batchLimit = 5000
    private static let actionTimeout: TimeInterval = 30
    private static let probeTimeout: TimeInterval = 10
    private static let cliDefaultsKey = "NoSyncAurelianTwinSparrowCLI"
    private static let agentDirDefaultsKey = "NoSyncAurelianTwinSparrowAgentDir"
    private static let lastPurgeDefaultsKey = "NoSyncAurelianLibraryLastPurge"
    private static let purgeInterval: TimeInterval = 24 * 60 * 60

    private let queue = DispatchQueue(label: "com.aurelian.session-library-actions", qos: .userInitiated)
    // `queue` only: the CLI and the PATH it runs with, found once.
    private var resolved: (cli: String, path: String)?

    // MARK: - Checking what the page sends

    /// Twin-Sparrow's agent folder: the index's own folder.
    static func agentDirectory() -> URL {
        iTermSessionLibraryIndexSource.defaultIndexURL().deletingLastPathComponent()
    }

    /// A session file the Library may act on, or nil: an existing regular
    /// `<folder>/<file>.jsonl` directly inside the sessions folder (or the
    /// holding folder when `held`), its folder compared by real path. Only a
    /// plain path (no ".", ".." or "//") is taken, and it is returned exactly
    /// as given: the index's own spelling, which Resume matches against the
    /// path a tab announces. (Standardizing would respell it, /private/tmp as
    /// /tmp, and miss the open tab.)
    static func validatedArcPath(_ value: Any?, held: Bool) -> String? {
        guard let raw = value as? String, raw.hasPrefix("/"), raw.hasSuffix(".jsonl"), !raw.contains("\0") else {
            return nil
        }
        let components = raw.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        guard !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
            return nil
        }
        let file = URL(fileURLWithPath: raw)
        let root = agentDirectory()
            .appendingPathComponent(held ? "sessions-removed" : "sessions")
            .resolvingSymlinksInPath()
        let folder = file.deletingLastPathComponent().resolvingSymlinksInPath()
        guard folder.deletingLastPathComponent().path == root.path,
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              attributes[.type] as? FileAttributeType == .typeRegular else {
            return nil
        }
        return raw
    }

    /// One line of text: control characters and line breaks become spaces,
    /// trimmed, at most `limit` characters. (Format characters stay: emoji
    /// sequences are joined by one.)
    static func cleanedText(_ value: Any?, limit: Int) -> String? {
        guard let raw = value as? String else {
            return nil
        }
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            let breaksLine = scalar.properties.generalCategory == .control
                || scalar.properties.generalCategory == .lineSeparator
                || scalar.properties.generalCategory == .paragraphSeparator
            scalars.append(breaksLine ? " " : scalar)
        }
        return String(String(scalars).trimmingCharacters(in: .whitespaces).prefix(limit))
    }

    // MARK: - Running the CLI

    /// Runs `twin-sparrow library <verb> --json -- <arguments…>`. `completion`
    /// runs on the main thread with whether all of it worked, a plain sentence
    /// when it did not, and, for a removal, where each arc that moved is now
    /// held (some of a batch can move while others are refused).
    func perform(verb: String,
                 arguments: [String],
                 completion: @escaping (_ ok: Bool, _ message: String, _ held: [String]) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let outcome = self.run(verb: verb, arguments: arguments)
            DispatchQueue.main.async {
                completion(outcome.ok, outcome.message, outcome.held)
            }
        }
    }

    /// Whether a purge is due: none yet, a day since the last, or a clock that went back.
    static func purgeIsDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now < last || now.timeIntervalSince(last) >= purgeInterval
    }

    /// The holding folder's schedule (plan §4.3): arcs held over 30 days go to
    /// the Trash, by Twin-Sparrow's `library purge`, which never unlinks and
    /// keeps a file the Trash refuses. At most once a day, when the Library
    /// opens, queued behind any action. A purge that ran is recorded even when
    /// a file was kept (trying again sooner would not change that); one that
    /// could not run (no CLI, a timeout) is tried on the next open.
    @objc func purgeIfDue() {
        queue.async { [weak self] in
            guard let self else { return }
            let defaults = iTermUserDefaults.userDefaults()
            guard Self.purgeIsDue(last: defaults.object(forKey: Self.lastPurgeDefaultsKey) as? Date, now: Date()) else {
                return
            }
            let outcome = self.run(verb: "purge", arguments: [])
            if outcome.ran {
                defaults.set(Date(), forKey: Self.lastPurgeDefaultsKey)
            }
            if !outcome.ok {
                XLog("Library: purge: \(outcome.message)")
            }
        }
    }

    /// The working folder recorded in a session's header, when it still
    /// exists; `completion` runs on the main thread.
    @objc(readFolderOfSessionAtPath:completion:)
    func readFolder(ofSessionAtPath path: String, completion: @escaping (String?) -> Void) {
        queue.async {
            var folder: String?
            if let handle = FileHandle(forReadingAtPath: path) {
                // A header is a few hundred bytes; past this the first line is not one.
                let head = handle.readData(ofLength: 64 * 1024)
                try? handle.close()
                let firstLine = head.split(separator: UInt8(ascii: "\n"), maxSplits: 1, omittingEmptySubsequences: false).first.map { Data($0) } ?? Data()
                if let header = (try? JSONSerialization.jsonObject(with: firstLine)) as? [String: Any],
                   header["type"] as? String == "session",
                   let cwd = header["cwd"] as? String,
                   cwd.hasPrefix("/") {
                    var isDirectory: ObjCBool = false
                    if FileManager.default.fileExists(atPath: cwd, isDirectory: &isDirectory), isDirectory.boolValue {
                        folder = cwd
                    }
                }
            }
            DispatchQueue.main.async {
                completion(folder)
            }
        }
    }

    /// What a run came to. `ran` is whether the CLI ran to the end and answered.
    private struct Outcome {
        var ok: Bool
        var message: String
        var held: [String] = []
        var ran = false
    }

    private static let pastTense = ["remove": "Removed", "restore": "Restored", "purge": "Moved to the Trash"]

    private func run(verb: String, arguments: [String]) -> Outcome {
        dispatchPrecondition(condition: .onQueue(queue))
        let found: (cli: String, path: String)
        switch resolve() {
        case .success(let value):
            found = value
        case .failure(let reason):
            return Outcome(ok: false, message: reason.text)
        }
        let environment = Self.cliEnvironment(path: found.path)
        guard let result = execute(URL(fileURLWithPath: found.cli),
                                   ["library", verb, "--json", "--"] + arguments,
                                   environment: environment,
                                   timeout: Self.actionTimeout) else {
            return Outcome(ok: false, message: "Twin-Sparrow's CLI (\(found.cli)) could not be started.")
        }
        if result.timedOut {
            return Outcome(ok: false, message: "twin-sparrow library \(verb) took longer than \(Int(Self.actionTimeout)) s and was stopped.")
        }
        // A report is the CLI's `{ ok: [...], failed: [...] }`; anything else is not one.
        let report = (try? JSONSerialization.jsonObject(with: result.stdout)) as? [String: Any]
        guard let done = report?["ok"] as? [[String: Any]], let failed = report?["failed"] as? [[String: Any]] else {
            let firstError = String(decoding: result.stderr, as: UTF8.self)
                .split(separator: "\n").first.map(String.init) ?? ""
            return Outcome(ok: false,
                           message: firstError.isEmpty ? "twin-sparrow library \(verb) exited with status \(result.status)." : firstError,
                           ran: true)
        }
        let held = verb == "remove" ? done.compactMap { $0["to"] as? String } : []
        // A purge with nothing to move is done; any other verb must have done something.
        if result.status == 0, failed.isEmpty, !done.isEmpty || verb == "purge" {
            return Outcome(ok: true, message: "", held: held, ran: true)
        }
        let reason = (failed.first?["reason"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? "twin-sparrow library \(verb) exited with status \(result.status)"
        if !done.isEmpty {
            // Part of a batch: what moved, and what did not.
            let did = Self.pastTense[verb] ?? "Did"
            return Outcome(ok: false, message: "\(did) \(done.count); \(failed.count) could not be: \(reason).", held: held, ran: true)
        }
        let what = failed.count > 1 ? "\(failed.count) arcs" : "it"
        return Outcome(ok: false, message: "Could not \(verb) \(what): \(reason).", ran: true)
    }

    private struct ResolveFailure: Error, LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    /// What the CLI runs with: the PATH found for it, HOME, and the agent
    /// folder the Library reads when it isn't the default one.
    private static func cliEnvironment(path: String) -> [String: String] {
        var environment = ["PATH": path, "HOME": NSHomeDirectory()]
        let agentDir = iTermUserDefaults.userDefaults().string(forKey: Self.agentDirDefaultsKey) ?? ""
        if !agentDir.isEmpty {
            environment["TWIN-SPARROW_CODING_AGENT_DIR"] = (agentDir as NSString).expandingTildeInPath
        }
        return environment
    }

    /// Twin-Sparrow's CLI and the environment to run it with, found as the
    /// Library finds them (once, on the Library's queue). For Settings' MCP
    /// sign-in (iTermMcpSignIn). `completion` runs on the main queue.
    func findTwinSparrowCLI(_ completion: @escaping (Result<(cli: URL, environment: [String: String]), Error>) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let found = self.resolve().map { (cli: URL(fileURLWithPath: $0.cli), environment: Self.cliEnvironment(path: $0.path)) }
            DispatchQueue.main.async {
                completion(found.mapError { $0 as Error })
            }
        }
    }

    /// The CLI: the NoSyncAurelianTwinSparrowCLI default, else `twin-sparrow`
    /// on the user's PATH. A GUI app has no user PATH, and the user's may be
    /// set in ~/.zshrc, so an interactive login zsh is asked; its PATH is kept
    /// too, since the CLI's `#!/usr/bin/env node` needs it. Only marked lines
    /// are read, as plugins may print. A failure is not cached.
    private func resolve() -> Result<(cli: String, path: String), ResolveFailure> {
        if let resolved {
            return .success(resolved)
        }
        let probe = execute(URL(fileURLWithPath: "/bin/zsh"),
                            ["-i", "-l", "-c", "print -r -- \"aurelian-cli=$(whence -p twin-sparrow)\"; print -r -- \"aurelian-path=$PATH\""],
                            environment: ["HOME": NSHomeDirectory(), "TERM": "dumb"],
                            timeout: Self.probeTimeout)
        let lines = probe.map { String(decoding: $0.stdout, as: UTF8.self) }?
            .split(separator: "\n").map(String.init) ?? []
        func marked(_ name: String) -> String? {
            lines.last(where: { $0.hasPrefix("\(name)=") }).map { String($0.dropFirst(name.count + 1)) }
        }
        let path = marked("aurelian-path").flatMap { $0.isEmpty ? nil : $0 }
            ?? "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        let override = iTermUserDefaults.userDefaults().string(forKey: Self.cliDefaultsKey) ?? ""
        let cli = override.isEmpty ? marked("aurelian-cli") ?? "" : (override as NSString).expandingTildeInPath
        guard cli.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: cli) else {
            let tried = override.isEmpty ? "twin-sparrow on your shell's PATH" : cli
            return .failure(ResolveFailure(text: "Twin-Sparrow's CLI was not found (looked for \(tried); the \(Self.cliDefaultsKey) default names it)."))
        }
        resolved = (cli, path)
        return .success((cli, path))
    }

    /// Runs a process to completion with both pipes drained at once (so a
    /// full one never stalls the other), stopping it after `timeout`.
    private func execute(_ executable: URL,
                         _ arguments: [String],
                         environment: [String: String],
                         timeout: TimeInterval) -> (status: Int32, stdout: Data, stderr: Data, timedOut: Bool)? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            DLog("Library: could not start \(executable.path): \(error)")
            return nil
        }
        let stdout = iTermSessionLibraryCollected()
        let stderr = iTermSessionLibraryCollected()
        let group = DispatchGroup()
        for (pipe, sink) in [(out, stdout), (err, stderr)] {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                // In chunks, so what arrived before a timeout is still read.
                let handle = pipe.fileHandleForReading
                while case let chunk = handle.availableData, !chunk.isEmpty {
                    sink.append(chunk)
                }
                group.leave()
            }
        }
        var timedOut = false
        if group.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            // A child that keeps a pipe open must not hold this queue forever.
            if group.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.waitUntilExit()
        return (process.terminationStatus, stdout.get(), stderr.get(), timedOut)
    }
}
