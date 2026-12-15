//
//  iTermCreateBriefView.swift
//  2041
//
//  Create's content (plan 2026-12-15, Phase 1): a web view showing
//  create.html, where Chief writes a brief, attaches what it should read and
//  picks where it runs. Native owns everything with consequences. Pasted,
//  dropped and chosen files are read here, never by the page, and copied into
//  the brief's folder by iTermCreateBriefStore on a queue of their own; the
//  project and agent menus are native; Create seals the brief and hands the
//  host one command for a new tab. The page sends back only the ids it was
//  given and the brief's text, and every message is checked before anything
//  acts on it.
//

import AppKit
import ImageIO
import WebKit

@objc(iTermCreateBriefViewDelegate)
protocol iTermCreateBriefViewDelegate: AnyObject {
    func createBriefViewDidRequestClose(_ view: iTermCreateBriefView)
    /// The agent's command as set in 2041 (it may carry options of its own);
    /// nil for the agent's plain name.
    @objc(createBriefView:commandForAgent:)
    func createBriefView(_ view: iTermCreateBriefView, commandForAgent agent: String) -> String?
    /// Starts `command` in a new tab in `directory`. The brief is sealed.
    @objc(createBriefView:didSubmitCommand:inDirectory:agent:)
    func createBriefView(_ view: iTermCreateBriefView,
                         didSubmitCommand command: String,
                         inDirectory directory: String,
                         agent: String)
}

/// WKUserContentController keeps its handlers alive; this keeps the view from
/// being one of them, so closing a window frees Create with it.
private final class iTermCreateBriefMessageProxy: NSObject, WKScriptMessageHandler {
    weak var view: iTermCreateBriefView?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        view?.receive(message)
    }
}

/// The brief's web view. File drops are taken natively, before the page sees
/// them, so the brief gets the files' real paths; anything else is WebKit's.
private final class iTermCreateBriefWebView: WKWebView {
    var onFilesDropped: (([URL]) -> Void)?
    var onDropActive: ((Bool) -> Void)?
    private var takingDrop = false

    private static func fileURLs(_ info: NSDraggingInfo) -> [URL] {
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                          options: [.urlReadingFileURLsOnly: true])
        return (objects as? [URL]) ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if !Self.fileURLs(sender).isEmpty {
            takingDrop = true
            onDropActive?(true)
            return .copy
        }
        takingDrop = false
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        return takingDrop ? .copy : super.draggingUpdated(sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if takingDrop {
            takingDrop = false
            onDropActive?(false)
            return
        }
        super.draggingExited(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        return takingDrop ? true : super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard takingDrop else {
            return super.performDragOperation(sender)
        }
        takingDrop = false
        onDropActive?(false)
        let urls = Self.fileURLs(sender)
        guard !urls.isEmpty else {
            return false
        }
        onFilesDropped?(urls)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        if !takingDrop {
            super.concludeDragOperation(sender)
        }
    }
}

@objc(iTermCreateBriefView)
final class iTermCreateBriefView: NSView, WKNavigationDelegate {
    private static let messageName = "create"
    private static let agentDefaultsKey = "NoSyncAurelianBriefAgent"
    private static let maxThumbnailPixels = 360
    private static let maxThumbnailBytes = 600 * 1024

    @objc weak var delegate: iTermCreateBriefViewDelegate?

    private let webView: iTermCreateBriefWebView
    private let pageURL: URL?
    private var pageReady = false
    private var pageAppearance: [String: Any] = ["theme": "dark", "zoom": 1, "hairlines": false, "lane": 0]

    /// Confined to `work`: never touched on the main thread.
    private let store: iTermCreateBriefStore
    private let work = DispatchQueue(label: "com.aurelian.create.brief", qos: .userInitiated)

    // Main-thread state: what the page is shown.
    private var attachments: [iTermCreateBriefAttachment] = []
    private var thumbnails: [String: String] = [:]
    private var busy = 0
    private var notice = ""
    private var directory = NSHomeDirectory()
    private var directoryTitle = "Home"
    /// Set when Chief picks where the brief runs; kept until it is sent.
    private var directoryChosen = false
    private var projects: [(title: String, path: String)] = []
    private var activeFolder: String?
    private var agent: iTermCreateAgent
    private var submitting = false

    // Rooms (Phase 2): where the brief runs, here or in a room of its own.
    private enum Where: String {
        case here
        case room
    }
    private var whereTo = Where.here
    private var templates: [iTermRoomTemplate] = iTermRoomTemplates.defaults
    private var template = iTermRoomTemplates.defaults[0]
    /// What a room of `directory` would be; nil while it is being checked.
    private var probe: iTermRoomProbe?
    private var probeGeneration = 0
    /// Confined to `work`, as the store is.
    private let roomFactory = iTermRooms.factory()
    private var agentObserver: NSObjectProtocol?

    @objc init(frame frameRect: NSRect, briefsFolder: String) {
        pageURL = Bundle.main.url(forResource: "create", withExtension: "html")
        store = iTermCreateBriefStore(root: URL(fileURLWithPath: briefsFolder, isDirectory: true))
        agent = iTermCreateAgent(rawValue: iTermUserDefaults.userDefaults().string(forKey: Self.agentDefaultsKey) ?? "") ?? .twinSparrow
        let proxy = iTermCreateBriefMessageProxy()
        let content = WKUserContentController()
        content.add(proxy, name: Self.messageName)
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = content
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = iTermCreateBriefWebView(frame: .zero, configuration: configuration)
        super.init(frame: frameRect)
        proxy.view = self
        webView.navigationDelegate = self
        // The native panel paints the ground; the page draws none.
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = false
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        webView.onFilesDropped = { [weak self] urls in
            self?.attach(urls)
        }
        webView.onDropActive = { [weak self] active in
            self?.call("window.AurelianCreate && window.AurelianCreate.setDropActive(active)", arguments: ["active": active])
        }
        addSubview(webView)
        // Settings › General can change the agent while the brief is open.
        agentObserver = NotificationCenter.default.addObserver(forName: iTermWorkspaceSettingsController.briefAgentDidChangeNotification,
                                                               object: nil,
                                                               queue: .main) { [weak self] _ in
            guard let self else { return }
            self.agent = iTermCreateAgent(rawValue: iTermUserDefaults.userDefaults().string(forKey: Self.agentDefaultsKey) ?? "") ?? .twinSparrow
            self.pushState()
        }
        loadPage()
    }

    @objc override convenience init(frame frameRect: NSRect) {
        let support = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        self.init(frame: frameRect, briefsFolder: (support as NSString).appendingPathComponent("2041/Briefs"))
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is not supported")
    }

    deinit {
        if let agentObserver {
            NotificationCenter.default.removeObserver(agentObserver)
        }
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageName)
    }

    // MARK: - Host API

    /// The window's look: theme token (light, dark, graphite, carbon), App zoom,
    /// the Hairlines switch, and the header lane's height the page keeps clear.
    @objc(setPageTheme:zoom:hairlines:laneHeight:)
    func setPageAppearance(theme: String, zoom: CGFloat, hairlines: Bool, laneHeight: CGFloat) {
        let next: [String: Any] = ["theme": theme, "zoom": zoom, "hairlines": hairlines, "lane": laneHeight]
        if NSDictionary(dictionary: next).isEqual(to: pageAppearance) {
            return
        }
        pageAppearance = next
        pushAppearance()
    }

    /// Where a brief can run: the registered projects ({title, path}) and the
    /// active tab's folder. Sent on every open; a folder Chief picked is kept
    /// until the brief is sent.
    @objc(setProjects:activeFolder:)
    func setProjects(_ list: [[String: String]], activeFolder folder: String?) {
        projects = list.compactMap { entry in
            guard let path = entry["path"], path.hasPrefix("/") else { return nil }
            let title = entry["title"].flatMap { $0.isEmpty ? nil : $0 } ?? (path as NSString).lastPathComponent
            return (title: title, path: (path as NSString).standardizingPath)
        }
        activeFolder = folder.flatMap { $0.hasPrefix("/") ? ($0 as NSString).standardizingPath : nil }
        if !directoryChosen {
            chooseDirectory(activeFolder ?? NSHomeDirectory(), chosen: false)
        }
        pushState()
    }

    /// Opens on a room (the sidebar's Rooms +): the brief runs in a copy of its own.
    @objc func presetRoom() {
        setWhere(.room)
    }

    /// Gives the page keyboard focus: the brief's text.
    @objc func focusPage() {
        window?.makeFirstResponder(webView)
        call("window.AurelianCreate && window.AurelianCreate.focus()", arguments: [:])
    }

    // MARK: - Page

    private func loadPage() {
        guard let pageURL else {
            XLog("Create: create.html is missing from the bundle")
            return
        }
        pageReady = false
        webView.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent())
    }

    fileprivate func receive(_ message: WKScriptMessage) {
        guard message.name == Self.messageName,
              message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else {
            return
        }
        switch action {
        case "ready":
            pageReady = true
            pushAppearance()
            pushState()
        case "close":
            delegate?.createBriefViewDidRequestClose(self)
        case "pickProject":
            showProjectMenu(at: Self.rect(body["rect"]))
        case "pickAgent":
            showAgentMenu(at: Self.rect(body["rect"]))
        case "attach":
            chooseFiles()
        case "setWhere":
            guard let raw = body["where"] as? String, let next = Where(rawValue: raw) else { return }
            setWhere(next)
        case "pickTemplate":
            showTemplateMenu(at: Self.rect(body["rect"]))
        case "paste":
            paste(from: .general)
        case "remove":
            guard let id = body["id"] as? String, attachments.contains(where: { $0.id == id }) else {
                DLog("Create: ignoring removal of an unknown attachment")
                return
            }
            remove(id)
        case "submit":
            guard let request = body["request"] as? Int, request > 0, let text = body["text"] as? String else {
                DLog("Create: ignoring a submit without a request number or text")
                return
            }
            submit(request: request, text: text)
        default:
            DLog("Create: ignoring page message \(action)")
        }
    }

    // MARK: - Where it runs

    private func chooseDirectory(_ path: String, chosen: Bool) {
        let standardized = (path as NSString).standardizingPath
        directory = standardized
        directoryChosen = chosen
        // A project's own folder goes by the project's name; any other by its own.
        if let project = projects.first(where: { $0.path == standardized }) {
            directoryTitle = project.title
        } else if standardized == (NSHomeDirectory() as NSString).standardizingPath {
            directoryTitle = "Home"
        } else {
            directoryTitle = (standardized as NSString).lastPathComponent
        }
        if whereTo == .room {
            reprobe()
        }
    }

    // MARK: - Rooms

    private func setWhere(_ next: Where) {
        whereTo = next
        notice = ""
        if next == .room {
            templates = iTermRoomTemplates.load(from: iTermRooms.templatesFolder)
            if !templates.contains(template) {
                template = templates.first ?? iTermRoomTemplates.defaults[0]
            }
            reprobe()
        }
        pushState()
    }

    /// Finds out what a room of the folder would be, off the main thread;
    /// an answer for a folder no longer chosen is dropped.
    private func reprobe() {
        probeGeneration += 1
        let generation = probeGeneration
        let folder = directory
        probe = nil
        work.async { [weak self] in
            guard let self else { return }
            let answer = self.roomFactory.probe(folder: folder)
            DispatchQueue.main.async { [weak self] in
                guard let self, generation == self.probeGeneration else { return }
                self.probe = answer
                self.pushState()
            }
        }
    }

    private func showTemplateMenu(at rect: NSRect?) {
        templates = iTermRoomTemplates.load(from: iTermRooms.templatesFolder)
        let menu = NSMenu(title: "Room")
        let heading = NSMenuItem(title: "A room of its own", action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        for candidate in templates {
            let item = NSMenuItem(title: candidate.name, action: #selector(templateMenuItemChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = candidate.name
            item.state = (whereTo == .room && candidate == template) ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let edit = NSMenuItem(title: "Edit Templates…", action: #selector(editTemplates(_:)), keyEquivalent: "")
        edit.target = self
        menu.addItem(edit)
        popUp(menu, at: rect)
    }

    @objc private func templateMenuItemChosen(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String,
              let chosen = templates.first(where: { $0.name == name }) else { return }
        template = chosen
        setWhere(.room)
    }

    @objc private func editTemplates(_ sender: Any?) {
        iTermRoomActions.revealTemplatesFolder()
    }

    private func showProjectMenu(at rect: NSRect?) {
        let menu = NSMenu(title: "Where it runs")
        for project in projects {
            let item = NSMenuItem(title: project.title, action: #selector(projectMenuItemChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = project.path
            item.toolTip = project.path
            item.state = project.path == directory ? .on : .off
            menu.addItem(item)
        }
        if let activeFolder, !projects.contains(where: { $0.path == activeFolder }) {
            if !projects.isEmpty {
                menu.addItem(.separator())
            }
            let item = NSMenuItem(title: "This tab’s folder: \((activeFolder as NSString).lastPathComponent)",
                                  action: #selector(projectMenuItemChosen(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = activeFolder
            item.toolTip = activeFolder
            item.state = activeFolder == directory ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let choose = NSMenuItem(title: "Choose Folder…", action: #selector(chooseFolder(_:)), keyEquivalent: "")
        choose.target = self
        menu.addItem(choose)
        popUp(menu, at: rect)
    }

    @objc private func projectMenuItemChosen(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        chooseDirectory(path, chosen: true)
        notice = ""
        pushState()
    }

    @objc private func chooseFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder the brief runs in."
        panel.directoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.chooseDirectory(url.path, chosen: true)
            self.notice = ""
            self.pushState()
        }
    }

    private func showAgentMenu(at rect: NSRect?) {
        let menu = NSMenu(title: "Agent")
        for candidate in iTermCreateAgent.allCases {
            let item = NSMenuItem(title: candidate.title, action: #selector(agentMenuItemChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = candidate.rawValue
            item.state = candidate == agent ? .on : .off
            menu.addItem(item)
        }
        popUp(menu, at: rect)
    }

    @objc private func agentMenuItemChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let chosen = iTermCreateAgent(rawValue: raw) else { return }
        agent = chosen
        iTermUserDefaults.userDefaults().set(chosen.rawValue, forKey: Self.agentDefaultsKey)
        pushState()
    }

    private func popUp(_ menu: NSMenu, at rect: NSRect?) {
        // The page's coordinates are the web view's (flipped, top-left origin).
        let anchor = rect ?? NSRect(x: 72, y: 72, width: 0, height: 0)
        menu.popUp(positioning: nil, at: NSPoint(x: anchor.minX, y: anchor.maxY + 4), in: webView)
    }

    private static func rect(_ raw: Any?) -> NSRect? {
        guard let dict = raw as? [String: Any] else { return nil }
        let numbers = ["x", "y", "width", "height"].compactMap { (dict[$0] as? NSNumber)?.doubleValue }
        guard numbers.count == 4, numbers.allSatisfy({ $0.isFinite && abs($0) < 100_000 }) else { return nil }
        return NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
    }

    // MARK: - Attachments

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Attach"
        panel.message = "Files are copied into the brief. Folders are read where they are."
        panel.begin { [weak self] response in
            guard let self, response == .OK else { return }
            self.attach(panel.urls)
        }
    }

    /// A paste the page handed over because it carried files: the files'
    /// paths, else the picture's bytes, else the text goes back to the page.
    private func paste(from pasteboard: NSPasteboard) {
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !urls.isEmpty {
            attach(urls)
            return
        }
        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            attachImage(data)
            return
        }
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            call("window.AurelianCreate && window.AurelianCreate.insertText(text)", arguments: ["text": text])
        }
    }

    private func attach(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        notice = ""
        busy += urls.count
        pushState()
        for url in urls {
            work.async { [weak self] in
                guard let self else { return }
                let result: Result<iTermCreateBriefAttachment, iTermCreateBriefRefusal>
                do {
                    result = .success(try self.store.addItem(at: url))
                } catch let refusal as iTermCreateBriefRefusal {
                    result = .failure(refusal)
                } catch {
                    result = .failure(.unreadable(name: url.lastPathComponent))
                }
                self.finishAttaching(result)
            }
        }
    }

    private func attachImage(_ data: Data) {
        notice = ""
        busy += 1
        pushState()
        work.async { [weak self] in
            guard let self else { return }
            let result: Result<iTermCreateBriefAttachment, iTermCreateBriefRefusal>
            if let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) {
                do {
                    result = .success(try self.store.addImage(pngData: png, name: self.store.nextPastedImageName()))
                } catch let refusal as iTermCreateBriefRefusal {
                    result = .failure(refusal)
                } catch {
                    result = .failure(.writeFailed(reason: error.localizedDescription))
                }
            } else {
                result = .failure(.unreadable(name: "The pasted picture"))
            }
            self.finishAttaching(result)
        }
    }

    /// On `work`: makes a thumbnail for a picture, then reports on main.
    private func finishAttaching(_ result: Result<iTermCreateBriefAttachment, iTermCreateBriefRefusal>) {
        let snapshot = store.attachments
        var thumbnail: (id: String, url: String)?
        if case .success(let attachment) = result, attachment.kind == .image,
           let url = Self.thumbnailDataURL(for: URL(fileURLWithPath: attachment.path)) {
            thumbnail = (attachment.id, url)
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.busy = max(0, self.busy - 1)
            self.attachments = snapshot
            if let thumbnail {
                self.thumbnails[thumbnail.id] = thumbnail.url
            }
            if case .failure(let refusal) = result {
                self.notice = refusal.message
            }
            self.pushState()
        }
    }

    private func remove(_ id: String) {
        thumbnails[id] = nil
        work.async { [weak self] in
            guard let self else { return }
            self.store.removeAttachment(id: id)
            let snapshot = self.store.attachments
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.attachments = snapshot
                self.notice = ""
                self.pushState()
            }
        }
    }

    // MARK: - Create

    private func submit(request: Int, text: String) {
        guard !submitting else {
            answer(request, ok: false, message: "The brief is already starting.")
            return
        }
        guard busy == 0 else {
            answer(request, ok: false, message: "Wait for the attachments to finish copying.")
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue else {
            answer(request, ok: false, message: "“\(directoryTitle)” is no longer there. Choose where the brief runs.")
            return
        }
        if whereTo == .room {
            guard let probe, probe.kind != .unavailable else {
                answer(request, ok: false, message: probe?.reason ?? "Still checking the folder.")
                return
            }
        }
        submitting = true
        let agent = self.agent
        let folder = directory
        let executable = delegate?.createBriefView(self, commandForAgent: agent.rawValue) ?? agent.rawValue
        if whereTo == .room {
            submitRoom(request: request, text: text, agent: agent, folder: folder, executable: executable)
            return
        }
        work.async { [weak self] in
            guard let self else { return }
            let outcome: Result<String, iTermCreateBriefRefusal>
            do {
                let brief = try self.store.validatedText(text)
                let attachments = self.store.attachments
                let prompt = iTermCreateLaunchCommand.prompt(agent: agent, text: brief, attachments: attachments)
                let promptURL = try self.store.seal(prompt: prompt,
                                                    record: ["agent": agent.rawValue, "directory": folder])
                outcome = .success(iTermCreateLaunchCommand.command(agent: agent,
                                                                     executable: executable,
                                                                     attachments: attachments,
                                                                     promptPath: promptURL.path))
            } catch let refusal as iTermCreateBriefRefusal {
                outcome = .failure(refusal)
            } catch {
                outcome = .failure(.writeFailed(reason: error.localizedDescription))
            }
            let snapshot = self.store.attachments
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.submitting = false
                switch outcome {
                case .success(let command):
                    self.attachments = snapshot
                    self.thumbnails = [:]
                    self.notice = ""
                    self.directoryChosen = false
                    self.delegate?.createBriefView(self, didSubmitCommand: command, inDirectory: folder, agent: agent.rawValue)
                    self.answer(request, ok: true, message: "")
                case .failure(let refusal):
                    self.answer(request, ok: false, message: refusal.message)
                }
                self.pushState()
            }
        }
    }

    /// On `work`: makes the room, copies the brief's files into it, writes the
    /// prompt there, and hands the host a command that starts in the room.
    /// Anything that fails after the room exists archives it again, so no
    /// half-made room is left behind.
    private func submitRoom(request: Int, text: String, agent: iTermCreateAgent, folder: String, executable: String) {
        let chosen = template
        let projectTitle = directoryTitle
        work.async { [weak self] in
            guard let self else { return }
            var made: iTermRoom?
            let outcome: Result<(iTermRoom, String), Error>
            do {
                let brief = try self.store.validatedText(text)
                let room = try self.roomFactory.makeRoom(folder: folder,
                                                         projectTitle: projectTitle,
                                                         title: iTermRoomFactory.roomTitle(template: chosen.name, brief: brief),
                                                         template: chosen)
                made = room
                let attachments = try self.roomFactory.copyAttachments(self.store.attachments, into: room)
                var prompt = iTermCreateLaunchCommand.prompt(agent: agent, text: brief, attachments: attachments)
                if !chosen.instruction.isEmpty {
                    prompt = chosen.instruction + "\n\n" + prompt
                }
                let promptURL = URL(fileURLWithPath: room.contextPath).appendingPathComponent(iTermCreateBriefStore.promptFileName)
                try Data(prompt.utf8).write(to: promptURL, options: [.atomic])
                _ = try self.store.seal(prompt: prompt,
                                        record: ["agent": agent.rawValue, "directory": room.workPath, "room": room.id])
                outcome = .success((room, iTermCreateLaunchCommand.command(agent: agent,
                                                                            executable: executable,
                                                                            attachments: attachments,
                                                                            promptPath: promptURL.path)))
            } catch {
                if let made {
                    _ = try? self.roomFactory.archive(made, archiveRoot: iTermRooms.archiveRoot, force: true)
                }
                outcome = .failure(error)
            }
            let snapshot = self.store.attachments
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.submitting = false
                switch outcome {
                case .success(let (room, command)):
                    iTermRoomsStore.shared.add(room)
                    self.attachments = snapshot
                    self.thumbnails = [:]
                    self.notice = ""
                    self.directoryChosen = false
                    self.delegate?.createBriefView(self, didSubmitCommand: command, inDirectory: room.workPath, agent: agent.rawValue)
                    self.answer(request, ok: true, message: "")
                case .failure(let error):
                    let message = (error as? iTermRoomFailure)?.message
                        ?? (error as? iTermCreateBriefRefusal)?.message
                        ?? error.localizedDescription
                    self.answer(request, ok: false, message: message)
                }
                self.pushState()
            }
        }
    }

    private func answer(_ request: Int, ok: Bool, message: String) {
        call("window.AurelianCreate && window.AurelianCreate.submitResult(request, ok, message)",
             arguments: ["request": request, "ok": ok, "message": message])
    }

    // MARK: - Pushing

    private func pushAppearance() {
        call("window.AurelianCreate && window.AurelianCreate.setAppearance(appearance)",
             arguments: ["appearance": pageAppearance])
    }

    private func pushState() {
        let items: [[String: Any]] = attachments.map { attachment in
            var item: [String: Any] = [
                "id": attachment.id,
                "name": attachment.name,
                "kind": attachment.kind.rawValue,
                "detail": attachment.kind == .folder
                    ? "folder, by path"
                    : ByteCountFormatter.string(fromByteCount: attachment.byteCount, countStyle: .file),
            ]
            if let thumb = thumbnails[attachment.id] {
                item["thumb"] = thumb
            }
            return item
        }
        let state: [String: Any] = [
            "project": ["title": directoryTitle, "path": Self.abbreviated(directory)],
            "agent": ["id": agent.rawValue, "title": agent.title],
            "attachments": items,
            "busy": busy,
            "notice": notice,
            "maxText": store.limits.maxTextCharacters,
            "where": whereTo.rawValue,
            "template": ["name": template.name, "result": template.resultFile ?? ""],
            "room": roomState(),
        ]
        call("window.AurelianCreate && window.AurelianCreate.setState(state)", arguments: ["state": state])
    }

    private func roomState() -> [String: Any] {
        guard let probe else { return ["kind": "checking"] }
        switch probe.kind {
        case .worktree:
            return ["kind": "worktree", "base": probe.base ?? ""]
        case .clone:
            return ["kind": "clone"]
        case .unavailable:
            return ["kind": "unavailable", "reason": probe.reason ?? ""]
        }
    }

    private func call(_ body: String, arguments: [String: Any]) {
        guard pageReady else { return }
        webView.callAsyncJavaScript(body, arguments: arguments, in: nil, in: .page) { result in
            if case .failure(let error) = result {
                XLog("Create: page call failed: \(error)")
            }
        }
    }

    private static func abbreviated(_ path: String) -> String {
        let home = (NSHomeDirectory() as NSString).standardizingPath
        if path == home {
            return "~"
        }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    /// A small PNG of a picture, as a data URL; nil when it cannot be read or is too large.
    private static func thumbnailDataURL(for url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxThumbnailPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              data.count <= maxThumbnailBytes else {
            return nil
        }
        return "data:image/png;base64," + data.base64EncodedString()
    }

    // MARK: - WKNavigationDelegate

    /// The page is the bundled create.html and stays it: no link navigates the panel.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        let isPage = url?.isFileURL == true && url?.standardizedFileURL.path == pageURL?.standardizedFileURL.path
        decisionHandler(isPage ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        XLog("Create: web content process ended; reloading")
        loadPage()
    }
}
