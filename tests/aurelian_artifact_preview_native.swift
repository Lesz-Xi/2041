// Real offscreen WKWebView fixture. Not a running-2041, pointer, or oldest-OS acceptance test.
import AppKit
import WebKit

@main
struct ArtifactPreviewTests {
    static var failures = 0
    static func check(_ condition: Bool, _ name: String) { print("\(condition ? "ok" : "FAIL") - \(name)"); if !condition { failures += 1 } }
    static func pump(_ condition: () -> Bool, seconds: TimeInterval = 15) {
        let until = Date().addingTimeInterval(seconds)
        while !condition() && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    static func js(_ expression: String, in view: WKWebView) -> String? {
        var finished = false
        var output: String?
        view.evaluateJavaScript(expression) { value, _ in output = value as? String; finished = true }
        pump { finished }; return output
    }
    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let window = NSWindow(contentRect: NSRect(x: 0,y: 0,width: 528,height: 730), styleMask: [.borderless], backing: .buffered, defer: false)
        let reader = ArtifactRenderedPreview(frame: NSRect(x:0,y:0,width:528,height:730))
        window.contentView = reader
        reader.layoutSubtreeIfNeeded()
        func capture(_ name: String) {
            guard let directory = CommandLine.arguments.dropFirst().first else { return }
            reader.layoutSubtreeIfNeeded()
            var complete = false
            reader.webView.takeSnapshot(with: nil) { image, error in
                defer { complete = true }
                guard error == nil, let image, let data = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data:data), let png = bitmap.representation(using:.png,properties:[:]) else { check(false,"rendered snapshot exists"); return }
                do { try png.write(to: URL(fileURLWithPath:directory).appendingPathComponent(name+".png")) }
                catch { check(false,"rendered snapshot written") }
            }
            pump { complete }
        }
        let palette = ArtifactRenderedPreview.Palette(background: "#f6f6f4", foreground: "#20201e", secondary: "#676760", scale: 1)
        var finished = false
        var succeeded = false
        reader.onFinished = { value in succeeded = value; finished = true }
        let source = "# Offline document\n\n<!-- impeccable:product-schema 1 -->\n\nBefore <!-- private inline marker --> after.\n<!-- machine-metadata\n# Internal heading\n-->\nContinued prose.\n\n- First\n- Second\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n$E=mc^2$\n\n```tex\n$x$\n```\n\n<script>window.artifactInjected=true</script>\n\n![remote](https://example.invalid/image.png)"
        reader.render(source: source, format: "markdown", palette: palette)
        pump { finished }
        check(finished && succeeded,"bundled Markdown and math load in real WebKit without a server")
        guard finished && succeeded else { exit(1) }
        var fontsReady = false
        pump({ fontsReady = js("String(document.fonts.check('16px KaTeX_Main'))",in:reader.webView) == "true"; return fontsReady },seconds:5)
        check(fontsReady,"bundled math fonts are available without a CDN")
        capture("markdown-light")
        check(js("String(document.querySelectorAll('h1,ul,table,.katex,pre').length)",in:reader.webView) == "5","real WebKit contains heading, list, table, math and code structure")
        check(js("String(window.artifactInjected)",in:reader.webView) == "undefined","document-provided script is not executed")
        check(js("String(!document.getElementById('document').textContent.includes('impeccable:') && !document.getElementById('document').textContent.includes('private inline marker') && document.getElementById('document').textContent.includes('Before  after.'))",in:reader.webView) == "true", "real WebKit hides metadata comments while preserving surrounding prose")
        check(js("String(document.querySelectorAll('img,iframe,a').length)",in:reader.webView) == "0","document links, images and frames do not acquire active capabilities")
        // data: would succeed without CSP, so this cannot pass merely because DNS/network failed.
        _ = js("window.artifactFetch='pending';document.addEventListener('securitypolicyviolation',function(e){if(e.violatedDirective==='connect-src'){window.artifactFetch='csp-blocked'}});fetch('data:text/plain,probe').then(function(){window.artifactFetch='allowed'},function(){});'started'",in:reader.webView)
        var network = "pending"
        pump({ network = js("window.artifactFetch",in:reader.webView) ?? "pending"; return network != "pending" },seconds:5)
        check(network == "csp-blocked","actual renderer enforces connect-src none, independently of network availability")
        _ = js("window.artifactFile='pending';fetch('file:///etc/passwd').then(function(){window.artifactFile='allowed'},function(){window.artifactFile='blocked'});'started'",in:reader.webView)
        var file = "pending"
        pump({ file = js("window.artifactFile",in:reader.webView) ?? "pending"; return file != "pending" },seconds:5)
        check(file == "blocked","renderer cannot fetch an arbitrary local file")
        reader.updatePalette(.init(background:"#20201e",foreground:"#f0efe8",secondary:"#b9b9ad",scale:1.25))
        check(js("getComputedStyle(document.documentElement).fontSize",in:reader.webView) == "16.25px","theme and zoom update without reloading source")
        capture("markdown-dark")
        finished = false
        reader.render(source:"\\documentclass{article}\n\\begin{document}Hello\\end{document}",format:"tex",palette:palette)
        pump { finished }
        check(finished && !succeeded && (js("document.getElementById('document').textContent",in:reader.webView)?.contains("full LaTeX document") == true),"full LaTeX produces an honest unavailable message, not a compiler invocation")
        finished = false
        reader.render(source:"\\frac{a}{b}",format:"tex",palette:palette);pump { finished }
        check(finished && succeeded && js("String(document.querySelectorAll('.katex').length)",in:reader.webView) == "1","standalone TeX math renders independently of full documents")
        capture("tex-math")
        print("\(failures) rendered-preview failures")
        exit(failures == 0 ? 0 : 1)
    }
}
