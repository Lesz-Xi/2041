//
//  iTermWorkspaceSettingsView.swift
//  2041
//
//  Settings' page (plan 2026-12-15, Phase 3): a web view showing
//  workspace-settings.html in the well, while the sidebar shows the index.
//  The page draws iTermWorkspaceSettingsController's table and asks; this
//  view checks each message's shape, and the controller checks each value
//  against its row before its owner sets it. Which page is shown, and the
//  search, belong to the host, which tells both the index and this page.
//

import AppKit
import WebKit

@objc(iTermWorkspaceSettingsViewDelegate)
protocol iTermWorkspaceSettingsViewDelegate: AnyObject {
    func settingsViewDidRequestClose(_ view: iTermWorkspaceSettingsView)
    @objc(settingsView:didRequestPage:)
    func settingsView(_ view: iTermWorkspaceSettingsView, didRequestPage page: String)
    /// ⌘F on the page: the search is in the index.
    func settingsViewDidRequestSearch(_ view: iTermWorkspaceSettingsView)
}

/// WKUserContentController keeps its handlers alive; this keeps the view from
/// being one of them.
private final class iTermWorkspaceSettingsMessageProxy: NSObject, WKScriptMessageHandler {
    weak var view: iTermWorkspaceSettingsView?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        view?.receive(message)
    }
}

/// ⌘F is the menu's Find; while Settings shows, it finds a setting.
private final class iTermWorkspaceSettingsWebView: WKWebView {
    var onFind: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "f", let onFind {
            onFind()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@objc(iTermWorkspaceSettingsView)
final class iTermWorkspaceSettingsView: NSView, WKNavigationDelegate {
    private static let messageName = "settings"
    private static let maxSearchLength = 200

    @objc weak var delegate: iTermWorkspaceSettingsViewDelegate?
    /// After a redraw for a change: the host updates the index (a project renamed, added or removed).
    @objc var onRefresh: (() -> Void)?
    @objc let controller: iTermWorkspaceSettingsController

    private let webView: iTermWorkspaceSettingsWebView
    private let pageURL: URL?
    private var pageReady = false
    private var pageAppearance: [String: Any] = ["theme": "dark", "zoom": 1, "hairlines": false, "lane": 0]
    private var page = "appearance"
    private var query = ""

    @objc init(frame frameRect: NSRect, controller: iTermWorkspaceSettingsController) {
        self.controller = controller
        pageURL = Bundle.main.url(forResource: "workspace-settings", withExtension: "html")
        let proxy = iTermWorkspaceSettingsMessageProxy()
        let content = WKUserContentController()
        content.add(proxy, name: Self.messageName)
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = content
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = iTermWorkspaceSettingsWebView(frame: .zero, configuration: configuration)
        super.init(frame: frameRect)
        proxy.view = self
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = false
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        webView.onFind = { [weak self] in
            guard let self else { return }
            self.delegate?.settingsViewDidRequestSearch(self)
        }
        addSubview(webView)
        controller.onChange = { [weak self] in
            guard let self else { return }
            self.pushState()
            self.onRefresh?()
        }
        loadPage()
    }

    required init?(coder: NSCoder) {
        it_fatalError("init(coder:) is not supported")
    }

    deinit {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageName)
    }

    // MARK: - Host API

    @objc(setPageTheme:zoom:hairlines:laneHeight:)
    func setPageAppearance(theme: String, zoom: CGFloat, hairlines: Bool, laneHeight: CGFloat) {
        let next: [String: Any] = ["theme": theme, "zoom": zoom, "hairlines": hairlines, "lane": laneHeight]
        if NSDictionary(dictionary: next).isEqual(to: pageAppearance) {
            return
        }
        pageAppearance = next
        call("window.AurelianSettings && window.AurelianSettings.setAppearance(appearance)", arguments: ["appearance": pageAppearance])
    }

    /// The page shown; the host has checked it is one of the controller's.
    @objc(showPage:)
    func showPage(_ id: String) {
        page = id
        query = ""
        pushState()
    }

    @objc(setQuery:)
    func setQuery(_ text: String) {
        query = String(text.prefix(Self.maxSearchLength))
        pushState()
    }

    /// Draws again from the owners' values now.
    @objc func refresh() {
        pushState()
    }

    @objc func focusPage() {
        window?.makeFirstResponder(webView)
    }

    // MARK: - The page

    private func loadPage() {
        guard let pageURL else {
            XLog("Settings: workspace-settings.html is missing from the bundle")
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
            call("window.AurelianSettings && window.AurelianSettings.setAppearance(appearance)", arguments: ["appearance": pageAppearance])
            pushState()
        case "close":
            delegate?.settingsViewDidRequestClose(self)
        case "showPage":
            guard let id = body["page"] as? String, controller.hasPage(id) else {
                DLog("Settings: ignoring a request for an unknown page")
                return
            }
            delegate?.settingsView(self, didRequestPage: id)
        case "search":
            delegate?.settingsViewDidRequestSearch(self)
        case "set":
            guard let key = body["key"] as? String else {
                return
            }
            if let refusal = controller.setValue(body["value"], forSettingKey: key) {
                // The owner's value again, then why: a redraw clears notices.
                pushState()
                say(refusal, key: key)
            }
        case "perform":
            guard let key = body["key"] as? String else {
                return
            }
            if let refusal = controller.performAction(forSettingKey: key) {
                say(refusal, key: key)
            }
        default:
            DLog("Settings: ignoring page message \(action)")
        }
    }

    private func say(_ notice: String, key: String) {
        call("window.AurelianSettings && window.AurelianSettings.notice(key, text)", arguments: ["key": key, "text": notice])
    }

    private func pushState() {
        var state = controller.pageState()
        state["page"] = page
        state["query"] = query
        call("window.AurelianSettings && window.AurelianSettings.setState(state)", arguments: ["state": state])
    }

    private func call(_ body: String, arguments: [String: Any]) {
        guard pageReady else { return }
        webView.callAsyncJavaScript(body, arguments: arguments, in: nil, in: .page) { result in
            if case .failure(let error) = result {
                XLog("Settings: page call failed: \(error)")
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        let isPage = url?.isFileURL == true && url?.standardizedFileURL.path == pageURL?.standardizedFileURL.path
        decisionHandler(isPage ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        XLog("Settings: web content process ended; reloading")
        loadPage()
    }
}
