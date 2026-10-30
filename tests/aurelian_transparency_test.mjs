// Settings > Transparency thins every piece of workspace chrome by one rule.
// The Files panel painted an opaque background, so at 100% it stood as a slab
// beside a see-through sidebar. Source-level checks.
// Run: node --test tests/aurelian_transparency_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const metricsHeader = read("sources/TerminalView/iTermWorkspaceChromeMetrics.h");
const metrics = read("sources/TerminalView/iTermWorkspaceChromeMetrics.m");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
const files = read("sources/TerminalView/iTermWorkspaceFilesTreeView.m");
const fn = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};
const formula = /1\.0 - \(CGFloat\)iTermWorkspace\w*TransparencyPercent\w*\([^)]*\) \/ 100\.0/;

test("one Transparency rule, in the chrome metrics, owned by the window", () => {
  assert.match(metricsHeader, /double iTermWorkspaceChromeTransparencyPercent\(void\);/);
  assert.match(metricsHeader, /double iTermWorkspaceTransparencyPercentForWindow\(NSWindow \* _Nullable window\);/);
  assert.match(metricsHeader, /CGFloat iTermWorkspaceChromeAlphaForWindow\(CGFloat baseAlpha, NSWindow \* _Nullable window\);/);
  // No window-blind alpha is left to reach for.
  assert.doesNotMatch(metricsHeader, /CGFloat iTermWorkspaceChromeAlpha\(CGFloat baseAlpha\);/);
  assert.match(metrics, formula);
  assert.match(metrics, /@"NoSyncWorkspaceTransparency"/);
  // The sidebar and the root view delegate instead of keeping their own copy.
  for (const [name, source] of [["root view", root], ["sidebar", rail]]) {
    assert.doesNotMatch(source, formula, `${name} keeps a private copy of the rule`);
    assert.match(fn(source, "static CGFloat iTermWorkspaceAlphaForBaseAlpha(NSView *view, CGFloat baseAlpha) {"),
      /return iTermWorkspaceChromeAlphaForWindow\(baseAlpha, view\.window\);/);
  }
  // Every chrome alpha names the view it is drawn in.
  assert.doesNotMatch(root, /iTermWorkspaceAlphaForBaseAlpha\((?!NSView \*view, |self, |view, |self\.workspaceSidecarView, )/);
  // The sidebar keeps a reader of the setting only for its slider.
  assert.match(fn(rail, "static double iTermWorkspaceTransparencyPercent(void) {"), /return iTermWorkspaceChromeTransparencyPercent\(\);/);
});

test("full screen has no transparency, for the terminal and the chrome alike", () => {
  // There is no desktop to show in full screen. The terminal knew; the chrome
  // and the sidecar panel did not, and stayed see-through over black.
  const forWindow = fn(metrics, "double iTermWorkspaceTransparencyPercentForWindow(NSWindow *window) {");
  assert.match(forWindow, /iTermWorkspaceHostWindow\(window\)\.styleMask & NSWindowStyleMaskFullScreen/);
  // A child panel (the sidecar) answers for its host window.
  assert.match(fn(metrics, "static NSWindow *iTermWorkspaceHostWindow(NSWindow *window) {"), /while \(window\.parentWindow\)/);
  const textView = read("sources/TerminalView/PTYTextView.m");
  assert.match(fn(textView, "- (double)workspaceTransparency {"), /return iTermWorkspaceTransparencyPercentForWindow\(self\.window\) \/ 100\.0;/);
  assert.doesNotMatch(textView, /@"NoSyncWorkspaceTransparency"/);
  // The root view reads only the window's rule; no hand-written exception.
  assert.doesNotMatch(root, /iTermWorkspaceTransparencyPercent\(\)/);
  assert.doesNotMatch(root, /TransparencyPercent\w*\([^)]*\) > 0 &&\s*!\(self\.window\.styleMask & NSWindowStyleMaskFullScreen\)/);
  // Entering or leaving full screen repaints with the window's new rule.
  const observe = fn(metrics, "void iTermWorkspaceObserveFullScreenTransparency(void) {");
  assert.match(observe, /NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification/);
  assert.match(observe, /postNotificationName:iTermWorkspaceTransparencyDidChangeNotification/);
  assert.match(root, /iTermWorkspaceObserveFullScreenTransparency\(\);/);
});

test("an expanded sidecar replaces what it covers, so 2041 never shows through itself", () => {
  const replace = fn(root, "- (void)setWorkspaceColumnReplacedByExpandedSidecar:(BOOL)replaced {");
  // Everything right of the rail: the terminal, its well, the Files panel and the edge.
  assert.match(replace, /self\.tabView, self\.workspaceFilesTreeView, _workspaceLeftChromeEdgeView, _workspaceTerminalWellView/);
  // Alpha, not hidden: hiding the terminal would move keyboard focus.
  assert.match(replace, /alphaValue = alpha/);
  assert.doesNotMatch(replace, /\.hidden =/);
  const layout = fn(root, "- (void)layoutWorkspaceSidecar {");
  // The replacement is decided first, before either panel is placed.
  const decided = layout.slice(0, layout.indexOf("if (libraryShowing ||"));
  assert.match(decided, /^- \(void\)layoutWorkspaceSidecar \{\n {4}const CGFloat sidecarWidth = \[self workspaceSidecarWidth\];\n {4}NSWindow \*parentWindow = self\.window;\n/);
  assert.match(decided, /\[self setWorkspaceColumnReplacedByExpandedSidecar:\(\(self\.workspaceSidecarExpanded &&/);
  // The Library takes the expanded sidecar's place, so it replaces the same column.
  assert.match(decided, /\|\|\s+libraryShowing\)\];/);
});

test("the Files panel is thinned like the sidebar", () => {
  const background = fn(files, "static NSColor *iTermFilesTreeBackground(NSView *view) {");
  assert.match(background, /const CGFloat alpha = iTermWorkspaceChromeAlphaForWindow\(light \? 0\.98 : 1\.0, view\.window\);/);
  assert.match(background, /iTermWorkspacePairedThemeRailColor\(theme, alpha\)/);
  assert.doesNotMatch(background, /alpha:1\]|RailColor\(theme, 1\)/, "no opaque branch left");
  // The sidebar uses the same base.
  assert.match(rail, /iTermWorkspaceAlphaForBaseAlpha\(self, lightTheme \? 0\.98 : 1\.0\)/);
  // Moving the slider repaints the panel.
  assert.match(files, /selector:@selector\(chromeThemeDidChange:\)\s*name:iTermWorkspaceTransparencyDidChangeNotification/);
  assert.match(fn(files, "- (void)applyChromeAppearance {"), /\[self setNeedsDisplay:YES\];/);
});

test("a Transparency drag repaints; it never reloads a session or resizes a terminal", () => {
  // Each slider tick posted the chrome-theme change: every session reloaded
  // its colours and jiggled its terminal (a SIGWINCH redraw in every TUI),
  // and every sidebar re-sent its state. Transparency is read when drawing.
  const set = fn(metrics, "void iTermWorkspaceSetChromeTransparencyPercent(double percent) {");
  assert.match(set, /postNotificationName:iTermWorkspaceTransparencyDidChangeNotification/);
  assert.doesNotMatch(set, /ChromeThemeDidChangeNotification/);
  // At most one post per run-loop turn, however many ticks arrive.
  assert.match(set, /if \(postScheduled\) \{\n {8}return;/);
  assert.match(set, /dispatch_async\(dispatch_get_main_queue\(\)/);
  assert.match(fn(rail, "static void iTermWorkspaceSetTransparencyPercent(double value) {"),
    /^static void iTermWorkspaceSetTransparencyPercent\(double value\) \{\n {4}iTermWorkspaceSetChromeTransparencyPercent\(value\);\n\}/);

  const session = read("sources/PTYSession/PTYSession.m");
  const tick = fn(session, "- (void)workspaceTransparencyDidChange:(NSNotification *)notification {");
  assert.match(tick, /\[self invalidateBlend\];/);
  assert.match(tick, /iTermWorkspaceTransparencyCrossedZeroKey\] boolValue\]\) \{\n {8}\[self useTransparencyDidChange\];/);
  assert.doesNotMatch(tick, /loadColorsFromProfile|Jiggl|applyWorkspaceTerminalFont/);
  assert.match(session, /selector:@selector\(workspaceTransparencyDidChange:\)\s*name:iTermWorkspaceTransparencyDidChangeNotification/);

  // The sidebar only repaints its own fill; the web sidebar draws none.
  assert.doesNotMatch(fn(rail, "- (void)workspaceTransparencyDidChange:(NSNotification *)notification {"), /pushSidebarState/);
  // The window's chrome listens too, and nothing reloads a theme for it.
  assert.equal((root.match(/name:iTermWorkspaceTransparencyDidChangeNotification/g) || []).length, 3,
    "the root view, the sidecar and the preview panel");
  assert.doesNotMatch(fn(root, "- (void)workspaceTransparencyDidChange:(NSNotification *)notification {\n    [self setWorkspaceBackingColor"),
    /updateWorkspaceMainViewTheme|pushDesignLabTheme/);
});
