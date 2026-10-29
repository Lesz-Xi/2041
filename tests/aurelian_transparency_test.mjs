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
const formula = /1\.0 - \(CGFloat\)iTermWorkspace\w*TransparencyPercent\(\) \/ 100\.0/;

test("one Transparency rule, in the chrome metrics", () => {
  assert.match(metricsHeader, /double iTermWorkspaceChromeTransparencyPercent\(void\);/);
  assert.match(metricsHeader, /CGFloat iTermWorkspaceChromeAlpha\(CGFloat baseAlpha\);/);
  assert.match(metrics, formula);
  assert.match(metrics, /@"NoSyncWorkspaceTransparency"/);
  // The sidebar and the root view delegate instead of keeping their own copy.
  for (const [name, source] of [["root view", root], ["sidebar", rail]]) {
    assert.doesNotMatch(source, formula, `${name} keeps a private copy of the rule`);
    assert.match(fn(source, "static CGFloat iTermWorkspaceAlphaForBaseAlpha(CGFloat baseAlpha) {"), /return iTermWorkspaceChromeAlpha\(baseAlpha\);/);
    assert.match(fn(source, "static double iTermWorkspaceTransparencyPercent(void) {"), /return iTermWorkspaceChromeTransparencyPercent\(\);/);
  }
});

test("the Files panel is thinned like the sidebar", () => {
  const background = fn(files, "static NSColor *iTermFilesTreeBackground(NSView *view) {");
  assert.match(background, /const CGFloat alpha = iTermWorkspaceChromeAlpha\(light \? 0\.98 : 1\.0\);/);
  assert.match(background, /iTermWorkspacePairedThemeRailColor\(theme, alpha\)/);
  assert.doesNotMatch(background, /alpha:1\]|RailColor\(theme, 1\)/, "no opaque branch left");
  // The sidebar uses the same base.
  assert.match(rail, /iTermWorkspaceAlphaForBaseAlpha\(lightTheme \? 0\.98 : 1\.0\)/);
  // Moving the slider repaints the panel (it posts the chrome-theme change).
  assert.match(rail, /iTermWorkspaceSetTransparencyPercent[\s\S]*?postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification/);
  assert.match(fn(files, "- (void)applyChromeAppearance {"), /\[self setNeedsDisplay:YES\];/);
});
