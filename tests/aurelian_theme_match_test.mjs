// The terminal main view follows the Appearance unless a terminal theme is
// chosen: each Appearance's own terminal sits one tonal step from its sheet,
// brighter on light Appearances and deeper on dark ones. The mapping itself is
// covered by ModernTests/iTermWorkspaceThemeMatchTests.m.
// Run: node --test tests/aurelian_theme_match_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const fn = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};
const paired = read("sources/TerminalView/iTermWorkspacePairedTheme.m");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");

test("one rule: every reader of the main view's theme resolves it in one place", () => {
  for (const path of ["sources/PTYSession/PTYSession.m", "sources/TerminalView/iTermRootTerminalView.m",
    "sources/TerminalView/iTermWorkspaceRailView.m"]) {
    assert.match(fn(read(path), "static NSString *iTermWorkspaceMainViewCurrentTheme(void) {"),
      /return iTermWorkspaceMainViewResolvedTheme\(\);/, path);
  }
  // A terminal program is told the resolved theme by the name its contract knows
  // (Sumi's Paper as white; iTermWorkspaceThemeNameForEnvironment).
  assert.match(fn(read("sources/SessionCreation/iTermSessionFactory.m"), "static NSString *iTermWorkspaceMainViewThemeForEnvironment(void) {"),
    /return iTermWorkspaceThemeNameForEnvironment\(iTermWorkspaceMainViewResolvedTheme\(\)\);/);
  // No copy keeps its own fallback.
  for (const path of ["sources/PTYSession/PTYSession.m", "sources/SessionCreation/iTermSessionFactory.m",
    "sources/TerminalView/iTermRootTerminalView.m", "sources/TerminalView/iTermWorkspaceRailView.m"]) {
    assert.doesNotMatch(read(path), /legacyTheme/, path);
  }
});

test("Settings offers Match Appearance first and shows the choice", () => {
  // The gear's menu became Settings › Terminal › Colours (plan 2026-12-15, Phase 3).
  assert.match(fn(rail, "NSArray<NSString *> *iTermWorkspaceSettingsMainViewThemes(void) {"),
    /return \[@\[ iTermWorkspaceMainViewThemeMatchAppearance,/);
  assert.match(fn(rail, "NSString *iTermWorkspaceSettingsMainViewTheme(void) {"), /return iTermWorkspaceMainViewThemeChoice\(\);/);
  assert.match(fn(rail, "void iTermWorkspaceSettingsSetMainViewTheme(NSString *theme) {"), /iTermWorkspaceMainViewSetCurrentTheme\(theme\);/);
  assert.match(fn(rail, "static void iTermWorkspaceMainViewSetCurrentTheme(NSString *theme) {"),
    /\[theme isEqualToString:iTermWorkspaceMainViewThemeMatchAppearance\]/);
  // A whole-window theme leaves the main view following the Appearance.
  assert.match(fn(rail, "static void iTermWorkspaceSetPairedTheme(NSString *theme) {"),
    /setObject:iTermWorkspaceMainViewThemeMatchAppearance\s*forKey:iTermWorkspaceMainViewThemePreferenceKey/);
});

test("each Appearance's terminal is one tonal step from its sheet", () => {
  const rgbAfter = (source, marker) => {
    const at = source.indexOf(marker);
    assert.notEqual(at, -1, marker);
    const m = source.slice(at).match(/Red:(\d+)\.0 \/ 255\.0\s*green:(\d+)\.0 \/ 255\.0\s*blue:(\d+)\.0 \/ 255\.0/);
    return [Number(m[1]), Number(m[2]), Number(m[3])];
  };
  const hexOf = (ramp, field) => {
    const block = paired.slice(paired.indexOf(ramp));
    const m = block.match(new RegExp(`\\.${field} = 0x([0-9A-F]{6})`));
    return [0, 2, 4].map((i) => parseInt(m[1].slice(i, i + 2), 16));
  };
  const chrome = fn(root, "static NSColor *iTermWorkspaceChromeBackgroundColorForView(NSView *view, CGFloat alpha) {");
  const ground = fn(root, "static NSColor *iTermWorkspaceMainViewBackgroundColorForView(NSView *view, CGFloat alpha) {");
  const luminance = ([r, g, b]) => [r, g, b]
    .map((v) => v / 255).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4))
    .reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0);
  const pairs = [
    ["Material Light", rgbAfter(chrome, "iTermWorkspaceChromeThemeMaterialLight]"), rgbAfter(ground, "iTermWorkspaceMainViewThemeWhite]")],
    ["Material Dark", rgbAfter(chrome, "iTermWorkspaceChromeThemeMaterialDark]"), rgbAfter(ground, "iTermWorkspaceMainViewThemeBlack]")],
    ["Graphite", hexOf("iTermWorkspacePairedThemeGraphiteRamp", "rail"), hexOf("iTermWorkspacePairedThemeGraphiteRamp", "ground")],
    ["Carbon", hexOf("iTermWorkspacePairedThemeCarbonRamp", "rail"), hexOf("iTermWorkspacePairedThemeCarbonRamp", "ground")],
  ];
  for (const [name, sheet, well] of pairs) {
    const [s, w] = [luminance(sheet), luminance(well)];
    if (s > 0.5) {
      assert.ok(w > s, `${name}: the well is brighter than a light sheet`);
    } else {
      assert.ok(w < s, `${name}: the well is deeper than a dark sheet`);
    }
    const ratio = (Math.max(s, w) + 0.05) / (Math.min(s, w) + 0.05);
    assert.ok(ratio >= 1.04, `${name}: a visible step (${ratio.toFixed(3)})`);
  }
  // And the mapping names those terminals.
  const map = fn(paired, "NSString *iTermWorkspaceMainViewThemeForAppearance(NSString * _Nullable appearance, BOOL systemIsDark) {");
  assert.match(map, /@"material-light"\][^}]*return @"white";/);
  assert.match(map, /@"material-dark"\][^}]*return @"black";/);
  assert.match(map, /iTermWorkspaceThemeIsPaired\(appearance\)\) \{\n {8}return appearance;/);
});
