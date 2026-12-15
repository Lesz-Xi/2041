//
//  iTermRoomAgentServer.swift
//  2041
//
//  Phase 4, agent control (docs/plans/2026-12-15-phase4-agent-control.md):
//  the app's side. Off until Chief turns on Settings › Agents › "Let agents
//  make rooms". While it is on, a tab 2041 opens in a project gets a token in
//  its environment, and the socket answers 2041-room. Turning it off stops
//  the socket and revokes every token; so does quitting. A tab's token goes
//  when the tab's session ends.
//
//  The rules are iTermRoomAgentService's; the socket iTermRoomAgentSocketServer's.
//  This file only decides when, for which project, and keeps the switch.
//

import AppKit

@objc(iTermRoomAgentServer)
final class iTermRoomAgentServer: NSObject {
    @objc static let shared = iTermRoomAgentServer()
    @objc static let enabledDefaultsKey = "NoSyncAurelianAgentRooms"
    /// The switch, the socket or the tokens changed: Settings draws again.
    @objc static let stateDidChangeNotification = Notification.Name("iTermRoomAgentServerStateDidChange")
    @objc static let tokenVariable = iTermRoomAgentWire.tokenVariable

    static var socketPath: String {
        return iTermRooms.supportFolder.appendingPathComponent("agent/socket").path
    }

    private let service: iTermRoomAgentService
    private var socket: iTermRoomAgentSocketServer?
    /// Why the socket could not start, until it does.
    private var failure: String?
    private var observers: [NSObjectProtocol] = []

    private override init() {
        let backend = iTermRoomAgentRoomsBackend(
            factory: iTermRooms.factory(),
            store: iTermRoomsStore.shared,
            templatesFolder: iTermRooms.templatesFolder,
            archiveRoot: iTermRooms.archiveRoot,
            onMain: { body in
                if Thread.isMainThread {
                    body()
                } else {
                    DispatchQueue.main.sync(execute: body)
                }
            })
        service = iTermRoomAgentService(backend: backend)
        super.init()
        service.log = { line in
            XLog(line)
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .iTermSessionWillTerminate,
                                            object: nil, queue: .main) { [weak self] note in
            guard let self, let guid = (note.object as? PTYSession)?.guid, !guid.isEmpty else { return }
            let before = self.service.liveTokens
            self.service.revoke(sessionGUID: guid)
            if self.service.liveTokens != before {
                self.changed()
            }
        })
        observers.append(center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop()
        })
    }

    // MARK: - The switch

    /// In iTerm2's own defaults, which honour `-suite`: a dev copy run with
    /// `make run` keeps its switch to itself instead of turning on the
    /// installed app's. Without `-suite` they are the standard defaults.
    private static var defaults: UserDefaults {
        return iTermUserDefaults.userDefaults()
    }

    @objc var isEnabled: Bool {
        return Self.defaults.bool(forKey: Self.enabledDefaultsKey)
    }

    @objc func setEnabled(_ enabled: Bool) {
        Self.defaults.set(enabled, forKey: Self.enabledDefaultsKey)
        if enabled {
            _ = start()
        } else {
            stop()
        }
        changed()
    }

    /// What Settings shows beside the switch: listening (and how many tabs
    /// may use it), off, or why it could not start.
    @objc var stateLine: String {
        if !isEnabled {
            return "off"
        }
        if let failure {
            return "not listening: \(failure)"
        }
        guard socket?.isListening == true else {
            return "starts with the next tab in a project"
        }
        let tabs = service.liveTokens
        return "listening · \(tabs) \(tabs == 1 ? "tab" : "tabs")"
    }

    // MARK: - Tabs

    /// The variables a new tab in `directory` gets, or nil when it gets none:
    /// the switch is off, the folder is in no project, or the socket can't
    /// start. `projectIdentifier` names the project the tab is opened for, when
    /// the launch knows it; it counts only if the folder is inside it.
    /// `agent` names what runs in the tab, for "made by".
    @objc(environmentForTabInDirectory:projectIdentifier:agent:)
    func environmentForTab(inDirectory directory: String, projectIdentifier: String?, agent: String?) -> [String: String]? {
        guard isEnabled, let project = Self.project(forDirectory: directory, identifier: projectIdentifier), start() else {
            return nil
        }
        let label = "\((agent?.isEmpty == false) ? agent! : "a shell") in \(project.title)"
        let token = service.issue(projectPath: project.path, projectTitle: project.title, label: label)
        var environment = [iTermRoomAgentWire.tokenVariable: token,
                           iTermRoomAgentWire.socketVariable: Self.socketPath]
        if let tool = Self.toolPath {
            environment[iTermRoomAgentWire.toolVariable] = tool
        }
        changed()
        return environment
    }

    /// Ties a token to its tab once the tab's session exists.
    @objc(bindToken:toSessionGUID:)
    func bind(token: String, sessionGUID: String) {
        service.bind(token: token, sessionGUID: sessionGUID)
    }

    /// A tab that never started gives its token back.
    @objc(revokeToken:)
    func revoke(token: String) {
        service.revoke(token: token)
        changed()
    }

    // MARK: - The tool, and MCP (step 2)

    /// 2041-room in this app (Contents/MacOS), or nil in a build without it.
    static var toolPath: String? {
        return Bundle.main.path(forAuxiliaryExecutable: "2041-room")
    }

    /// The command that gives Claude Code the room tools. Claude Code passes
    /// its environment to an MCP server it starts, so the tab's token reaches
    /// `2041-room mcp` as it is; nothing secret is written to its config.
    static func claudeCodeCommand(tool: String) -> String {
        return "claude mcp add --scope user 2041-rooms -- '\(tool.replacingOccurrences(of: "'", with: "'\\''"))' mcp"
    }

    /// Codex's lines for ~/.codex/config.toml. Codex passes an MCP server only
    /// a short list of variables and those its `env_vars` names: these name
    /// the two the tools need, by name, so the token itself is never written.
    static func codexConfig(tool: String) -> String {
        let escaped = tool.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return """
        [mcp_servers."2041-rooms"]
        command = "\(escaped)"
        args = ["mcp"]
        env_vars = ["\(iTermRoomAgentWire.tokenVariable)", "\(iTermRoomAgentWire.socketVariable)"]
        """
    }

    // MARK: - Projects

    /// The project a tab in `directory` belongs to: the one it was opened for,
    /// if the folder is in it; else the pinned project holding the folder
    /// (for a room's tab, the folder the room was made from), the innermost
    /// when projects nest; else a room's own project. Nil: no project, no token.
    static func project(forDirectory directory: String, identifier: String?) -> (path: String, title: String)? {
        var folder = iTermRoomAgentService.resolved((directory as NSString).expandingTildeInPath)
        var roomProject: (path: String, title: String)?
        let store = iTermRoomsStore.shared
        if let id = store.roomIdentifier(containingPath: folder), let room = store.room(id: id) {
            folder = iTermRoomAgentService.resolved(room.sourcePath)
            roomProject = (folder, room.projectTitle)
        }
        let model = iTermAurelianProjectsModel.sharedInstance()
        if let identifier, let named = model.project(forIdentifier: identifier) {
            let path = iTermRoomAgentService.resolved(named.path)
            if iTermRoomAgentService.isInside(folder, path) {
                return (path, named.displayTitle)
            }
        }
        let holding = model.orderedProjects
            .map { (path: iTermRoomAgentService.resolved($0.path), title: $0.displayTitle) }
            .filter { $0.path != "/" && iTermRoomAgentService.isInside(folder, $0.path) }
            .max { $0.path.count < $1.path.count }
        return holding ?? roomProject
    }

    // MARK: - The socket

    /// Starts the socket if it isn't listening. False, with the reason kept
    /// for Settings, when it can't.
    private func start() -> Bool {
        if socket?.isListening == true {
            return true
        }
        let server = iTermRoomAgentSocketServer(path: Self.socketPath, handler: service.handle)
        do {
            try server.start()
        } catch let failure as iTermRoomAgentWire.Failure {
            self.failure = failure.message
            XLog("Rooms agent: the socket did not start: \(failure.message)")
            changed()
            return false
        } catch {
            self.failure = error.localizedDescription
            changed()
            return false
        }
        socket = server
        failure = nil
        XLog("Rooms agent: listening at \(Self.socketPath)")
        return true
    }

    private func stop() {
        socket?.stop()
        socket = nil
        failure = nil
        service.revokeAll()
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.stateDidChangeNotification, object: self)
    }
}
