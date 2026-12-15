// 2O41 speaks for itself: its app menu, About card and Field Guide make only
// claims that are true of this build, credit iTerm2 once, and never point an
// updater at iTerm2's servers. Source-level checks; nothing here runs the app.
// Run: node --test tests/aurelian_identity_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const menu = read("sources/MainMenu/MainMenu.xib");
const mangler = read("sources/MainMenu/MainMenuMangler.swift");
const delegate = read("sources/AppKit/iTermApplicationDelegate.m");
const launch = read("sources/AppLaunch/iTermLaunchExperienceController.m");
const general = read("sources/Settings/GeneralPreferencesViewController.m");
const controller = read("sources/iTermController/iTermController.m");
const devPlist = read("plists/dev-iTerm2.plist");
const stamp = read("tools/stamp-build-identity");
const makefile = read("Makefile");
const identity = read("sources/AboutWindow/iTermAurelianIdentity.m");
const project = read("iTerm2.xcodeproj/project.pbxproj");

const appMenu = menu.slice(menu.indexOf('<menu key="submenu" title="Sumi" systemMenu="apple"'),
                           menu.indexOf('<menuItem title="Shell"'));

test("the app menu has no updater and no tip of the day", () => {
  assert.doesNotMatch(menu, /Check for Updates/);
  assert.doesNotMatch(menu, /customClass="SUUpdater"/);
  assert.doesNotMatch(menu, /property="suUpdater"/);
  assert.doesNotMatch(menu, /Show Tip of the Day|showTipOfTheDay:|_showTipOfTheDay/);
  assert.doesNotMatch(delegate, /checkForUpdatesFromMenu|Check For Updates|iTermTipController|suUpdater/);
});

test("the Field Guide takes the tip's place and opens only from the menu", () => {
  assert.match(appMenu, /<menuItem title="Field Guide" identifier="Field Guide"[^>]*>\s*<connections>\s*<action selector="showFieldGuide:"/);
  assert.match(delegate, /- \(IBAction\)showFieldGuide:\(id\)sender \{\n    \[\[iTermAurelianFieldGuideWindowController sharedInstance\] showWindow:self\];/);
  // Never scheduled: the launch path neither picks nor starts iTerm2's tips.
  assert.doesNotMatch(launch, /iTermTipController/);
  const preferred = launch.slice(launch.indexOf("+ (iTermLaunchExperienceChoice)preferredChoice"), launch.indexOf("+ (void)quellAnnoyancesForDays"));
  assert.doesNotMatch(preferred, /return iTermLaunchExperienceChoiceTipOfTheDay/);
  assert.doesNotMatch(launch, /SUUpdater/);
});

test("diagnostics live in one submenu, and the icon map matches the menu", () => {
  const diagnostics = appMenu.slice(appMenu.indexOf('<menuItem title="Diagnostics"'), appMenu.indexOf('<menuItem title="Settings..."'));
  for (const action of ["debugLogging:", "copyPerformanceStats:", "captureNextMetalFrame:"]) {
    assert.match(diagnostics, new RegExp(`selector="${action}"`), action);
    assert.equal(appMenu.split(`selector="${action}"`).length, 2, `${action} appears once`);
  }
  assert.match(delegate, /NSMenu \*diagnostics = \[\[appMenu itemWithTitle:@"Diagnostics"\] submenu\] \?: appMenu;/);
  // MainMenuMangler fatal-errors in debug builds on a stale key, or on an
  // icon for a submenu item.
  assert.match(mangler, /"Field Guide": "map",/);
  assert.doesNotMatch(mangler, /"Show Tip of the Day"|"Check For Updates…"|"Diagnostics"/);
});

test("no update feed anywhere: plist, saved settings, Settings pane", () => {
  assert.doesNotMatch(devPlist, /iterm2\.com|SUFeedURL|SUPublicEDKey/);
  for (const key of ["SUFeedURLForFinal", "SUFeedURLForTesting", "SUPublicEDKey"]) {
    assert.match(stamp, new RegExp(`\\b${key}\\b`), `stamp drops ${key}`);
  }
  const refresh = controller.slice(controller.indexOf("- (void)refreshSoftwareUpdateUserDefaults"), controller.indexOf("- (BOOL)selectionRespectsSoftBoundaries"));
  assert.match(refresh, /removeObjectForKey:@"SUFeedURL"\]/);
  assert.doesNotMatch(refresh, /setObject:/);
  assert.match(general, /\[self removeTabContainingView:_checkUpdate\];/);
  assert.doesNotMatch(general, /defineControl:_checkUpdate|defineControl:_checkTestRelease/);
});

test("the build is stamped with its commit, read-only, before Xcode runs", () => {
  assert.match(stamp, /git --no-optional-locks rev-parse --short HEAD/);
  assert.match(stamp, /git --no-optional-locks diff --quiet HEAD --/);
  assert.match(stamp, /if cmp -s "\$work" "\$plist"; then/);
  // Claude's Agent SDK is staged alongside (chat-mode plan, Phase 4).
  assert.match(makefile, /^Development: check-swift-abi build-identity stage-agent-sdk$/m);
  assert.match(makefile, /^Deployment: check-swift-abi build-identity stage-agent-sdk$/m);
  assert.match(makefile, /^build-identity:\n\t@tools\/stamp-build-identity$/m);
});

test("the About card is 2O41's, and credits iTerm2 once", () => {
  assert.match(delegate, /\[\[iTermAurelianAboutWindowController sharedInstance\] showWindow:self\];/);
  assert.doesNotMatch(delegate, /iTermAboutWindowController/);
  assert.doesNotMatch(identity, /iterm2\.com|Patreon|Sponsor/i);
  assert.match(identity, /@"AurelianBuildCommit"/);
  assert.match(identity, /https:\/\/github\.com\/Lesz-Xi\/2041/);
  assert.match(identity, /Based on iTerm2 %@ by George Nachman and contributors\./);
  assert.match(identity, /@"GNU GPL v2"/);
  assert.equal(identity.split("George Nachman").length, 2, "the lineage is named once");
});

test("the identity module is compiled into the app", () => {
  assert.match(project, /A6F1LES00000000000000D2 \/\* iTermAurelianIdentity\.m in Sources \*\/ = \{isa = PBXBuildFile; fileRef = A6F1LES00000000000000D1/);
  assert.match(project, /\t\t\t\tA6F1LES00000000000000D2 \/\* iTermAurelianIdentity\.m in Sources \*\/,\n/);
});

// Every Field Guide entry, keyed by its gesture as written in the source,
// with the code that makes it true. A new entry without proof, or a gesture
// whose code is gone, fails here.
const proofs = {
  "⌘B": ["sources/MainMenu/MainMenu.xib", '<menuItem title="Show Workspace Sidebar" keyEquivalent="b"'],
  "⌃⌘S": ["sources/MainMenu/MainMenu.xib", '<menuItem title="Show Workspace Sidecar" keyEquivalent="s" identifier="Show Workspace Sidecar" id="workspace-sidecar-toggle">\n                                <modifierMask key="keyEquivalentModifierMask" control="YES" command="YES"/>'],
  "⌘\\\\": ["sources/MainMenu/MainMenu.xib", '<menuItem title="Show Files" keyEquivalent="\\\\"'],
  "Drag a project or recent": ["sources/Browser/Sidebar/sidebar.ts", 'action: "reorderSidebar"'],
  "Hover the mark": ["sources/TerminalView/iTermWorkspaceMainHeaderView.m", 'self.toolTip = status ? [NSString stringWithFormat:@"%@ \\u00B7 %@"'],
  "Click the line": ["sources/TerminalView/iTermWorkspaceMainHeaderView.m", '@"Copy Branch Name"'],
  "• 12   ↑ 2": ["sources/TerminalView/iTermWorkspaceMainHeaderView.m", 'token(@"arrow.up", 10, status.ahead, sync);'],
  "Click the app icon": ["sources/TerminalView/iTermWorkspaceMainHeaderView.m", "segmentButtonWithAction:@selector(openInCurrentTarget:)"],
  "Click the chevron": ["sources/TerminalView/iTermWorkspaceMainHeaderView.m", "    if (!iTermWorkspaceOpenTargetIsKnown(target)) {\n        return;\n    }\n    iTermWorkspaceOpenTargetSetCurrent(target);\n}"],
  "⌘, › Appearance › Theme": ["sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift", 'iTermSettingsRow(key: "appearance.look", page: "appearance", title: "Theme",'],
  "⌘-click a path or URL": ["sources/Settings/PointerPreferencesViewController.m", "// Cmd-click to launch url."],
};

test("every Field Guide gesture is tied to the code that implements it", () => {
  const gestures = [...identity.matchAll(/iTermFieldGuideEntry\(@"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]);
  assert.ok(gestures.length >= 10, `found ${gestures.length} entries`);
  assert.deepEqual([...gestures].sort(), Object.keys(proofs).sort());
  for (const [gesture, [path, token]] of Object.entries(proofs)) {
    assert.ok(read(path).includes(token), `${gesture}: ${path} no longer has ${JSON.stringify(token.slice(0, 60))}`);
  }
});
