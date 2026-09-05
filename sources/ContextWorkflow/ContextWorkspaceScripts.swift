//
//  ContextWorkspaceScripts.swift
//  iTerm2SharedARC
//
//  Companion-writable Setup/Run scripts. File is the source of truth.
//  Parsing does not execute.
//

import Foundation

enum ContextWorkspaceScripts {
    static let relativePath = ".aurelian/workspace.toml"
    static let maxBytes = 65_536

    struct Scripts: Equatable {
        var setup: String?
        var run: String?
    }

    static func load(directory: String) -> Scripts {
        guard !directory.isEmpty else { return Scripts() }
        let url = URL(fileURLWithPath: directory)
            .appendingPathComponent(".aurelian")
            .appendingPathComponent("workspace.toml")
        guard let data = try? Data(contentsOf: url), data.count <= maxBytes,
              let text = String(data: data, encoding: .utf8) else {
            return Scripts()
        }
        return parse(text)
    }

    static func parse(_ text: String) -> Scripts {
        var setup: String?
        var run: String?
        var inScripts = false
        var index = text.startIndex
        while index < text.endIndex {
            skipWhitespaceAndComments(text, index: &index)
            guard index < text.endIndex else { break }
            if text[index] == "[" {
                let header = readHeader(text, index: &index)
                inScripts = header == "scripts"
                continue
            }
            guard inScripts else {
                skipLine(text, index: &index)
                continue
            }
            let key = readBareKey(text, index: &index)
            skipWhitespaceAndComments(text, index: &index)
            guard index < text.endIndex, text[index] == "=" else {
                skipLine(text, index: &index)
                continue
            }
            text.formIndex(after: &index)
            skipWhitespaceAndComments(text, index: &index)
            let value = readValue(text, index: &index)
            switch key {
            case "setup": setup = emptyToNil(value)
            case "run": run = emptyToNil(value)
            default: break
            }
        }
        return Scripts(setup: setup, run: run)
    }

    private static func emptyToNil(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : value
    }

    private static func skipWhitespaceAndComments(_ text: String, index: inout String.Index) {
        while index < text.endIndex {
            let ch = text[index]
            if ch == " " || ch == "\t" || ch == "\n" || ch == "\r" {
                text.formIndex(after: &index)
                continue
            }
            if ch == "#" {
                skipLine(text, index: &index)
                continue
            }
            break
        }
    }

    private static func skipLine(_ text: String, index: inout String.Index) {
        while index < text.endIndex, text[index] != "\n" {
            text.formIndex(after: &index)
        }
        if index < text.endIndex {
            text.formIndex(after: &index)
        }
    }

    private static func readHeader(_ text: String, index: inout String.Index) -> String {
        text.formIndex(after: &index)
        var name = ""
        while index < text.endIndex, text[index] != "]" {
            if text[index] != "\n" {
                name.append(text[index])
            }
            text.formIndex(after: &index)
        }
        if index < text.endIndex {
            text.formIndex(after: &index)
        }
        return name.trimmingCharacters(in: .whitespaces)
    }

    private static func readBareKey(_ text: String, index: inout String.Index) -> String {
        var key = ""
        while index < text.endIndex {
            let ch = text[index]
            if ch.isLetter || ch.isNumber || ch == "_" || ch == "-" {
                key.append(ch)
                text.formIndex(after: &index)
            } else {
                break
            }
        }
        return key
    }

    private static func readValue(_ text: String, index: inout String.Index) -> String {
        guard index < text.endIndex else { return "" }
        if text[index] == "\"" {
            let triple = text.index(index, offsetBy: 2, limitedBy: text.endIndex)
            if let triple, text[index...triple] == "\"\"\"" {
                index = text.index(after: triple)
                return readUntil(text, index: &index, delimiter: "\"\"\"")
            }
            text.formIndex(after: &index)
            return readQuoted(text, index: &index, quote: "\"")
        }
        if text[index] == "'" {
            let triple = text.index(index, offsetBy: 2, limitedBy: text.endIndex)
            if let triple, text[index...triple] == "'''" {
                index = text.index(after: triple)
                return readUntil(text, index: &index, delimiter: "'''")
            }
            text.formIndex(after: &index)
            return readQuoted(text, index: &index, quote: "'")
        }
        var value = ""
        while index < text.endIndex, text[index] != "\n", text[index] != "#" {
            value.append(text[index])
            text.formIndex(after: &index)
        }
        return value.trimmingCharacters(in: .whitespaces)
    }

    private static func readQuoted(_ text: String, index: inout String.Index, quote: Character) -> String {
        var value = ""
        while index < text.endIndex {
            let ch = text[index]
            if ch == quote {
                text.formIndex(after: &index)
                break
            }
            if ch == "\\" {
                text.formIndex(after: &index)
                guard index < text.endIndex else { break }
                let escaped = text[index]
                switch escaped {
                case "n": value.append("\n")
                case "t": value.append("\t")
                case "\\": value.append("\\")
                default: value.append(escaped)
                }
                text.formIndex(after: &index)
                continue
            }
            value.append(ch)
            text.formIndex(after: &index)
        }
        return value
    }

    private static func readUntil(_ text: String, index: inout String.Index, delimiter: String) -> String {
        var value = ""
        while index < text.endIndex {
            if text[index...].hasPrefix(delimiter) {
                index = text.index(index, offsetBy: delimiter.count)
                break
            }
            value.append(text[index])
            text.formIndex(after: &index)
        }
        if value.hasPrefix("\n") {
            value.removeFirst()
        }
        return value
    }

    static func encode(_ scripts: Scripts) -> String {
        func block(_ key: String, _ value: String) -> String {
            let body = value.hasSuffix("\n") ? String(value.dropLast()) : value
            return "\(key) = \"\"\"\n\(body)\n\"\"\""
        }
        var parts = ["[scripts]"]
        if let setup = scripts.setup, !setup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(block("setup", setup))
        }
        if let run = scripts.run, !run.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(block("run", run))
        }
        return parts.joined(separator: "\n") + "\n"
    }

    static func save(directory: String, updating key: String, body: String) throws {
        guard !directory.isEmpty else {
            throw ContextIngestError(code: .malformed, message: "No source folder")
        }
        var scripts = load(directory: directory)
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? nil : body
        if key == "setup" {
            scripts.setup = value
        } else if key == "run" {
            scripts.run = value
        } else {
            throw ContextIngestError(code: .malformed, message: "Unknown script kind")
        }
        let encoded = encode(scripts)
        let data = Data(encoded.utf8)
        if data.count > maxBytes {
            throw ContextIngestError(code: .oversized, message: "workspace.toml exceeds size limit")
        }
        let dir = URL(fileURLWithPath: directory).appendingPathComponent(".aurelian")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appendingPathComponent("workspace.toml"), options: .atomic)
    }

    static func companionPrompt(kind: String) -> String {
        let focus = kind == "run" ? "run" : "setup"
        return """
Write or update `.aurelian/workspace.toml` in this repository, focusing on the \(focus) script.

Use this shape:

[scripts]
setup = \"\"\"
commands that prepare this folder
\"\"\"
run = \"\"\"
the command you repeat
\"\"\"

Inspect Makefile, package files, README, and existing scripts. Keep commands non-interactive. Do not execute the scripts. Only write the file. Preserve any script you are not changing.
"""
    }
}
