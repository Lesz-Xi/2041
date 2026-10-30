// Minimal separates the sidebar, main view and sidecar by space and tone. One
// workspace switch, Hairlines (off by default), draws their structural lines
// back: region edges and section rules, never control outlines. A line only
// appears or disappears; nothing moves.
// Run: node --test tests/aurelian_hairlines_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const fn = (source, signature, from = 0) => {
  const start = source.indexOf(signature, from);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};
const gate = "iTermWorkspaceChromeShowsHairlines()";

test("one preference, off by default, redrawing every surface when it changes", () => {
  const header = read("sources/TerminalView/iTermWorkspaceChromeMetrics.h");
  const metrics = read("sources/TerminalView/iTermWorkspaceChromeMetrics.m");
  assert.match(header, /BOOL iTermWorkspaceChromeShowsHairlines\(void\);/);
  assert.match(header, /void iTermWorkspaceSetChromeShowsHairlines\(BOOL show\);/);
  assert.match(metrics, /iTermWorkspaceChromeHairlinesKey = @"NoSyncWorkspaceHairlines";/);
  assert.match(fn(metrics, "BOOL iTermWorkspaceChromeShowsHairlines(void) {"), /boolForKey:iTermWorkspaceChromeHairlinesKey/);
  const setter = fn(metrics, "void iTermWorkspaceSetChromeShowsHairlines(BOOL show) {");
  assert.match(setter, /if \(show == iTermWorkspaceChromeShowsHairlines\(\)\) \{\n {8}return;/);
  assert.match(setter, /postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification/);
  assert.match(metrics, /iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";/);
});

test("the workspace settings menu ends with a Hairlines switch", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(fn(rail, "- (NSMenu *)workspaceSettingsMenu {"),
    /\[menu addItem:\[self workspaceScrollSpeedMenuItem\]\];\n {4}\[menu addItem:\[NSMenuItem separatorItem\]\];\n {4}\[menu addItem:\[self workspaceHairlinesMenuItem\]\];\n {4}return menu;/);
  const item = fn(rail, "- (NSMenuItem *)workspaceHairlinesMenuItem {");
  assert.match(item, /NSSwitch \*toggle/);
  assert.match(item, /toggle\.state = iTermWorkspaceChromeShowsHairlines\(\) \? NSControlStateValueOn : NSControlStateValueOff;/);
  assert.match(item, /toggle\.accessibilityLabel = @"Hairlines";/);
  assert.match(fn(rail, "- (void)workspaceHairlinesSwitchDidChange:(NSSwitch *)sender {"),
    /iTermWorkspaceSetChromeShowsHairlines\(sender\.state == NSControlStateValueOn\);/);
});

test("every native structural line draws only when the switch is on", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  const railDraw = fn(rail, "- (void)drawRect:(NSRect)dirtyRect {\n    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);");
  const railGate = railDraw.indexOf(`if (${gate}) {`);
  assert.ok(railGate > 0, "rail edge and Settings line are gated");
  assert.ok(railDraw.indexOf("NSMaxX(self.bounds) - hairlineWidth") > railGate);
  assert.ok(railDraw.indexOf("separatorY") > railGate);

  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(fn(root, "- (void)layoutWorkspaceLeftChromeEdge {"),
    /if \(leftChrome <= 0 \|\| _workspaceDesignLabBackFaceActive \|\| !iTermWorkspaceChromeShowsHairlines\(\)\) \{\n {8}_workspaceLeftChromeEdgeView\.hidden = YES;/);
  const strip = root.slice(root.indexOf("@implementation iTermWorkspaceRailIconStripView"));
  const stripDraw = fn(strip, "- (void)drawRect:(NSRect)dirtyRect {");
  assert.ok(stripDraw.indexOf(`if (${gate}) {`) >= 0 && stripDraw.indexOf(`if (${gate}) {`) < stripDraw.indexOf("[hairline stroke]"));
  // Flipping the switch lays the left edge out at once; nothing else does
  // until the next resize.
  assert.match(fn(root, "- (void)workspaceMainViewThemeDidChange:(NSNotification *)notification {"),
    /\[self layoutWorkspaceLeftChromeEdge\];/);
  const handle = root.slice(root.indexOf("@implementation iTermWorkspaceSidecarResizeHandleView"));
  // The switch gates the sidecar edge first; phase 4 also drops it for the well.
  assert.match(fn(handle, "- (void)drawRect:(NSRect)dirtyRect {"), /if \(!iTermWorkspaceChromeShowsHairlines\(\)( \|\| [^\n]*)?\) \{\n {8}return;\n {4}\}/);

  const header = read("sources/TerminalView/iTermWorkspaceMainHeaderView.m");
  assert.match(header, /#import "iTermWorkspaceChromeMetrics\.h"/);
  assert.match(header, /if \(iTermWorkspaceChromeShowsHairlines\(\)\) \{\n {8}\[\[self\.delegate workspaceMainHeaderHairlineColor\] set\];/);

  const files = read("sources/TerminalView/iTermWorkspaceFilesTreeView.m");
  const filesDraw = fn(files, "- (void)drawRect:(NSRect)dirtyRect {\n    [iTermFilesTreeBackground(self) setFill];");
  assert.ok(filesDraw.indexOf(`if (!${gate}) {`) < filesDraw.indexOf("[edge stroke]"));
});

test("the sidebar's section rules are clear unless the switch is on, and keep their space", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /@"hairlines": @\(iTermWorkspaceChromeShowsHairlines\(\)\),/);
  const css = read("sources/Browser/Shared/tokens.css") + read("sources/Browser/Sidebar/sidebar.css");
  assert.match(css, /html \{\n {2}--sb-rule: transparent;\n\}/);
  assert.match(css, /html\[data-hairlines="on"\] \{\n {2}--sb-rule: var\(--sb-hairline\);\n\}/);
  const rule = (selector) => css.slice(css.indexOf(`${selector} {`), css.indexOf("}", css.indexOf(`${selector} {`)));
  assert.match(rule(".rail-rule"), /background: var\(--sb-rule\);/);
  assert.match(rule(".section.loose"), /border-top: 0\.5px solid var\(--sb-rule\);/);
  assert.match(rule(".script-section"), /border-top: 0\.5px solid var\(--sb-rule\);/);
  // Theme blocks never set the rule colour themselves.
  assert.equal(css.split("--sb-rule:").length - 1, 2);
});

test("sidebar.js marks the document with the switch state", () => {
  const attributes = new Map();
  const element = () => ({
    style: { setProperty() {} }, classList: { add() {}, remove() {}, contains: () => false, toggle() {} },
    dataset: {}, children: [], appendChild(child) { return child; }, replaceChildren() {}, addEventListener() {},
    setAttribute() {}, getAttribute: () => null, removeAttribute() {}, querySelector: () => null, querySelectorAll: () => [],
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 200, height: 10, bottom: 10, right: 200 }),
    closest: () => null, focus() {}, contains: () => false, scrollTop: 0, clientWidth: 0,
  });
  const html = { ...element(), setAttribute: (name, value) => attributes.set(name, value), getAttribute: (name) => attributes.get(name) ?? null };
  const document = {
    documentElement: html, body: element(), activeElement: null, addEventListener() {},
    createElement: element, createElementNS: element, createTextNode: () => element(),
    getElementById: () => element(), querySelector: () => null, querySelectorAll: () => [],
  };
  const window = { webkit: { messageHandlers: { sidebar: { postMessage() {} } } }, addEventListener() {}, matchMedia: () => ({ matches: false, addEventListener() {} }) };
  const context = vm.createContext({
    console, document, window, Date, requestAnimationFrame: (callback) => callback(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} }, setTimeout: () => 0, clearTimeout() {},
  });
  vm.runInContext(read("sources/Browser/Sidebar/sidebar.js"), context, { filename: "sidebar.js" });
  const base = { theme: "carbon", primaryActions: [], projects: [], unfiled: [], nodesFilter: "all" };
  window.AurelianSidebar.setState({ ...base });
  assert.equal(attributes.get("data-hairlines"), "off");
  window.AurelianSidebar.setState({ ...base, hairlines: true });
  assert.equal(attributes.get("data-hairlines"), "on");
  window.AurelianSidebar.setState({ ...base, hairlines: "yes" });
  assert.equal(attributes.get("data-hairlines"), "off");
});
