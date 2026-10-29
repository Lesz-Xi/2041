// Dragging a chrome edge keeps the window whole. The terminal stays frozen
// until the mouse is released (no resize storm for TUIs), but the chrome moves
// as one strip and whatever the frozen terminal leaves uncovered is painted as
// terminal. Dragging the Files edge used to open a light band (the backing
// colour) and dragging the sidebar left the Files panel behind.
// Run: node --test tests/aurelian_live_resize_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const files = read("sources/TerminalView/iTermWorkspaceFilesTreeView.m");
const method = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};

test("sidebar and Files drags lay out the whole left strip every frame", () => {
  // The file holds several views with a -mouseDragged:; this is the root view's.
  const start = root.indexOf("    if (_workspaceRailResizing) {\n        const CGFloat deltaX");
  assert.notEqual(start, -1, "missing the sidebar drag branch");
  const dragged = root.slice(start, root.indexOf("    [super mouseDragged:event];", start));
  const rail = dragged.slice(0, dragged.indexOf("if (_workspaceFilesTreeResizing)"));
  const filesDrag = dragged.slice(dragged.indexOf("if (_workspaceFilesTreeResizing)"), dragged.indexOf("if (_workspaceSidecarResizing)"));
  for (const branch of [rail, filesDrag]) {
    assert.match(branch, /\[self layoutWorkspaceLeftChromeForLiveResize\];/);
  }
  const strip = method(root, "- (void)layoutWorkspaceLeftChromeForLiveResize {");
  const order = ["synchronizeWorkspaceRailGeometry", "layoutWorkspaceFilesTree", "layoutWorkspaceLeftChromeEdge", "applyLiveWorkspaceChromeReservation"]
    .map((name) => strip.indexOf(`[self ${name}]`));
  assert.ok(order.every((index) => index > 0), "every piece is laid out");
  assert.deepEqual([...order].sort((a, b) => a - b), order, "rail, Files, edge, then the terminal's reservation");
});

test("the band a frozen terminal leaves is painted as terminal", () => {
  const fill = method(root, "- (NSColor *)workspaceLiveFillColor {");
  assert.match(fill, /iTermWorkspaceMainViewBackgroundColorForView\(self, 1\)/);
  assert.match(fill, /revealDesktop \? NSColor\.clearColor/);
  const apply = method(root, "- (void)applyLiveWorkspaceChromeReservation {");
  assert.match(apply, /NSColor \*fillColor = \[self workspaceLiveFillColor\];/);
  assert.doesNotMatch(apply, /self\.color \?:/, "not the backing colour, which can be white or a tab colour");
  assert.match(method(root, "- (void)setWorkspaceBackingColor:(NSColor *)color {"), /_workspaceChromeLiveFill\.color = \[self workspaceLiveFillColor\];/);
});

test("the Files panel repaints when its width changes", () => {
  assert.match(files, /self\.layerContentsRedrawPolicy = NSViewLayerContentsRedrawDuringViewResize;/);
  assert.match(method(files, "- (void)setFrameSize:(NSSize)newSize {"), /\[self setNeedsDisplay:YES\];/);
});
