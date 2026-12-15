// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Browser/Create/iTermCreateBriefStore.swift \
//   sources/Browser/Create/iTermCreateLaunchCommand.swift \
//   tests/aurelian_create_native.swift -o /tmp/aurelian-create-test \
//   && /tmp/aurelian-create-test
//
// Create's trust boundary (plan 2026-12-15, Phase 1): what a brief keeps of the
// files given to it, what it refuses, and the command line that starts an
// agent. The command is run through a real zsh, once as the app nests it, with
// a stand-in agent that prints its arguments, so what an agent would receive
// is checked exactly. Everything happens in a temporary folder.
import Darwin
import Foundation

@main
struct CreateBriefTest {
    static var failures = 0
    static var passes = 0

    static func check(_ condition: @autoclosure () -> Bool, _ label: String, file: String = #file, line: Int = #line) {
        if condition() {
            passes += 1
        } else {
            failures += 1
            print("FAIL \(label) (line \(line))")
        }
    }

    static func expectRefusal(_ expected: iTermCreateBriefRefusal, _ label: String, _ body: () throws -> Void) {
        do {
            try body()
            check(false, "\(label): no refusal")
        } catch let refusal as iTermCreateBriefRefusal {
            check(refusal == expected, "\(label): got \(refusal)")
        } catch {
            check(false, "\(label): unexpected \(error)")
        }
    }

    static func main() throws {
        let temp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("aurelian-create-test-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)

        let originals = temp.appendingPathComponent("originals", isDirectory: true)
        try fm.createDirectory(at: originals, withIntermediateDirectories: true)
        let picture = originals.appendingPathComponent("first image.png")
        try Data(repeating: 7, count: 2048).write(to: picture)
        let pdf = originals.appendingPathComponent("notes 'quoted'.pdf")
        try Data("%PDF-1.3 test".utf8).write(to: pdf)
        let folder = originals.appendingPathComponent("docs folder", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: folder.appendingPathComponent("inside.txt"))
        let link = originals.appendingPathComponent("link to picture.png")
        try fm.createSymbolicLink(at: link, withDestinationURL: picture)

        try safeNames()
        try attaching(temp: temp, picture: picture, pdf: pdf, folder: folder, link: link)
        try limits(temp: temp, picture: picture, pdf: pdf, originals: originals)
        try sealing(temp: temp, picture: picture)
        try pruning(temp: temp)
        try commands(temp: temp, picture: picture, pdf: pdf, folder: folder)

        // exit() skips defer: the folder is removed here, before it.
        try? fm.removeItem(at: temp)
        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Names

    static func safeNames() throws {
        check(iTermCreateBriefStore.safeName("a/b:c.png") == "abc.png", "separators removed")
        check(iTermCreateBriefStore.safeName("..hidden.txt") == "hidden.txt", "leading dots removed")
        check(iTermCreateBriefStore.safeName("") == "attachment", "empty becomes attachment")
        check(iTermCreateBriefStore.safeName("..") == "attachment", "dots alone become attachment")
        check(iTermCreateBriefStore.safeName("bad\u{0}\nname.md") == "badname.md", "control characters removed")
        let long = String(repeating: "x", count: 300) + ".png"
        let safe = iTermCreateBriefStore.safeName(long)
        check(safe.count == 120 && safe.hasSuffix(".png"), "long names cut to 120, extension kept")
    }

    // MARK: - Attaching

    static func attaching(temp: URL, picture: URL, pdf: URL, folder: URL, link: URL) throws {
        let store = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-a"))
        let image = try store.addItem(at: picture)
        check(image.kind == .image, "png is an image")
        check(image.name == "first image.png", "shown name is the original's")
        check(image.path.hasPrefix(store.draftFolder.path + "/attachments/"), "copy lives in the draft folder")
        check(image.path != picture.path, "the original is not the copy")
        check(FileManager.default.contentsEqual(atPath: image.path, andPath: picture.path), "copy is byte-equal")
        check(image.byteCount == 2048, "byte count recorded")

        let document = try store.addItem(at: pdf)
        check(document.kind == .file, "pdf is a file")

        let mention = try store.addItem(at: folder)
        check(mention.kind == .folder && mention.path == folder.resolvingSymlinksInPath().path, "folder is named by path")
        check(mention.byteCount == 0, "a folder adds no bytes")
        check(!FileManager.default.fileExists(atPath: store.draftFolder.appendingPathComponent("attachments/\(mention.id)").path),
              "a folder is not copied")

        expectRefusal(.alreadyAttached(name: "link to picture.png"), "a symlink to an attached file") {
            try store.addItem(at: link)
        }
        expectRefusal(.unreadable(name: "missing.png"), "a missing file") {
            try store.addItem(at: temp.appendingPathComponent("missing.png"))
        }
        let fifo = temp.appendingPathComponent("a pipe")
        check(mkfifo(fifo.path, 0o600) == 0, "made a fifo")
        expectRefusal(.notFileOrFolder(name: "a pipe"), "a fifo") {
            try store.addItem(at: fifo)
        }

        let removedPath = image.path
        check(store.removeAttachment(id: image.id), "remove finds the attachment")
        check(!FileManager.default.fileExists(atPath: removedPath), "remove deletes the copy")
        check(FileManager.default.fileExists(atPath: picture.path), "remove leaves the original")
        check(!store.removeAttachment(id: image.id), "removing twice is a no-op")
        check(store.removeAttachment(id: mention.id), "a folder can be removed")
        check(FileManager.default.fileExists(atPath: folder.path), "removing a folder leaves it in place")

        check(store.nextPastedImageName() == "Pasted image.png", "first pasted name")
        let pasted = try store.addImage(pngData: Data([0x89, 0x50, 0x4E, 0x47]), name: store.nextPastedImageName())
        check(pasted.kind == .image && pasted.name == "Pasted image.png", "pasted image attached")
        check(store.nextPastedImageName() == "Pasted image 2.png", "second pasted name")
    }

    // MARK: - Limits

    static func limits(temp: URL, picture: URL, pdf: URL, originals: URL) throws {
        var limits = iTermCreateBriefLimits.standard
        limits.maxItems = 2
        let few = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-b"), limits: limits)
        try few.addItem(at: picture)
        try few.addItem(at: pdf)
        expectRefusal(.tooMany(limit: 2), "a third item") {
            try few.addItem(at: originals)
        }

        limits = .standard
        limits.maxFileBytes = 1000
        let small = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-c"), limits: limits)
        expectRefusal(.fileTooLarge(name: "first image.png", limitBytes: 1000), "a file over the per-file limit") {
            try small.addItem(at: picture)
        }
        check(small.attachments.isEmpty, "a refused file leaves nothing")

        limits = .standard
        limits.maxTotalBytes = 3000
        let total = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-d"), limits: limits)
        try total.addItem(at: picture)
        let second = originals.appendingPathComponent("second.png")
        try Data(repeating: 1, count: 2048).write(to: second)
        expectRefusal(.totalTooLarge(limitBytes: 3000), "a file over the brief's total") {
            try total.addItem(at: second)
        }

        limits = .standard
        limits.maxTextCharacters = 10
        let text = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-e"), limits: limits)
        expectRefusal(.emptyText, "blank text") { _ = try text.validatedText("  \n\t ") }
        expectRefusal(.textTooLong(limit: 10), "long text") { _ = try text.validatedText(String(repeating: "a", count: 11)) }
        check((try? text.validatedText("  brief\n")) == "brief", "text is trimmed")
    }

    // MARK: - Sealing

    static func sealing(temp: URL, picture: URL) throws {
        let store = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-f"))
        try store.addItem(at: picture)
        let firstDraft = store.draftID
        let folder = store.draftFolder
        let promptURL = try store.seal(prompt: "the prompt\nline two", record: ["agent": "tws", "directory": "/tmp"])
        check(promptURL.path == folder.appendingPathComponent("prompt.md").path, "prompt file in the brief's folder")
        check((try? String(contentsOf: promptURL, encoding: .utf8)) == "the prompt\nline two", "prompt written exactly")
        let recordData = try Data(contentsOf: folder.appendingPathComponent("brief.json"))
        let record = try JSONSerialization.jsonObject(with: recordData) as? [String: Any]
        check(record?["agent"] as? String == "tws", "record keeps the agent")
        check((record?["attachments"] as? [[String: String]])?.first?["name"] == "first image.png", "record lists attachments")
        check(store.draftID != firstDraft && store.attachments.isEmpty, "sealing starts the next draft")

        try store.addItem(at: picture)
        let abandoned = store.draftFolder
        check(FileManager.default.fileExists(atPath: abandoned.path), "a draft with a copy has a folder")
        store.discardDraft()
        check(!FileManager.default.fileExists(atPath: abandoned.path), "discard removes the draft")
        check(FileManager.default.fileExists(atPath: folder.path), "discard leaves sealed briefs")
    }

    // MARK: - Pruning

    static func pruning(temp: URL) throws {
        let fm = FileManager.default
        let root = temp.appendingPathComponent("briefs-g", isDirectory: true)
        let old = Date(timeIntervalSinceNow: -8 * 24 * 60 * 60)
        func folder(_ name: String, sealed: Bool, modified: Date) throws -> URL {
            let url = root.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            if sealed {
                try Data("{}".utf8).write(to: url.appendingPathComponent("brief.json"))
            }
            try fm.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
            return url
        }
        let abandoned = try folder(UUID().uuidString, sealed: false, modified: old)
        let sealedOld = try folder(UUID().uuidString, sealed: true, modified: old)
        let recent = try folder(UUID().uuidString, sealed: false, modified: Date())
        let foreign = try folder("not-a-draft", sealed: false, modified: old)
        _ = iTermCreateBriefStore(root: root)
        check(!fm.fileExists(atPath: abandoned.path), "an old unsealed draft is removed")
        check(fm.fileExists(atPath: sealedOld.path), "an old sealed brief stays")
        check(fm.fileExists(atPath: recent.path), "a recent draft stays")
        check(fm.fileExists(atPath: foreign.path), "a folder not named like a draft stays")

        // Audit 2026-12-15. A draft open in another window is never removed,
        // however old, and a draft's age is the newest date anywhere inside it.
        func age(_ folder: URL) throws {
            for case let item as URL in fm.enumerator(at: folder, includingPropertiesForKeys: nil)! {
                try fm.setAttributes([.modificationDate: old], ofItemAtPath: item.path)
            }
            try fm.setAttributes([.modificationDate: old], ofItemAtPath: folder.path)
        }
        let note = temp.appendingPathComponent("note.txt")
        try Data("note".utf8).write(to: note)
        let shared = temp.appendingPathComponent("briefs-g2", isDirectory: true)
        var windowA: iTermCreateBriefStore? = iTermCreateBriefStore(root: shared)
        _ = try windowA?.addItem(at: note)
        let openDraft = windowA!.draftFolder
        try age(openDraft)
        _ = iTermCreateBriefStore(root: shared)
        check(fm.fileExists(atPath: openDraft.path), "a draft open in another window stays, however old")
        windowA = nil
        _ = iTermCreateBriefStore(root: shared)
        check(!fm.fileExists(atPath: openDraft.path), "once no window holds it, an old draft goes")

        let quiet = try folder(UUID().uuidString, sealed: false, modified: old)
        let inner = quiet.appendingPathComponent("attachments/A1", isDirectory: true)
        try fm.createDirectory(at: inner, withIntermediateDirectories: true)
        try Data("fresh".utf8).write(to: inner.appendingPathComponent("added today.png"))
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: inner.path)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: quiet.appendingPathComponent("attachments").path)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: quiet.path)
        _ = iTermCreateBriefStore(root: root)
        check(fm.fileExists(atPath: quiet.path), "an attachment added today keeps an old-looking draft")

        let held = iTermCreateBriefStore(root: shared)
        let first = held.draftID
        check(iTermCreateBriefStore.openDrafts.contains(first), "a store's draft is open")
        held.discardDraft()
        check(!iTermCreateBriefStore.openDrafts.contains(first) && iTermCreateBriefStore.openDrafts.contains(held.draftID),
              "a discarded draft is closed, and the next one open")
    }

    // MARK: - Commands

    static func commands(temp: URL, picture: URL, pdf: URL, folder: URL) throws {
        let store = iTermCreateBriefStore(root: temp.appendingPathComponent("briefs-h"))
        let image = try store.addItem(at: picture)
        let document = try store.addItem(at: pdf)
        let mention = try store.addItem(at: folder)
        // Names that broke the launch through iTerm2's own command-line parsing
        // (audit, 2026-12-15): an apostrophe, and a quote behind a backslash
        // carrying a command. A name cannot hold "/", so the command needs none.
        let named = { (name: String) throws -> iTermCreateBriefAttachment in
            let url = temp.appendingPathComponent("names").appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
            return try store.addItem(at: url)
        }
        let apostrophe = try named("Chief's notes.pdf")
        let hostileName = try named("x\\'$(touch PWNED)\\'.png")
        let attachments = [image, document, mention]

        let twsPrompt = iTermCreateLaunchCommand.prompt(agent: .twinSparrow, text: "Read these.", attachments: attachments)
        check(!twsPrompt.contains(image.path), "Twin-Sparrow's prompt does not repeat attached files")
        check(twsPrompt.contains(iTermCreateLaunchCommand.foldersHeading) && twsPrompt.contains(mention.path),
              "Twin-Sparrow's prompt names the folder")
        let claudePrompt = iTermCreateLaunchCommand.prompt(agent: .claude, text: "Read these.", attachments: attachments)
        check(claudePrompt.hasPrefix("Read these.\n\n" + iTermCreateLaunchCommand.filesHeading), "Claude's prompt lists files after the brief")
        check(claudePrompt.contains("- \(image.path)") && claudePrompt.contains("- \(document.path)"), "Claude's prompt names each file")
        check(claudePrompt.contains("- \(mention.path)"), "Claude's prompt names the folder")
        check(iTermCreateLaunchCommand.prompt(agent: .codex, text: "Only text.", attachments: []) == "Only text.",
              "no attachments, no sections")

        // A stand-in agent: prints each argument it receives, NUL-terminated.
        let stub = temp.appendingPathComponent("stand-in agent")
        try Data("#!/bin/sh\nfor a in \"$@\"; do printf '%s\\0' \"$a\"; done\n".utf8).write(to: stub)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
        let marker = temp.appendingPathComponent("pwned")
        let hostile = """
        Brief with $(touch \(marker.path)) and `touch \(marker.path)` and "double" and 'single' quotes;
        a second line; rm nothing \\ backslash $HOME
        """
        let promptPath = temp.appendingPathComponent("prompt it's.md")
        let executable = iTermCreateLaunchCommand.shellQuoted(stub.path)
        let nameMarker = temp.appendingPathComponent("PWNED")
        let withNames = attachments + [apostrophe, hostileName]
        check(hostileName.name.contains("$(touch PWNED)") && apostrophe.name == "Chief's notes.pdf",
              "names are kept as they are, quotes and all")

        for agent in iTermCreateAgent.allCases {
            let prompt = iTermCreateLaunchCommand.prompt(agent: agent, text: hostile, attachments: withNames)
            try Data(prompt.utf8).write(to: promptPath)
            let command = iTermCreateLaunchCommand.command(agent: agent, executable: executable,
                                                          attachments: withNames, promptPath: promptPath.path)
            let expected: [String]
            switch agent {
            case .twinSparrow:
                expected = ["@" + image.path, "@" + document.path, "@" + apostrophe.path, "@" + hostileName.path, prompt]
            case .claude:
                expected = [prompt]
            case .codex:
                expected = [prompt, "-i", image.path, "-i", hostileName.path]
            }
            // Once directly, and once as the app runs it: the tab's command line
            // is a constant, and the folder and command come from the environment.
            let direct = try argv(of: command, in: temp)
            check(direct == expected, "\(agent.title): agent receives exactly its arguments")
            let nested = try argv(of: "cd \"$AURELIAN_LAUNCH_DIRECTORY\" && eval \"$AURELIAN_LAUNCH_COMMAND\"",
                                  in: FileManager.default.temporaryDirectory,
                                  environment: ["AURELIAN_LAUNCH_DIRECTORY": temp.path, "AURELIAN_LAUNCH_COMMAND": command])
            check(nested == expected, "\(agent.title): as the app launches it, the same arguments")
        }
        check(!FileManager.default.fileExists(atPath: marker.path), "nothing in the brief ran")
        check(!FileManager.default.fileExists(atPath: nameMarker.path), "nothing in a file's name ran")

        // A brief that opens with a bullet list is still one message, not an option.
        let bullets = iTermCreateLaunchCommand.prompt(agent: .claude, text: "- first\n- second", attachments: [])
        check(bullets == "\n- first\n- second", "a leading dash is kept off the front of the argument")
        try Data(bullets.utf8).write(to: promptPath)
        let dashed = try argv(of: iTermCreateLaunchCommand.command(agent: .claude, executable: executable,
                                                                   attachments: [], promptPath: promptPath.path),
                              in: temp)
        check(dashed.count == 1 && !dashed[0].hasPrefix("-") && dashed[0].hasSuffix("- second"),
              "the message argument does not begin with a dash")
        check(iTermCreateLaunchCommand.prompt(agent: .claude, text: "Plain.", attachments: []) == "Plain.",
              "other briefs are left as written")
        check(iTermCreateLaunchCommand.command(agent: .claude, executable: "  ", attachments: [], promptPath: "/p")
              == "claude \"$(cat '/p')\"", "an empty executable falls back to the agent's name")
    }

    /// Runs `command` with zsh and returns the NUL-separated words the stand-in printed.
    static func argv(of command: String, in directory: URL, environment: [String: String] = [:]) throws -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-f", "-c", command]
        process.currentDirectoryURL = directory
        if !environment.isEmpty {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        }
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        var words = data.split(separator: 0, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        if words.last == "" {
            words.removeLast()
        }
        return words
    }
}
