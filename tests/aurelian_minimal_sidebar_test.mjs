// Minimal, phase 3: the sidebar sits on the window's sheet. The project glyph
// has no tile, sections are separated by space, and the sidebar's colour is
// the sheet's, so it reads as one surface with the header and the area round
// the terminal well. Source-level checks.
// Run: node --test tests/aurelian_minimal_sidebar_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const css = read("sources/Browser/Shared/tokens.css") + read("sources/Browser/Sidebar/sidebar.css");
const rule = (selector) => {
  const start = css.indexOf(`\n${selector} {`);
  assert.notEqual(start, -1, `missing ${selector}`);
  return css.slice(start, css.indexOf("}", start));
};
const fn = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};

test("the project's >_ glyph sits on the sheet, not on a tile", () => {
  assert.match(rule(".project-header .chevron"), /background: transparent;/);
});

test("sections are separated by space, and a rule never changes the gap", () => {
  assert.match(rule(".rail-rule"), /height: 1px;\n {2}margin: 9px 16px 11px;/);
  assert.match(rule(".section.loose"), /margin-top: 13px;\n {2}padding-top: 13px;/);
  assert.match(rule(".script-section"), /margin-top: 13px;\n {2}padding-top: 11px;/);
  // Hairlines off clears the rules' colour; nothing removes or resizes them.
  assert.doesNotMatch(css, /data-hairlines="off"/);
  assert.doesNotMatch(css, /\.rail-rule[^{]*\{[^}]*display:\s*none/);
});

test("the sidebar and the sheet round the well are one colour", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const railDraw = fn(rail, "- (void)drawRect:(NSRect)dirtyRect {\n    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);");
  assert.match(railDraw, /iTermWorkspaceChromeBackgroundColorForView\(self, iTermWorkspaceAlphaForBaseAlpha\(self, lightTheme \? 0\.98 : 1\.0\)\)/);
  assert.match(root, /static CGFloat iTermWorkspaceChromeBaseAlphaForView\(NSView \*view\) \{\n {4}return iTermWorkspaceChromeUsesLightThemeForView\(view\) \? 0\.98 : 1\.0;/);
  assert.match(fn(root, "- (void)setWorkspaceBackingColor:(NSColor *)color {"),
    /iTermWorkspaceChromeBackgroundColorForView\(self, iTermWorkspaceAlphaForBaseAlpha\(self, iTermWorkspaceChromeBaseAlphaForView\(self\)\)\)/);
  assert.match(fn(root, "- (NSColor *)workspaceMainHeaderBackgroundColor {"),
    /iTermWorkspaceChromeBackgroundColorForView\(self,\s*iTermWorkspaceAlphaForBaseAlpha\(self, iTermWorkspaceChromeBaseAlphaForView\(self\)\)\)/);
});
