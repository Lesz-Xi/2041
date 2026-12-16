//
//  iTermWorkspaceSettingsController.swift
//  2041
//
//  Settings (plan 2026-12-15, Phase 3): the table of 2041's settings, built
//  each time from the values' owners. Appearance and Terminal reach the rail
//  menu's own functions (iTermWorkspaceSettingsAccess.h); App zoom,
//  Transparency and Hairlines their public ones (iTermWorkspaceChromeMetrics.h);
//  projects the projects model; Plugins & MCP the rail, which has always listed
//  them (iTermWorkspaceSettingsPluginSource). Nothing is stored twice.
//
//  Only what works is shown: a row is a value its owner reads, an action that
//  does what it says, or a fact. The page asks; iTermWorkspaceSettingsModel
//  checks every value against its row first.
//

import AppKit

/// The rail's Plugins & MCP inventory and actions, as Settings shows them.
@objc(iTermWorkspaceSettingsPluginSource)
protocol iTermWorkspaceSettingsPluginSource: AnyObject {
    /// Each {id, title, scope: user|directory|setup, state: listed|disabled|invalid|setup, credential?}.
    func settingsMcpConnections() -> [[String: Any]]
    /// Why some configuration could not be read; "" when it all could.
    func settingsMcpIssue() -> String
    /// The current tab's folder is read for MCP configuration too.
    func settingsMcpDirectoryAvailable() -> Bool
    /// That folder, where Twin-Sparrow's CLI runs to sign in; nil without one.
    func settingsMcpDirectory() -> String?
    /// Each {id (the script's path), title, kind: script, subtitle}.
    func settingsScriptPlugins() -> [[String: Any]]
    func settingsRefreshMcpConnections()
    func settingsEditFirecrawlConnection()
    @objc(settingsRunScriptAtPath:)
    func settingsRunScript(atPath path: String)
}

@objc(iTermWorkspaceSettingsController)
final class iTermWorkspaceSettingsController: NSObject {
    /// Posted when Settings changes the brief's agent, so an open brief follows.
    @objc static let briefAgentDidChangeNotification = Notification.Name("iTermWorkspaceSettingsBriefAgentDidChange")
    static let briefAgentDefaultsKey = "NoSyncAurelianBriefAgent"

    @objc weak var pluginSource: iTermWorkspaceSettingsPluginSource?
    /// Something a row shows changed, here or elsewhere: draw again.
    @objc var onChange: (() -> Void)?

    private var observers: [NSObjectProtocol] = []

    override init() {
        super.init()
        let names: [Notification.Name] = [
            Notification.Name("iTermWorkspaceChromeThemeDidChangeNotification"),
            Notification.Name("iTermWorkspaceCursorStyleDidChangeNotification"),
            .iTermWorkspaceChromeZoomDidChange,
            .iTermWorkspaceTransparencyDidChange,
            .iTermAurelianProjectsDidChange,
            iTermRoomAgentServer.stateDidChangeNotification,
            iTermMcpSignIn.didChangeNotification,
            iTermChatAgents.didChangeNotification,
            iTermChatStore.paperDidChangeNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.onChange?()
            })
        }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - For the index and the page

    @objc func indexPages() -> [[String: Any]] {
        return pages().map(iTermWorkspaceSettingsModel.encode)
    }

    @objc func hasPage(_ id: String) -> Bool {
        return pages().contains { $0.id == id }
    }

    /// Everything the page draws: every page, and every row (search runs over all of them).
    @objc func pageState() -> [String: Any] {
        return [
            "pages": pages().map(iTermWorkspaceSettingsModel.encode),
            "rows": rows().map(iTermWorkspaceSettingsModel.encode),
        ]
    }

    /// Sets a value from the page once its row accepts it. Returns why not, or nil.
    @objc(setValue:forSettingKey:)
    func setValue(_ value: Any?, forSettingKey key: String) -> String? {
        let refusal = iTermWorkspaceSettingsModel.apply(value, key: key, in: rows())
        if let refusal {
            DLog("Settings: refused \(key): \(refusal)")
            return refusal.message
        }
        onChange?()
        return nil
    }

    /// Does an action from the page. Returns why not, or nil.
    @objc(performActionForSettingKey:)
    func performAction(forSettingKey key: String) -> String? {
        let refusal = iTermWorkspaceSettingsModel.perform(key: key, in: rows())
        if let refusal {
            DLog("Settings: refused action \(key): \(refusal)")
            return refusal.message
        }
        onChange?()
        return nil
    }

    // MARK: - Pages

    func pages() -> [iTermSettingsPage] {
        var out = [
            iTermSettingsPage(id: "general", group: "You", title: "General",
                              detail: "What ⌘T opens, and who a brief goes to.", glyph: "sliders"),
            iTermSettingsPage(id: "appearance", group: "You", title: "Appearance",
                              detail: "How 2041 looks: the window, the sidebar, its scale and its lines.", glyph: "palette"),
            iTermSettingsPage(id: "terminal", group: "You", title: "Terminal",
                              detail: "The terminal’s colours, font, cursor and scrolling.", glyph: "terminal"),
            iTermSettingsPage(id: "keyboard", group: "You", title: "Keyboard",
                              detail: "2041’s shortcuts, as the menus have them.", glyph: "keyboard"),
            iTermSettingsPage(id: "create", group: "Work", title: "Create",
                              detail: "The brief: what it can hold, and where it keeps its copies.", glyph: "create"),
            iTermSettingsPage(id: "rooms", group: "Work", title: "Rooms",
                              detail: "Where rooms live, what they start from, and where findings are kept.", glyph: "door"),
            iTermSettingsPage(id: "agents", group: "Work", title: "Agents",
                              detail: "The command each agent starts with. Flags may follow it.", glyph: "person"),
            iTermSettingsPage(id: "plugins", group: "Work", title: "Plugins & MCP",
                              detail: "MCP connections, TUI integrations and script plugins.", glyph: "plug"),
        ]
        for project in iTermAurelianProjectsModel.sharedInstance().orderedProjects {
            out.append(iTermSettingsPage(id: Self.projectPage(project.identifier), group: "Projects",
                                         title: project.displayTitle, detail: Self.abbreviated(project.path),
                                         glyph: "prompt"))
        }
        out.append(iTermSettingsPage(id: "advanced", group: "More", title: "Advanced",
                                     detail: "iTerm2’s own settings, and 2041’s files.", glyph: "dots"))
        return out
    }

    // MARK: - Rows

    func rows() -> [iTermSettingsRow] {
        return generalRows() + appearanceRows() + terminalRows() + keyboardRows() + createRows()
            + roomsRows() + agentsRows() + pluginRows() + projectRows() + advancedRows()
    }

    private static let agents: [(id: String, title: String)] = [
        ("tws", "Twin-Sparrow"), ("claude", "Claude Code"), ("codex", "Codex"), ("grok", "Grok CLI"),
    ]

    private func generalRows() -> [iTermSettingsRow] {
        let briefAgents = iTermCreateAgent.allCases.map { iTermSettingsOption(value: $0.rawValue, title: $0.title) }
        let current = iTermCreateAgent(rawValue: iTermUserDefaults.userDefaults().string(forKey: Self.briefAgentDefaultsKey) ?? "") ?? .twinSparrow
        return [
            iTermSettingsRow(key: "general.agent", page: "general", title: "Agent for a brief",
                             detail: "Who a brief goes to. The brief remembers the last one you chose.",
                             control: .choice(briefAgents), value: current.rawValue,
                             set: { value in
                                 iTermUserDefaults.userDefaults().set(value as? String, forKey: Self.briefAgentDefaultsKey)
                                 NotificationCenter.default.post(name: Self.briefAgentDidChangeNotification, object: nil)
                             }),
            iTermSettingsRow(key: "general.newTabs", page: "general", title: "New tabs open as",
                             detail: "Chat: ⌘T opens a chat and ⇧⌘T a terminal. Terminal: ⌘T opens a terminal and ⇧⌘T reopens a closed tab.",
                             control: .choice([iTermSettingsOption(value: "chat", title: "Chat"),
                                               iTermSettingsOption(value: "terminal", title: "Terminal")]),
                             value: iTermNewTabKind.opensChats ? "chat" : "terminal",
                             set: { value in
                                 iTermNewTabKind.setOpensChats((value as? String) != "terminal")
                             }),
        ]
    }

    private func appearanceRows() -> [iTermSettingsRow] {
        let looks = iTermWorkspaceSettingsWindowLooks().map { iTermSettingsOption(value: $0, title: Self.themeTitle($0)) }
        let sidebarThemes = iTermWorkspaceSettingsAppearanceThemes().map { iTermSettingsOption(value: $0, title: Self.themeTitle($0)) }
        return [
            iTermSettingsRow(key: "appearance.look", page: "appearance", title: "Theme",
                             detail: "The whole window at once: sheet, rail and well.",
                             control: .looks(looks), value: iTermWorkspaceSettingsWindowLook(),
                             set: { iTermWorkspaceSettingsSetWindowLook(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "appearance.background", page: "appearance", title: "Background",
                             detail: "The paper a chat is drawn on: in full before the first message, then a trace behind the conversation.",
                             control: .papers(iTermChatStore.papers.map { iTermSettingsOption(value: $0, title: iTermChatStore.paperTitle($0)) }),
                             value: iTermChatStore.chatPaper(),
                             set: { iTermChatStore.setChatPaper(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "appearance.sidebar", page: "appearance", title: "Sidebar theme",
                             detail: "The sidebar’s own look. The terminal matches it unless you choose its colours.",
                             control: .choice(sidebarThemes), value: iTermWorkspaceSettingsAppearanceTheme(),
                             set: { iTermWorkspaceSettingsSetAppearanceTheme(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "appearance.transparency", page: "appearance", title: "Transparency",
                             detail: "How much of the desktop shows through the sheet.",
                             control: .slider(min: 0, max: 100, step: 1, unit: "%"),
                             value: iTermWorkspaceChromeTransparencyPercent(),
                             set: { iTermWorkspaceSetChromeTransparencyPercent(($0 as? Double) ?? 0) }),
            iTermSettingsRow(key: "appearance.zoom", page: "appearance", title: "App zoom",
                             detail: "Scales the rail, header and sidecar together.",
                             control: .slider(min: 80, max: 140, step: 1, unit: "%"),
                             value: Double(iTermWorkspaceChromeZoomPercent()),
                             set: { iTermWorkspaceSetChromeZoomPercent(CGFloat(($0 as? Double) ?? 100)) }),
            iTermSettingsRow(key: "appearance.hairlines", page: "appearance", title: "Hairlines",
                             detail: "Draw the structural rules. Nothing moves when they appear.",
                             control: .toggle, value: iTermWorkspaceChromeShowsHairlines(),
                             set: { iTermWorkspaceSetChromeShowsHairlines(($0 as? Bool) ?? false) }),
            iTermSettingsRow(key: "appearance.next", page: "appearance", title: "Terminal colours and font",
                             control: .link("terminal")),
        ]
    }

    private func terminalRows() -> [iTermSettingsRow] {
        let themes = iTermWorkspaceSettingsMainViewThemes().map { iTermSettingsOption(value: $0, title: Self.themeTitle($0)) }
        let fonts = iTermWorkspaceSettingsTerminalFonts().map { iTermSettingsOption(value: $0, title: $0) }
        let cursors = [("bar", "Bar"), ("block", "Block"), ("underline", "Underline")].map { iTermSettingsOption(value: $0.0, title: $0.1) }
        return [
            iTermSettingsRow(key: "terminal.theme", page: "terminal", title: "Colours",
                             detail: "The terminal’s own. Match Appearance takes the sidebar’s.",
                             control: .choice(themes), value: iTermWorkspaceSettingsMainViewTheme(),
                             set: { iTermWorkspaceSettingsSetMainViewTheme(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "terminal.font", page: "terminal", title: "Font",
                             detail: "Fonts installed on this Mac.",
                             control: .choice(fonts), value: iTermWorkspaceSettingsTerminalFont(),
                             set: { iTermWorkspaceSettingsSetTerminalFont(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "terminal.cursor", page: "terminal", title: "Cursor",
                             detail: "How the cursor is drawn.",
                             control: .segments(cursors), value: iTermWorkspaceSettingsCursorStyle(),
                             set: { iTermWorkspaceSettingsSetCursorStyle(($0 as? String) ?? "") }),
            iTermSettingsRow(key: "terminal.scroll", page: "terminal", title: "Scroll speed",
                             detail: "Lines moved by one step of the wheel or trackpad.",
                             control: .slider(min: 1, max: 10, step: 1, unit: " lines"),
                             value: Double(iTermWorkspaceSettingsScrollLines()),
                             set: { iTermWorkspaceSettingsSetScrollLines(Int((($0 as? Double) ?? 3).rounded())) }),
        ]
    }

    /// 2041's menu items, read from the menu bar as it is now; only those with a key.
    private static let shortcutIdentifiers = [
        "New Chat", "New Tab", "New Brief", "Settings...", "Show Workspace Sidebar", "Show Files", "Show Workspace Sidecar",
        "Show Inline Chat", "Composer", "Make Interface Bigger", "Make Interface Smaller",
    ]

    private func keyboardRows() -> [iTermSettingsRow] {
        guard let menu = NSApp.mainMenu else {
            return []
        }
        var found: [String: (item: NSMenuItem, menu: String)] = [:]
        func walk(_ menu: NSMenu, name: String) {
            for item in menu.items {
                if let id = item.identifier?.rawValue, Self.shortcutIdentifiers.contains(id), found[id] == nil {
                    found[id] = (item, name)
                }
                if let submenu = item.submenu {
                    walk(submenu, name: name.isEmpty ? submenu.title : name)
                }
            }
        }
        for top in menu.items {
            if let submenu = top.submenu {
                walk(submenu, name: top === menu.items.first ? "2041" : submenu.title)
            }
        }
        return Self.shortcutIdentifiers.compactMap { id in
            guard let entry = found[id] else { return nil }
            let item = entry.item
            let menuName = entry.menu
            let mask = item.keyEquivalentModifierMask
            let shortcut = iTermWorkspaceSettingsModel.shortcut(key: item.keyEquivalent,
                                                                control: mask.contains(.control),
                                                                option: mask.contains(.option),
                                                                shift: mask.contains(.shift),
                                                                command: mask.contains(.command))
            guard !shortcut.isEmpty else { return nil }
            let title = item.title.replacingOccurrences(of: "...", with: "…")
            return iTermSettingsRow(key: "keyboard.\(id)", page: "keyboard", title: title,
                                    detail: "\(menuName) menu", control: .info, meta: shortcut)
        }
    }

    private func createRows() -> [iTermSettingsRow] {
        let limits = iTermCreateBriefLimits.standard
        let size = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        let drafts = iTermRooms.briefsFolder
        let days = Int((iTermCreateBriefStore.abandonedDraftAge / 86_400).rounded())
        return [
            iTermSettingsRow(key: "create.attachments", page: "create", title: "Attachments",
                             detail: "Copies kept by 2041, never in the project. Folders are read in place.",
                             control: .info,
                             meta: "\(limits.maxItems) items · \(size(limits.maxFileBytes)) a file · \(size(limits.maxTotalBytes)) a brief"),
            iTermSettingsRow(key: "create.length", page: "create", title: "Length",
                             detail: "How long a brief can be.",
                             control: .info,
                             meta: "\(NumberFormatter.localizedString(from: NSNumber(value: limits.maxTextCharacters), number: .decimal)) characters"),
            iTermSettingsRow(key: "create.drafts", page: "create", title: "Drafts",
                             detail: "A brief never sent is removed after \(days) days.",
                             control: .action("Reveal in Finder"), meta: Self.abbreviated(drafts.path),
                             perform: { Self.reveal(drafts) }),
        ]
    }

    private func roomsRows() -> [iTermSettingsRow] {
        let root = iTermRooms.roomsRoot
        let archive = iTermRooms.archiveRoot
        return [
            iTermSettingsRow(key: "rooms.location", page: "rooms", title: "Where rooms live",
                             detail: "Each room is a folder here, under its project’s name.",
                             control: .action("Reveal in Finder"), meta: Self.abbreviated(root.path),
                             perform: { Self.reveal(root) }),
            iTermSettingsRow(key: "rooms.kind", page: "rooms", title: "What a room starts from",
                             detail: "A git project: a worktree on its own branch, from the last commit. A plain folder: an instant copy, up to 100,000 files.",
                             control: .info),
            iTermSettingsRow(key: "rooms.templates", page: "rooms", title: "Templates",
                             detail: "Markdown files: each one’s instruction, and the finding it asks for.",
                             control: .action("Edit Templates…"),
                             perform: { iTermRoomActions.revealTemplatesFolder() }),
            iTermSettingsRow(key: "rooms.archive", page: "rooms", title: "Archived findings",
                             detail: "Archive keeps a room’s .context folder here. Its branch is never deleted.",
                             control: .action("Reveal in Finder"), meta: Self.abbreviated(archive.path),
                             perform: { Self.reveal(archive) }),
        ]
    }

    private static let agentCommandMaxLength = 300

    private func agentsRows() -> [iTermSettingsRow] {
        return chatAgentRows() + agentCommandRows() + agentRoomsRows()
    }

    /// The agents a chat can use (Phase 4): installed or not, where, and for
    /// Claude and Codex whether each is signed in, as its CLI says.
    private func chatAgentRows() -> [iTermSettingsRow] {
        let agents = iTermChatAgents.shared
        agents.refresh()
        let section = "In a chat"
        let twinSparrowMeta: String
        switch agents.twinSparrow {
        case .unknown, .checking: twinSparrowMeta = "Checking…"
        case .known(let path): twinSparrowMeta = path.map(Self.abbreviated) ?? "Not found"
        }
        var rows = [iTermSettingsRow(key: "agents.chat.twin-sparrow", page: "agents", section: section, title: "Twin-Sparrow",
                                     detail: "A chat runs tws with Sumi’s gate, which asks before commands and file changes. It signs in with /login in its own terminal.",
                                     control: .info, meta: twinSparrowMeta)]
        if iTermChatStore.availableAgents().contains("claude") {
            rows.append(Self.chatAgentSignInRow(agents.claude, key: "agents.chat.claude", section: section, title: "Claude",
                                                notFound: "Install Claude Code: a chat runs the claude it finds on your PATH.",
                                                signIn: "claude auth login"))
        } else {
            rows.append(iTermSettingsRow(key: "agents.chat.claude", page: "agents", section: section, title: "Claude",
                                         detail: "This build doesn’t carry Claude’s Agent SDK. Install it (cd agent-host && npm ci) and build again.",
                                         control: .info, meta: "Not in this build"))
        }
        rows.append(Self.chatAgentSignInRow(agents.codex, key: "agents.chat.codex", section: section, title: "Codex",
                                            notFound: "Install Codex: a chat runs the codex it finds on your PATH, and asks before commands and file changes.",
                                            signIn: "codex login"))
        return rows
    }

    /// An agent that signs in with its own CLI: where it is, whether it is
    /// signed in, and a terminal with its sign-in typed when it isn't.
    private static func chatAgentSignInRow(_ state: iTermChatAgents.State<iTermChatAgents.Agent>, key: String, section: String,
                                           title: String, notFound: String, signIn: String) -> iTermSettingsRow {
        switch state {
        case .unknown, .checking:
            return iTermSettingsRow(key: key, page: "agents", section: section, title: title,
                                    detail: "Runs the \(title.lowercased()) you installed, signed in as you.", control: .info, meta: "Checking…")
        case .known(let agent) where agent.path == nil:
            return iTermSettingsRow(key: key, page: "agents", section: section, title: title,
                                    detail: notFound, control: .info, meta: "Not found")
        case .known(let agent) where agent.signedIn:
            return iTermSettingsRow(key: key, page: "agents", section: section, title: title,
                                    detail: "Runs \(abbreviated(agent.path ?? title.lowercased())), signed in as you. Sumi never reads its sign-in.",
                                    control: .info, meta: agent.how.map { "Signed in · \($0)" } ?? "Signed in")
        case .known(let agent):
            return iTermSettingsRow(key: key, page: "agents", section: section, title: title,
                                    detail: "Runs \(abbreviated(agent.path ?? title.lowercased())). Sign In opens a terminal with \(signIn) typed; press Return.",
                                    control: .action("Sign In…"), meta: "Not signed in",
                                    perform: { typeInNewTerminal(signIn) })
        }
    }

    /// A terminal tab in the home folder with `command` typed, not run.
    private static func typeInNewTerminal(_ command: String) {
        guard let terminal = iTermController.sharedInstance().currentTerminal else {
            return
        }
        terminal.openTerminalTab(inDirectory: NSHomeDirectory(), typing: command)
    }

    /// Phase 4: off by default. On, a tab 2041 opens in a project can ask for
    /// rooms in that project with 2041-room; nothing else can.
    private func agentRoomsRows() -> [iTermSettingsRow] {
        let server = iTermRoomAgentServer.shared
        let section = "Rooms made by agents"
        return [
            iTermSettingsRow(key: "agents.rooms", page: "agents", section: section, title: "Let agents make rooms",
                             detail: "An agent in a project’s tab can make rooms in that project, list them, read their findings and mark them finished: ten a tab, thirty open in a project. Archiving stays yours. Tabs opened after it’s on.",
                             control: .toggle, value: server.isEnabled, meta: server.stateLine,
                             set: { value in server.setEnabled((value as? Bool) ?? false) }),
            iTermSettingsRow(key: "agents.roomsTool", page: "agents", section: section, title: "How an agent asks",
                             detail: "$AURELIAN_ROOM_TOOL new --title “…” [--brief “…”], then list, read and finish. It works only in the tab it was given to.",
                             control: .info, meta: "2041-room"),
        ] + agentRoomsMCPRows(section: section)
    }

    /// The same four as MCP tools, set up once per agent. Shown only when this
    /// build has the tool, so each action does what it says.
    private func agentRoomsMCPRows(section: String) -> [iTermSettingsRow] {
        guard let tool = iTermRoomAgentServer.toolPath else {
            return []
        }
        return [
            iTermSettingsRow(key: "agents.roomsClaudeCode", page: "agents", section: section, title: "MCP in Claude Code",
                             detail: "The four as tools, for Claude Code started in a 2041 tab. Copies the command to run once.",
                             control: .action("Copy Command"),
                             perform: { Self.copy(iTermRoomAgentServer.claudeCodeCommand(tool: tool)) }),
            iTermSettingsRow(key: "agents.roomsCodex", page: "agents", section: section, title: "MCP in Codex",
                             detail: "Codex hands an MCP server only the variables its config names. Copies the lines for ~/.codex/config.toml.",
                             control: .action("Copy Config"),
                             perform: { Self.copy(iTermRoomAgentServer.codexConfig(tool: tool)) }),
        ]
    }

    private static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func agentCommandRows() -> [iTermSettingsRow] {
        return Self.agents.map { agent in
            let key = "NoSyncAurelianAgentCommand.\(agent.id)"
            let inBrief = iTermCreateAgent(rawValue: agent.id) != nil
            return iTermSettingsRow(key: "agents.\(agent.id)", page: "agents", title: agent.title,
                                    detail: inBrief
                                        ? "Starts in a new tab; a brief follows it. Empty runs \(agent.id)."
                                        : "Starts in a new tab from the sidebar. Empty runs \(agent.id).",
                                    control: .text(placeholder: agent.id, maxLength: Self.agentCommandMaxLength),
                                    value: iTermUserDefaults.userDefaults().string(forKey: key) ?? "",
                                    set: { value in
                                        let command = (value as? String) ?? ""
                                        if command.isEmpty {
                                            iTermUserDefaults.userDefaults().removeObject(forKey: key)
                                        } else {
                                            iTermUserDefaults.userDefaults().set(command, forKey: key)
                                        }
                                    })
        }
    }

    private func pluginRows() -> [iTermSettingsRow] {
        guard let source = pluginSource else {
            return []
        }
        var out: [iTermSettingsRow] = []
        let mcp = "MCP connections"
        let directory = source.settingsMcpDirectory()
        let signIn = iTermMcpSignIn.shared
        signIn.refreshIfStale(directory: directory)
        var note = source.settingsMcpDirectoryAvailable()
            ? "User and current folder configuration. Sign in here; a running session picks it up on /mcp reload."
            : "User configuration. Sign in here; a running session picks it up on /mcp reload."
        let issue = source.settingsMcpIssue()
        if !issue.isEmpty {
            note += " " + issue
        }
        if let problem = signIn.problem {
            note += " Sign-in state unavailable: \(problem)"
        }
        out.append(iTermSettingsRow(key: "plugins.refresh", page: "plugins", section: mcp, title: "Configuration",
                                    detail: note, control: .action("Refresh"),
                                    perform: { [weak source] in
                                        source?.settingsRefreshMcpConnections()
                                        signIn.refresh(directory: directory)
                                    }))
        for connection in source.settingsMcpConnections() {
            guard let id = connection["id"] as? String, !id.isEmpty else { continue }
            let title = (connection["title"] as? String) ?? id
            let scope: String
            switch connection["scope"] as? String {
            case "directory": scope = "This folder"
            case "user": scope = "User-wide"
            default: scope = "Not in MCP config"
            }
            let state = connection["state"] as? String
            if id == "firecrawl" {
                let credential: String
                switch connection["credential"] as? String {
                case "saved": credential = "key saved"
                case "missing": credential = "no saved key"
                default: credential = "key unavailable"
                }
                out.append(iTermSettingsRow(key: "plugins.mcp.firecrawl", page: "plugins", section: mcp, title: title,
                                            detail: "\(scope) · Search and Scrape", control: .action("Manage Key…"),
                                            meta: state == "setup" ? "not listed · \(credential)" : credential,
                                            perform: { [weak source] in source?.settingsEditFirecrawlConnection() }))
                continue
            }
            let shown: String
            switch state {
            case "disabled": shown = "disabled"
            case "invalid": shown = "invalid"
            case "setup": shown = "not listed"
            default: shown = "listed"
            }
            if shown == "listed", let row = Self.signInRow(id: id, title: title, scope: scope,
                                                           state: signIn.states[id], directory: directory) {
                out.append(row)
                continue
            }
            out.append(iTermSettingsRow(key: "plugins.mcp.\(id)", page: "plugins", section: mcp, title: title,
                                        detail: scope, control: .info, meta: shown))
        }
        out.append(iTermSettingsRow(key: "plugins.tui.pinterest", page: "plugins", section: "TUI integrations",
                                    title: "Pinterest",
                                    detail: "Read-only boards and Pins. /pinterest status in Twin-Sparrow says its state.",
                                    control: .info, meta: "TUI"))
        let scripts = "Script plugins"
        let plugins = source.settingsScriptPlugins()
        if plugins.isEmpty {
            out.append(iTermSettingsRow(key: "plugins.script.none", page: "plugins", section: scripts,
                                        title: "No script plugins installed.", detail: "Scripts you add appear here.",
                                        control: .info))
        }
        for plugin in plugins {
            guard let path = plugin["id"] as? String, path.hasPrefix("/") else { continue }
            out.append(iTermSettingsRow(key: "plugins.script.\(path)", page: "plugins", section: scripts,
                                        title: (plugin["title"] as? String) ?? (path as NSString).lastPathComponent,
                                        detail: (plugin["subtitle"] as? String) ?? "script",
                                        control: .action("Run"),
                                        perform: { [weak source] in source?.settingsRunScript(atPath: path) }))
        }
        return out
    }

    /// A listed server's row once Twin-Sparrow has said its sign-in state:
    /// Sign In…, Sign Out or Cancel where one applies; nil keeps the plain row.
    private static func signInRow(id: String, title: String, scope: String,
                                  state: iTermMcpSignInState?, directory: String?) -> iTermSettingsRow? {
        guard let state, iTermMcpSignInModel.isServerName(id) else {
            return nil
        }
        let key = "plugins.mcp.\(id)"
        let section = "MCP connections"
        let signIn = iTermMcpSignIn.shared
        switch state {
        case .signedIn:
            return iTermSettingsRow(key: key, page: "plugins", section: section, title: title,
                                    detail: scope, control: .action("Sign Out"), meta: state.meta,
                                    perform: { signIn.signOut(id, directory: directory) })
        case .signingIn:
            return iTermSettingsRow(key: key, page: "plugins", section: section, title: title,
                                    detail: "\(scope) · Approve in the browser that opened.",
                                    control: .action("Cancel"), meta: state.meta,
                                    perform: { signIn.cancelSignIn(id) })
        case .failed(let why):
            return iTermSettingsRow(key: key, page: "plugins", section: section, title: title,
                                    detail: why.isEmpty ? scope : "\(scope) · \(why)",
                                    control: .action("Sign In…"), meta: state.meta,
                                    perform: { signIn.signIn(id, directory: directory) })
        case .needsSignIn, .signedOut:
            return iTermSettingsRow(key: key, page: "plugins", section: section, title: title,
                                    detail: scope, control: .action("Sign In…"), meta: state.meta,
                                    perform: { signIn.signIn(id, directory: directory) })
        case .unreachable(let why):
            return iTermSettingsRow(key: key, page: "plugins", section: section, title: title,
                                    detail: why.isEmpty ? scope : "\(scope) · \(why)",
                                    control: .info, meta: state.meta)
        case .checking, .local, .key, .open:
            return nil
        }
    }

    private static let projectColours: [iTermSettingsOption] = [
        iTermSettingsOption(value: "", title: "None"),
        iTermSettingsOption(value: "#fb6b62", title: "Red"),
        iTermSettingsOption(value: "#f6ac47", title: "Orange"),
        iTermSettingsOption(value: "#f0dc4f", title: "Yellow"),
        iTermSettingsOption(value: "#b5d749", title: "Green"),
        iTermSettingsOption(value: "#5fa3f8", title: "Blue"),
        iTermSettingsOption(value: "#c18ed9", title: "Purple"),
        iTermSettingsOption(value: "#787878", title: "Grey"),
    ]

    private func projectRows() -> [iTermSettingsRow] {
        let model = iTermAurelianProjectsModel.sharedInstance()
        return model.orderedProjects.flatMap { project -> [iTermSettingsRow] in
            let id = project.identifier
            let page = Self.projectPage(id)
            let folder = URL(fileURLWithPath: project.path, isDirectory: true)
            return [
                iTermSettingsRow(key: "project.\(id).name", page: page, title: "Name",
                                 detail: "As the sidebar shows it. Empty uses the folder’s name.",
                                 control: .text(placeholder: folder.lastPathComponent, maxLength: 80),
                                 value: project.title ?? "",
                                 set: { value in
                                     let title = (value as? String) ?? ""
                                     model.setTitle(title.isEmpty ? nil : title, forIdentifier: id)
                                 }),
                iTermSettingsRow(key: "project.\(id).colour", page: page, title: "Colour",
                                 detail: "The project’s mark in the sidebar.",
                                 control: .swatches(Self.projectColours),
                                 value: (project.colorHex ?? "").lowercased(),
                                 set: { value in
                                     let hex = (value as? String) ?? ""
                                     model.setColorHex(hex.isEmpty ? nil : hex, forIdentifier: id)
                                 }),
                iTermSettingsRow(key: "project.\(id).pinned", page: page, title: "Pinned",
                                 detail: "Kept at the top of the sidebar.",
                                 control: .toggle, value: project.pinned,
                                 set: { model.setPinned(($0 as? Bool) ?? false, forIdentifier: id) }),
                iTermSettingsRow(key: "project.\(id).folder", page: page, title: "Folder",
                                 detail: "Where the project is on this Mac.",
                                 control: .action("Reveal in Finder"), meta: Self.abbreviated(project.path),
                                 perform: { NSWorkspace.shared.activateFileViewerSelecting([folder]) }),
            ]
        }
    }

    private func advancedRows() -> [iTermSettingsRow] {
        let support = Self.supportFolder()
        return [
            iTermSettingsRow(key: "advanced.iterm2", page: "advanced", title: "iTerm2 Settings",
                             detail: "The settings 2041 inherits: profiles, keys, and all it doesn’t show here.",
                             control: .action("Open…"),
                             perform: { (NSApp.delegate as? iTermApplicationDelegate)?.showPrefWindow(nil) }),
            iTermSettingsRow(key: "advanced.files", page: "advanced", title: "2041’s files",
                             detail: "Briefs, the rooms list, room templates and archived findings.",
                             control: .action("Reveal in Finder"), meta: Self.abbreviated(support.path),
                             perform: { Self.reveal(support) }),
        ]
    }

    // MARK: - Helpers

    static func projectPage(_ identifier: String) -> String {
        return "project:" + identifier
    }

    private static func themeTitle(_ value: String) -> String {
        switch value {
        case "sumi": return "Sumi"
        case "paper": return "Paper"
        case "auto": return "Auto"
        case "light": return "Light"
        case "dark": return "Dark"
        case "material-light": return "Material Light"
        case "material-dark": return "Material Dark"
        case "match": return "Match Appearance"
        default: return value.prefix(1).uppercased() + value.dropFirst()
        }
    }

    /// 2041's folder; never nil, even when Application Support can't be made.
    private static func supportFolder() -> URL {
        return iTermRooms.supportFolder
    }

    /// Shows a folder of 2041's own in the Finder, making it first if need be.
    private static func reveal(_ folder: URL) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            XLog("Settings: could not make \(folder.path): \(error)")
        }
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }

    static func abbreviated(_ path: String) -> String {
        let home = (NSHomeDirectory() as NSString).standardizingPath
        if path == home {
            return "~"
        }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
