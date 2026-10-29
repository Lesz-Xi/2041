// 2041 has one tab style, Minimal. Regular (iTerm2's classic tab bar, offered
// as Regular, Light, Dark and their high-contrast forms) and Compact are gone
// from every place that could choose them, and whatever is stored reads as
// Minimal. Source-level checks.
// Run: node --test tests/aurelian_tab_style_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const fn = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};

test("the workspace settings menu has no tab style to choose", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.doesNotMatch(rail, /Terminal tab style/);
  assert.doesNotMatch(rail, /TerminalTabStyle|kPreferenceKeyTabStyle|TAB_STYLE_/);
  // Where the tab styles were, the menu now ends with the Hairlines switch
  // (tests/aurelian_hairlines_test.mjs).
  assert.match(fn(rail, "- (NSMenu *)workspaceSettingsMenu {"), /\[menu addItem:\[self workspaceHairlinesMenuItem\]\];\n {4}return menu;/);
});

test("Settings > Appearance hides the tab style row", () => {
  const nib = read("sources/Settings/PreferencePanel.xib");
  const at = nib.indexOf('id="uFJ-bZ-kag"');
  const popupStart = nib.lastIndexOf("<popUpButton", at);
  const popup = nib.slice(popupStart, nib.indexOf("</popUpButton>", at));
  assert.match(popup, /^<popUpButton hidden="YES"/);
  const items = [...popup.matchAll(/<menuItem ([^>]*)\/>/g)].map((m) => m[1]);
  assert.deepEqual(items.map((attrs) => attrs.match(/title="([^"]*)"/)?.[1]), ["Minimal"]);
  assert.match(nib, /<textField hidden="YES" [^>]*id="ThU-HR-f8F">/);
  assert.match(nib, /<outlet property="_tabStyleLabel" destination="ThU-HR-f8F"/);

  const appearance = read("sources/Settings/AppearancePreferencesViewController.m");
  assert.doesNotMatch(appearance, /defineControl:_tabStyle/);
  assert.doesNotMatch(appearance, /TAB_STYLE_/);
});

test("whatever is stored reads as Minimal", () => {
  const prefs = read("sources/Settings/iTermPreferences.m");
  assert.match(prefs, /\n {18}kPreferenceKeyTabStyle: @\(TAB_STYLE_MINIMAL\),/);
  assert.match(fn(prefs, "+ (NSNumber *)computedTabStyle {"), /^\+ \(NSNumber \*\)computedTabStyle \{\n {4}return @\(TAB_STYLE_MINIMAL\);\n\}/);
  // Every reader goes through the computed value; nothing reads the raw key.
  assert.doesNotMatch(prefs, /objectForKey:kPreferenceKeyTabStyle\]/);
});
