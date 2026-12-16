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
  // Asking for a chat takes the menu's own path.
  assert.match(probe, /NSApp\.sendAction\(Selector\(\("newChat:"\)\), to: nil, from: nil\)/);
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
