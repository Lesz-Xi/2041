// 2041's own settings honour -suite. `make run` starts a dev copy as
// `2O41 -suite <workspace>`; iTerm2's defaults (iTermUserDefaults) then live
// in that suite, while the standard defaults are the installed app's own
// (same bundle id). A setting 2041 keeps in the standard defaults is shared
// with the installed app: a dev copy could overwrite its projects.
// Run: node --test tests/aurelian_suite_defaults_test.mjs
import assert from "node:assert/strict";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";

const root = new URL("../", import.meta.url).pathname;

function sources(dir) {
  return readdirSync(join(root, dir)).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(join(root, path)).isDirectory()) return sources(path);
    return /\.(m|mm|h|swift)$/.test(name) ? [path] : [];
  });
}

// The standard defaults on purpose, each for a reason of its own.
const ALLOWED = new Map([
  ["sources/Settings/iTermUserDefaults.m", "it is the store: the standard defaults when there is no suite"],
  ["sources/Hacks/FutureMethods.h", "a system setting (font smoothing), read where macOS keeps it"],
  ["sources/TerminalView/PseudoTerminal.swift", "ColorPicker reads its own key from the standard defaults, unaware of -suite"],
]);

test("only the store itself and two deliberate reads use the standard defaults directly", () => {
  const direct = sources("sources").filter((path) => {
    const text = readFileSync(join(root, path), "utf8");
    return /\[NSUserDefaults standardUserDefaults\]|NSUserDefaults\.standardUserDefaults|UserDefaults\.standard\b/.test(text);
  });
  assert.deepEqual(direct.sort(), [...ALLOWED.keys()].sort(),
    "a new setting goes through iTermUserDefaults, so a dev copy keeps it to itself");
});

test("ModernTests set what the code reads: their host runs with -suite iterm2-tests", () => {
  const plan = readFileSync(join(root, "ModernTests/ModernTests.xctestplan"), "utf8");
  assert.match(plan, /"argument" : "-suite"[\s\S]*?"argument" : "iterm2-tests"/, "the test plan's suite");
  const direct = sources("ModernTests").filter((path) =>
    /\[NSUserDefaults standardUserDefaults\]|NSUserDefaults\.standardUserDefaults|UserDefaults\.standard\b/.test(readFileSync(join(root, path), "utf8")));
  // The argument domain is the process's, whichever defaults object sets it.
  assert.deepEqual(direct, ["ModernTests/iTermAurelianProjectIdentityTests.m"],
    "a test that sets a setting through the standard defaults sets it where the code no longer reads");
});

test("2041's projects, sidebar, launches, brief and rooms switch are in iTermUserDefaults", () => {
  const read = (path) => readFileSync(join(root, path), "utf8");
  assert.match(read("sources/Aurelian/iTermAurelianProjectsModel.m"), /\[\[iTermUserDefaults userDefaults\] objectForKey:kProjectsDefaultsKey\]/);
  assert.match(read("sources/Aurelian/iTermAurelianProjectsModel.m"), /\[\[iTermUserDefaults userDefaults\] setObject:dicts forKey:kProjectsDefaultsKey\]/);
  assert.match(read("sources/TerminalView/PseudoTerminal.m"), /\[\[iTermUserDefaults userDefaults\] stringForKey:@"NoSyncAurelianLaunchLastAgent"\]/);
  assert.match(read("sources/Browser/Create/iTermCreateBriefView.swift"), /iTermUserDefaults\.userDefaults\(\)/);
  assert.match(read("sources/Aurelian/Agents/iTermRoomAgentServer.swift"), /return iTermUserDefaults\.userDefaults\(\)/);
  for (const path of ["sources/Aurelian/iTermAurelianProjectsModel.m", "sources/TerminalView/iTermWorkspaceRailView.m",
    "sources/TerminalView/iTermWorkspaceChromeMetrics.m", "sources/SessionCreation/iTermSessionFactory.m"]) {
    assert.match(read(path), /#import "iTermUserDefaults\.h"/, `${path} imports it`);
  }
});
