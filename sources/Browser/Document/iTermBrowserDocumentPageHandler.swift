//
//  iTermBrowserDocumentPageHandler.swift
//  iTerm2
//
//  Serves a Document tab (iterm2-about:document?path=…) and keeps it current
//  (docs/plans/2026-12-15-chat-mode.md, Phase 1). The page is document.html
//  with everything inlined; the file's text goes to it as data, never as
//  markup, and is sent again whenever the file changes on disk.
//
//  The page can only ask for things: its text again, the path or a code
//  block copied, the file opened in the user's editor, a link followed, or
//  its local images. Each request carries the secret written into the page;
//  links are checked here, so a document can open web pages in the browser
//  and other Markdown files as documents, and reveal (never run) anything else.
//

import AppKit
import WebKit

@available(macOS 11.0, *)
@MainActor
protocol iTermBrowserDocumentPageHandlerDelegate: AnyObject {
    /// Show another Sumi page in the same tab.
    func documentPageHandler(_ handler: iTermBrowserDocumentPageHandler, navigateTo urlString: String)
}

@available(macOS 11.0, *)
@MainActor
final class iTermBrowserDocumentPageHandler: NSObject, iTermBrowserPageHandler {
    /// Larger files aren't drawn; the page offers the editor instead.
    static let maximumDocumentBytes = 5 * 1024 * 1024
    private static let maximumImageBytes = 8 * 1024 * 1024
    private static let maximumImagesBytes = 32 * 1024 * 1024
    private static let maximumImages = 64
    private static let maximumCopyBytes = 1024 * 1024
    private static let imageTypes = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
                                     "gif": "image/gif", "webp": "image/webp", "svg": "image/svg+xml"]

    let urlString: String
    let path: String
    weak var delegate: iTermBrowserDocumentPageHandlerDelegate?
    private let secret: String
    private let nonce: String
    private weak var webView: iTermBrowserWebView?
    private var watcher: iTermDocumentFileWatcher?

    init?(urlString: String) {
        guard let path = iTermSumiPages.documentPath(fromURLString: urlString),
              let secret = String.makeSecureHexString(),
              let nonce = String.makeSecureHexString() else {
            return nil
        }
        self.urlString = urlString
        self.path = path
        self.secret = secret
        self.nonce = nonce
        super.init()
    }

    // MARK: - iTermBrowserPageHandler

    func start(urlSchemeTask: WKURLSchemeTask, url: URL) {
        let html = iTermBrowserTemplateLoader.loadTemplate(
            named: "document",
            type: "html",
            substitutions: ["NONCE": nonce,
                            "HANDLER": Self.scriptLiteral(urlString),
                            "SECRET": Self.scriptLiteral(secret)])
        let data = Data(html.utf8)
        let response = URLResponse(url: url,
                                   mimeType: "text/html",
                                   expectedContentLength: data.count,
                                   textEncodingName: "utf-8")
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func injectJavaScript(into webView: iTermBrowserWebView) {
        // Everything is inlined by the template.
    }

    func resetState() {
        watcher = nil
    }

    // MARK: - Messages from the page

    func handleMessage(_ message: [String: Any], webView: iTermBrowserWebView) {
        guard let action = message["action"] as? String,
              let sessionSecret = message["sessionSecret"] as? String,
              sessionSecret == secret else {
            DLog("Document page: message without the page's secret")
            return
        }
        switch action {
        case "ready":
            self.webView = webView
            sendDocument()
            startWatching()
        case "copyPath":
            copyToPasteboard(path)
            call("copied", argument: "path")
        case "copyText":
            if let text = message["text"] as? String, text.utf8.count <= Self.maximumCopyBytes {
                copyToPasteboard(text)
                call("copied", argument: "text")
            }
        case "openInEditor":
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case "ask":
            // The window that shows this document chooses the chat (PseudoTerminal).
            (webView.window?.windowController as? PseudoTerminal)?.askAboutDocument(atPath: path)
        case "openLink":
            if let href = message["href"] as? String {
                openLink(href)
            }
        case "images":
            if let sources = message["sources"] as? [String] {
                call("images", argument: imageDataURLs(for: sources))
            }
        default:
            DLog("Document page: unknown action \(action)")
        }
    }

    // MARK: - The file

    private var directory: String {
        (path as NSString).deletingLastPathComponent
    }

    private func payload() -> [String: Any] {
        var result: [String: Any] = ["path": path,
                                     "name": (path as NSString).lastPathComponent,
                                     "markdown": iTermSumiPages.isMarkdownPath(path)]
        let manager = FileManager.default
        guard manager.fileExists(atPath: path) else {
            result["state"] = "missing"
            return result
        }
        let size = ((try? manager.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.intValue ?? 0
        result["size"] = size
        if size > Self.maximumDocumentBytes {
            result["state"] = "tooLarge"
            return result
        }
        guard let data = manager.contents(atPath: path) else {
            result["state"] = "unreadable"
            return result
        }
        guard let text = String(data: data, encoding: .utf8) else {
            result["state"] = "binary"
            return result
        }
        result["state"] = "ok"
        result["text"] = text
        return result
    }

    private func sendDocument() {
        call("load", argument: payload())
    }

    private func startWatching() {
        let watcher = iTermDocumentFileWatcher(path: path) { [weak self] in
            Task { @MainActor in
                self?.sendDocument()
            }
        }
        self.watcher = watcher
        watcher.start()
    }

    // MARK: - Links and images

    /// A link's target as a file on this Mac: a file: URL, an absolute path,
    /// or a path relative to the document. Query and fragment are dropped.
    private func localPath(for reference: String) -> String? {
        var raw = reference
        if let url = URL(string: reference), url.scheme?.lowercased() == "file" {
            raw = url.path
        } else {
            if let cut = raw.firstIndex(where: { $0 == "#" || $0 == "?" }) {
                raw = String(raw[..<cut])
            }
            raw = raw.removingPercentEncoding ?? raw
        }
        guard !raw.isEmpty, !raw.contains("\0") else {
            return nil
        }
        let absolute = raw.hasPrefix("/") ? raw : (directory as NSString).appendingPathComponent(raw)
        return (absolute as NSString).standardizingPath
    }

    private func openLink(_ href: String) {
        guard href.count <= 4096 else {
            return
        }
        if let url = URL(string: href), let scheme = url.scheme?.lowercased() {
            switch scheme {
            case "http", "https", "mailto":
                NSWorkspace.shared.open(url)
                return
            case "file":
                break
            default:
                DLog("Document page: refusing a link with scheme \(scheme)")
                return
            }
        }
        guard let target = localPath(for: href),
              FileManager.default.fileExists(atPath: target) else {
            return
        }
        if iTermSumiPages.isMarkdownPath(target),
           let page = iTermSumiPages.documentURLString(forPath: target) {
            delegate?.documentPageHandler(self, navigateTo: page)
            return
        }
        // Anything else is shown in Finder, never opened: a link in a
        // document mustn't be able to run a script or an app.
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target)])
    }

    private func imageDataURLs(for sources: [String]) -> [String: String] {
        var result: [String: String] = [:]
        var total = 0
        for source in sources.prefix(Self.maximumImages) {
            guard let target = localPath(for: source),
                  let mime = Self.imageTypes[(target as NSString).pathExtension.lowercased()],
                  let size = ((try? FileManager.default.attributesOfItem(atPath: target))?[.size] as? NSNumber)?.intValue,
                  size <= Self.maximumImageBytes,
                  total + size <= Self.maximumImagesBytes,
                  let data = FileManager.default.contents(atPath: target) else {
                continue
            }
            total += data.count
            result[source] = "data:\(mime);base64,\(data.base64EncodedString())"
        }
        return result
    }

    // MARK: - Talking to the page

    private func call(_ function: String, argument: Any) {
        guard let webView,
              let data = try? JSONSerialization.data(withJSONObject: argument, options: [.fragmentsAllowed]),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let script = "window.SumiDocument && window.SumiDocument.\(function)(\(json)); return true;"
        webView.safelyEvaluateJavaScript(iife(script), contentWorld: .page, completionHandler: nil)
    }

    private func copyToPasteboard(_ string: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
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

/// Watches one file and calls back, debounced, when it changes. Editors often
/// save by replacing the file, so after a delete or rename it waits for the
/// path to come back and watches the new file. Stops when released.
final class iTermDocumentFileWatcher {
    private let path: String
    private let changed: () -> Void
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var rewatchAttempts = 0

    init(path: String, changed: @escaping () -> Void) {
        self.path = path
        self.changed = changed
    }

    deinit {
        pending?.cancel()
        source?.cancel()
    }

    func start() {
        source?.cancel()
        source = nil
        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else {
            rewatchLater()
            return
        }
        rewatchAttempts = 0
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                               eventMask: [.write, .extend, .delete, .rename, .attrib],
                                                               queue: .main)
        source.setEventHandler { [weak self] in
            guard let self, let source = self.source else {
                return
            }
            let events = source.data
            self.notifySoon()
            if events.contains(.delete) || events.contains(.rename) {
                source.cancel()
                self.source = nil
                self.rewatchLater()
            }
        }
        source.setCancelHandler {
            close(descriptor)
        }
        self.source = source
        source.resume()
    }

    private func notifySoon() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.changed()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func rewatchLater() {
        guard rewatchAttempts < 20 else {
            return
        }
        rewatchAttempts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.source == nil else {
                return
            }
            if FileManager.default.fileExists(atPath: self.path) {
                self.start()
                self.notifySoon()
            } else {
                self.rewatchLater()
            }
        }
    }
}
