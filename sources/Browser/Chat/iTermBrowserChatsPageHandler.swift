//
//  iTermBrowserChatsPageHandler.swift
//  iTerm2
//
//  A window's chats in one page (one page per window,
//  docs/plans/2026-12-16-sumi-electron.md §7, stage 3): served as
//  iterm2-about:chats?window=…, it mounts each chat into the page's shell and
//  routes every message to the chat it names. Each chat keeps its own
//  iTermBrowserChatPageHandler, which still checks its own id and secret.
//

import WebKit

@MainActor
final class iTermBrowserChatsPageHandler: NSObject, iTermBrowserPageHandler {
    let urlString: String
    let windowID: String
    private let secret: String
    private let nonce: String
    private var chats: [String: iTermBrowserChatPageHandler] = [:]
    /// Chats asked for before the shell said it was ready, in order.
    private var waiting: [String] = []
    private var shown: String?
    private weak var webView: iTermBrowserWebView?

    /// The page of each window, while it is open.
    private static var pages: [String: WeakBox] = [:]
    private final class WeakBox {
        weak var page: iTermBrowserChatsPageHandler?
        init(_ page: iTermBrowserChatsPageHandler) { self.page = page }
    }

    static func page(forWindowID id: String) -> iTermBrowserChatsPageHandler? {
        pages[id]?.page
    }

    init?(urlString: String) {
        guard let windowID = iTermSumiPages.chatsWindowID(fromURLString: urlString),
              let secret = String.makeSecureHexString(),
              let nonce = String.makeSecureHexString() else {
            return nil
        }
        self.urlString = urlString
        self.windowID = windowID
        self.secret = secret
        self.nonce = nonce
        super.init()
        Self.pages[windowID] = WeakBox(self)
    }

    var isReady: Bool {
        webView != nil
    }

    // MARK: - iTermBrowserPageHandler

    func start(urlSchemeTask: WKURLSchemeTask, url: URL) {
        let html = iTermBrowserTemplateLoader.loadTemplate(
            named: "chats",
            type: "html",
            substitutions: ["NONCE": nonce,
                            "HANDLER": Self.scriptLiteral(urlString),
                            "SECRET": Self.scriptLiteral(secret),
                            "NEWSREADER": iTermBrowserChatPageHandler.newsreader])
        let data = Data(html.utf8)
        let response = URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8")
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func injectJavaScript(into webView: iTermBrowserWebView) {
        // Everything is inlined by the template.
    }

    /// The page is going: every chat in it lets go of its conversation.
    func resetState() {
        chats.values.forEach { $0.resetState() }
        webView = nil
    }

    // MARK: - Chats

    /// Mounts a chat in the page, hidden; it says it is ready itself.
    func mount(chatID: String) {
        guard chats[chatID] == nil,
              let chatURL = iTermSumiPages.chatURLString(forID: chatID),
              let handler = iTermBrowserChatPageHandler(urlString: chatURL) else {
            return
        }
        chats[chatID] = handler
        if isReady {
            sendMount(handler)
        } else {
            waiting.append(chatID)
        }
    }

    func show(chatID: String) {
        guard chats[chatID] != nil else {
            return
        }
        shown = chatID
        if isReady {
            shell("show", [chatID])
        }
    }

    func unmount(chatID: String) {
        guard let handler = chats.removeValue(forKey: chatID) else {
            return
        }
        handler.resetState()
        waiting.removeAll { $0 == chatID }
        if shown == chatID {
            shown = nil
        }
        if isReady {
            shell("unmount", [chatID])
        }
    }

    var mountedChatIDs: [String] {
        Array(chats.keys)
    }

    // MARK: - Messages from the page

    func handleMessage(_ message: [String: Any], webView: iTermBrowserWebView) {
        if message["action"] as? String == "shell.ready" {
            guard message["sessionSecret"] as? String == secret else {
                DLog("Chats page: shell.ready without the page's secret")
                return
            }
            self.webView = webView
            let pending = waiting
            waiting = []
            for id in pending {
                if let handler = chats[id] {
                    sendMount(handler)
                }
            }
            if let shown {
                shell("show", [shown])
            }
            return
        }
        // Every other message is a chat's: it goes to the chat it names, whose
        // handler checks that chat's id and secret before acting.
        guard let chatID = message["chat"] as? String, let handler = chats[chatID] else {
            DLog("Chats page: a message for no chat mounted here")
            return
        }
        handler.handleMessage(message, webView: webView)
    }

    // MARK: - Talking to the shell

    private func sendMount(_ handler: iTermBrowserChatPageHandler) {
        iTermSumiTiming.mark("chat.page", detail: handler.chatID + " shell")
        shell("mount", [handler.chatID, urlString, handler.secret])
    }

    private func shell(_ function: String, _ arguments: [String]) {
        guard let webView,
              let data = try? JSONSerialization.data(withJSONObject: arguments),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let script = "window.SumiShell && window.SumiShell.\(function)(...\(json)); return true;"
        webView.safelyEvaluateJavaScript(iife(script), contentWorld: .page, completionHandler: nil)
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
