// Document tabs and one Markdown renderer (plan 2026-12-15-chat-mode, Phase 1):
// the renderer, the page's bounds, and how a Markdown file reaches a tab.
// Run: node --test tests/aurelian_document_test.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const exists = (path) => existsSync(new URL(`../${path}`, import.meta.url));

function renderer() {
  const context = vm.createContext({});
  vm.runInContext(read("sources/Browser/Shared/markdown-it.min.js"), context, { filename: "markdown-it.min.js" });
  vm.runInContext(`${read("sources/Browser/Shared/sumi-markdown.js")}\nthis.SumiMarkdown = SumiMarkdown;`, context, {
    filename: "sumi-markdown.js",
  });
  return context.SumiMarkdown;
}

/** The body of one Objective-C method, from its signature to the next method. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const next = source.indexOf("\n- (", start + signature.length);
  return source.slice(start, next === -1 ? undefined : next);
}

/** The body of one Swift function, from its signature to the next at the same indent. */
function swiftFunction(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const next = source.indexOf("\n    func ", start + signature.length);
  return source.slice(start, next === -1 ? undefined : next);
}

// ── The renderer ──────────────────────────────────────────────────────────

test("tables, links and lists render, as this plan needs", () => {
  const plan = read("docs/plans/2026-12-15-chat-mode.md");
  const { html } = renderer().render(plan);
  const tables = (plan.match(/^\| ?:?-{3}/gm) ?? []).length;
  assert.ok(tables >= 6, "the plan has its tables");
  assert.equal((html.match(/<table>/g) ?? []).length, tables, "every table renders");
  assert.match(html, /<div class="table-wrap"><table>/, "tables scroll sideways inside a wrapper");
  assert.match(html, /<a href="https:\/\/www\.heil-xi\.dev\/\?view=canvas&amp;file=sumi">/, "links");
  assert.match(html, /<ol>\n<li>/, "numbered lists");
  assert.match(html, /<li>[^]*?<ul>/, "nested lists");
  assert.match(html, /<h2 id="1-the-decision">1\. The decision<\/h2>/, "headings carry ids for in-page links");
});

test("raw HTML is shown as text, never run", () => {
  const { html } = renderer().render(
    '<script>alert(1)</script>\n\n<img src=x onerror="alert(2)">\n\nok <b>bold</b> <iframe src="https://e.com"></iframe>',
  );
  assert.doesNotMatch(html, /<script|<img|<iframe|<b>/);
  assert.match(html, /&lt;script&gt;alert\(1\)&lt;\/script&gt;/);
});

test("only safe links become links", () => {
  const { html } = renderer().render(
    "[web](https://e.com) [mail](mailto:a@b.c) [doc](notes/next.md#part) [js](javascript:alert(1)) " +
      "[vb](vbscript:x) [data](data:text/html,<b>x</b>) <https://auto.link>",
  );
  assert.match(html, /<a href="https:\/\/e\.com">web<\/a>/);
  assert.match(html, /<a href="mailto:a@b\.c">mail<\/a>/);
  assert.match(html, /<a href="notes\/next\.md#part">doc<\/a>/);
  assert.match(html, /<a href="https:\/\/auto\.link">/);
  assert.doesNotMatch(html, /href="(javascript|vbscript|data):/i);
});

test("task lists, code and duplicate headings", () => {
  const { html } = renderer().render(
    "# Same\n\n# Same\n\n- [ ] open\n- [x] done\n- [X] done too\n- plain\n\n```swift\nlet a = 1 < 2\n```\n\n    indented <code>\n",
  );
  assert.match(html, /<h1 id="same">Same<\/h1>\n<h1 id="same-2">Same<\/h1>/);
  assert.match(html, /<li class="task"><span class="task-box" data-checked="false"[^>]*><\/span>open<\/li>/);
  assert.equal((html.match(/data-checked="true"/g) ?? []).length, 2);
  assert.match(html, /<li>plain<\/li>/, "an ordinary item is left alone");
  assert.match(html, /<div class="code"><div class="code-lang">swift<\/div><pre><code>let a = 1 &lt; 2\n<\/code><\/pre><\/div>/);
  assert.match(html, /<div class="code"><pre><code>indented &lt;code&gt;\n<\/code><\/pre><\/div>/);
});

test("images: nothing is fetched; local ones are listed for the host", () => {
  const { html, images } = renderer().render(
    "![shot](images/a.png) ![again](images/a.png) ![web](https://e.com/x.png) ![proto](//e.com/y.png) " +
      "![inline](data:image/png;base64,AAAA) ![file](file:///etc/passwd) ![svgdata](data:image/svg+xml;base64,AA)",
  );
  assert.deepEqual([...images], ["images/a.png"], "local images, once each");
  assert.match(html, /<img class="local" data-src="images\/a\.png" alt="shot">/);
  assert.doesNotMatch(html, /<img[^>]* src="https?:|<img[^>]* src="\/\//, "remote images aren't loaded");
  assert.match(html, /<a class="image-link" href="https:\/\/e\.com\/x\.png">web<\/a>/);
  assert.match(html, /<img src="data:image\/png;base64,AAAA" alt="inline">/);
  assert.doesNotMatch(html, /(src|href)="(file:|data:image\/svg)/, "other schemes leave only their text");
});

// ── The page ──────────────────────────────────────────────────────────────

test("the page fetches nothing and runs only its own scripts", () => {
  const html = read("sources/Browser/Document/document.html");
  const csp = html.match(/Content-Security-Policy"\s+content="([^"]+)"/)?.[1] ?? "";
  assert.match(csp, /default-src 'none'/);
  assert.match(csp, /script-src 'nonce-\{\{NONCE\}\}'/);
  assert.match(csp, /img-src data:/);
  assert.doesNotMatch(csp, /https?:|\*/);
  const scripts = html.match(/<script[^>]*>/g) ?? [];
  assert.equal(scripts.length, 4);
  for (const tag of scripts) {
    assert.equal(tag, '<script nonce="{{NONCE}}">');
  }
  const order = ["markdown-it.min.js", "sumi-markdown.js", "SUMI_DOCUMENT_BRIDGE", "document.js"].map((s) => html.indexOf(s));
  assert.deepEqual([...order].sort((a, b) => a - b), order, "the renderer loads before the page that uses it");
  assert.doesNotMatch(html.replace(/<!--[^]*?-->/g, ""), /(src|href)="https?:/);
});

test("links don't navigate the page; every request carries the secret", () => {
  const ts = read("sources/Browser/Document/document.ts");
  assert.match(ts, /event\.preventDefault\(\);[^]*post\("openLink", \{ href \}\)/);
  assert.match(ts, /sessionSecret: SUMI_DOCUMENT_BRIDGE\.secret/);
  assert.doesNotMatch(ts, /location\.(href|assign|replace)|window\.open\(/);
  assert.match(ts, /docEl\.innerHTML = result\.html/, "only the renderer's output is written as markup");
  assert.equal((ts.match(/innerHTML/g) ?? []).length, 1);
});

test("the handler acts only for its own page, and checks links itself", () => {
  const swift = read("sources/Browser/Document/iTermBrowserDocumentPageHandler.swift");
  const handle = swiftFunction(swift, "func handleMessage(");
  assert.ok(handle.indexOf("sessionSecret == secret") < handle.indexOf("switch action"), "secret before any action");
  const open = swiftFunction(swift, "private func openLink(");
  assert.match(open, /case "http", "https", "mailto":\s+NSWorkspace\.shared\.open\(url\)/);
  assert.match(open, /default:[^]*return/, "other schemes are refused");
  assert.match(open, /isMarkdownPath\(target\)[^]*navigateTo: page/, "Markdown opens as a document");
  assert.match(open, /activateFileViewerSelecting/, "anything else is revealed");
  assert.equal((open.match(/NSWorkspace\.shared\.open\(/g) ?? []).length, 1, "a local file is never opened");
  assert.match(swift, /maximumDocumentBytes = 5 \* 1024 \* 1024/);
});

// ── How a Markdown file reaches a tab ─────────────────────────────────────

test("the file tree opens Markdown as a Document tab, everything else in the sidecar", () => {
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const opened = method(root, "- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didOpenNode:");
  assert.match(opened, /if \(!\[self openDocumentTabIfMarkdownAtPath:node\.path\]\) \{\s+\[self openWorkspaceFileViewerAtPath:node\.path\];/);
  const viewed = method(root, "- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didRequestViewNode:");
  assert.match(viewed, /openDocumentTabIfMarkdownAtPath:node\.path/);
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const tab = method(pseudo, "- (void)openDocumentTabAtPath:(NSString *)path {");
  assert.match(tab, /\[self openSumiPageTabWithURLString:urlString\];/);
  const page = method(pseudo, "- (void)openSumiPageTabWithURLString:(NSString *)urlString {");
  assert.match(page, /\[PseudoTerminal sumiPageProfileForURLString:urlString\]/);
  // The profile is its own method, so a chat can open in a new window too (Phase 5a).
  const profile = method(pseudo, "+ (Profile *)sumiPageProfileForURLString:(NSString *)urlString {");
  assert.match(profile, /defaultBrowserProfileCreatingIfNeeded/);
  assert.match(profile, /isSumiPageURLString:urlString/, "only Sumi's own pages open this way");
  assert.match(profile, /profile\[KEY_INITIAL_URL\] = urlString;/);
  assert.match(tab, /selectTabWithGUID:tab\.stringUniqueIdentifier\];[^]*return;/, "an open document comes forward");
});

test("a Document tab reads as its file in the sidebar, not as a blank or stopped session", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  // One answer to "which Sumi page is this session", shared with Chat tabs.
  const shown = method(pseudo, "- (NSString *)workspaceSumiPageURLStringForSession:(PTYSession *)session {");
  // Found live: -isBrowserSession is always NO in 2041 (main-view browsing is
  // retired), so a check on it never matched and Document and Chat rows were blank.
  assert.doesNotMatch(shown, /isBrowserSession/);
  assert.match(read("sources/PTYSession/PTYSession.m"), /- \(BOOL\)isBrowserSession \{[^}]*return NO;/, "still retired");
  assert.match(shown, /iTermBrowserViewController \*browser = session\.view\.browserViewController;\s+if \(!browser\) \{\s+return nil;/);
  assert.match(shown, /browser\.currentURL\.absoluteString \?:\s+\[iTermProfilePreferences stringForKey:KEY_INITIAL_URL/);
  const which = method(pseudo, "- (NSString *)workspaceDocumentPathForSession:(PTYSession *)session {");
  assert.match(which, /documentPathFromURLString:\[self workspaceSumiPageURLStringForSession:session\]/);
  assert.match(pseudo, /if \(documentPath\) \{\s+rowTitle = [^;]*documentPath\.lastPathComponent;\s+subtitle = \[documentPath\.stringByDeletingLastPathComponent stringByAbbreviatingWithTildeInPath\];\s+rowKind = @"document";/);
  assert.match(pseudo, /@"title": rowTitle,\s+@"subtitle": subtitle,\s+@"kind": rowKind,/);
  const tab = method(pseudo, "- (void)openDocumentTabAtPath:(NSString *)path {");
  assert.match(tab, /workspaceDocumentPathForSession:session\] isEqualToString:wanted/, "one answer to 'which file is this tab'");
});

test("a Sumi page needs no plugin, shows no toolbar and can't browse away", () => {
  const session = read("sources/PTYSession/PTYSession.swift");
  assert.match(session, /if !isSumiPage && !iTermBrowserGateway\.browserAllowed\(checkIfNo: true\) \{\s+return false/);
  const vc = read("sources/Browser/Core/iTermBrowserViewController.swift");
  assert.match(vc, /let toolbarHeight: CGFloat = isSumiPage \? 0 : 44/);
  assert.match(vc, /isSumiPage = iTermSumiPages\.isSumiPageURLString\(url\)\n\s+toolbar\.updateURL\(url\)/);
  const manager = read("sources/Browser/Core/iTermBrowserManager.swift");
  const policy = manager.slice(manager.indexOf("decidePolicyFor navigationAction: WKNavigationAction"));
  const lock = policy.indexOf("!iTermSumiPages.isSumiPageURLString(navigationAction.request.url?.absoluteString)");
  assert.ok(lock > 0 && lock < policy.indexOf("unregisterAllMessageHandlers"), "refused before handlers are dropped");
  const state = read("sources/Browser/Core/iTermBrowserRestorableState.swift");
  assert.match(state, /case url/, "a restored tab knows it was a document");
});

test("the sidecar's hand-written Markdown renderer is gone", () => {
  const viewer = read("sources/TerminalView/iTermWorkspaceFileViewerView.m");
  assert.doesNotMatch(viewer, /renderedMarkdownHTML|<style|<html|loadHTMLString/);
});

test("every new file ships, with markdown-it's licences", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["document.html", "document.css", "document.js", "markdown-it.min.js", "markdown-it-LICENSE.txt", "sumi-markdown.js"]) {
    assert.equal(project.split(`/* ${name} in Resources */,`).length - 1, 3, `${name} in all three apps' resources`);
  }
  for (const name of ["iTermBrowserDocumentPageHandler.swift", "iTermSumiPages.swift"]) {
    assert.equal(project.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled`);
  }
  for (const path of ["sources/Browser/Shared/sumi-markdown.ts", "sources/Browser/Document/document.ts"]) {
    assert.ok(exists(path.replace(/\.ts$/, ".js")), `${path} is compiled`);
  }
  assert.match(read("sources/Browser/Shared/markdown-it.min.js"), /^\/\*! markdown-it 14\.3\.4 /);
  const licence = read("sources/Browser/Shared/markdown-it-LICENSE.txt");
  for (const name of ["markdown-it 14.3.4", "entities", "linkify-it", "mdurl", "punycode.js", "uc.micro"]) {
    assert.ok(licence.includes(name), `${name}'s licence`);
  }
});
