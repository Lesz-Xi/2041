//
//  iTermCreateLaunchCommand.swift
//  2041
//
//  How a brief starts its agent (plan 2026-12-15, Phase 1). The brief's text
//  never enters the command line: it is written to the brief's prompt file and
//  the shell reads it back with "$(cat '…')", whose output is never parsed
//  again, so nothing typed in a brief can run as a command. Paths are quoted
//  one by one. How each agent takes attachments was checked on 2026-12-15
//  (two PNGs and a PDF, names with spaces, each read back exactly):
//
//  - Twin-Sparrow takes files as @path arguments.
//  - Claude Code reads files named by path in its prompt.
//  - Codex takes images with -i and reads other files named by path.
//
//  A folder is never copied; every agent is given its path.
//

import Foundation

enum iTermCreateAgent: String, CaseIterable {
    case twinSparrow = "tws"
    case claude = "claude"
    case codex = "codex"

    var title: String {
        switch self {
        case .twinSparrow:
            return "Twin-Sparrow"
        case .claude:
            return "Claude Code"
        case .codex:
            return "Codex"
        }
    }
}

enum iTermCreateLaunchCommand {
    static let filesHeading = "Attached files (copies made for this brief; read them from these paths):"
    static let foldersHeading = "Folders (read them in place):"

    /// The prompt the agent starts with: the brief, then the paths the agent
    /// is not otherwise given.
    static func prompt(agent: iTermCreateAgent,
                       text: String,
                       attachments: [iTermCreateBriefAttachment]) -> String {
        let folders = attachments.filter { $0.kind == .folder }
        // Twin-Sparrow is handed files as @arguments; the others read them by path.
        let files = agent == .twinSparrow ? [] : attachments.filter { $0.kind != .folder }
        // The prompt is one argument; an agent's option parser would take one
        // that begins with "-" (a brief that opens with a bullet list) for an
        // option. A leading line break keeps it a message, whatever the agent.
        var sections = [text.hasPrefix("-") ? "\n" + text : text]
        if !files.isEmpty {
            sections.append(([filesHeading] + files.map { "- \($0.path)" }).joined(separator: "\n"))
        }
        if !folders.isEmpty {
            sections.append(([foldersHeading] + folders.map { "- \($0.path)" }).joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }

    /// The command line for the agent. `executable` is the agent's command as
    /// set in 2041 (it may carry options of its own); `promptPath` is the
    /// sealed prompt file.
    static func command(agent: iTermCreateAgent,
                        executable: String,
                        attachments: [iTermCreateBriefAttachment],
                        promptPath: String) -> String {
        let trimmed = executable.trimmingCharacters(in: .whitespacesAndNewlines)
        var words = [trimmed.isEmpty ? agent.rawValue : trimmed]
        let message = "\"$(cat \(shellQuoted(promptPath)))\""
        switch agent {
        case .twinSparrow:
            words += attachments.filter { $0.kind != .folder }.map { "@" + shellQuoted($0.path) }
            words.append(message)
        case .claude:
            words.append(message)
        case .codex:
            words.append(message)
            for image in attachments where image.kind == .image {
                words += ["-i", shellQuoted(image.path)]
            }
        }
        return words.joined(separator: " ")
    }

    /// One word to the shell, whatever it holds: single quotes, with each
    /// single quote closed, escaped and reopened.
    static func shellQuoted(_ value: String) -> String {
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
