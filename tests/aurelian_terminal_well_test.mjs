// Minimal's terminal well (phase 2, on by default; NoSyncWorkspaceTerminalWell
// NO turns it off): the terminal sits inset in a rounded well of its own
// colour, set into one sheet with the sidebar and header. The geometry is
// covered by ModernTests/iTermWorkspaceTerminalWellTests.m; these are the
// root view's wiring checks.
// Run: node --test tests/aurelian_terminal_well_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const fn = (source, signature) => {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  return source.slice(start, source.indexOf("\n}\n", start) + 2);
};
const metrics = read("sources/TerminalView/iTermWorkspaceChromeMetrics.m");
const root = read("sources/TerminalView/iTermRootTerminalView.m");

test("one home for the well's numbers, on by default", () => {
  assert.match(metrics, /iTermWorkspaceChromeTerminalWellKey = @"NoSyncWorkspaceTerminalWell";/);
  // Unset means on; only an explicit NO turns the well off.
  assert.match(fn(metrics, "BOOL iTermWorkspaceChromeShowsTerminalWell(void) {"),
    /objectForKey:iTermWorkspaceChromeTerminalWellKey\];\n {4}return \[value isKindOfClass:NSNumber\.class\] \? value\.boolValue : YES;/);
  for (const [name, value] of [["Radius", 14], ["Margin", 10], ["Padding", 8]]) {
    assert.match(metrics, new RegExp(`static const CGFloat kTerminalWell${name} = ${value};`));
  }
  // Nothing outside the metrics names a well size.
  assert.doesNotMatch(root, /kTerminalWell(Radius|Margin|Padding)/);
});

test("the terminal is inset into the well, and the column keeps a usable terminal", () => {
  const terminal = fn(root, "- (NSRect)frameByApplyingWorkspaceChromeToTerminalFrame:(NSRect)frame {");
  assert.ok(terminal.indexOf("workspaceMainHeaderHeight") < terminal.indexOf("workspaceTerminalWellInsets"),
    "the well insets after the header has taken its strip");
  assert.match(terminal, /NSMinX\(result\) \+ well\.left,\s*NSMinY\(result\) \+ well\.bottom,/);
  assert.match(fn(root, "- (NSRect)frameByApplyingWorkspaceChromeToFrame:(NSRect)frame {"),
    /terminalWidthAfterLeft - kWorkspaceMinimumTerminalLayoutWidth - well\.left - well\.right/);
  assert.match(fn(root, "- (NSEdgeInsets)workspaceTerminalWellInsets {"), /if \(!\[self workspaceMainHeaderVisible\]\) \{\n {8}return NSEdgeInsetsZero;/);
});

test("code that measures from the terminal's edges measures from its space", () => {
  assert.match(fn(root, "- (NSRect)workspaceLiveTerminalReservationRect {"),
    /NSRect tab = \[self workspaceTerminalSpaceForTerminalFrame:self\.tabView\.frame\];/);
  assert.match(fn(root, "- (CGFloat)workspaceRailContentAlignedTopInset {"),
    /NSMaxY\(space\)/);
  const space = fn(root, "- (NSRect)workspaceTerminalSpaceForTerminalFrame:(NSRect)frame {");
  assert.match(space, /NSMinX\(frame\) - well\.left,\s*NSMinY\(frame\) - well\.bottom,\s*NSWidth\(frame\) \+ well\.left \+ well\.right,\s*NSHeight\(frame\) \+ well\.top \+ well\.bottom/);
});

test("the well is a rounded underlay; the terminal itself is never masked", () => {
  assert.match(root, /_tabView\.postsFrameChangedNotifications = YES;/);
  assert.match(root, /selector:@selector\(workspaceTabViewFrameDidChange:\)\s*name:NSViewFrameDidChangeNotification\s*object:_tabView\]/);
  const well = fn(root, "- (void)layoutWorkspaceTerminalWell {");
  assert.match(well, /addSubview:_workspaceTerminalWellView positioned:NSWindowBelow relativeTo:self\.tabView\]/);
  assert.match(well, /const CGFloat radius = MIN\(iTermWorkspaceTerminalWellRadius\(\), MIN\(NSWidth\(wellFrame\), NSHeight\(wellFrame\)\) \/ 2\);/);
  assert.match(well, /layer\.cornerRadius = radius;/);
  assert.match(well, /NSInsetRect\(self\.tabView\.frame, -padding, -padding\)/);
  // See-through terminals (desktop or a background image) draw themselves.
  assert.match(well, /\(seeThrough \|\| !_backgroundImage\.hidden\) \? NSColor\.clearColor\s*: iTermWorkspaceMainViewBackgroundColorForView\(self, 1\)/);
  assert.match(well, /!_backgroundImage\.hidden/);
  // With hairlines on, the well's edge is the main view's only line.
  assert.match(well, /iTermWorkspaceChromeShowsHairlines\(\) \? 1\.0 \/ MAX\(1, self\.window\.backingScaleFactor\) : 0/);
  assert.doesNotMatch(root, /tabView\.layer\.(cornerRadius|masksToBounds|mask)\b/);
  assert.doesNotMatch(well, /masksToBounds/);
});

test("window sizing counts the well, so fitting the window never shrinks it", () => {
  // Fitting sizes the window as terminal + decoration. The terminal frame
  // already gave up the well's insets; leaving them out of the decoration
  // shrank the window 36x31pt on every fit (a theme change, closing a tab).
  const width = fn(root, "- (CGFloat)workspaceChromeReservedWidthForWindowSizing {");
  assert.match(width, /const NSEdgeInsets well = \[self workspaceTerminalWellInsets\];/);
  assert.match(width, /well\.left \+ well\.right/);
  const height = fn(root, "- (CGFloat)workspaceChromeReservedHeightForWindowSizing {");
  assert.match(height, /\[self workspaceMainHeaderHeight\] \+ well\.top \+ well\.bottom/);
  // The terminal frame takes exactly those insets.
  assert.match(fn(root, "- (NSRect)frameByApplyingWorkspaceChromeToTerminalFrame:(NSRect)frame {"),
    /const NSEdgeInsets well = \[self workspaceTerminalWellInsets\];/);
});

test("a tab switch never repaints the well's margin", () => {
  // Selecting a tab picked the backing by the sessions' brightness, which on a
  // light theme with the system in Dark mode painted the margin near-black.
  const terminal = read("sources/TerminalView/PseudoTerminal.m");
  const guard = terminal.indexOf("if (![_contentView workspaceTerminalWellIsActive]) {");
  assert.ok(guard > 0, "the tab-switch backing is skipped while the well is active");
  for (const write of ["_contentView.color = [NSColor colorWithSRGBRed:170/255.0", "_contentView.color = [NSColor windowBackgroundColor];"]) {
    const at = terminal.indexOf(write);
    assert.ok(at > guard && at < terminal.indexOf("\n    }\n", guard), `${write} sits inside the guard`);
  }
  assert.match(read("sources/TerminalView/iTermRootTerminalView.h"), /- \(BOOL\)workspaceTerminalWellIsActive;/);
});

test("around the well the window is one sheet with the sidebar and header", () => {
  const backing = fn(root, "- (void)setWorkspaceBackingColor:(NSColor *)color {");
  assert.ok(backing.indexOf("workspaceTerminalWellIsActive") < backing.indexOf("revealDesktop"));
  assert.match(backing, /self\.color = \(iTermWorkspaceTransparencyPercentForWindow\(self\.window\) > 0\s*\? NSColor\.clearColor\s*: iTermWorkspaceChromeBackgroundColorForView\(self, iTermWorkspaceAlphaForBaseAlpha\(self, iTermWorkspaceChromeBaseAlphaForView\(self\)\)\)\);/);
  assert.match(fn(root, "- (NSColor *)workspaceMainHeaderBackgroundColor {"), /iTermWorkspaceChromeBackgroundColorForView/);
  assert.match(fn(root, "- (void)updateWorkspaceMainViewTheme {"), /\[self layoutWorkspaceTerminalWell\];/);
});

test("see-through, every point of the window gets exactly one translucent fill", () => {
  // The backing painted the sheet under the sidebar, header, Files and the
  // terminal, so those were denser than the slider said and the terminal was
  // tinted. See-through, the backing paints nothing round the well (above);
  // the margin view paints the sheet round the well and the well its ring.
  const well = fn(root, "- (void)layoutWorkspaceTerminalWell {");
  assert.match(well, /const BOOL seeThrough = transparency > 0;/);
  assert.match(well, /_workspaceTerminalWellRingLayer\.hidden = !seeThrough;\n {4}_workspaceTerminalMarginView\.hidden = !seeThrough;/);
  // The ring: the rounded well minus the terminal, in the terminal's colour at its alpha.
  assert.match(well, /CGPathAddRoundedRect\(ring, NULL, wellBounds, radius, radius\);\n {8}CGPathAddRect\(ring, NULL, NSInsetRect\(wellBounds, padding, padding\)\);/);
  assert.match(well, /_workspaceTerminalWellRingLayer\.fillColor = iTermWorkspaceMainViewBackgroundColorForView\(self, 1\.0 - transparency \/ 100\.0\)\.CGColor;/);
  // The margin: the terminal's space minus the well, in the sheet's colour.
  assert.match(well, /CGPathAddRect\(margin, NULL, spaceBounds\);\n {8}CGPathAddRoundedRect\(margin, NULL, NSOffsetRect\(wellFrame, -NSMinX\(space\), -NSMinY\(space\)\), radius, radius\);/);
  assert.match(root, /_shapeLayer\.fillRule = kCAFillRuleEvenOdd;/);
  assert.match(well, /_workspaceTerminalWellRingLayer\.fillRule = kCAFillRuleEvenOdd;/);
  // Decoration never takes a click, and a resize never animates the shapes.
  const margin = root.slice(root.indexOf("@implementation iTermWorkspaceTerminalMarginView"));
  assert.match(fn(margin, "- (NSView *)hitTest:(NSPoint)point {"), /return nil;/);
  assert.match(well, /\[CATransaction setDisableActions:YES\];[\s\S]*\[CATransaction commit\];/);
  // An expanded sidecar replaces the margin too.
  assert.match(fn(root, "- (void)setWorkspaceColumnReplacedByExpandedSidecar:(BOOL)replaced {"), /_workspaceTerminalWellView, _workspaceTerminalMarginView \}/);
  // The sidecar panel's view paints its fill; its see-through window does not as well.
  assert.equal((root.match(/self\.window\.backgroundColor = self\.window\.opaque \? backgroundColor : NSColor\.clearColor;/g) || []).length, 2);
  assert.doesNotMatch(root, /self\.window\.backgroundColor = backgroundColor;/);
});
