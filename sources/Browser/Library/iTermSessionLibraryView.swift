//
//  iTermSessionLibraryView.swift
//  2041
//
//  The Library's content: a web view showing library.html, fed the session
//  index by iTermSessionLibraryIndexSource and the window's appearance by its
//  host (iTermRootTerminalView). The page asks to close, to resume an arc
//  (its host does that), to reveal one in Finder, and to rename, note,
//  remove or restore one (iTermSessionLibraryActions does, through
//  Twin-Sparrow's CLI). Every path it sends is checked against the
//  library's folders, and every text against its limit, before anything
//  acts on it.
//

import AppKit
import WebKit

@objc(iTermSessionLibraryViewDelegate)
protocol iTermSessionLibraryViewDelegate: AnyObject {
    func sessionLibraryViewDidRequestClose(_ view: iTermSessionLibraryView)
    /// Go to the arc's tab when it is open, else resume it in a new one. The
    /// path is a checked session file in the sessions folder.
    @objc(sessionLibraryView:didRequestResumeOfArcAtPath:)
    func sessionLibraryView(_ view: iTermSessionLibraryView, didRequestResumeOfArcAtPath path: String)
}

/// WKUserContentController keeps its handlers alive; this keeps the view from
/// being one of them, so closing a window frees the Library with it.
private final class iTermSessionLibraryMessageProxy: NSObject, WKScriptMessageHandler {
    weak var view: iTermSessionLibraryView?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        view?.receive(message)
    }
}

@objc(iTermSessionLibraryView)
final class iTermSessionLibraryView: NSView, WKNavigationDelegate {
    private static let messageName = "library"

    @objc weak var delegate: iTermSessionLibraryViewDelegate?

    private let webView: WKWebView
    private let source: iTermSessionLibraryIndexSource
    private let actions: iTermSessionLibraryActions
    private let pageURL: URL?
    private var pageReady = false
    /// What the page is told about the window's look (not NSView.appearance).
    private var pageAppearance: [String: Any] = ["theme": "dark", "zoom": 1, "hairlines": false, "lane": 0]
    private var snapshot: iTermSessionLibrarySnapshot?
    private var observation: NSUUID?
    /// Where the page opens: a folder ("" for every project) and the tab's own arc ("" for none).
    private var scope: [String: String] = ["folder": "", "home": NSHomeDirectory(), "arc": ""]
    /// Arcs open in a tab when the Library opened (their session files).
    private var liveArcs: [String] = []

    @objc override convenience init(frame frameRect: NSRect) {
        self.init(frame: frameRect, source: .shared, actions: .shared)
    }

    init(frame frameRect: NSRect, source: iTermSessionLibraryIndexSource, actions: iTermSessionLibraryActions) {
        self.source = source
        self.actions = actions
        pageURL = Bundle.main.url(forResource: "library", withExtension: "html")
        let proxy = iTermSessionLibraryMessageProxy()
        let content = WKUserContentController()
        content.add(proxy, name: Self.messageName)
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = content
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: frameRect)
        proxy.view = self
        webView.navigationDelegate = self
        // The native panel paints the ground; the page draws none.
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = false
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
        loadPage()
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is not supported")
    }

    deinit {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageName)
        if let observation {
            source.removeObserver(observation)
        }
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

    /// Opens the page on `directory` (the active tab's folder; nil or empty
    /// for every project), with `activeArc` (that tab's announced session
    /// file) selected when it is listed. Sent on every open, so each starts
    /// from there. The arc is only ever compared with the index's paths.
    @objc(setScopeDirectory:home:activeArc:)
    func setScope(directory: String?, home: String, activeArc: String?) {
        let folder = directory.map { ($0 as NSString).standardizingPath } ?? ""
        scope = ["folder": folder, "home": home, "arc": activeArc ?? ""]
        pushScope()
    }

    /// The arcs open in a tab: the page marks them, and Remove waits for them
    /// to close. (Twin-Sparrow refuses to remove a live one in any case.)
    @objc(setLiveArcs:)
    func setLiveArcs(_ paths: [String]) {
        liveArcs = paths
        pushLive()
    }

    /// Starts following the index (a fresh read now, then each change), and
    /// lets the holding folder's daily purge run.
    @objc func startObservingIndex() {
        guard observation == nil else { return }
        actions.purgeIfDue()
        observation = source.addObserver { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    /// Stops following it while the Library is hidden; nothing is read meanwhile.
    @objc func stopObservingIndex() {
        guard let observation else { return }
        source.removeObserver(observation)
        self.observation = nil
    }

    /// Gives the page keyboard focus: its search box.
    @objc func focusPage() {
        window?.makeFirstResponder(webView)
        call("window.AurelianLibrary && window.AurelianLibrary.focus()", arguments: [:])
    }

    // MARK: - Page

    private func loadPage() {
        guard let pageURL else {
            XLog("Library: library.html is missing from the bundle")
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
            pushScope()
            pushLive()
            pushSnapshot()
        case "close":
            delegate?.sessionLibraryViewDidRequestClose(self)
        case "resume":
            guard let path = iTermSessionLibraryActions.validatedArcPath(body["path"], held: false) else {
                DLog("Library: ignoring resume of a path outside the sessions folder")
                return
            }
            delegate?.sessionLibraryView(self, didRequestResumeOfArcAtPath: path)
        case "reveal":
            guard let path = iTermSessionLibraryActions.validatedArcPath(body["path"], held: false) else {
                DLog("Library: ignoring reveal of a path outside the sessions folder")
                return
            }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        case "rename", "note", "remove", "restore":
            perform(action, body)
        default:
            DLog("Library: ignoring page message \(action)")
        }
    }

    /// Checks a request, runs it, and answers the page by its request number.
    private func perform(_ verb: String, _ body: [String: Any]) {
        guard let request = body["request"] as? Int, request > 0 else {
            DLog("Library: ignoring \(verb) without a request number")
            return
        }
        var arguments: [String]
        switch verb {
        case "remove", "restore":
            // One arc, or Tidy's batch. Every path is checked; one that fails refuses the batch.
            guard let raw = body["paths"] as? [Any], (1...iTermSessionLibraryActions.batchLimit).contains(raw.count) else {
                answer(request, ok: false, message: "No arcs were named.", held: [])
                return
            }
            let checked = raw.compactMap { iTermSessionLibraryActions.validatedArcPath($0, held: verb == "restore") }
            guard checked.count == raw.count else {
                let refused = raw.count - checked.count
                answer(request,
                       ok: false,
                       message: raw.count == 1 ? "That arc is no longer in the library's folder."
                           : "Nothing was \(verb == "remove" ? "removed" : "restored"): \(refused) of these arcs \(refused == 1 ? "is" : "are") no longer in the library's folder.",
                       held: [])
                return
            }
            var seen = Set<String>()
            arguments = checked.filter { seen.insert($0).inserted }
        case "rename", "note":
            guard let path = iTermSessionLibraryActions.validatedArcPath(body["path"], held: false) else {
                answer(request, ok: false, message: "That arc is no longer in the library's folder.", held: [])
                return
            }
            let isName = verb == "rename"
            guard let text = iTermSessionLibraryActions.cleanedText(body[isName ? "name" : "text"],
                                                                    limit: isName ? iTermSessionLibraryActions.nameLimit : iTermSessionLibraryActions.noteLimit) else {
                answer(request, ok: false, message: isName ? "No name was given." : "No note was given.", held: [])
                return
            }
            // An empty one clears it.
            arguments = [path, text]
        default:
            return
        }
        actions.perform(verb: verb, arguments: arguments) { [weak self] ok, message, held in
            self?.answer(request, ok: ok, message: message, held: held)
        }
    }

    private func answer(_ request: Int, ok: Bool, message: String, held: [String]) {
        guard pageReady else { return }
        call("window.AurelianLibrary && window.AurelianLibrary.actionResult(request, ok, message, held)",
             arguments: ["request": request, "ok": ok, "message": message, "held": held])
    }

    private func apply(_ snapshot: iTermSessionLibrarySnapshot) {
        self.snapshot = snapshot
        pushSnapshot()
    }

    private func pushAppearance() {
        guard pageReady else { return }
        call("window.AurelianLibrary && window.AurelianLibrary.setAppearance(appearance)",
             arguments: ["appearance": pageAppearance])
    }

    private func pushScope() {
        guard pageReady else { return }
        call("window.AurelianLibrary && window.AurelianLibrary.setScope(folder, home, arc)",
             arguments: ["folder": scope["folder"] ?? "", "home": scope["home"] ?? "", "arc": scope["arc"] ?? ""])
    }

    private func pushLive() {
        guard pageReady else { return }
        call("window.AurelianLibrary && window.AurelianLibrary.setLive(paths)", arguments: ["paths": liveArcs])
    }

    private func pushSnapshot() {
        guard pageReady, let snapshot else { return }
        if snapshot.state == "ready", let text = snapshot.indexText {
            // Passed as an argument, not spliced into source: no escaping, no base64.
            call("window.AurelianLibrary && window.AurelianLibrary.setIndex(text)", arguments: ["text": text])
        } else {
            call("window.AurelianLibrary && window.AurelianLibrary.setIndexState(kind, reason)",
                 arguments: ["kind": snapshot.state, "reason": snapshot.reason ?? ""])
        }
    }

    private func call(_ body: String, arguments: [String: Any]) {
        webView.callAsyncJavaScript(body, arguments: arguments, in: nil, in: .page) { result in
            if case .failure(let error) = result {
                XLog("Library: page call failed: \(error)")
            }
        }
    }

    // MARK: - WKNavigationDelegate

    /// The page is the bundled library.html and stays it: no link navigates the panel.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        let isPage = url?.isFileURL == true && url?.standardizedFileURL.path == pageURL?.standardizedFileURL.path
        decisionHandler(isPage ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        XLog("Library: web content process ended; reloading")
        loadPage()
    }
}
