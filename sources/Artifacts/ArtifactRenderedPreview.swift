// Trusted, bundled renderers only. Imported document text never becomes script or a file base URL.
import AppKit
import WebKit

final class ArtifactRenderedPreview: NSView, WKNavigationDelegate {
    struct Palette: Codable, Equatable {
        let background: String
        let foreground: String
        let secondary: String
        let scale: Double
    }
    private struct Request: Encodable { let source: String; let format: String; let palette: Palette }
    let webView: WKWebView
    private let status = NSTextField(wrappingLabelWithString: "Loading readable preview…")
    private let entryURL: URL?
    private var loaded = false
    private var pending: Request?
    private var palette: Palette?
    private var sequence = 0
    var onFinished: ((Bool) -> Void)?

    override convenience init(frame: NSRect) {
        self.init(frame: frame, resources: Bundle.main.url(forResource: "ArtifactPreview", withExtension: nil))
    }
    init(frame: NSRect, resources: URL?) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController = WKUserContentController() // Deliberately no native message handlers.
        webView = WKWebView(frame: .zero, configuration: config)
        entryURL = resources?.appendingPathComponent("preview.html")
        super.init(frame: frame)
        addSubview(webView); addSubview(status)
        webView.navigationDelegate = self
        webView.setAccessibilityLabel("Read-only rendered artifact")
        webView.allowsBackForwardNavigationGestures = false
        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabelColor
        status.setAccessibilityLabel("Preview status")
        webView.isHidden = true
        // Fail closed: no entry page is loaded until the network block rule is installed.
        // Block network schemes, while retaining file: access limited to the trusted asset directory.
        let networkRules = "[{\"trigger\":{\"url-filter\":\"^https?://\"},\"action\":{\"type\":\"block\"}},{\"trigger\":{\"url-filter\":\"^wss?://\"},\"action\":{\"type\":\"block\"}},{\"trigger\":{\"url-filter\":\"^ftp://\"},\"action\":{\"type\":\"block\"}}]"
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "2041.ArtifactPreview.NetworkBlock.v1", encodedContentRuleList: networkRules) { [weak self] list, error in
            guard let self else { return }
            guard error == nil, let list, let entry = self.entryURL, entry.isFileURL,
                  FileManager.default.fileExists(atPath: entry.path) else { self.fail(); return }
            self.webView.configuration.userContentController.add(list)
            self.webView.loadFileURL(entry, allowingReadAccessTo: entry.deletingLastPathComponent())
        }
    }
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        webView.frame = bounds
        status.frame = NSRect(x: 16, y: max(0, bounds.midY-40), width: max(0, bounds.width-32), height: 80)
    }
    func render(source: String, format: String, palette: Palette) {
        sequence += 1
        let token = sequence
        self.palette = palette
        pending = Request(source: source, format: format, palette: palette)
        status.stringValue = "Loading readable preview…"; status.isHidden = false
        if loaded { deliver() }
        DispatchQueue.main.asyncAfter(deadline: .now()+10) { [weak self] in
            guard let self, self.sequence == token, !self.status.isHidden else { return }
            self.sequence += 1; self.pending = nil; self.webView.stopLoading(); self.fail()
        }
    }
    func updatePalette(_ next: Palette) {
        guard palette != next else { return }
        palette = next
        if let request = pending { pending = Request(source: request.source, format: request.format, palette: next) }
        guard loaded, let data = try? JSONEncoder().encode(next), let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.ArtifactsPreview.theme(\(json));", completionHandler: nil)
    }
    private func deliver() {
        guard let pending, let data = try? JSONEncoder().encode(pending), let json = String(data: data, encoding: .utf8) else { fail(); return }
        self.pending = nil
        let token = sequence
        webView.evaluateJavaScript("window.ArtifactsPreview.render(\(json));") { [weak self] result, error in
            guard let self, token == self.sequence else { return }
            guard error == nil, let value = result as? String, value == "ready" || value == "unavailable" else { self.fail(); return }
            self.status.isHidden = true; self.webView.isHidden = false
            self.onFinished?(value == "ready")
        }
    }
    private func fail() {
        sequence += 1
        pending = nil; loaded = false
        status.stringValue = "Readable preview is unavailable. Use Source; the stored document is unchanged."
        status.isHidden = false; webView.isHidden = true
        onFinished?(false)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.standardizedFileURL == entryURL?.standardizedFileURL else { fail(); return }
        loaded = true
        if pending != nil { deliver() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail() }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let initial = !loaded && action.targetFrame?.isMainFrame == true && action.request.url?.standardizedFileURL == entryURL?.standardizedFileURL
        decisionHandler(initial ? .allow : .cancel)
    }
}
