// The main header strip (after Conductor) and the shared "Open in" target that
// also drives ⌘-click on paths. Source-level checks in the style of the other
// Aurelian node tests; the open-target model itself is exercised natively.
// Run: node --test tests/aurelian_main_header_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const header = read("sources/TerminalView/iTermWorkspaceMainHeaderView.m");
const overlay = read("sources/TerminalView/iTermTitlebarOverlayView.m");
const target = read("sources/TerminalView/iTermWorkspaceOpenTarget.m");
const helper = read("sources/SemanticHistory/iTermURLActionHelper.m");
const terminal = read("sources/TerminalView/PseudoTerminal.m");
const project = read("iTerm2.xcodeproj/project.pbxproj");
const sidebarHtml = read("sources/Browser/Sidebar/sidebar.html");
const sidebarCss = read("sources/Browser/Shared/tokens.css") + read("sources/Browser/Sidebar/sidebar.css");

test("every terminal frame is placed under the header", () => {
  assert.doesNotMatch(root, /tabView(?: setFrame:|\.frame = )\[self frameByApplyingWorkspaceChromeToFrame:outputs\.tabViewFrame\]/);
  assert.equal((root.match(/frameByApplyingWorkspaceChromeToTerminalFrame:outputs\.tabViewFrame/g) ?? []).length, 5);
  assert.match(root, /workspaceLiveTerminalReservationRect \{[\s\S]*?return \[self frameByApplyingWorkspaceChromeToTerminalFrame:proposed\];/);
});

test("the header reservation is a clamp, so live resize cannot shrink the terminal twice", () => {
  const body = root.slice(root.indexOf("- (NSRect)frameByApplyingWorkspaceChromeToTerminalFrame:"));
  assert.match(body, /const CGFloat top = NSHeight\(self\.bounds\) - headerHeight - \[self workspaceMainHeaderTopStatusBarHeight\];\s*if \(NSMaxY\(result\) > top\) \{\s*result\.size\.height = MAX\(0, top - NSMinY\(result\)\);/);
  assert.match(root, /static const CGFloat kWorkspaceMainHeaderHeight = 33;/);
});

test("a shared status bar at the top hangs under the header, not under its paint", () => {
  // Regression: the status bar was placed at the window top behind the header,
  // while window sizing still counted both heights, leaving the terminal a
  // status bar's height of empty space.
  assert.match(root, /- \(CGFloat\)workspaceMainHeaderTopStatusBarHeight \{\s*if \(!\[self workspaceMainHeaderVisible\] \|\|\s*!\[_delegate rootTerminalViewSharedStatusBarViewController\] \|\|\s*\[iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition\] != iTermStatusBarPositionTop\) \{\s*return 0;\s*\}\s*return iTermGetStatusBarHeight\(\);/);
  const statusBar = root.slice(root.indexOf("- (NSRect)frameByApplyingWorkspaceChromeToStatusBarFrame:"));
  assert.match(statusBar, /const CGFloat top = NSHeight\(self\.bounds\) - \[self workspaceMainHeaderHeight\];\s*result\.origin\.y = MIN\(NSMinY\(result\), top - NSHeight\(result\)\);/);
  const layout = root.slice(root.indexOf("- (void)layoutStatusBarWithOutputs:"));
  assert.match(layout, /NSRect statusBarFrame = \[self frameByApplyingWorkspaceChromeToStatusBarFrame:outputs\.statusBarFrame\];/);
});

test("window sizing counts the header as decoration (otherwise every fit shrinks the window by it)", () => {
  // Regression: without this, fitting the window to the terminal collapsed it
  // to a strip exactly one header tall.
  assert.match(terminal, /- \(NSSize\)windowDecorationSize \{[\s\S]*?decorationSize\.height \+= _contentView\.workspaceChromeReservedHeightForWindowSizing;[\s\S]*?frameRectForContentRect/);
  // The header, plus the well's insets (aurelian_terminal_well_test.mjs).
  assert.match(root, /- \(CGFloat\)workspaceChromeReservedHeightForWindowSizing \{[\s\S]*?return \[self workspaceMainHeaderHeight\] \+ /);
});

test("the header never paints outside its strip", () => {
  // Regression: filling the raw dirty rect painted rail chrome over the whole
  // window, hiding the terminal and the sidebar (views no longer clip to their
  // bounds by default).
  const draw = header.slice(header.indexOf("#pragma mark - Drawing"), header.indexOf("#pragma mark - Actions"));
  assert.doesNotMatch(draw, /NSRectFill\(dirtyRect\)/);
  assert.match(draw, /NSRectFill\(NSIntersectionRect\(dirtyRect, self\.bounds\)\);/);
  assert.match(header, /if \(@available\(macOS 14, \*\)\) \{\s*self\.clipsToBounds = YES;\s*\}/);
});

test("the header is on by default and NoSyncWorkspaceMainHeader = NO hides it", () => {
  assert.match(root, /- \(BOOL\)workspaceMainHeaderVisible \{\s*NSNumber \*enabled = \[\[iTermUserDefaults userDefaults\] objectForKey:@"NoSyncWorkspaceMainHeader"\];\s*return \(\(enabled == nil \|\| enabled\.boolValue\) &&/);
  assert.doesNotMatch(root + header, /NoSyncWorkspaceMainHeaderDebug/);
});

test("the sidecar toggle lives in the header and the header sits below the titlebar overlay", () => {
  assert.match(root, /_workspaceMainHeaderView\.trailingAccessoryView = self\.workspaceSidecarToggleButton;/);
  assert.match(root, /addSubview:_workspaceMainHeaderView positioned:NSWindowAbove relativeTo:self\.tabView\]/);
  // The line under the strip is one of the structural lines the Hairlines
  // switch draws (tests/aurelian_hairlines_test.mjs).
  assert.match(header, /With hairlines on, a line closes the strip off from the terminal below\./);
});

test("choosing an app in the menu only selects it; nothing opens", () => {
  const choose = header.slice(header.indexOf("- (void)chooseTarget:"), header.indexOf("- (void)copyCurrentDirectory:"));
  assert.match(choose, /iTermWorkspaceOpenTargetSetCurrent\(target\);/);
  assert.doesNotMatch(choose, /iTermWorkspaceOpenTargetOpenPath/);
});

test("the menu offers exactly Finder, Xcode, Antigravity and Preview, then Copy Path", () => {
  assert.match(target, /return @\[ iTermWorkspaceOpenTargetFinder,\s*iTermWorkspaceOpenTargetXcode,\s*iTermWorkspaceOpenTargetAntigravity,\s*iTermWorkspaceOpenTargetPreview \];/);
  assert.match(target, /@"com\.apple\.dt\.Xcode"/);
  assert.match(target, /@"com\.google\.antigravity"/);
  assert.match(header, /copyPath\.title = @"Copy Path";/);
  assert.match(header, /item\.enabled = iTermWorkspaceOpenTargetIsAvailable\(target\);/);
});

test("the dropdown is the window's own thin surface, not a numbered system menu", () => {
  assert.doesNotMatch(header, /NSMenuItem|keyEquivalent|popUpMenuPositioningItem/);
  assert.match(header, /static const CGFloat kMenuRowHeight = 26;/);
  assert.match(header, /static const CGFloat kMenuCornerRadius = 8;/);
  assert.match(header, /layer\.borderWidth = 1\.0 \/ MAX\(1, self\.window\.backingScaleFactor\);/);
  assert.match(header, /return iTermWorkspacePairedThemeCardColor\(theme\);|workspaceMainHeaderMenuSurfaceColor\]/);
  assert.match(root, /- \(NSColor \*\)workspaceMainHeaderMenuSurfaceColor \{[\s\S]*?iTermWorkspacePairedThemeCardColor\(theme\)/);
  // The current app is marked by a single ink dot, not a checkmark column.
  assert.match(header, /if \(item\.current\) \{\s*\[self\.inkColor setFill\];\s*\[\[NSBezierPath bezierPathWithOvalInRect:/);
});

test("the dropdown never takes focus from the terminal and closes like a menu", () => {
  assert.match(header, /- \(BOOL\)canBecomeKeyWindow \{\s*return NO;/);
  assert.match(header, /case 53:  \/\/ Escape\s*\[self closeTargetMenu\];\s*return nil;/);
  assert.match(header, /NSWindowDidResignKeyNotification object:self\.window/);
  assert.match(header, /NSApplicationDidResignActiveNotification/);
  assert.match(header, /accessibilityDisplayShouldReduceMotion/);
  assert.match(header, /return NSAccessibilityMenuRole;/);
  assert.match(header, /element\.accessibilityRole = NSAccessibilityMenuItemRole;/);
});

test("⌘-click on detected paths and on file:// links goes to the open target first", () => {
  assert.match(helper, /case kURLActionOpenExistingFile: \{[\s\S]*?if \(\[self openPathWithWorkspaceTarget:action\.fullPath lineNumber:action\.lineNumber\]\) \{\s*break;\s*\}[\s\S]*?openSemanticHistoryPath:action\.fullPath/);
  assert.match(helper, /if \(url\.isFileURL && \[self openPathWithWorkspaceTarget:url\.path lineNumber:url\.fragment\]\) \{\s*return;\s*\}/);
  assert.match(helper, /conformsToProtocol:@protocol\(iTermWorkspaceOpenTargetHost\)\]\) \{\s*return NO;/);
  assert.match(terminal, /iTermWorkspaceRailViewDelegate,\s*iTermWorkspaceOpenTargetHost,/);
  assert.match(terminal, /- \(void\)workspaceOpenTargetPreviewFileAtPath:\(NSString \*\)path \{/);
});

test("the open target never overrides a chosen Semantic History action or a line number", () => {
  // Regression: ⌘-click on `main.c:42` opened a preview at the top of the file
  // and ignored a profile's "open with editor" or "run command" choice.
  const route = helper.slice(helper.indexOf("- (BOOL)openPathWithWorkspaceTarget:(NSString *)path lineNumber:(NSString *)lineNumber {"),
                             helper.indexOf("- (void)openURL:(NSURL *)url"));
  assert.match(route, /if \(lineNumber\.length\) \{\s*return NO;\s*\}/);
  assert.match(route, /NSString \*configured = \[NSString castFrom:self\.semanticHistoryController\.prefs\[kSemanticHistoryActionKey\]\];\s*if \(configured && !\[configured isEqualToString:kSemanticHistoryBestEditorAction\]\) \{\s*return NO;\s*\}/);
  // Both gates come before anything is opened.
  assert.ok(route.indexOf("lineNumber.length") < route.indexOf("iTermWorkspaceOpenTargetOpenPath("));
  assert.ok(route.indexOf("kSemanticHistoryBestEditorAction") < route.indexOf("iTermWorkspaceOpenTargetOpenPath("));
});

test("both new modules are compiled into the app", () => {
  for (const name of ["iTermWorkspaceOpenTarget", "iTermWorkspaceMainHeaderView"]) {
    const buildFile = new RegExp(`(\\w+) /\\* ${name}\\.m in Sources \\*/ = \\{isa = PBXBuildFile`);
    const match = project.match(buildFile);
    assert.ok(match, `${name}.m has a build file`);
    assert.match(project, new RegExp(`\\t\\t\\t\\t${match[1]} /\\* ${name}\\.m in Sources \\*/,`));
  }
});

test("a closed sidebar is gone: no compact strip, the terminal takes the width", () => {
  assert.match(root, /- \(CGFloat\)workspaceRailWidth \{[\s\S]*?if \(!self\.shouldShowWorkspaceRail\) \{[\s\S]*?return 0;\s*\}/);
  assert.doesNotMatch(root.slice(root.indexOf("- (CGFloat)workspaceRailWidth {"), root.indexOf("- (CGFloat)constrainedWorkspaceFilesTreeWidthForPreferredWidth:")), /kWorkspaceRailCompactWidth/);
});

test("the sidebar toggle stays beside the window buttons, open or closed", () => {
  const layout = root.slice(root.indexOf("- (void)layoutWorkspaceRailRevealButton {"), root.indexOf("- (NSColor *)workspaceMainHeaderHairlineColor {"));
  assert.match(layout, /button\.hidden = _workspaceDesignLabBackFaceActive;/);
  assert.doesNotMatch(layout, /const BOOL hidden = YES;/);
  assert.match(layout, /haveStoplights\s*\? \[self titlebarOverlayContentInsets\]\.left \+ \[self titlebarOverlayCornerWidth\]\s*: 8/);
  assert.match(root, /toggle\.panelOnLeadingEdge = YES;/);
  assert.match(root, /self\.shouldShowWorkspaceRail \? @"Hide Workspace Sidebar" : @"Show Workspace Sidebar"/);
  // The web sidebar no longer carries its own collapse button.
  assert.doesNotMatch(sidebarHtml, /id="collapse"/);
  assert.match(sidebarCss, /\.topbar-right \{[^}]*margin-left: auto;/);
});

test("the sidebar ends on its own full-height hairline, the header's line", () => {
  assert.match(root, /@implementation iTermWorkspaceEdgeHairlineView[\s\S]*?- \(NSView \*\)hitTest:\(NSPoint\)point \{\s*return nil;/);
  assert.match(root, /_workspaceLeftChromeEdgeView\.frame = NSMakeRect\(leftChrome - pixel, 0, pixel, NSHeight\(self\.bounds\)\);/);
  assert.match(root, /_workspaceLeftChromeEdgeView\.color = \[self workspaceMainHeaderHairlineColor\];/);
  assert.match(header, /\[\[self\.delegate workspaceMainHeaderHairlineColor\] set\];/);
  // Files-tree drags move the edge too.
  assert.match(root, /\[self layoutWorkspaceFilesTree\];\s*\[self layoutWorkspaceLeftChromeEdge\];\s*\[self applyLiveWorkspaceChromeReservation\];/);
});

test("the window buttons sit at the window's leading corner, beside the sidebar toggle", () => {
  // With the header showing, the overlay's corner starts at the window edge,
  // not after the sidebar, and shares the header band's center line.
  assert.match(root, /- \(NSEdgeInsets\)titlebarOverlayContentInsets \{[\s\S]*?\[self workspaceMainHeaderVisible\]\s*\? 0/);
  assert.match(root, /- \(NSRect\)frameForTitlebarOverlay \{[\s\S]*?\? kWorkspaceMainHeaderHeight/);
  assert.match(root, /_titlebarOverlayView\.alwaysRevealed = \(\[self workspaceMainHeaderVisible\] &&\s*!\[self\.delegate anyFullScreen\]\);/);
  assert.match(root, /\[self titlebarOverlayContentInsets\]\.left \+ \[self titlebarOverlayCornerWidth\]/);
  assert.match(root, /buttonY = NSHeight\(self\.bounds\) - kWorkspaceMainHeaderHeight \/ 2\.0 - buttonHeight \/ 2\.0;/);
  // The corner paints nothing over the band (a second translucent coat showed as a patch).
  assert.match(root, /- \(NSColor \*\)titlebarOverlayBackgroundColor \{\s*if \(\[self workspaceMainHeaderVisible\]\) \{[\s\S]*?return NSColor\.clearColor;/);
  // Always-revealed survives hover; leaving overlay mode still conceals.
  assert.match(overlay, /- \(void\)concealAnimated \{\s*if \(!_revealed \|\| _alwaysRevealed\) \{/);
  assert.match(overlay, /- \(void\)concealImmediately \{\s*_alwaysRevealed = NO;/);
});

test("the window buttons sit level with the toggles, one button's gap from the sidebar toggle", () => {
  assert.match(root, /buttons\.origin\.y = \[self retinaRound:NSHeight\(overlayFill\) \/ 2\.0 - NSMidY\(circles\)\];/);
  assert.match(root, /return ceil\(NSMinX\(_standardWindowButtonsView\.frame\) \+ NSMaxX\(circles\) - leading\) \+ 2;/);
  assert.match(root, /\/\/ The sidebar toggle is placed from the buttons just laid out\.\s*\[self layoutWorkspaceRailRevealButton\];/);
});

test("edge toggles are the same thin glyph, mirrored, in ink that reads on the chrome", () => {
  // Ink follows the surface the toggle sits on, not the terminal's theme.
  assert.match(root, /- \(NSColor \*\)workspaceEdgeToggleGlyphColorOnChrome:\(BOOL\)onChrome \{[\s\S]*?const BOOL lightChrome = iTermWorkspaceChromeUsesLightThemeForView\(self\);/);
  assert.match(root, /button\.glyphColor = \[self workspaceEdgeToggleGlyphColorOnChrome:\[self workspaceMainHeaderVisible\]\];/);
  // One static glyph: outline and divider, no state fill, no motion.
  assert.match(root, /button\.panelOnLeadingEdge = NO;/);
  assert.match(root, /toggle\.panelOnLeadingEdge = YES;/);
  assert.doesNotMatch(root, /panelOpenProgress|setPanelOpen/);
  // One sidecar toggle, never two: while the sidecar shows its own hide button
  // (in the window's top-right corner, where the header's toggle was), the
  // header's steps aside; during a file preview the sidecar hides its button
  // and the header's stays, so the sidecar can always be closed.
  assert.match(root, /self\.workspaceSidecarToggleButton\.hidden = \(_workspaceDesignLabBackFaceActive \|\|\s*\[self workspaceSidecarShowsItsOwnHideButton\]\);\s*self\.workspaceSidecarToggleButton\.frame = NSMakeRect\(0, 0, buttonWidth, buttonHeight\);/);
  assert.match(root, /- \(BOOL\)workspaceSidecarShowsItsOwnHideButton \{\s*return \(self\.shouldShowWorkspaceSidecar &&\s*self\.workspaceSidecarView != nil &&\s*!\[self\.workspaceSidecarView filePreviewActive\]\);/);
  assert.match(root, /_toggleButton\.hidden = previewing;/, "the sidecar's own button hides exactly while previewing");
  // Each change to the preview re-lays the header, so the swap is immediate.
  const notified = root.match(/\[self\.delegate workspaceSidecarViewDidChangeFilePreview:self\];/g) ?? [];
  assert.equal(notified.length, 5, "show, show again, hide, a mode switch away, and the document chip");
  assert.match(root, /- \(void\)workspaceSidecarViewDidChangeFilePreview:\(iTermWorkspaceSidecarView \*\)sidecarView \{\s*\[self layoutWorkspaceSidecar\];/);
});
