// Minimal, phase 4: the sidecar sits on the sheet. Its mode switcher is a soft
// pill in the header's lane, its content starts level with the terminal's
// first line, and its structural lines (edge, drawer divider, card and slot
// outlines) follow the Hairlines switch. Control outlines (fields, buttons)
// belong to their controls and stay. Source-level checks.
// Run: node --test tests/aurelian_minimal_sidecar_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const fn = (source, signature, end = "\n}\n") => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf(end, start) + end.length);
};
// A Swift member, ending at its closing brace at four spaces' indent.
const member = (source, signature) => fn(source, signature, "\n    }\n");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const context = read("sources/ContextWorkflow/iTermContextWorkView.swift");
const sidecarLayout = fn(root, "- (void)layout {\n    [super layout];\n\n    const CGFloat width = NSWidth(self.bounds);");

test("the mode switcher is a soft pill as wide as its segments", () => {
  const cell = fn(root, "@implementation iTermWorkspaceSoftSegmentedCell", "\n@end\n");
  // A tonal track and a raised knob; the cell strokes nothing.
  assert.match(cell, /colorWithAlphaComponent:\(lightTheme \? 0\.05 : 0\.06\)\] setFill\]/);
  assert.match(cell, /isSelectedForSegment:i\]/);
  assert.doesNotMatch(cell, /stroke\]|setStroke\]/);
  assert.match(root, /\+ \(Class\)cellClass \{\n {4}return iTermWorkspaceSoftSegmentedCell\.class;/);
  assert.match(root, /_modeControl = \[\[iTermWorkspaceSoftSegmentedControl alloc\] initWithFrame:NSZeroRect\];/);
  // The cell divides the pill equally, so the control must too.
  assert.match(root, /_modeControl\.segmentDistribution = NSSegmentDistributionFillEqually;/);
  assert.doesNotMatch(root, /\[_modeControl setWidth:/);
  assert.match(sidecarLayout, /const CGFloat modeWidth = holdingDocument \? iTermWorkspaceChromeSize\(132\) : modeMinWidth;/);
});

test("the mode row shares the header's lane; the content meets the terminal's first line", () => {
  assert.match(sidecarLayout, /if \(lane > 0\) \{\n {8}y = MAX\(0, floor\(\(lane - chromeH\) \/ 2\)\);/);
  assert.ok(sidecarLayout.indexOf("floor((lane - chromeH) / 2)") < sidecarLayout.indexOf("_modeControl.frame = NSMakeRect"),
    "the lane sets the mode row before it is placed");
  assert.match(sidecarLayout, /y = \(lane > 0\s*\? MAX\(y \+ chromeH \+ 5, _workspaceTerminalTopInset\)\s*: y \+ iTermWorkspaceChromeSize\(34\)\);/);
  // The root says where the lane and the first line are, and nothing else does.
  const place = fn(root, "- (void)layoutWorkspaceSidecar {");
  assert.match(place, /setWorkspaceTitleLaneHeight:\(topChromeHeight > 0 \? 0 : \[self workspaceMainHeaderHeight\]\)\s*terminalTopInset:\[self workspaceTerminalTopInset\]\s*wellActive:\[self workspaceTerminalWellIsActive\]\];/);
  // The first line is found by the same steps that place the terminal.
  const topInset = fn(root, "- (CGFloat)workspaceTerminalTopInset {");
  assert.match(topInset, /\[self workspaceMainHeaderHeight\]/);
  assert.match(topInset, /\[self workspaceTerminalWellInsets\]\.top/);
  const terminal = fn(root, "- (NSRect)frameByApplyingWorkspaceChromeToTerminalFrame:(NSRect)frame {");
  assert.equal(/workspaceMainHeaderTopStatusBarHeight/.test(topInset), /workspaceMainHeaderTopStatusBarHeight/.test(terminal),
    "the top inset counts a top status bar exactly when the terminal frame does");
});

test("the sidecar's edge goes when the well's edge is the boundary", () => {
  const handle = fn(root, "@implementation iTermWorkspaceSidecarResizeHandleView", "\n@end\n");
  assert.match(fn(handle, "- (void)drawRect:(NSRect)dirtyRect {"),
    /if \(!iTermWorkspaceChromeShowsHairlines\(\) \|\| self\.sidecarView\.workspaceTerminalWellActive\) \{\n {8}return;/);
  // Still a resize handle with or without its line.
  assert.match(handle, /addCursorRect:self\.bounds cursor:\[NSCursor resizeLeftRightCursor\]/);
});

test("the drawer divider is space, shown as a line only while handled", () => {
  const draw = member(fn(context, "private final class ContextTaskRunDividerView", "\n}\n"), "override func draw(_ dirtyRect: NSRect) {");
  assert.match(draw, /let handling = hovering \|\| dragOriginY != nil \|\| window\?\.firstResponder === self/);
  assert.match(draw, /guard iTermWorkspaceChromeShowsHairlines\(\) \|\| handling else \{ return \}/);
  // Still a splitter: cursor, keyboard and VoiceOver are untouched.
  assert.match(context, /addCursorRect\(bounds, cursor: \.resizeUpDown\)/);
  assert.match(context, /setAccessibilityRole\(\.splitter\)/);
});

test("cards and the empty script slot are tonal with hairlines off; running work keeps its edge", () => {
  const cardView = fn(context, "private final class ContextWorkCardView", "\n}\n");
  const cardChrome = member(cardView, "func applyChrome(light: Bool) {");
  assert.match(cardChrome, /layer\?\.borderWidth = \(running \|\| iTermWorkspaceChromeShowsHairlines\(\)\) \? 0\.5 : 0/);
  // The card carries its running state, so restyling it keeps the brass edge.
  assert.match(cardChrome, /layer\?\.borderColor = running \? ContextWorkChrome\.brass\.withAlphaComponent\(0\.55\)\.cgColor : hair\.cgColor/);
  assert.match(member(context, "private func activityCard("), /return card\(rows, running: working\)/);
  assert.match(member(context, "private func card(_ views: [NSView], running: Bool = false) -> NSView {"), /box\.running = running/);
  const slot = fn(context, "private final class ContextScriptWellView", "\n}\n");
  assert.match(member(slot, "override func draw(_ dirtyRect: NSRect) {"), /guard iTermWorkspaceChromeShowsHairlines\(\) else \{ return \}/);
  assert.match(member(slot, "func applyChrome(light: Bool) {"), /if iTermWorkspaceChromeShowsHairlines\(\) \{/);
  assert.match(member(slot, "func configure(title: String, purpose: String, light: Bool) {"), /applyChrome\(light: light\)/);
});

test("toggling hairlines restyles the Context view in place, keeping unsaved edits", () => {
  const refresh = member(context, "@objc func refreshChrome() {");
  // A rebuild reloads the stored script into the editor; the theme
  // notification fires on every Transparency slider tick.
  assert.doesNotMatch(refresh, /rebuild\(\)/);
  assert.match(refresh, /if let card = view as\? ContextWorkCardView \{\n {16}card\.applyChrome\(light: light\)/);
  assert.match(refresh, /wellView\.applyChrome\(light: light\)/);
  assert.match(fn(root, "- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {"),
    /\[_contextWorkView refreshChrome\];/);
  // No layout pass reads the switch, so no frame depends on it.
  assert.doesNotMatch(sidecarLayout, /ShowsHairlines/);
  for (const signature of ["override func layout() {"]) {
    let at = context.indexOf(signature);
    assert.notEqual(at, -1);
    while (at !== -1) {
      assert.doesNotMatch(context.slice(at, context.indexOf("\n    }\n", at)), /ShowsHairlines/);
      at = context.indexOf(signature, at + 1);
    }
  }
});

test("the sidecar's web views never hold its panel wider than asked", () => {
  // Measured live: a sizable web view made with a zero frame while the sidecar
  // was 286pt froze its margins there, and with Auto Layout active in the
  // panel that held the panel at 286pt. Dragged to its 240pt minimum, the panel
  // hung 46pt past the window's edge, its toggle and right side cut off.
  const designLab = root.slice(root.indexOf("_designLabSidecarWebView = [[WKWebView alloc]"),
                               root.indexOf("[self addSubview:_designLabSidecarWebView];"));
  assert.match(designLab, /_designLabSidecarWebView\.autoresizingMask = NSViewNotSizable;/);
  assert.doesNotMatch(designLab, /NSViewWidthSizable|NSViewHeightSizable/);
  const browserTab = root.slice(root.indexOf("? [self newBrowserWebViewWithConfiguration:configuration]"),
                                root.indexOf("[_browserWebViews addObject:webView];"));
  assert.match(browserTab, /webView\.autoresizingMask = NSViewNotSizable;/);
  assert.doesNotMatch(browserTab, /NSViewWidthSizable|NSViewHeightSizable/);
  // Their frames come from -layout whenever they show.
  assert.match(sidecarLayout, /_designLabSidecarWebView\.frame = NSMakeRect\(kWorkspaceSidecarInset,/);
  assert.match(sidecarLayout, /for \(WKWebView \*webView in _browserWebViews\) \{\n\s*webView\.frame = webFrame;/);
});
