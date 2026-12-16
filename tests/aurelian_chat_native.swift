// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Browser/Document/iTermSumiPages.swift \
//   sources/Browser/Chat/iTermChatStore.swift \
//   sources/Browser/Chat/iTermChatAgents.swift \
//   sources/Browser/Chat/iTermNewTabKind.swift \
//   sources/Browser/Chat/iTermOutsideThreads.swift \
//   tests/aurelian_chat_native.swift -o /tmp/aurelian-chat-test \
//   && /tmp/aurelian-chat-test
//
// A Chat tab (plan 2026-12-15-chat-mode, Phase 3), natively: its address lets
// a page past the browser plugin's gate, so only an exact chat id may pass;
// its record says where an agent runs, so a tampered one must not load; and a
// command a page asks to have typed is typed, never run, so no line break may
// reach the terminal.
import AppKit

// The iTerm2 helpers the store and the new-tab setting use, for a build
// without the app.
func DLog(_ message: @autoclosure () -> String) {}

/// Defaults held in memory, so the test writes nothing to ~/Library/Preferences.
final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
}

let testDefaults: UserDefaults = MemoryDefaults(suiteName: nil)!

final class iTermUserDefaults {
    static func userDefaults() -> UserDefaults { testDefaults }
}

/// The host bridge, as iTermOutsideThreads uses it: what it was asked, kept.
@MainActor
final class iTermAgentHost {
    static let shared = iTermAgentHost()
    var sent: [[String: Any]] = []
    var attached: [String] = []
    func attach(_ session: String, page: ObjectIdentifier, listener: @escaping ([String: Any]) -> Void) { attached.append(session) }
    func send(_ command: [String: Any]) -> Bool { sent.append(command); return true }
}

extension FileManager {
    func applicationSupportDirectory() -> String? { nil }
}

@main
struct ChatNativeTest {
    static var failures = 0
    static var passes = 0

    static func check(_ condition: @autoclosure () -> Bool, _ label: String, line: Int = #line) {
        if condition() {
            passes += 1
        } else {
            failures += 1
            print("FAIL \(label) (line \(line))")
        }
    }

    @MainActor
    static func main() {
        addresses()
        commands()
        files()
        store()
        agents()
        papers()
        asks()
        newTabs()
        outsideThreads()
        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - The address

    static func addresses() {
        let id = UUID().uuidString
        let url = iTermSumiPages.chatURLString(forID: id)
        check(url == "iterm2-about:chat?id=\(id)", "a chat's address")
        check(iTermSumiPages.chatID(fromURLString: url) == id, "round trip")
        check(iTermSumiPages.chatURLString(forID: id.lowercased()) == url, "an id is written one way")
        check(iTermSumiPages.chatID(fromURLString: url! + "#turn-3") == id, "a fragment is not part of the id")
        check(iTermSumiPages.isSumiPageURLString(url), "a chat is a Sumi page")
        check(iTermSumiPages.chatURLString(forID: "not-a-uuid") == nil, "only a UUID makes an address")

        let nearMisses = [
            "iterm2-about:chat?id=",
            "iterm2-about:chat?id=\(id.lowercased())",
            "iterm2-about:chat?id=\(id)&x=1",
            "iterm2-about:chat?id=\(id)/../x",
            "iterm2-about:chat?id= \(id)",
            "iterm2-about:chat?id=\(id) ",
            "iterm2-about:chat?id=\(id)?",
            "iterm2-about:chat?id=\(id)%00",
            "iterm2-about:chat?ID=\(id)",
            "iterm2-about:chats?id=\(id)",
            "ITERM2-ABOUT:chat?id=\(id)",
            "https://example.com/?iterm2-about:chat?id=\(id)",
            "x-iterm2-about:chat?id=\(id)",
            "iterm2-about:document?path=%2Ftmp%2Fa.md&iterm2-about:chat?id=\(id)",
        ]
        for miss in nearMisses {
            check(iTermSumiPages.chatID(fromURLString: miss) == nil, "not a chat: \(miss)")
        }
        check(!iTermSumiPages.isSumiPageURLString("iterm2-about:chat?id=\(id)x"), "a near miss isn't a Sumi page")
        check(!iTermSumiPages.isSumiPageURLString(nil), "nothing isn't a Sumi page")
    }

    // MARK: - Open in terminal

    static func commands() {
        check(iTermSumiPages.typeableCommand("ls -la") == "ls -la", "a plain command is typed as it is")
        check(iTermSumiPages.typeableCommand("  git status  ") == "git status", "trimmed")
        check(iTermSumiPages.typeableCommand("echo 'café' → ok") == "echo 'café' → ok", "text is kept")
        let breaks = ["ls\nrm -rf x", "ls\r", "ls\r\nrm x", "\nls", "ls\u{2028}x", "ls\u{2029}x", "ls\u{85}x", "ls\u{0B}x", "ls\u{0C}x"]
        for command in breaks {
            check(iTermSumiPages.spansLines(command), "spans lines: \(command.debugDescription)")
            check(iTermSumiPages.typeableCommand(command) == nil, "never typed: \(command.debugDescription)")
        }
        check(!iTermSumiPages.spansLines("ls -la"), "one line")
        check(iTermSumiPages.typeableCommand("ls\u{1B}[201~; rm x") == "ls[201~; rm x", "an escape can't end a paste or move the cursor")
        check(iTermSumiPages.typeableCommand("ls\u{03}\u{04}\u{7F}\u{9B}x") == "lsx", "C0, DEL and C1 controls are removed")
        check(iTermSumiPages.typeableCommand("ls\tx") == "lsx", "a tab would complete; it is removed")
        check(iTermSumiPages.typeableCommand("") == nil, "nothing to type")
        check(iTermSumiPages.typeableCommand("\u{07}\u{1B}") == nil, "only controls: nothing to type")
        for command in breaks + ["a\u{1B}b", "x\u{9B}y"] {
            let typed = iTermSumiPages.typeableCommand(command) ?? ""
            check(!typed.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F || (0x80...0x9F).contains($0.value) },
                  "nothing typed holds a control: \(command.debugDescription)")
        }
    }

    // MARK: - A file a chat names (the acceptance run, 2026-12-16)

    static func files() {
        let folder = "/Users/me/project"
        check(iTermSumiPages.filePath("planets.md", inFolder: folder) == "/Users/me/project/planets.md",
              "a file named as Twin-Sparrow names it, relative to the chat's folder")
        check(iTermSumiPages.filePath("docs/./a.md", inFolder: folder) == "/Users/me/project/docs/a.md", "standardized")
        check(iTermSumiPages.filePath("../notes.md", inFolder: folder) == "/Users/me/notes.md", "up from the folder")
        check(iTermSumiPages.filePath("/tmp/x.md", inFolder: folder) == "/tmp/x.md", "an absolute path as it is")
        check(iTermSumiPages.filePath("~/x.md", inFolder: folder) == (NSHomeDirectory() as NSString).appendingPathComponent("x.md"),
              "from home")
        check(iTermSumiPages.filePath("~other/x.md", inFolder: folder) == "/Users/me/project/~other/x.md",
              "only ~/ means home")
        check(iTermSumiPages.filePath("", inFolder: folder) == nil, "nothing named")
        check(iTermSumiPages.filePath("a\0b.md", inFolder: folder) == nil, "no NUL")
        check(iTermSumiPages.filePath(String(repeating: "a", count: 4097), inFolder: folder) == nil, "bounded")
        check(iTermSumiPages.filePath("a.md", inFolder: "relative") == nil, "only against a real folder")
    }

    // MARK: - Settings › Agents

    static func agents() {
        // What `claude auth status --json` says, with the parts Settings must not keep.
        let signedIn = #"{"loggedIn": true, "authMethod": "claude.ai", "subscriptionType": "max", "email": "someone@example.com", "orgName": "Org"}"#
        let claude = iTermChatAgents.claude(path: "/Users/me/.local/bin/claude", statusJSON: signedIn)
        check(claude.signedIn && claude.how == "claude.ai · max", "signed in, with how")
        check(!String(describing: claude).contains("example.com") && !String(describing: claude).contains("Org"), "the email and organisation aren't kept")
        let out = iTermChatAgents.claude(path: "/usr/local/bin/claude", statusJSON: #"{"loggedIn": false}"#)
        check(!out.signedIn && out.how == nil && out.path == "/usr/local/bin/claude", "installed, not signed in")
        check(iTermChatAgents.claude(path: nil, statusJSON: signedIn).path == nil, "not installed: nothing else matters")
        check(!iTermChatAgents.claude(path: "/c", statusJSON: "not json").signedIn, "an answer that isn't JSON is not signed in")
        check(!iTermChatAgents.claude(path: "/c", statusJSON: nil).signedIn, "no answer is not signed in")
        check(iTermChatAgents.claude(path: "/c", statusJSON: #"{"loggedIn": true, "authMethod": ""}"#).how == nil, "empty fields say nothing")
        // What `codex login status` says, on stderr, kept as signed in and how.
        let codex = iTermChatAgents.codex(path: "/usr/local/bin/codex", statusText: "Logged in using ChatGPT")
        check(codex.signedIn && codex.how == "ChatGPT" && codex.path == "/usr/local/bin/codex", "Codex signed in, with how")
        check(iTermChatAgents.codex(path: "/c", statusText: "WARNING: proceeding\nLogged in using an API key").how == "an API key",
              "a warning before the answer doesn't hide it")
        check(!iTermChatAgents.codex(path: "/c", statusText: "Not logged in").signedIn, "Codex not signed in")
        check(!iTermChatAgents.codex(path: "/c", statusText: nil).signedIn, "no answer is not signed in")
        check(!iTermChatAgents.codex(path: "/c", statusText: "Logged in as someone@example.com").signedIn,
              "a line with an address in it says nothing")
        check(iTermChatAgents.codex(path: nil, statusText: "Logged in using ChatGPT").path == nil, "Codex not installed")
        // A test binary carries no Agent SDK: never Claude; Codex when it's installed.
        let available = iTermChatStore.availableAgents()
        check(available.first == "twin-sparrow" && !available.contains("claude"), "without the SDK, no Claude")
        check(available.contains("codex") == iTermChatAgents.isInstalled("codex"), "Codex when it's installed")
        check(!iTermChatAgents.isInstalled("no-such-agent-\(UUID().uuidString)"), "not installed is not installed")
    }

    // MARK: - What ⌘T opens (Phase 5a)

    static func newTabs() {
        check(iTermNewTabKind.opensChats, "⌘T opens a chat until Settings says otherwise")
        let chats = iTermNewTabKind.shortcuts(opensChats: true)
        let terminals = iTermNewTabKind.shortcuts(opensChats: false)
        check(chats["New Chat"] == .init(key: "t", modifiers: [.command]), "chat: ⌘T is New Chat")
        check(chats["New Tab"] == .init(key: "t", modifiers: [.command, .shift]), "chat: ⇧⌘T is a terminal")
        check(chats["New Tab with Current Profile"] == iTermNewTabKind.Shortcut.unbound && chats["Undo Close"] == iTermNewTabKind.Shortcut.unbound,
              "chat: ⇧⌘T is only the terminal's, not Undo Close's (Chief, 2026-12-16)")
        check(terminals["New Tab"] == .init(key: "t", modifiers: [.command]), "terminal: ⌘T is New Tab again")
        check(terminals["New Chat"] == iTermNewTabKind.Shortcut.unbound && terminals["Undo Close"] == .init(key: "t", modifiers: [.command, .shift])
              && terminals["New Tab with Current Profile"] == iTermNewTabKind.Shortcut.unbound,
              "terminal: ⇧⌘T reopens a closed tab, as it did")
        for table in [chats, terminals] {
            let used = table.values.filter { !$0.key.isEmpty }.map { "\($0.key)\($0.modifiers.rawValue)" }
            check(Set(used).count == used.count, "no two items share a shortcut")
            check(table["New Tab Next to Current Tab"]?.modifiers == table["New Tab"].map { $0.modifiers.union(.option) },
                  "New Tab's alternate stays one ⌥ from it")
        }

        // Applied to a menu like the Shell menu, by identifier, starting from
        // the keys MainMenu.xib gives it. Found live: New Tab took "t" while it
        // still had ⌘ alone, which for a moment was New Chat's ⌘T, and AppKit
        // blanked its key.
        let shell = NSMenu(title: "Shell")
        let xib: [(String, String, NSEvent.ModifierFlags)] = [
            ("New Chat", "", []), ("New Tab", "t", [.command]), ("New Tab Next to Current Tab", "t", [.command, .option]),
            ("New Tab with Current Profile", "T", [.command]), ("Undo Close", "T", [.command]), ("Close", "w", [.command]),
        ]
        for (id, key, modifiers) in xib {
            let item = NSMenuItem(title: id, action: nil, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            item.identifier = NSUserInterfaceItemIdentifier(id)
            shell.addItem(item)
        }
        func keys(_ id: String) -> String {
            guard let item = shell.item(withTitle: id) else { return "missing" }
            return "\(item.keyEquivalent)/\(item.keyEquivalentModifierMask.rawValue)"
        }
        let top = NSMenu(title: "Main")
        top.addItem(NSMenuItem(title: "Shell", action: nil, keyEquivalent: ""))
        top.items[0].submenu = shell
        iTermNewTabKind.apply(to: top)
        let command = NSEvent.ModifierFlags.command.rawValue, shift = NSEvent.ModifierFlags.shift.rawValue
        check(keys("New Chat") == "t/\(command)", "chat: New Chat has ⌘T (\(keys("New Chat")))")
        check(keys("New Tab") == "t/\(command | shift)", "chat: New Tab has ⇧⌘T (\(keys("New Tab")))")
        check(keys("New Tab with Current Profile") == "/0" && keys("Undo Close") == "/0", "chat: neither of the xib's ⇧⌘T items keeps it")
        check(shell.item(withTitle: "Close")?.keyEquivalent == "w", "other items keep theirs")
        testDefaults.set("terminal", forKey: iTermNewTabKind.defaultsKey)
        check(!iTermNewTabKind.opensChats, "set back to terminals")
        iTermNewTabKind.apply(to: top)
        check(keys("New Chat") == "/0" && keys("New Tab") == "t/\(command)" && keys("Undo Close") == "t/\(command | shift)",
              "terminal: ⌘T a terminal and ⇧⌘T Undo Close (\(keys("New Tab")), \(keys("Undo Close")))")
        testDefaults.removeObject(forKey: iTermNewTabKind.defaultsKey)
        iTermNewTabKind.apply(to: top)
        check(keys("New Chat") == "t/\(command)" && keys("New Tab") == "t/\(command | shift)", "and to chats again")
        testDefaults.removeObject(forKey: iTermNewTabKind.defaultsKey)

        // The agent: the last chosen while this build can run it.
        check(iTermNewTabKind.agentForNewChat() == "twin-sparrow", "Twin-Sparrow first")
        testDefaults.set("claude", forKey: "NoSyncAurelianChatLastAgent")
        check(iTermNewTabKind.agentForNewChat() == "twin-sparrow", "not Claude in a build without its SDK")
        if iTermChatStore.availableAgents().contains("codex") {
            testDefaults.set("codex", forKey: "NoSyncAurelianChatLastAgent")
            check(iTermNewTabKind.agentForNewChat() == "codex", "the last chosen, when it can run")
        }
        testDefaults.removeObject(forKey: "NoSyncAurelianChatLastAgent")
    }

    // MARK: - Threads started outside Sumi (Phase 5c)

    @MainActor
    static func outsideThreads() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aurelian-outside-test-\(UUID().uuidString)", isDirectory: true)
        iTermChatStore.directoryOverride = directory
        defer {
            try? FileManager.default.removeItem(at: directory)
            iTermChatStore.directoryOverride = nil
        }
        let threads = iTermOutsideThreads()
        threads.refreshIfStale()
        check(iTermAgentHost.shared.attached == [iTermOutsideThreads.channel], "it listens on its own channel")
        let asked = iTermAgentHost.shared.sent.compactMap { $0["agent"] as? String }
        check(asked == iTermChatStore.availableAgents() && iTermAgentHost.shared.sent.allSatisfy { $0["type"] as? String == "threads.list" },
              "it asks every agent this build can run")
        threads.refreshIfStale()
        check(iTermAgentHost.shared.sent.count == asked.count, "and not again within a minute")

        // What the host sends, held to its shape.
        check(iTermOutsideThreads.isResume("/Users/me/.twin-sparrow/agent/sessions/--p--/s.jsonl", agent: "twin-sparrow"), "a Twin-Sparrow session file")
        check(!iTermOutsideThreads.isResume("/etc/passwd", agent: "twin-sparrow"), "only a session file")
        check(!iTermOutsideThreads.isResume("/a/../b.jsonl", agent: "twin-sparrow"), "no way out of a folder")
        check(iTermOutsideThreads.isResume("01a27a17-828d-7240-b5c9-270b20bb5dcb", agent: "codex"), "a Codex thread id")
        check(!iTermOutsideThreads.isResume("--yolo", agent: "claude") && !iTermOutsideThreads.isResume("a b", agent: "claude"), "an id is an id")
        threads.receive(["type": "threads", "session": iTermOutsideThreads.channel, "agent": "codex", "entries": [
            ["resume": "t-new", "title": "Which file\nis the plan?", "cwd": "/p", "updated": 2_000],
            ["resume": "t-old", "title": "", "cwd": "/p", "updated": 1_000],
            ["resume": "t-bad", "title": "relative", "cwd": "p", "updated": 1_000],
            ["resume": "--flag", "title": "not an id", "cwd": "/p", "updated": 1_000],
            "not an entry",
        ] as [Any], "error": NSNull()])
        threads.receive(["type": "threads", "agent": "gemini", "entries": [["resume": "x", "cwd": "/p", "updated": 1]]])
        check(threads.entries["codex"]?.map(\.resume) == ["t-new", "t-old"] && threads.entries["gemini"] == nil, "only good entries, from known agents")
        check(threads.entries["codex"]?.first?.title == "Which file" && threads.entries["codex"]?.last?.title == "Untitled", "titles on one line")

        // A session a chat already continues isn't listed again.
        let rows = threads.threadRows(excludingChats: [["agent": "codex", "resume": "t-old"], ["agent": "claude", "resume": "t-new"]])
        check(rows.map { $0["id"] as? String } == ["codex|t-new"] && rows.first?["outside"] as? Bool == true, "listed once: here, or as its chat")

        // Opening one continues it in a chat that resumes it; opening it again finds that chat.
        guard let chat = threads.chatID(forThreadID: "codex|t-new"), let record = iTermChatStore.load(chat) else {
            check(false, "an outside thread opens as a chat")
            return
        }
        check(record.agent == "codex" && record.resume == "t-new" && record.cwd == "/p" && record.title == "Which file", "the chat resumes it, in its folder, by its title")
        check(record.updated == Date(timeIntervalSince1970: 2), "and keeps its time until it does more")
        check(threads.chatID(forThreadID: "codex|t-new") == chat, "the same session opens the same chat")
        check(threads.chatID(forThreadID: "codex|nothing") == nil, "an unknown thread opens nothing")
        check(record.fork == nil, "a session not in use is continued as itself")

        // The in-use guard: a session written to in the last five minutes may
        // be open elsewhere, so it is continued as a copy, or not yet.
        let now = Date(timeIntervalSince1970: 1_000_000)
        let ago = { (seconds: Double) -> Double in (now.timeIntervalSince1970 - seconds) * 1000 }
        threads.receive(["type": "threads", "agent": "claude", "entries": [
            ["resume": "c-busy", "title": "Busy", "cwd": "/p", "updated": ago(60)],
            ["resume": "c-quiet", "title": "Quiet", "cwd": "/p", "updated": ago(6 * 60)],
        ] as [Any]])
        threads.receive(["type": "threads", "agent": "twin-sparrow", "entries": [
            ["resume": "/s/--p--/busy.jsonl", "title": "Busy here too", "cwd": "/p", "updated": ago(60)],
        ] as [Any]])
        var marked: [String: [String: Any]] = [:]
        for row in threads.threadRows(excludingChats: [], now: now) {
            if let id = row["id"] as? String {
                marked[id] = row
            }
        }
        check(marked["claude|c-busy"]?["inUse"] as? Bool == true && marked["claude|c-busy"]?["canOpen"] as? Bool == true,
              "in use, Claude's is marked, and opens")
        check(marked["claude|c-quiet"]?["inUse"] as? Bool == false && marked["claude|c-quiet"]?["canOpen"] as? Bool == true,
              "quiet for five minutes: not in use")
        check(marked["twin-sparrow|/s/--p--/busy.jsonl"]?["inUse"] as? Bool == true && marked["twin-sparrow|/s/--p--/busy.jsonl"]?["canOpen"] as? Bool == false,
              "in use, Twin-Sparrow's can't open: its RPC can't copy it")
        let copied = threads.chatID(forThreadID: "claude|c-busy", now: now).flatMap { iTermChatStore.load($0) }
        check(copied?.resume == "c-busy" && copied?.fork == true, "in use, the chat continues it as a copy")
        let quiet = threads.chatID(forThreadID: "claude|c-quiet", now: now).flatMap { iTermChatStore.load($0) }
        check(quiet?.resume == "c-quiet" && quiet?.fork == nil, "not in use, as itself")
        check(threads.chatID(forThreadID: "twin-sparrow|/s/--p--/busy.jsonl", now: now) == nil, "Twin-Sparrow's waits while it is in use")
        let later = threads.chatID(forThreadID: "twin-sparrow|/s/--p--/busy.jsonl", now: now.addingTimeInterval(5 * 60)).flatMap { iTermChatStore.load($0) }
        check(later?.resume == "/s/--p--/busy.jsonl" && later?.fork == nil, "and opens, as itself, once it isn't")
        check(iTermChatStore.createChat(inDirectory: "/p", agent: "twin-sparrow", resume: "/s/x.jsonl", title: nil, updated: nil, fork: true) == nil
              && iTermChatStore.createChat(inDirectory: "/p", agent: "claude", resume: nil, title: nil, updated: nil, fork: true) == nil,
              "only a Claude or Codex session that is continued is copied")
    }

    // MARK: - The chat's paper (Settings › Appearance › Background)

    static func papers() {
        testDefaults.removeObject(forKey: iTermChatStore.paperDefaultsKey)
        check(iTermChatStore.chatPaper() == "stipple", "Stipple until one is chosen")
        var heard = 0
        let observer = NotificationCenter.default.addObserver(forName: iTermChatStore.paperDidChangeNotification, object: nil, queue: nil) { _ in
            heard += 1
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
            testDefaults.removeObject(forKey: iTermChatStore.paperDefaultsKey)
        }
        iTermChatStore.setChatPaper("washi")
        check(iTermChatStore.chatPaper() == "washi" && heard == 1, "chosen, and open chats are told")
        iTermChatStore.setChatPaper("velvet")
        check(iTermChatStore.chatPaper() == "washi" && heard == 1, "only a paper there is")
        testDefaults.set("velvet", forKey: iTermChatStore.paperDefaultsKey)
        check(iTermChatStore.chatPaper() == "stipple", "a stored value that isn't a paper reads as the default")
        check(iTermChatStore.papers == ["none", "stipple", "felt", "washi", "inkstone"], "none first")
        check(iTermChatStore.papers.map(iTermChatStore.paperTitle) == ["None", "Stipple", "Felt", "Washi", "Inkstone"], "their names")
    }

    // MARK: - Ask about this document (Phase 7b)

    static func asks() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aurelian-ask-test-\(UUID().uuidString)", isDirectory: true)
        iTermChatStore.directoryOverride = directory
        defer {
            try? FileManager.default.removeItem(at: directory)
            iTermChatStore.directoryOverride = nil
        }
        // A draft waits for its chat's page, once.
        iTermChatStore.setDraft("@a.md ", forChatID: "X")
        check(iTermChatStore.takeDraft(forChatID: "X") == "@a.md " && iTermChatStore.takeDraft(forChatID: "X") == nil, "taken once")

        let older = iTermChatStore.createChat(inDirectory: "/work/site", agent: "claude", resume: nil, title: nil,
                                              updated: Date(timeIntervalSince1970: 100))!
        let newer = iTermChatStore.createChat(inDirectory: "/work/site", agent: "codex", resume: nil, title: nil,
                                              updated: Date(timeIntervalSince1970: 200))!
        let elsewhere = iTermChatStore.createChat(inDirectory: "/other", agent: "codex")!
        let ask = iTermChatStore.askAboutDocument("/work/site/docs/plan.md", openChatIDs: [older, elsewhere, newer], projectPaths: ["/work"])
        check(ask["chat"] == newer, "the newest open chat whose folder holds the document")
        check(ask["draft"] == "@docs/plan.md ", "the document from that chat's folder")
        let fresh = iTermChatStore.askAboutDocument("/work/site/docs/plan.md", openChatIDs: [elsewhere], projectPaths: ["/work", "/work/site"])
        check(fresh["chat"] == nil && fresh["folder"] == "/work/site", "no such chat: a new one in the deepest project holding it")
        check(fresh["draft"] == "@docs/plan.md ", "and the document from there")
        let loose = iTermChatStore.askAboutDocument("/tmp/notes/My File.md", openChatIDs: [], projectPaths: ["/work"])
        check(loose["folder"] == "/tmp/notes" && loose["draft"] == "@\"My File.md\" ", "no project: its own folder; a space is quoted")
        check(iTermChatStore.askAboutDocument("/work/sitemap.md", openChatIDs: [newer], projectPaths: [])["chat"] == nil,
              "a folder holds a document only below it, not beside it")
    }

    // MARK: - The record

    static func store() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aurelian-chat-test-\(UUID().uuidString)", isDirectory: true)
        iTermChatStore.directoryOverride = directory
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        guard let id = iTermChatStore.createChat(inDirectory: "/tmp/project", agent: "twin-sparrow") else {
            check(false, "a chat is created")
            return
        }
        guard var record = iTermChatStore.load(id) else {
            check(false, "a new chat loads")
            return
        }
        check(record.id == id && record.agent == "twin-sparrow" && record.cwd == "/tmp/project", "as created")
        check(record.resume == nil, "nothing to resume yet")
        record.resume = "/Users/me/.twin-sparrow/sessions/one.jsonl"
        check(iTermChatStore.save(record), "saved")
        check(iTermChatStore.load(id)?.resume == record.resume, "the agent's token for continuing is kept")
        check(record.model == nil, "the agent's own model unless a chat asks")
        record.model = "gpt-6.1-terra"
        check(iTermChatStore.save(record) && iTermChatStore.load(id)?.model == "gpt-6.1-terra", "a chat's model is kept")
        check(iTermChatStore.createChat(inDirectory: "/tmp", agent: "codex") != nil, "Codex is a chat agent")

        // The model card: the models last chosen, per agent, latest first, four at most.
        for model in ["a", "b", "c", "d", "e", "b"] {
            iTermChatStore.noteRecentModel(model, agent: "codex")
        }
        check(iTermChatStore.recentModels(agent: "codex") == ["b", "e", "d", "c"], "latest first, once each, four at most")
        check(iTermChatStore.recentModels(agent: "claude").isEmpty, "each agent its own")
        testDefaults.set(["--flag", "ok-model"], forKey: "AurelianRecentModels.claude")
        check(iTermChatStore.recentModels(agent: "claude") == ["ok-model"], "only models' names")
        testDefaults.removeObject(forKey: "AurelianRecentModels.codex")
        testDefaults.removeObject(forKey: "AurelianRecentModels.claude")

        // Phase 5b: a chat's title is its first request, its time its last activity.
        check(iTermChatStore.title(from: "\n  Markdown   in the\tmain view \nand more") == "Markdown in the main view", "the first line with words, spaces collapsed")
        check(iTermChatStore.title(from: "  \n\t ") == nil, "a request of spaces is no title")
        check(iTermChatStore.title(from: "a\u{7}b") == "ab", "no control characters")
        let long = iTermChatStore.title(from: String(repeating: "word ", count: 40)) ?? ""
        check(long.count == iTermChatStore.maximumTitleLength && long.hasSuffix("…"), "a long request is cut, and says so")
        let morning = Date(timeIntervalSince1970: 1_800_000_000)
        iTermChatStore.noteRequest(id, text: "First, this", at: morning)
        iTermChatStore.noteRequest(id, text: "Then that", at: morning.addingTimeInterval(60))
        check(iTermChatStore.load(id)?.title == "First, this", "the first request names it")
        check(iTermChatStore.load(id)?.updated == morning.addingTimeInterval(60), "each request is activity")
        iTermChatStore.noteActivity(id, at: morning.addingTimeInterval(120))
        check(iTermChatStore.load(id)?.updated == morning.addingTimeInterval(120), "so is a turn's end")
        let recent = iTermChatStore.recentRecords()
        check(recent.first?.id == id, "the most recently active first")
        check(recent.count >= 2 && zip(recent, recent.dropFirst()).allSatisfy { ($0.updated ?? $0.created) >= ($1.updated ?? $1.created) },
              "latest first, all the way down")
        let threads = iTermChatStore.recentThreads()
        check(threads.first?["title"] as? String == "First, this" && threads.first?["updated"] as? Double == (morning.addingTimeInterval(120).timeIntervalSince1970 * 1000),
              "as the sidebar takes them: title, and the time in ms")
        check(threads.contains { $0["title"] as? String == "New chat" }, "an untitled chat is a New chat")

        check(iTermChatStore.createChat(inDirectory: "relative/path", agent: "claude") == nil, "a folder must be absolute")
        check(iTermChatStore.createChat(inDirectory: "/tmp", agent: "shell") == nil, "only a known agent")
        check(iTermChatStore.load("../\(id)") == nil, "an id can't name another file")
        check(iTermChatStore.load(id.lowercased()) == nil, "an id is written one way")

        // A record edited on disk loads only if it still describes a chat.
        let file = directory.appendingPathComponent("\(id).json")
        func tamper(_ change: (inout [String: Any]) -> Void) -> iTermChatRecord? {
            guard let data = try? Data(contentsOf: file),
                  var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return nil
            }
            change(&json)
            let other = UUID().uuidString
            json["id"] = json["id"] as? String == id ? other : json["id"]
            let target = directory.appendingPathComponent("\(other).json")
            try? JSONSerialization.data(withJSONObject: json).write(to: target)
            return iTermChatStore.load(other)
        }
        check(tamper { _ in } != nil, "an untouched copy loads")
        check(tamper { $0["agent"] = "bash" } == nil, "an unknown agent doesn't load")
        check(tamper { $0["cwd"] = "~/x" } == nil, "a relative folder doesn't load")
        check(tamper { $0["created"] = "yesterday" } == nil, "a malformed date doesn't load")
        check(tamper { $0["model"] = "gpt-6.1-terra\n--yolo" } == nil, "a model that isn't a model's name doesn't load")
        check(tamper { $0["model"] = "claude-opus-5-5" } != nil, "a model's name loads")
        // The model card: a Twin-Sparrow model is provider/id; an effort is a known one.
        check(tamper { $0["model"] = "openai-codex/gpt-6.3-astra"; $0["effort"] = "xhigh" } != nil, "a Twin-Sparrow model, at an effort")
        check(tamper { $0["effort"] = "ludicrous" } == nil, "an effort no agent names doesn't load")
        check(tamper { $0["model"] = "gpt-6.1-terra\n" } == nil, "not even a line break at its end")
        let mismatched = UUID().uuidString
        if let data = try? Data(contentsOf: file) {
            try? data.write(to: directory.appendingPathComponent("\(mismatched).json"))
        }
        check(iTermChatStore.load(mismatched) == nil, "a record under another chat's name doesn't load")
    }
}
