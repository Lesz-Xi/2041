import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

// Phase 0 of the Electron decision (docs/plans/2026-12-16-sumi-electron.md):
// the timing probe and the tool that measures from outside.

const root = new URL("../", import.meta.url);
const read = (path) => readFileSync(new URL(path, root), "utf8");

test("the timing probe is off unless this launch asks for it", () => {
  const probe = read("sources/Browser/Chat/iTermSumiTiming.swift");
  // Only this launch's arguments turn it on, never a saved default, and only
  // with an absolute path.
  assert.match(probe, /ProcessInfo\.processInfo\.arguments/);
  assert.doesNotMatch(probe, /UserDefaults/);
  assert.match(probe, /arguments\[i \+ 1\]\.hasPrefix\("\/"\)/);
  // While it is off, nothing is written and no notification is listened for.
  assert.match(probe, /static func start\(\) \{\n\s+guard let logPath else \{\n\s+return/);
  assert.match(probe, /static func mark\([^)]*\) \{\n\s+guard enabled, let handle else \{/);
  // Asking for a chat takes the menu's own path; closing one takes ⌘W's.
  assert.match(probe, /NSApp\.sendAction\(Selector\(\("newChat:"\)\), to: nil, from: nil\)/);
  assert.match(probe, /"sumi\.timing\.\\\(getpid\(\)\)\.closetab"[^]*currentTerminal\?\.closeCurrentTab\(nil\)/);
  // The one-page spike: a new chat loaded into the current tab's running page.
  assert.match(probe, /"sumi\.timing\.\\\(getpid\(\)\)\.reusechat"[^]*browser\.loadURL\(url\)/);
  // All three are registered only after the guard that keeps the probe off.
  assert.ok(probe.indexOf("guard let logPath else") < probe.indexOf(".reusechat"));
});

test("the probe marks a chat on its way to being typed in", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  for (const name of ["chat.page", "chat.ready", "chat.booted", "chat.painted"]) {
    assert.ok(handler.includes(`"${name}"`), `missing mark ${name}`);
  }
  // The boot's own completion marks it booted, so the mark can't come first,
  // and only when launched to measure.
  assert.match(handler, /let afterBoot: \(\(\) -> Void\)\? = iTermSumiTiming\.enabled \? \{ \[weak self\] in self\?\.markTypeable\(\) \} : nil/);
  assert.match(handler, /completion: afterBoot\)/);
  assert.match(read("sources/AppKit/iTermApplicationDelegate.m"), /\[iTermSumiTiming start\];/);
  assert.match(read("iTerm2.xcodeproj/project.pbxproj"), /iTermSumiTiming\.swift in Sources \*\/,/);
});

test("the measuring tool only reads", () => {
  const tool = read("tools/sumi-measure.swift");
  assert.match(tool, /proc_pid_rusage/);
  assert.match(tool, /responsibility_get_pid_responsible_for_pid/);
  // It opens the app it is asked to time, and touches no other process.
  assert.doesNotMatch(tool, /\bkill\(|task_for_pid|setpriority|SIGTERM|terminate\(/);
});

test("a profile change logs return addresses, not symbols (Phase 0, next step 2)", () => {
  const thread = read("sources/Categories/NSThread+iTerm.m");
  assert.match(thread, /\+ \(NSString \*\)it_callStackAddresses \{\s+NSArray<NSNumber \*> \*addresses = \[self callStackReturnAddresses\];/);
  const session = read("sources/PTYSession/PTYSession.m");
  const decree = session.slice(session.indexOf("- (void)setIsDivorced:(BOOL)isDivorced withDecree:"), session.indexOf("- (void)setDivorceDecree:"));
  assert.match(decree, /\[NSThread it_callStackAddresses\]/);
  assert.doesNotMatch(decree, /callStackSymbols/);
  const divorce = session.slice(session.indexOf("- (NSString *)divorceAddressBookEntryFromPreferences"), session.indexOf("- (void)refreshOverriddenFields"));
  assert.match(divorce, /\[logs addObject:\[NSThread it_callStackAddresses\]\];/);
  assert.doesNotMatch(divorce.slice(divorce.indexOf("Stack trace:")), /callStackSymbols/);
  const model = read("sources/Settings/Profiles/ProfileModel.m");
  assert.match(model, /Replace bookmark at index %@ \(%@\) with %@\\n%@",[^;]*\[NSThread it_callStackAddresses\]\]\];/);
  assert.doesNotMatch(model, /callStackSymbols/);
});

test("a lighter chat tab: one rail update, no Metal, templates expanded once (Phase 0, next step 3)", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  // 3a: will-insert and inserted schedule one update; a selection during an
  // insertion is covered by it, and a tab chosen by itself updates at once.
  assert.match(pseudo, /- \(void\)scheduleWorkspaceRailUpdate \{\s+if \(_workspaceRailUpdateScheduled\) \{\s+return;\s+\}\s+_workspaceRailUpdateScheduled = YES;/);
  assert.match(pseudo, /\[_workspaceController noteTabInserted:theTab\];\s+\[self scheduleWorkspaceRailUpdate\];/);
  assert.match(pseudo, /\[_workspaceController noteTabSelected:tab\];\s+if \(!_workspaceRailUpdateScheduled\) \{\s+(\/\/[^\n]*\n\s+)*\[self updateWorkspaceRail\];/);
  const insert = pseudo.slice(pseudo.indexOf("- (void)insertTab:(PTYTab*)aTab atIndex:(int)anIndex"), pseudo.indexOf("[self scheduleWorkspaceSidebarListsRefresh];", pseudo.indexOf("- (void)insertTab:(PTYTab*)aTab atIndex:(int)anIndex")));
  assert.match(insert, /\[self scheduleWorkspaceRailUpdate\];/);
  assert.doesNotMatch(insert, /\[self updateWorkspaceRail\]/);
  // 3b: a browser profile is refused Metal before its session becomes a browser.
  assert.match(read("sources/PTYSession/PTYSession.m"), /if \(_view\.isBrowser \|\| \[self\.profile profileIsBrowser\]\) \{\s+if \(reason\) \{\s+\*reason = iTermMetalUnavailableReasonNotATerminal;/);
  // 3c: a template's shared part is expanded once per file; keys every call.
  const loader = read("sources/Browser/LocalPages/iTermBrowserTemplateLoader.swift");
  assert.match(loader, /return substitute\(expandedTemplate\(named: templateName, type: type\), substitutions: substitutions\)/);
  assert.match(loader, /private static func expandedTemplate[^]*expandedLock\.lock\(\)[^]*if let cached \{\s+return cached/);
  const shared = loader.slice(loader.indexOf("private static func expandShared"), loader.indexOf("private static func substitute"));
  assert.match(shared, /COMMON_CSS/);
  assert.match(shared, /INCLUDE/);
  assert.doesNotMatch(shared, /for \(key, value\) in substitutions/, "a session's keys are never cached");
});

test("a closed tab is not kept as a hidden workspace's tab", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const willRemove = pseudo.slice(pseudo.indexOf("- (void)tabView:(NSTabView *)tabView willRemoveTabViewItem:"), pseudo.indexOf("- (void)tabView:(NSTabView *)tabView willAddTabViewItem:"));
  // After the rail's projection, which may detach the leaving item, it's let go.
  assert.match(willRemove, /\[self updateWorkspaceRail\];\s+(\/\/[^\n]*\n\s+)*\[_workspaceDetachedTabViewItems removeObject:tabViewItem\];/);
  // Only outside a projection: the projection's own removals hide tabs, not close them.
  assert.match(willRemove, /if \(!_workspaceApplyingTabProjection\) \{/);
});

test("a browser tab's trigger handler doesn't keep its view controller", () => {
  // controller → manager → trigger handler → controller was a cycle: every
  // closed chat kept its web view and web content process.
  const handler = read("sources/Browser/Triggers/iTermBrowserTriggerHandler.swift");
  assert.match(handler, /\n\s+weak var delegate: iTermBrowserTriggerHandlerDelegate\?\n/);
  assert.match(read("sources/Browser/Core/iTermBrowserManager.swift"), /weak var delegate: iTermBrowserManagerDelegate\?  \{\s+didSet \{\s+triggerHandler\?\.delegate = delegate/);
});
