// The Files panel beside the sidebar reads as part of it: the sidebar's own
// ink, one sentence-case heading, no project title and no Changes mode.
// Source-level checks.
// Run: node --test tests/aurelian_files_panel_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const view = read("sources/TerminalView/iTermWorkspaceFilesTreeView.m");
const model = read("sources/TerminalView/iTermWorkspaceFilesTreeModel.m");
const modelHeader = read("sources/TerminalView/iTermWorkspaceFilesTreeModel.h");
const css = read("sources/Browser/Shared/tokens.css") + read("sources/Browser/Sidebar/sidebar.css");

// --sb-ink and --sb-ink-secondary in the block opened by this selector. The
// last match: '[data-theme="carbon"] {' also closes the shared dark selector list.
const cssInk = (selector) => {
  const at = css.lastIndexOf(selector);
  const block = css.slice(at, css.indexOf("}", at));
  const rgba = (name) => {
    const m = block.match(new RegExp(`--${name}: rgba\\((\\d+), (\\d+), (\\d+), ([0-9.]+)\\);`));
    assert.ok(m, `${selector} defines --${name}`);
    return m.slice(1).map(Number);
  };
  const [r, g, b, ink] = rgba("sb-ink");
  const [, , , secondary] = rgba("sb-ink-secondary");
  return { r, g, b, ink, secondary };
};

test("file names wear the sidebar's ink, theme by theme", () => {
  // The panel drew 0.92 white at full alpha on dark, brighter than the
  // sidebar's names beside it.
  const native = (body) => {
    const m = body.match(/\(iTermFilesTreeSidebarInk\)\{ (\d+), (\d+), (\d+), ([0-9.]+), ([0-9.]+) \}/);
    assert.ok(m, body);
    const [r, g, b, ink, secondary] = m.slice(1).map(Number);
    return { r, g, b, ink, secondary };
  };
  const ramp = view.slice(view.indexOf("static iTermFilesTreeSidebarInk iTermFilesTreeSidebarInkForView(NSView *view) {"));
  const branch = (marker) => native(ramp.slice(ramp.indexOf(marker)));
  assert.deepEqual(branch("iTermWorkspacePairedThemeCarbon"), cssInk('[data-theme="carbon"] {'));
  assert.deepEqual(branch("iTermWorkspacePairedThemeGraphite"), cssInk('[data-theme="graphite"] {'));
  assert.deepEqual(branch("iTermFilesTreeUsesLightTheme(view)"), cssInk('[data-theme="light"] {'));
  // Every other theme is dark.
  assert.deepEqual(native(ramp.slice(ramp.lastIndexOf("return (iTermFilesTreeSidebarInk)"))), cssInk('[data-theme="dark"],'));
  // Names use the ink; nothing draws the old fixed white.
  assert.match(view, /cell\.textField\.textColor = iTermFilesTreeInk\(self\);/);
  assert.doesNotMatch(view, /colorWithCalibratedWhite:\(light \? 0\.10 : 0\.92\) alpha:1/);
});

test("one heading, All files, in sentence case; no project title and no Changes", () => {
  assert.match(view, /_heading = \[NSTextField labelWithString:@"All files"\];/);
  assert.match(view, /_heading\.textColor = iTermFilesTreeSecondaryInk\(self\);/);
  assert.doesNotMatch(view, /uppercaseString|_titleLabel|_changesTab|@"Changes"|showChanges/);
  // The Changes mode is gone from the model too, and a saved one is ignored,
  // so no one is left in a view with no way out.
  assert.doesNotMatch(modelHeader, /iTermWorkspaceFilesTreeTab|changeNodes/);
  assert.doesNotMatch(model, /@"tab"|_tab\b|_mutableChangeNodes/);
  // Files still carry their git status in the one view.
  assert.match(model, /_nodesByPath\[entry\[@"path"\]\]\.gitStatus = \[self gitStatusFromXY:entry\[@"xy"\]\];/);
});
