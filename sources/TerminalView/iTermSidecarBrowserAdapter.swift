//
//  iTermSidecarBrowserAdapter.swift
//  iTerm2SharedARC
//
//  Adapter that wraps each Sidecar browser tab's WKWebView with an
//  iTermBrowserManager instance. This gives the Sidecar browser the same
//  iterm2-about: scheme routing (bookmarks, history, settings, permissions,
//  local pages) that the retired main-view browser used, and unifies the
//  bookmark/history store with the shared BrowserDatabase.
//
//  Aurelian owns the sidecar browsing surface after the main-view browser
//  retirement; this adapter is the bridge between the ObjC Sidecar view and
//  the Swift iTermBrowserManager stack.
//

import Foundation
import WebKit

// MARK: - Delegate

@available(macOS 11.0, *)
@objc protocol iTermSidecarBrowserAdapterDelegate: AnyObject {
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didUpdateURL url: String?)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didUpdateTitle title: String?)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didUpdateFavicon favicon: NSImage?)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didUpdateCanGoBack canGoBack: Bool,
                               canGoForward: Bool)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didStartNavigation: Bool)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               webView: WKWebView,
                               didFinishNavigation: Bool)
    func sidecarBrowserAdapter(_ adapter: iTermSidecarBrowserAdapter,
                               openNewTabForURL url: URL)
}

// MARK: - Adapter

@available(macOS 11.0, *)
@objc(iTermSidecarBrowserAdapter)
@MainActor
class iTermSidecarBrowserAdapter: NSObject {
    // The Aurelian browser DB user id. Shared with any residual main-view
    // browser code so bookmarks and history round-trip until retirement is
    // complete; after Phase B this stays as the canonical Sidecar id.
    private static let sharedUserID = UUID(uuidString: "AC0E9812-7F88-478B-B361-5526082EDDB3")!

    private let user: iTermBrowserUser
    private var managers: [ObjectIdentifier: iTermBrowserManager] = [:]
    private var pointerControllers: [ObjectIdentifier: PointerController] = [:]
    private var navigationStates: [ObjectIdentifier: iTermBrowserNavigationState] = [:]
    private var historyControllers: [ObjectIdentifier: iTermBrowserHistoryController] = [:]
    private var profileObservers: [ObjectIdentifier: iTermProfilePreferenceObserver] = [:]

    @objc weak var delegate: iTermSidecarBrowserAdapterDelegate?

    @objc override init() {
        self.user = .regular(id: Self.sharedUserID)
        super.init()
    }

    // MARK: Tab lifecycle

    @objc func createTabWebView() -> WKWebView? {
        guard let profileLocation = Self.defaultBrowserProfileLocation() else {
            return nil
        }
        let profileGuid = profileLocation.guid
        let profileModel = profileLocation.model
        let sessionGuid = UUID().uuidString
        let navigationState = iTermBrowserNavigationState()
        let historyController = iTermBrowserHistoryController(user: user,
                                                              sessionGuid: sessionGuid,
                                                              navigationState: navigationState)
        let profileObserver = iTermProfilePreferenceObserver(guid: profileGuid,
                                                             model: profileModel)
        let profileMutator = iTermProfilePreferenceMutator(model: profileModel,
                                                           guid: profileGuid)
        let pointerController = PointerController()

        let manager = iTermBrowserManager(user: user,
                                          configuration: nil,
                                          sessionGuid: sessionGuid,
                                          historyController: historyController,
                                          navigationState: navigationState,
                                          profileObserver: profileObserver,
                                          profileMutator: profileMutator,
                                          pointerController: pointerController)
        manager.delegate = self

        let webView: WKWebView = manager.webView
        let key = ObjectIdentifier(webView)
        managers[key] = manager
        pointerControllers[key] = pointerController
        navigationStates[key] = navigationState
        historyControllers[key] = historyController
        profileObservers[key] = profileObserver
        return webView
    }

    @objc func destroyTab(_ webView: WKWebView) {
        let key = ObjectIdentifier(webView)
        managers[key] = nil
        pointerControllers[key] = nil
        navigationStates[key] = nil
        historyControllers[key] = nil
        profileObservers[key] = nil
    }

    // MARK: Navigation

    @objc func loadURL(_ url: URL, in webView: WKWebView) {
        guard let manager = managers[ObjectIdentifier(webView)] else {
            webView.load(URLRequest(url: url))
            return
        }
        manager.loadURL(url.absoluteString)
    }

    @objc func loadBookmarksPage(in webView: WKWebView) {
        loadURL(iTermBrowserBookmarkViewHandler.bookmarksURL, in: webView)
    }

    @objc func loadHistoryPage(in webView: WKWebView) {
        loadURL(iTermBrowserHistoryViewHandler.historyURL, in: webView)
    }

    @objc func loadSettingsPage(in webView: WKWebView) {
        loadURL(iTermBrowserSettingsHandler.settingsURL, in: webView)
    }

    @objc func goBack(in webView: WKWebView) {
        webView.goBack()
    }

    @objc func goForward(in webView: WKWebView) {
        webView.goForward()
    }

    @objc func reload(in webView: WKWebView) {
        webView.reload()
    }

    // MARK: Bookmark actions (Add Bookmark menu)

    @objc func presentAddBookmarkEditor(for webView: WKWebView, host window: NSWindow?) {
        guard let manager = managers[ObjectIdentifier(webView)] else { return }
        let url = manager.webView.url?.absoluteString ?? ""
        let title = manager.webView.title ?? url
        guard !url.isEmpty else { return }
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else { return }
            if await database.getBookmark(url: url) != nil {
                _ = await database.removeBookmark(url: url)
                return
            }
            _ = await database.addBookmark(url: url, title: title)
        }
    }

    // MARK: - Bookmarks (ObjC-friendly async → completion block)

    /// Fetch all bookmarks. Completion is called on the main actor with an
    /// array of `{title: String, url: String}` dictionaries suitable for the
    /// Sidecar's synchronous favorites-bar UI code.
    @objc func fetchBookmarks(completion: @escaping ([[String: String]]) -> Void) {
        let user = self.user
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else {
                completion([])
                return
            }
            let bookmarks = await database.getAllBookmarks(sortBy: .dateAdded, offset: 0, limit: 200)
            let dicts = bookmarks.map { (b: BrowserBookmarks) -> [String: String] in
                ["title": b.title ?? b.url, "url": b.url]
            }
            completion(dicts)
        }
    }

    @objc(addBookmarkWithURL:title:completion:)
    func addBookmark(url: String, title: String, completion: @escaping (Bool) -> Void) {
        let user = self.user
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else {
                completion(false)
                return
            }
            let ok = await database.addBookmark(url: url, title: title)
            completion(ok)
        }
    }

    @objc(removeBookmarkWithURL:completion:)
    func removeBookmark(url: String, completion: @escaping (Bool) -> Void) {
        let user = self.user
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else {
                completion(false)
                return
            }
            let ok = await database.removeBookmark(url: url)
            completion(ok)
        }
    }

    /// Clear every bookmark for this user. Iterates and deletes; the
    /// database has no bulk API today.
    @objc func clearAllBookmarks(completion: @escaping () -> Void) {
        let user = self.user
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else {
                completion()
                return
            }
            let all = await database.getAllBookmarks(sortBy: .dateAdded, offset: 0, limit: 10_000)
            for bookmark in all {
                _ = await database.removeBookmark(url: bookmark.url)
            }
            completion()
        }
    }

    /// One-shot migration: read legacy NSUserDefaults favorites, insert into
    /// BrowserDatabase, then delete the NSUserDefaults key. Idempotent (uses
    /// dedup at the DB layer + presence check on the key).
    @objc func migrateLegacyFavoritesIfNeeded(completion: @escaping () -> Void) {
        let key = "iTermWorkspaceSidecarBrowserFavorites"
        let defaults = iTermUserDefaults.userDefaults()
        guard let legacy = defaults.array(forKey: key) as? [[String: Any]], !legacy.isEmpty else {
            defaults.removeObject(forKey: key)
            completion()
            return
        }
        let user = self.user
        Task { @MainActor in
            guard let database = await BrowserDatabase.instance(for: user) else {
                completion()
                return
            }
            for entry in legacy {
                guard let url = entry["url"] as? String, !url.isEmpty else { continue }
                let title = (entry["title"] as? String) ?? url
                if await database.getBookmark(url: url) == nil {
                    _ = await database.addBookmark(url: url, title: title)
                }
            }
            defaults.removeObject(forKey: key)
            completion()
        }
    }

    // MARK: - Helpers

    private struct ProfileLocation {
        let guid: String
        let model: ProfileModel
    }

    // Locate a browser profile AND the ProfileModel that actually owns it, so
    // downstream observers/mutators can round-trip against the right model. If
    // we mismatched (e.g. found the profile in sessionsInstance but built the
    // observer against sharedInstance), `bookmark(withGuid:)` returns nil and
    // the ObjC bridge crashes on nil-Profile ImpUnw.
    private static func defaultBrowserProfileLocation() -> ProfileLocation? {
        if let shared = ProfileModel.sharedInstance(),
           let profile = shared.defaultBrowserProfile(),
           let guid = profile[KEY_GUID as String] as? String {
            return ProfileLocation(guid: guid, model: shared)
        }
        if let sessions = ProfileModel.sessionsInstance(),
           let profile = sessions.defaultBrowserProfileCreatingIfNeeded(),
           let guid = profile[KEY_GUID as String] as? String {
            return ProfileLocation(guid: guid, model: sessions)
        }
        return nil
    }
}

// MARK: - iTermBrowserManagerDelegate (32 methods; most are no-ops for Sidecar)

@available(macOS 11.0, *)
extension iTermSidecarBrowserAdapter: iTermBrowserManagerDelegate {
    func browserManager(_ manager: iTermBrowserManager, didUpdateURL url: String?) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didUpdateURL: url)
    }

    func browserManager(_ manager: iTermBrowserManager, didUpdateTitle title: String?) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didUpdateTitle: title)
    }

    func browserManager(_ manager: iTermBrowserManager, didUpdateFavicon favicon: NSImage?) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didUpdateFavicon: favicon)
    }

    func browserManager(_ manager: iTermBrowserManager, didUpdateCanGoBack canGoBack: Bool) {
        delegate?.sidecarBrowserAdapter(self,
                                        webView: manager.webView,
                                        didUpdateCanGoBack: canGoBack,
                                        canGoForward: manager.webView.canGoForward)
    }

    func browserManager(_ manager: iTermBrowserManager, didUpdateCanGoForward canGoForward: Bool) {
        delegate?.sidecarBrowserAdapter(self,
                                        webView: manager.webView,
                                        didUpdateCanGoBack: manager.webView.canGoBack,
                                        canGoForward: canGoForward)
    }

    func browserManager(_ manager: iTermBrowserManager, didStartNavigation navigation: WKNavigation?) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didStartNavigation: true)
    }

    func browserManager(_ manager: iTermBrowserManager, didFinishNavigation navigation: WKNavigation?) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didFinishNavigation: true)
    }

    func browserManager(_ manager: iTermBrowserManager, didFailNavigation navigation: WKNavigation?, withError error: Error) {
        delegate?.sidecarBrowserAdapter(self, webView: manager.webView, didFinishNavigation: false)
    }

    func browserManager(_ manager: iTermBrowserManager, requestNewWindowForURL url: URL, configuration: WKWebViewConfiguration) -> iTermBrowserWebView? {
        // Route _blank / target=_new links into a new Sidecar tab. The Sidecar
        // creates the tab; return nil so WebKit's default open-in-current
        // stays disabled.
        delegate?.sidecarBrowserAdapter(self, openNewTabForURL: url)
        return nil
    }

    func browserManager(_ manager: iTermBrowserManager, openNewTabForURL url: URL) {
        delegate?.sidecarBrowserAdapter(self, openNewTabForURL: url)
    }

    func browserManager(_ manager: iTermBrowserManager, openNewSplitPaneForURL url: URL, vertical: Bool) {
        // Sidecar has no split panes; open in a new tab instead.
        delegate?.sidecarBrowserAdapter(self, openNewTabForURL: url)
    }

    func browserManager(_ manager: iTermBrowserManager, openPasswordManagerForHost host: String?, forUser: Bool, didSendUserName: (() -> ())?) {
        // Sidecar does not host the password manager UI.
    }

    func browserManagerDidRequestSavePageAs(_ manager: iTermBrowserManager) {
        // Not supported from Sidecar tabs.
    }

    func browserManagerDidRequestAddNamedMark(_ manager: iTermBrowserManager, atPoint point: NSPoint) {
        // Named marks are a terminal-native concept; ignored in Sidecar.
    }

    func browserManager(_ manager: iTermBrowserManager, didChangeReaderModeState isActive: Bool) {}
    func browserManager(_ manager: iTermBrowserManager, didChangeDistractionRemovalState isActive: Bool) {}
    func browserManagerDidReceiveNamedMarkUpdate(_ manager: iTermBrowserManager) {}

    func browserManagerSetMouseInfo(_ browserManager: iTermBrowserManager,
                                     pointInView: NSPoint,
                                     button: Int,
                                     count: Int,
                                     modifiers: NSEvent.ModifierFlags,
                                     sideEffects: iTermClickSideEffects,
                                     state: iTermMouseState) {}

    func browserManager(_ browserManager: iTermBrowserManager, doSmartSelectionAtPointInWindow point: NSPoint) async {}

    func browserManager(_ browserManager: iTermBrowserManager, didHoverURL url: String?, frame: NSRect) {}

    func browserManagerDidBecomeFirstResponder(_ browserManager: iTermBrowserManager) {}

    func browserManager(_ browserManager: iTermBrowserManager, didCopyString: String) {}

    func browserManagerSmartSelectionRules(_ browserManager: iTermBrowserManager) -> [SmartSelectRule] {
        return []
    }

    func browserManagerRunCommand(_ browserManager: iTermBrowserManager, command: String) {}

    func browserManagerScope(_ browserManager: iTermBrowserManager) -> (iTermVariableScope, iTermObject)? {
        return nil
    }

    func browserManagerShouldInterpolateSmartSelectionParameters(_ browserManager: iTermBrowserManager) -> Bool {
        return false
    }

    func browserManager(_ browserManager: iTermBrowserManager, openFile file: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: file))
    }

    func browserManager(_ browserManager: iTermBrowserManager, performSplitPaneAction action: iTermBrowserSplitPaneAction) {}

    func browserManagerCurrentTabHasMultipleSessions(_ browserManager: iTermBrowserManager) -> Bool {
        return false
    }

    func browserManagerBroadcastWebViews(_ browserManager: iTermBrowserManager) -> [iTermBrowserWebView] {
        return []
    }

    func browserManager<T>(_ browserManager: iTermBrowserManager, announce: BrowserAnnouncement<T>) async -> T? {
        return nil
    }

    func browserManager(_ browserManager: iTermBrowserManager, handleKeyDown event: NSEvent) -> Bool {
        return false
    }
}

// MARK: - iTermBrowserFindManagerDelegate (inherited)

@available(macOS 11.0, *)
extension iTermSidecarBrowserAdapter {
    nonisolated func browserFindManager(_ manager: iTermBrowserFindManager,
                                         didUpdateResult result: iTermBrowserFindResultBundle) {
        // Sidecar does not present a find bar today.
    }
}

// MARK: - iTermBrowserTriggerHandlerDelegate (inherited)

@available(macOS 11.0, *)
extension iTermSidecarBrowserAdapter {
    func triggerHandlerScope(_ sender: iTermBrowserTriggerHandler) -> iTermVariableScope? {
        return nil
    }

    func triggerHandlerObject(_ sender: iTermBrowserTriggerHandler) -> iTermObject? {
        return nil
    }
}

// MARK: - BrowserTriggerDelegate (inherited via TriggerHandlerDelegate; Sidecar
// does not honor triggers today, so every action is a no-op.)

@available(macOS 11.0, *)
extension iTermSidecarBrowserAdapter {
    func browserTriggerEnterReaderMode() async {}
    func browserTriggerHighlightText(matchID: String, textColor: String?, backgroundColor: String?) {}
    func browserTriggerMakeHyperlink(matchID: String, url: String) {}
    func browserTriggerInject(_ script: String) {}
    func browserTriggerEnterWorkgroup(uniqueIdentifier: String) {}
    func browserTriggerExitWorkgroup() {}
}
