//
//  iTermRoomTemplates.swift
//  2041
//
//  What a room is for (plan 2026-12-15, Phase 2): Cold review, Audit,
//  Research, Blank. Each is a Markdown file Chief owns, in 2041's
//  RoomTemplates folder, seeded with these four the first time it is needed
//  and never overwritten after. A template's text goes before the brief; an
//  optional first line names the file the agent leaves its finding in:
//
//      <!-- result: review.md -->
//      This is a cold review. …
//
//  The room shows "finding" once that file appears in its .context folder.
//

import Foundation

struct iTermRoomTemplate: Equatable {
    /// The file's name without .md: what the menu and the room's title show.
    let name: String
    /// A leaf name in the room's .context folder, or nil for none (Blank).
    let resultFile: String?
    /// Put before the brief; empty for none.
    let instruction: String
}

enum iTermRoomTemplates {
    static let folderName = "RoomTemplates"

    /// The four that ship, in the order the menu shows them.
    static let defaults: [iTermRoomTemplate] = [
        iTermRoomTemplate(
            name: "Cold review",
            resultFile: "review.md",
            instruction: """
            This is a cold review. You have not seen this work or any discussion of it, and that is the point: judge it on what is here. Read the brief and everything attached, check its claims against the files, and say what holds, what does not, and what you would cut. Write your verdict to .context/review.md.
            """),
        iTermRoomTemplate(
            name: "Audit",
            resultFile: "audit.md",
            instruction: """
            Audit what the brief names. Look for defects, risks and gaps, rank them by how much they matter, and name the file and line for each. Write your findings to .context/audit.md.
            """),
        iTermRoomTemplate(
            name: "Research",
            resultFile: "notes.md",
            instruction: """
            Research what the brief asks. Prefer primary sources, say what you could not confirm, and keep facts apart from inference. Write what you found, with its sources, to .context/notes.md.
            """),
        iTermRoomTemplate(name: "Blank", resultFile: nil, instruction: ""),
    ]

    /// The templates in `folder`, seeding the defaults when the folder does
    /// not exist yet. The shipped four come first in their order, then any
    /// others by name. Unreadable files are skipped.
    static func load(from folder: URL, fileManager: FileManager = .default) -> [iTermRoomTemplate] {
        seedIfMissing(folder, fileManager: fileManager)
        let files = (try? fileManager.contentsOfDirectory(at: folder,
                                                          includingPropertiesForKeys: nil,
                                                          options: [.skipsHiddenFiles])) ?? []
        var templates: [iTermRoomTemplate] = []
        for file in files where file.pathExtension.lowercased() == "md" {
            guard let data = try? Data(contentsOf: file), data.count <= 64 * 1024,
                  let text = String(data: data, encoding: .utf8) else {
                continue
            }
            templates.append(parse(name: file.deletingPathExtension().lastPathComponent, contents: text))
        }
        let order = defaults.map(\.name)
        templates.sort { a, b in
            let ia = order.firstIndex(of: a.name) ?? Int.max
            let ib = order.firstIndex(of: b.name) ?? Int.max
            return ia != ib ? ia < ib : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return templates.isEmpty ? defaults : templates
    }

    /// Writes the four defaults, once, when the folder does not exist.
    static func seedIfMissing(_ folder: URL, fileManager: FileManager = .default) {
        guard !fileManager.fileExists(atPath: folder.path) else { return }
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            for template in defaults {
                let url = folder.appendingPathComponent(template.name + ".md")
                try Data(render(template).utf8).write(to: url, options: [.withoutOverwriting])
            }
        } catch {
            // The menu falls back to the defaults in memory.
        }
    }

    static func render(_ template: iTermRoomTemplate) -> String {
        let head = template.resultFile.map { "<!-- result: \($0) -->\n\n" } ?? ""
        return head + template.instruction + (template.instruction.isEmpty ? "" : "\n")
    }

    /// A template from a file's text. The result line must name a plain leaf
    /// (letters, digits, . _ -, ending .md); anything else is ignored.
    static func parse(name: String, contents: String) -> iTermRoomTemplate {
        var body = contents
        var result: String?
        let lines = contents.components(separatedBy: "\n")
        if let first = lines.first?.trimmingCharacters(in: .whitespaces),
           first.hasPrefix("<!--"), first.hasSuffix("-->") {
            let inner = first.dropFirst(4).dropLast(3).trimmingCharacters(in: .whitespaces)
            if inner.lowercased().hasPrefix("result:") {
                let leaf = inner.dropFirst("result:".count).trimmingCharacters(in: .whitespaces)
                if isPlainResultName(leaf) {
                    result = leaf
                }
                body = lines.dropFirst().joined(separator: "\n")
            }
        }
        return iTermRoomTemplate(name: name,
                                 resultFile: result,
                                 instruction: body.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func isPlainResultName(_ leaf: String) -> Bool {
        guard leaf.count <= 64, leaf.hasSuffix(".md"), !leaf.hasPrefix(".") else { return false }
        return leaf.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0) }
    }
}
