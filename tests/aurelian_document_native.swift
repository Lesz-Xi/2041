// Run from the repo root:
// xcrun swiftc -swift-version 5 -parse-as-library \
//   sources/Browser/Document/iTermSumiPages.swift \
//   tests/aurelian_document_native.swift -o /tmp/aurelian-document-test \
//   && /tmp/aurelian-document-test
//
// A Document tab's address (plan 2026-12-15-chat-mode, Phase 1): the path a
// page shows travels inside iterm2-about:document?path=…, so it must come back
// out exactly as it went in, whatever a file name holds, and nothing that
// isn't a page this app made may be taken for one. The address is also what
// lets a page past the browser plugin's gate, so a near miss must fail.
import Foundation

@main
struct DocumentAddressTest {
    static var failures = 0
    static var passes = 0

    static func check(_ condition: @autoclosure () -> Bool, _ label: String, line: Int = #line) {
        if condition() {
            passes += 1
        } else {
            failures += 1
            print("FAIL \(label) (line \(line))")
        }
    }

    static func main() {
        // Round trips, including the characters that could change a query.
        let paths = [
            "/Users/lesz/Developer/Aurelian_v2/docs/plans/2026-12-15-chat-mode.md",
            "/tmp/a b/notes.md",
            "/tmp/q&a=1+2.md",
            "/tmp/#hash?.md",
            "/tmp/100%.md",
            "/tmp/墨/ノート.md",
            "/tmp/line\nbreak.md",
            "/tmp/'quote\".md",
            "/tmp/</script>.md",
        ]
        for path in paths {
            let url = iTermSumiPages.documentURLString(forPath: path)
            check(url != nil, "an address for \(path.debugDescription)")
            if let url {
                check(url.hasPrefix("iterm2-about:document?path=/"), "the address is a document page")
                check(!url.dropFirst("iterm2-about:document?path=".count).contains { "&#? <>\"'\n".contains($0) },
                      "nothing in \(path.debugDescription) is left raw in the query")
                check(iTermSumiPages.documentPath(fromURLString: url) == path, "\(path.debugDescription) comes back exactly")
                check(iTermSumiPages.isSumiPageURLString(url), "\(path.debugDescription) is a Sumi page")
            }
        }

        // A fragment (an in-page anchor) doesn't change the file.
        let plan = iTermSumiPages.documentURLString(forPath: "/tmp/plan.md")!
        check(iTermSumiPages.documentPath(fromURLString: plan + "#phases") == "/tmp/plan.md", "a fragment is ignored")

        // Paths a document can't show.
        for bad in ["", "/", "relative.md", "./x.md", "/tmp/../etc/x.md", "/tmp/./x.md", "/tmp/a\0b.md"] {
            check(iTermSumiPages.documentURLString(forPath: bad) == nil, "no address for \(bad.debugDescription)")
        }

        // Addresses that aren't exactly a document page this class makes.
        let near = [
            nil,
            "",
            "iterm2-about:document",
            "iterm2-about:document?path=",
            "iterm2-about:document?path=relative.md",
            "iterm2-about:document?path=/tmp/x.md&other=1",
            "iterm2-about:document?path=/tmp/%2E%2E/etc/x.md",
            "iterm2-about:document?path=/tmp/a%00b.md",
            "iterm2-about:documents?path=/tmp/x.md",
            "iterm2-about:welcome",
            "https://example.com/?iterm2-about:document?path=/tmp/x.md",
            "ITERM2-ABOUT:document?path=/tmp/x.md",
            "file:///tmp/x.md",
        ]
        for url in near {
            check(iTermSumiPages.documentPath(fromURLString: url) == nil, "\(String(describing: url)) isn't a document page")
            check(!iTermSumiPages.isSumiPageURLString(url), "\(String(describing: url)) doesn't pass as a Sumi page")
        }

        // Which files the file tree opens as documents.
        for yes in ["/a/README.md", "/a/b.MD", "/a/c.markdown", "/a/d.mdown", "/a/e.mkd", "/a/f.mkdn"] {
            check(iTermSumiPages.isMarkdownPath(yes), "\(yes) opens as a document")
        }
        for no in ["/a/b.txt", "/a/md", "/a/b.md.swp", "/a/b.mdx", "/a/b"] {
            check(!iTermSumiPages.isMarkdownPath(no), "\(no) stays in the sidecar")
        }

        print("\(passes) passed, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
