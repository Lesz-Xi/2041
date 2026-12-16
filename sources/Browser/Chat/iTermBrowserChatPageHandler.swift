//
//  iTermBrowserChatPageHandler.swift
//  iTerm2
//
//  Serves a Chat tab (iterm2-about:chat?id=…) and connects it to the agent
//  host (docs/plans/2026-12-15-chat-mode.md, Phase 3). The page is chat.html
//  with everything inlined; the host's events reach it as data, batched.
//
//  The page can only ask: send what the user wrote, stop the turn, answer a
//  permission, fetch a tool's full output, open a file or a link, open a
//  terminal with a command typed, or restart a stopped agent. Every request
//  carries the page's secret, and each is checked here: a file opens only if
//  it exists (Markdown as a document, anything else shown in Finder), a link
//  opens outside unless it is a Markdown file, and a command is typed only
//  if it is one line, with control characters removed, never run.
//

import AppKit
import WebKit

@available(macOS 11.0, *)
@MainActor
final class iTermBrowserChatPageHandler: NSObject, iTermBrowserPageHandler {
    private static let maximumPromptCharacters = 200_000
    private static let decisions: Set<String> = ["once", "project", "deny"]
    /// The page's state, in the words the attention mark reads (OSC 21337's sense).
    private static let statusWords = ["waiting": "Waiting", "working": "Working", "idle": "Idle", "failed": "Failed"]

    let urlString: String
    let chatID: String
    /// What this chat's messages must carry. A window's chats page passes it
    /// to the chat it mounts, and only that chat's bridge holds it.
    let secret: String
    private let nonce: String
    private weak var webView: iTermBrowserWebView?
    private var attached = false
    private var pending: [[String: Any]] = []
    private var flushScheduled = false
    /// The window's theme and the chat's paper change while the page is open.
    private var lookObservers: [NSObjectProtocol] = []
    /// Before the first message, where it runs: "folder" or "room" (Phase 7a).
    private var place = "folder"
    /// The first message, held while its room is made and the agent moves in.
    private var movingToRoom: String?

    init?(urlString: String) {
        guard let chatID = iTermSumiPages.chatID(fromURLString: urlString),
              let secret = String.makeSecureHexString(),
              let nonce = String.makeSecureHexString() else {
            return nil
        }
        self.urlString = urlString
        self.chatID = chatID
        self.secret = secret
        self.nonce = nonce
        super.init()
        iTermSumiTiming.mark("chat.page", detail: chatID)
    }

    deinit {
        lookObservers.forEach { NotificationCenter.default.removeObserver($0) }
        let chatID = chatID
        let page = ObjectIdentifier(self)
        if attached {
            Task { @MainActor in
                iTermAgentHost.shared.detach(chatID, page: page)
            }
        }
    }

    /// Newsreader, for the user's own words: inlined, so the page fetches nothing.
    static let newsreader: String = {
        guard let url = Bundle.main.url(forResource: "Newsreader", withExtension: "ttf"),
              let data = try? Data(contentsOf: url) else {
            return ""
        }
        return data.base64EncodedString()
    }()

    // MARK: - iTermBrowserPageHandler

    func start(urlSchemeTask: WKURLSchemeTask, url: URL) {
        let html = iTermBrowserTemplateLoader.loadTemplate(
            named: "chat",
            type: "html",
            substitutions: ["NONCE": nonce,
                            "HANDLER": Self.scriptLiteral(urlString),
                            "SECRET": Self.scriptLiteral(secret),
                            "CHAT": Self.scriptLiteral(chatID),
                            "NEWSREADER": Self.newsreader])
        let data = Data(html.utf8)
        let response = URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8")
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func injectJavaScript(into webView: iTermBrowserWebView) {
        // Everything is inlined by the template.
    }

    /// The page is going: its tab closed, or it navigated elsewhere. The
    /// conversation stops once no page has shown it for a moment.
    func resetState() {
        guard attached else {
            return
        }
        attached = false
        iTermAgentHost.shared.detach(chatID, page: ObjectIdentifier(self))
    }

    // MARK: - Messages from the page

    func handleMessage(_ message: [String: Any], webView: iTermBrowserWebView) {
        // A message names its chat and carries that chat's secret: when a
        // window's chats share one page, this is what keeps them apart.
        guard let action = message["action"] as? String,
              let sessionSecret = message["sessionSecret"] as? String,
              sessionSecret == secret,
              message["chat"] as? String == chatID else {
            DLog("Chat page: message without this chat's id and secret")
            return
        }
        switch action {
        case "ready":
            iTermSumiTiming.mark("chat.ready", detail: chatID)
            self.webView = webView
            ready()
        case "prompt":
            if let text = message["text"] as? String,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               text.count <= Self.maximumPromptCharacters {
                if place == "room", isNew, movingToRoom == nil {
                    moveToRoom(thenSend: text)
                    break
                }
                startIfNeeded()
                iTermAgentHost.shared.send(["type": "prompt", "session": chatID, "text": text])
                iTermChatStore.noteRequest(chatID, text: text)
            }
        case "connectTools":
            terminal?.showWorkspaceSettings(atPage: "plugins")
        case "placeOptions":
            sendPlaceOptions()
        case "place":
            // Chosen before the first message, and only then.
            if let value = message["place"] as? String, value == "folder" || value == "room", isNew, movingToRoom == nil {
                place = value
            }
        case "models":
            // The model card opened: its agent says what it can run.
            startIfNeeded()
            iTermAgentHost.shared.send(["type": "models.list", "session": chatID])
        case "setModel":
            if let model = message["model"] as? String, iTermChatStore.isModelName(model) {
                let effort = message["effort"] as? String
                guard effort.map(iTermChatStore.efforts.contains) ?? true else {
                    break
                }
                startIfNeeded()
                iTermAgentHost.shared.send(["type": "model.set", "session": chatID, "model": model, "effort": effort ?? NSNull()])
                if var record {
                    record.model = model
                    record.effort = effort
                    iTermChatStore.save(record)
                    iTermChatStore.noteRecentModel(model, agent: record.agent)
                }
            }
        case "abort":
            iTermAgentHost.shared.send(["type": "abort", "session": chatID])
        case "answer":
            if let id = message["id"] as? String, id.count <= 200,
               let decision = message["decision"] as? String, Self.decisions.contains(decision) {
                iTermAgentHost.shared.send(["type": "permission.answer", "session": chatID, "id": id, "decision": decision])
            }
        case "toolOutput":
            if let id = message["id"] as? String, id.count <= 200 {
                iTermAgentHost.shared.send(["type": "tool.output", "session": chatID, "id": id])
            }
        case "openTerminal":
            if let command = message["command"] as? String {
                openTerminal(command)
            }
        case "openFile":
            if let path = message["path"] as? String {
                openFile(path)
            }
        case "openLink":
            if let href = message["href"] as? String {
                openLink(href)
            }
        case "copyText":
            if let text = message["text"] as? String, text.utf8.count <= 1_000_000 {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                call("copied", argument: true)
            }
        case "restart":
            startIfNeeded()
        case "status":
            if let state = message["state"] as? String, let words = Self.statusWords[state] {
                let detail = (message["detail"] as? String).map { String($0.prefix(200)) }
                terminal?.setSumiPageStatus(words, detail: detail, forURLString: urlString)
            }
        default:
            DLog("Chat page: unknown action \(action)")
        }
    }

    // MARK: - The conversation

    private var record: iTermChatRecord? {
        iTermChatStore.load(chatID)
    }

    private func ready() {
        guard let record else {
            call("boot", argument: ["state": "missing"])
            return
        }
        guard Self.folderExists(record.cwd) else {
            // Twin-Sparrow can't resume a session whose folder has gone.
            call("boot", argument: ["state": "no-folder", "cwd": (record.cwd as NSString).abbreviatingWithTildeInPath])
            return
        }
        if !attached {
            attached = true
            iTermAgentHost.shared.attach(chatID, page: ObjectIdentifier(self)) { [weak self] event in
                self?.receive(event)
            }
        }
        observeLooks()
        // Whether any MCP server is usable, for Connect your tools; at most once a minute.
        iTermMcpSignIn.shared.refreshIfStale(directory: record.cwd)
        let folder = (record.cwd as NSString).lastPathComponent
        // Phase 0's timing, only when launched to measure.
        let afterBoot: (() -> Void)? = iTermSumiTiming.enabled ? { [weak self] in self?.markTypeable() } : nil
        call("boot", argument: ["state": "ok",
                                "agent": record.agent,
                                "cwd": (record.cwd as NSString).abbreviatingWithTildeInPath,
                                "folder": folder.isEmpty ? record.cwd : folder,
                                "running": iTermAgentHost.shared.isRunning(chatID),
                                // The model card: what it runs on, and what was chosen lately.
                                "model": record.model ?? NSNull(),
                                "effort": record.effort ?? NSNull(),
                                "recentModels": iTermChatStore.recentModels(agent: record.agent),
                                // What the window wears: its theme (Sumi by default) and the chat's paper.
                                "theme": iTermWorkspaceSettingsPageTheme(),
                                "paper": iTermChatStore.chatPaper(),
                                // Phase 7: where a new chat runs, Connect your tools, and words put in its box.
                                "place": place,
                                "placeOpen": isNew,
                                "connectTools": iTermMcpSignIn.shared.showsConnectYourTools == true,
                                "draft": iTermChatStore.takeDraft(forChatID: chatID) ?? NSNull(),
                                // The in-use guard: the page says it continues a copy.
                                "fork": record.fork == true && record.resume != nil],
             completion: afterBoot)
        if let started = iTermAgentHost.shared.startedEvent(chatID) {
            // The conversation was already running: say who it is talking to.
            receive(started)
        }
        // The sidebar first drew this tab before it was a page at all: now it
        // can say it is a chat, and in which folder.
        terminal?.updateWorkspaceSidebarLists()
        if iTermAgentHost.shared.isRunning(chatID) {
            // A reloaded or second page draws what came before.
            requestHistory()
        } else {
            // Not running: a new chat, or one reopened after a restart. No card
            // or turn outlives its agent, so what the tab last said is stale.
            terminal?.clearSumiPageStatus(forURLString: urlString)
            // A conversation with something behind it starts now, so its
            // history draws. One with nothing yet waits for what needs it (a
            // message, the model card, a restart): an agent and its MCP servers
            // held 0.5-0.7 GB idle (Phase 0, sumi-electron.md §6).
            if record.resume != nil {
                startIfNeeded()
            }
        }
    }

    /// Follows Settings › Appearance while the page is open: a new theme or
    /// paper is drawn at once, without reloading the chat.
    private func observeLooks() {
        guard lookObservers.isEmpty else {
            return
        }
        let names = [Notification.Name("iTermWorkspaceChromeThemeDidChangeNotification"), iTermChatStore.paperDidChangeNotification]
        for name in names {
            lookObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.call("look", argument: ["theme": iTermWorkspaceSettingsPageTheme(), "paper": iTermChatStore.chatPaper()])
                }
            })
        }
        lookObservers.append(NotificationCenter.default.addObserver(forName: iTermMcpSignIn.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.call("connectTools", argument: iTermMcpSignIn.shared.showsConnectYourTools == true)
            }
        })
        // Words put in this chat's box while its page is open (Ask about this document).
        lookObservers.append(NotificationCenter.default.addObserver(forName: iTermChatStore.draftDidChangeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, note.userInfo?["chat"] as? String == self.chatID,
                      let draft = iTermChatStore.takeDraft(forChatID: self.chatID) else {
                    return
                }
                self.call("draft", argument: draft)
            }
        })
    }

    /// No request yet: its place can still be chosen. A chat continuing an
    /// agent's own session has its title from the start, so it never is.
    private var isNew: Bool {
        return record?.title == nil
    }

    // MARK: - Where a new chat runs (Phase 7a)

    /// What a room of this chat's folder would be, asked before anything is made.
    private func sendPlaceOptions() {
        guard let record else {
            return
        }
        let folder = record.cwd
        let factory = iTermRooms.factory()
        DispatchQueue.global(qos: .userInitiated).async {
            let probe = factory.probe(folder: folder)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.call("placeOptions", argument: Self.placeOptions(probe, folder: folder))
                }
            }
        }
    }

    static func placeOptions(_ probe: iTermRoomProbe, folder: String) -> [String: Any] {
        let name = (folder as NSString).lastPathComponent
        let room: [String: Any]
        switch probe.kind {
        case .worktree:
            room = ["available": true, "detail": "A worktree on a branch of its own, from \(probe.base ?? "the last commit")."]
        case .clone:
            room = ["available": true, "detail": "An instant copy of \(name), changed apart from it."]
        case .unavailable:
            room = ["available": false, "detail": probe.reason ?? "This folder can't be a room."]
        }
        return ["folder": name, "room": room]
    }

    /// The first message, in a new room: the room is made (off the main
    /// thread, as the brief makes one), the chat's folder becomes the room's,
    /// and the agent, already running in the old folder, is stopped and started
    /// again there before the message goes. If the room can't be made, the
    /// page is told why and keeps the words.
    private func moveToRoom(thenSend text: String) {
        guard let record, let template = iTermRoomTemplates.defaults.first(where: { $0.name == "Blank" }) else {
            return
        }
        movingToRoom = text
        call("notice", argument: "Making a room for this chat…")
        let folder = record.cwd
        let projectTitle = (folder as NSString).lastPathComponent
        let title = iTermRoomFactory.roomTitle(template: template.name, brief: text)
        let factory = iTermRooms.factory()
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = Result { try factory.makeRoom(folder: folder, projectTitle: projectTitle, title: title, template: template) }
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.finishMove(outcome, text: text)
                }
            }
        }
    }

    private func finishMove(_ outcome: Result<iTermRoom, Error>, text: String) {
        switch outcome {
        case .failure(let error):
            movingToRoom = nil
            place = "folder"
            let reason = (error as? iTermRoomFailure)?.message ?? error.localizedDescription
            call("roomFailed", argument: ["message": "The room couldn't be made: \(reason)", "text": text])
        case .success(let room):
            iTermRoomsStore.shared.add(room)
            if var record {
                record.cwd = room.workPath
                record.resume = nil
                iTermChatStore.save(record)
            }
            call("place", argument: ["folder": (room.workPath as NSString).lastPathComponent, "cwd": (room.workPath as NSString).abbreviatingWithTildeInPath, "room": room.title])
            if iTermAgentHost.shared.isRunning(chatID) {
                // Started in the old folder; once it has ended, it starts again in the room (receive).
                iTermAgentHost.shared.send(["type": "session.stop", "session": chatID])
            } else {
                sendMovedPrompt()
            }
        }
    }

    private func sendMovedPrompt() {
        guard let text = movingToRoom else {
            return
        }
        movingToRoom = nil
        call("notice", argument: NSNull())
        startIfNeeded()
        iTermAgentHost.shared.send(["type": "prompt", "session": chatID, "text": text])
        iTermChatStore.noteRequest(chatID, text: text)
    }

    private static func folderExists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private func startIfNeeded() {
        guard let record, Self.folderExists(record.cwd), !iTermAgentHost.shared.isRunning(chatID) else {
            return
        }
        var command: [String: Any] = ["type": "session.start", "session": chatID, "agent": record.agent, "cwd": record.cwd]
        if let resume = record.resume {
            command["resume"] = resume
            // In use elsewhere when the chat was made: continued as a copy.
            if record.fork == true && record.agent != "twin-sparrow" {
                command["fork"] = true
            }
        }
        if let model = record.model {
            command["model"] = model
        }
        if let effort = record.effort {
            command["effort"] = effort
        }
        if !iTermAgentHost.shared.send(command) {
            receive(["type": "host.stopped", "session": chatID, "reason": "The agent host couldn't start."])
            return
        }
        // A reopened chat draws what came before; a new one gets an empty history.
        requestHistory()
    }

    /// Asked for once a conversation is (being) started, not on session.started:
    /// Claude says that only after the first prompt. The page applies history
    /// only while it has nothing, so asking twice is harmless.
    private func requestHistory() {
        iTermAgentHost.shared.send(["type": "history", "session": chatID])
    }

    private func receive(_ event: [String: Any]) {
        // The agent that ran in the old folder has ended: start it in the room, then send.
        if event["type"] as? String == "session.ended", movingToRoom != nil {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.sendMovedPrompt()
                }
            }
            return
        }
        if event["type"] as? String == "turn.finished" {
            iTermChatStore.noteActivity(chatID)
        }
        if event["type"] as? String == "session.started",
           let resume = event["resume"] as? String,
           var record, record.resume != resume {
            record.resume = resume
            // A copy, once made, is this chat's own session: continued, not copied again.
            record.fork = nil
            iTermChatStore.save(record)
        }
        pending.append(event)
        guard !flushScheduled else {
            return
        }
        flushScheduled = true
        // Streamed text arrives a few characters at a time: one call per frame.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else {
                    return
                }
                self.flushScheduled = false
                let batch = self.pending
                self.pending = []
                self.call("apply", argument: batch)
            }
        }
    }

    // MARK: - Files, links and terminals

    private var terminal: PseudoTerminal? {
        webView?.window?.windowController as? PseudoTerminal
    }

    /// A file the page names: in the receipt or the trail, or a link. Found in
    /// the acceptance run (2026-12-16): Twin-Sparrow names a file it wrote
    /// relative to the chat's folder, and the receipt's planets.md opened nothing.
    private func openFile(_ named: String) {
        guard let record, let path = iTermSumiPages.filePath(named, inFolder: record.cwd),
              FileManager.default.fileExists(atPath: path) else {
            return
        }
        if iTermSumiPages.isMarkdownPath(path), let terminal {
            terminal.openDocumentTab(atPath: path)
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    private func openLink(_ href: String) {
        guard href.count <= 4096 else {
            return
        }
        guard let url = URL(string: href), let scheme = url.scheme?.lowercased() else {
            // A path, relative to the chat's folder unless it starts at /.
            var path = href
            if let cut = path.firstIndex(where: { $0 == "#" || $0 == "?" }) {
                path = String(path[..<cut])
            }
            path = path.removingPercentEncoding ?? path
            openFile(path)
            return
        }
        switch scheme {
        case "http", "https", "mailto":
            NSWorkspace.shared.open(url)
        case "file":
            openFile(url.path)
        default:
            DLog("Chat page: refusing a link with scheme \(scheme)")
        }
    }

    /// A command an agent proposed, typed into a new terminal in the chat's
    /// folder and left for the user to run. Typed only if it is one line:
    /// a newline would run it. Otherwise it goes to the clipboard.
    private func openTerminal(_ command: String) {
        guard let record, let terminal, command.count <= 10_000 else {
            return
        }
        let typed = iTermSumiPages.typeableCommand(command)
        terminal.openTerminalTab(inDirectory: record.cwd, typing: typed)
        if iTermSumiPages.spansLines(command) {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(command, forType: .string)
            call("notice", argument: "The command is more than one line, so it's on the clipboard to paste.")
        }
    }

    // MARK: - Talking to the page

    private func call(_ function: String, argument: Any, completion: (() -> Void)? = nil) {
        guard let webView,
              let data = try? JSONSerialization.data(withJSONObject: argument, options: [.fragmentsAllowed]),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        // Addressed to this chat, among any others in the page.
        let script = "const chat = window.SumiChats && window.SumiChats[\(Self.scriptLiteral(chatID))]; chat && chat.\(function)(\(json)); return true;"
        webView.safelyEvaluateJavaScript(iife(script),
                                         contentWorld: .page,
                                         completionHandler: completion.map { done in { _, _ in done() } })
    }

    /// Phase 0's timing, only when the app was launched to measure: the boot
    /// has been applied (booted), then a frame has been drawn with it
    /// (painted). A window nobody can see draws no frames, so that gives up
    /// after two seconds and says so.
    private func markTypeable() {
        iTermSumiTiming.mark("chat.booted", detail: chatID)
        guard let webView else {
            return
        }
        let chatID = chatID
        let twoFrames = "return await new Promise(r => { requestAnimationFrame(() => requestAnimationFrame(() => r(1))); setTimeout(() => r(0), 2000); });"
        webView.callAsyncJavaScript(twoFrames, arguments: [:], in: nil, in: .page) { result in
            let drawn = ((try? result.get()) as? NSNumber)?.intValue == 1
            iTermSumiTiming.mark("chat.painted", detail: drawn ? chatID : chatID + " unseen")
        }
    }

    /// A JavaScript string literal that is safe inside a <script> element.
    private static func scriptLiteral(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]),
              let json = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return json.replacingOccurrences(of: "</", with: "<\\/")
    }
}
