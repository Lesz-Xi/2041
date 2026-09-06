//
//  iTermInlineSuggestionController.swift
//  iTerm2
//
//  Ghost suffix for the PTY prompt: path match first, then command history.
//  Drawn by PTYTextView; Tab injects the remainder into the PTY.
//  Predictions run on the keystroke so the ghost does not wait for PTY echo
//  or the idle display cadence.
//

import Foundation

@objc(iTermInlineSuggestionController)
final class iTermInlineSuggestionController: NSObject {
    @objc private(set) var remainder: String = ""
    @objc private(set) var pendingCells: Int = 0
    @objc var onChange: ((String) -> Void)?

    private var predicted = ""
    private var cwd: String?
    private var host: VT100RemoteHostReading?
    private var cachedDir: String?
    private var cachedNames: [String] = []

    private static let directoryCommands: Set<String> = [
        "cd", "ls", "open", "rm", "mv", "cp", "cat", "less", "more",
        "nvim", "vim", "code", "cursor", "bat", "head", "tail", "chmod"
    ]

    @objc var hasPredictedCommand: Bool {
        !predicted.isEmpty
    }

    @objc
    func clear() {
        predicted = ""
        pendingCells = 0
        publish("")
    }

    @objc(seedCommand:workingDirectory:host:)
    func seed(command: String, workingDirectory: String?, host: VT100RemoteHostReading?) {
        predicted = command
        pendingCells = 0
        cwd = workingDirectory
        self.host = host
        recompute()
    }

    @objc(applyTypedString:workingDirectory:host:)
    func applyTyped(string: String, workingDirectory: String?, host: VT100RemoteHostReading?) {
        guard !string.isEmpty else { return }
        if let workingDirectory {
            cwd = workingDirectory
        }
        if let host {
            self.host = host
        }
        predicted += string
        pendingCells += string.count
        recompute()
    }

    @objc(applyBackspaceWithWorkingDirectory:host:)
    func applyBackspace(workingDirectory: String?, host: VT100RemoteHostReading?) {
        if let workingDirectory {
            cwd = workingDirectory
        }
        if let host {
            self.host = host
        }
        if !predicted.isEmpty {
            predicted.removeLast()
            pendingCells = max(0, pendingCells - 1)
        }
        recompute()
    }

    @objc(updateWithCommand:workingDirectory:host:atPrompt:)
    func update(command: String?,
                workingDirectory: String?,
                host: VT100RemoteHostReading?,
                atPrompt: Bool) {
        guard atPrompt,
              iTermPreferences.bool(forKey: kPreferenceInlineSuggestions) else {
            clear()
            return
        }
        if let workingDirectory, !workingDirectory.isEmpty {
            cwd = workingDirectory
        }
        if let host {
            self.host = host
        }
        if let screen = command, !screen.isEmpty {
            reconcile(screen: screen)
        }
        recompute()
    }

    private func reconcile(screen: String) {
        if predicted.isEmpty || screen == predicted {
            predicted = screen
            pendingCells = 0
            return
        }
        if predicted.hasPrefix(screen) {
            pendingCells = max(0, predicted.count - screen.count)
            return
        }
        if screen.hasPrefix(predicted) {
            predicted = screen
            pendingCells = 0
            return
        }
        predicted = screen
        pendingCells = 0
    }

    private func recompute() {
        guard iTermPreferences.bool(forKey: kPreferenceInlineSuggestions) else {
            publish("")
            return
        }
        guard !predicted.isEmpty else {
            pendingCells = 0
            publish("")
            return
        }
        compute(command: predicted)
    }

    private func publish(_ value: String) {
        remainder = value
        onChange?(value)
    }

    private func compute(command: String) {
        let trailingSpace = command.hasSuffix(" ") || command.hasSuffix("\t")
        let trimmed = command.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            publish("")
            return
        }

        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let first = tokens.first ?? ""
        let lastIsCommand = !trailingSpace && tokens.count == 1
        let last: String = {
            if trailingSpace {
                return ""
            }
            return tokens.last ?? ""
        }()
        let preferPath = (!lastIsCommand && Self.directoryCommands.contains(first))
            || last.contains("/") || last.hasPrefix("~") || last.hasPrefix(".")

        if preferPath, let cwd, !cwd.isEmpty {
            var value = pathRemainder(lastToken: last,
                                      cwd: cwd,
                                      directoriesOnly: first == "cd") ?? ""
            if value.isEmpty {
                publish(historyRemainder(prefix: trailingSpace ? trimmed + " " : trimmed))
                return
            }
            if !trailingSpace && last.isEmpty {
                value = " " + value
            }
            publish(value)
            return
        }

        let historyPrefix = trailingSpace ? trimmed + " " : trimmed
        let history = historyRemainder(prefix: historyPrefix)
        if !history.isEmpty {
            publish(history)
            return
        }
        if Self.directoryCommands.contains(first), let cwd, !cwd.isEmpty {
            var value = pathRemainder(lastToken: lastIsCommand ? "" : last,
                                      cwd: cwd,
                                      directoriesOnly: first == "cd") ?? ""
            if !value.isEmpty && (lastIsCommand || (!trailingSpace && last.isEmpty)) {
                value = " " + value
            }
            publish(value)
            return
        }
        publish("")
    }

    private func historyRemainder(prefix: String) -> String {
        let uses = iTermShellHistoryController.sharedInstance()
            .autocompleteSuggestions(withPartialCommand: prefix, onHost: host) ?? []
        for use in uses {
            guard let command = use.command, command.hasPrefix(prefix), command.count > prefix.count else {
                continue
            }
            return String(command.dropFirst(prefix.count))
        }
        return ""
    }

    private func pathRemainder(lastToken: String,
                               cwd: String,
                               directoriesOnly: Bool) -> String? {
        var dir = cwd
        var prefix = lastToken
        if lastToken.hasPrefix("~") {
            prefix = (lastToken as NSString).expandingTildeInPath
        }
        if prefix.contains("/") {
            let expanded = (prefix as NSString).expandingTildeInPath
            dir = (expanded as NSString).deletingLastPathComponent
            if dir.isEmpty {
                dir = "/"
            }
            prefix = (expanded as NSString).lastPathComponent
        } else {
            prefix = lastToken
        }
        if dir.hasPrefix("~") {
            dir = (dir as NSString).expandingTildeInPath
        }
        let names = directoryNames(at: dir, directoriesOnly: directoriesOnly)
        return finishPathRemainder(names: names, prefix: prefix)
    }

    private func directoryNames(at dir: String, directoriesOnly: Bool) -> [String] {
        if cachedDir == dir, !cachedNames.isEmpty {
            if directoriesOnly {
                return cachedNames
            }
        }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: dir) else {
            return []
        }
        let names = items.compactMap { name -> String? in
            if name == "." || name == ".." || name.hasPrefix(".") {
                return nil
            }
            if directoriesOnly {
                var isDir: ObjCBool = false
                fm.fileExists(atPath: (dir as NSString).appendingPathComponent(name), isDirectory: &isDir)
                if !isDir.boolValue {
                    return nil
                }
            }
            return name
        }
        cachedDir = dir
        cachedNames = names
        return names
    }

    private func finishPathRemainder(names: [String], prefix: String) -> String? {
        let sorted = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        if prefix.isEmpty {
            return sorted.first
        }
        let folded = prefix.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        let matches = sorted.filter {
            $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                .hasPrefix(folded) && $0.count > prefix.count
        }
        guard !matches.isEmpty else {
            return nil
        }
        let pick = matches[0]
        var value = String(pick.dropFirst(prefix.count))
        if !value.hasSuffix("/") {
            value += "/"
        }
        return value
    }
}
