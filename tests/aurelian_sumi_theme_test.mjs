// Sumi, the default theme, and the chat's papers (Chief, 2026-12-16): the
// study of Polestar's system on the Canvas (untitled canvas p36, n925c9e) in
// our own ink, and Settings › Appearance › Background.
// Run: node --test tests/aurelian_sumi_theme_test.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
// chat.html as served: its {{INCLUDE:chat-markup.html}} expanded, as the template loader does.
const chatPage = () => ["chat-head.html", "chat-markup.html", "chat-libraries.html"].reduce(
  (page, part) => page.replace(`{{INCLUDE:${part}}}`, read(`sources/Browser/Chat/${part}`)),
  read("sources/Browser/Chat/chat.html"),
);
const block = (css, selector) => {
  const start = css.indexOf(`${selector} {`);
  assert.ok(start >= 0, selector);
  return css.slice(start, css.indexOf("\n}", start));
};

test("Sumi's tokens: black ink, grey for what is not chosen, one weight, one orange that points", () => {
  const sumi = block(read("sources/Browser/Shared/tokens.css"), '[data-theme="sumi"]');
  for (const [token, value] of [
    ["--sb-ink", "#000000"], ["--sb-ink-secondary", "#666666"], ["--sb-hairline", "#d9d9d9"],
    ["--sb-field-bg", "#ffffff"], ["--sb-waiting", "#e0762d"], ["--sb-signal", "#e0762d"],
    ["--sb-strong-weight", "400"], ["--sb-label-weight", "400"], ["--sb-corner", "0"],
    ["--sb-row-ink", "var(--sb-ink-secondary)"],
    ["--sb-way-on", '"\\2192"'],
  ]) {
    assert.match(sumi, new RegExp(`${token}: ${value.replace(/[()\\]/g, "\\$&")};`), token);
  }
  // Done and failed keep their colours: they carry meaning grey can't.
  assert.doesNotMatch(sumi, /--sb-done|--sb-failed/);
});

test("the sidebar and the Library keep no theme of their own: Sumi's hierarchy comes through tokens", () => {
  for (const path of ["sources/Browser/Sidebar/sidebar.css", "sources/Browser/Library/library.css"]) {
    const css = read(path);
    assert.doesNotMatch(css, /\[data-theme="/, path);
    assert.doesNotMatch(css, /border-radius: (8|6|5)px;/, `${path}: every drawn corner follows --sb-corner`);
  }
  const sidebar = read("sources/Browser/Sidebar/sidebar.css");
  // The one in front keeps the sidebar's own plate: no rail at its left (Chief, 2026-12-16).
  assert.match(sidebar, /\.row\.active \{\n\s*background: var\(--sb-selected\);\n\}/);
  assert.doesNotMatch(sidebar + read("sources/Browser/Shared/tokens.css"), /--sb-chosen-bar|\.row\.active::before/);
  assert.match(sidebar, /\.row \.rtitle \{[^}]*color: var\(--sb-row-ink, var\(--sb-ink\)\);/, "grey at rest where the theme says");
  assert.match(sidebar, /\.row:hover \.rtitle,\n\.row\.active \.rtitle \{\n\s*color: var\(--sb-ink\);/, "black when pointed at or in front");
  assert.match(sidebar, /\.row\.thread:not\(\.unavailable\):hover \.thread-time::after \{\n\s*content: var\(--sb-way-on, none\);[^}]*color: var\(--sb-signal, currentColor\);/,
    "a thread's way on, in the one orange");
  assert.match(read("sources/Browser/Library/library.css"), /\.arc\.is-chosen \{\n\s*background: var\(--sb-selected\);\n\}/);
  const ts = read("sources/Browser/Sidebar/sidebar.ts");
  assert.match(ts, /return value === "sumi" \|\| value === "light" \|\| value === "graphite" \|\| value === "carbon" \? value : "dark";/);
  assert.match(ts, /const dark = !isLightTheme\(theme\);/, "Sumi's project colours are drawn as on light");
});

test("native: Sumi is the default and a light theme, its rail the pale ground and its terminal white paper", () => {
  const paired = read("sources/TerminalView/iTermWorkspacePairedTheme.m");
  assert.match(paired, /NSString \*const iTermWorkspaceThemeSumi = @"sumi";/);
  assert.match(paired, /iTermWorkspacePairedThemeColor\(0xF0F0F0, alpha\)/);
  assert.match(paired, /iTermWorkspacePairedThemeColor\(0xFFFFFF, alpha\)/);
  assert.match(paired, /iTermWorkspacePairedThemeColor\(0xD9D9D9, 1\.0\)/);
  // The terminal matches: Paper for Sumi and for an unset or unknown Appearance; auto follows the system.
  assert.match(paired, /if \(\[appearance isEqualToString:@"auto"\]\) \{\s*return systemIsDark \? @"black" : @"white";\s*\}[\s\S]*?return iTermWorkspaceMainViewThemePaper;/);
  // A terminal program keeps its contract: Sumi is told as light, Paper as white.
  assert.match(paired, /if \(iTermWorkspaceThemeIsSumi\(theme\)\) \{\s*return @"light";[\s\S]*?isEqualToString:iTermWorkspaceMainViewThemePaper\]\) \{\s*return @"white";/);
  for (const path of ["sources/TerminalView/iTermRootTerminalView.m", "sources/TerminalView/iTermWorkspaceRailView.m"]) {
    const source = read(path);
    assert.match(source, /iTermWorkspaceThemeIsPaired\(theme\) \|\|\s*iTermWorkspaceThemeIsSumi\(theme\);/, `${path}: valid`);
    assert.match(source, /\? theme : iTermWorkspaceThemeSumi;|return iTermWorkspaceThemeSumi;/, `${path}: the default`);
    assert.equal(source.split("[theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight] ||\n        iTermWorkspaceThemeIsSumi(theme)").length - 1, 2, `${path}: light, twice`);
    assert.match(source, /if \(iTermWorkspaceThemeIsSumi\(theme\)\) \{\s*return iTermWorkspaceSumiRailColor\(alpha\);/, `${path}: the rail`);
  }
  assert.match(read("sources/PTYSession/PTYSession.m"), /isEqualToString:iTermWorkspaceMainViewThemePaper\]\) \{\s*return iTermWorkspaceSumiPaperColor\(iTermWorkspaceContentAlpha\(\)\);/);
  assert.match(read("sources/SessionCreation/iTermSessionFactory.m"), /return iTermWorkspaceThemeNameForEnvironment\(iTermWorkspaceMainViewResolvedTheme\(\)\);/);
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /return \[@\[ iTermWorkspaceThemeSumi, @"light" \] arrayByAddingObjectsFromArray:iTermWorkspacePairedThemeNames\(\)\];/, "Sumi first");
  assert.match(rail, /if \(iTermWorkspaceThemeIsSumi\(appearance\) && \[terminal isEqualToString:iTermWorkspaceMainViewThemePaper\]\) \{\s*return iTermWorkspaceThemeSumi;/);
  assert.match(rail, /- \(NSString \*\)filesRailThemeToken \{\s*return iTermWorkspacePageThemeToken\(/);
  assert.equal(read("sources/TerminalView/iTermRootTerminalView.m").split("iTermWorkspacePageThemeToken(chromeTheme, iTermWorkspaceChromeUsesLightThemeForView(self))").length - 1, 3,
    "Settings, the Library and Create are told sumi by name");
  assert.match(read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift"), /case "sumi": return "Sumi"/);
});

test("the papers: two after Chief's references, two of Sumi's own, each a ground, a grain and its trace", () => {
  const css = read("sources/Browser/Shared/papers.css");
  for (const paper of ["stipple", "felt", "washi", "inkstone"]) {
    const rule = block(css, `[data-paper="${paper}"]`);
    for (const token of ["--paper-ground", "--paper-ink", "--paper-quiet", "--paper-grain", "--paper-trace"]) {
      assert.match(rule, new RegExp(`${token}:`), `${paper} ${token}`);
    }
    assert.match(rule, /feTurbulence/, `${paper} is drawn, not photographed`);
  }
  assert.match(css, /n3ab00e/);
  assert.match(css, /n8a29e2/);
  // The stylesheet is what the generator writes: change a paper by its numbers.
  const dir = mkdtempSync(join(tmpdir(), "sumi-papers-"));
  try {
    const copy = join(dir, "papers.css");
    writeFileSync(copy, css);
    execFileSync("python3", ["-I", new URL("../tools/make-sumi-papers.py", import.meta.url).pathname, copy]);
    assert.equal(readFileSync(copy, "utf8"), css, "papers.css is tools/make-sumi-papers.py's output");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the chat wears its paper in full before the first message, and a trace of it after", () => {
  assert.match(chatPage(), /\{\{INCLUDE:papers\.css\}\}\s*<\/style>\s*<style>\s*\{\{INCLUDE:chat\.css\}\}/);
  const css = read("sources/Browser/Chat/chat.css");
  assert.match(css, /html\[data-paper\]:not\(\[data-paper="none"\]\):has\(> body\.is-empty\) \{\n\s*background-color: var\(--paper-ground\);\n\s*background-image: var\(--paper-grain\);/);
  assert.match(css, /html\[data-paper\]:not\(\[data-paper="none"\]\) \{\n\s*background-color: var\(--chat-ground\);\n\s*background-image: var\(--paper-trace\);\n\s*background-attachment: fixed;/);
  assert.match(css, /html\[data-paper\]:not\(\[data-paper="none"\]\) body:not\(\.is-empty\) \.dock \{[^}]*background-attachment: fixed;/,
    "in a conversation the dock's grain lines up with the page's; before it, the box sits on the paper itself");
  assert.match(css, /html\[data-paper="inkstone"\]:has\(> body\.is-empty\) \{[^}]*--sb-ink: #f2f1ee;/, "a dark paper turns the ink");
  const sumi = block(css, '[data-theme="sumi"]');
  assert.match(sumi, /--chat-ground: #ffffff;/);
  assert.match(sumi, /--send-arrow: var\(--sb-signal\);/, "the send arrow is the one orange");
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /const NAMED_THEMES: readonly string\[\] = \["sumi", "graphite", "carbon"\];/);
  assert.match(ts, /const PAPERS: readonly string\[\] = \["none", "stipple", "felt", "washi", "inkstone"\];/);
  assert.match(ts, /look\(look: unknown\): void \{/);
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /"theme": iTermWorkspaceSettingsPageTheme\(\),\s*"paper": iTermChatStore\.chatPaper\(\),/);
  assert.match(handler, /let names = \[Notification\.Name\("iTermWorkspaceChromeThemeDidChangeNotification"\), iTermChatStore\.paperDidChangeNotification\]/,
    "a new theme or paper is drawn without reloading the chat");
  assert.match(handler, /observeLooks\(\)\n[\s\S]{0,240}?let folder/);
});

test("the header's needs-you mark and the bundle follow", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  assert.equal(project.split("/* papers.css in Resources */,").length - 1, 3, "wherever sumi-prose.css ships");
  assert.match(read("sources/Browser/WorkspaceSettings/workspace-settings.html"), /href="papers\.css"/);
  assert.match(read("sources/AboutWindow/iTermAurelianIdentity.m"), /Sumi, Light, Graphite or Carbon/);
});
