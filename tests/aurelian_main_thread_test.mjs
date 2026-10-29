// The main thread never waits on the outside world. 2041 slowed over weeks and
// then hung because the Files rail and tree ran `git status -uall` on the main
// thread: in ~/Developer that grew to 26,693 entries and 1.25 s, re-run on
// every file change an agent made. Work that scales with the file system, git
// or the number of sessions belongs off the main thread, bounded, coalesced
// and spaced by its own cost. Source-level checks; nothing here runs git.
// Run: node --test tests/aurelian_main_thread_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const slice = (source, start, end) => {
  const from = source.indexOf(start);
  assert.notEqual(from, -1, `missing ${start}`);
  const to = source.indexOf(end, from + start.length);
  return source.slice(from, to === -1 ? undefined : to);
};

const repo = read("sources/TerminalView/iTermWorkspaceRepoStatus.m");
const terminal = read("sources/TerminalView/PseudoTerminal.m");
const treeModel = read("sources/TerminalView/iTermWorkspaceFilesTreeModel.m");
const treeView = read("sources/TerminalView/iTermWorkspaceFilesTreeView.m");
const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");

// Main-thread UI code: none of it may start a process or wait for one.
const mainThreadFiles = [
  "sources/TerminalView/PseudoTerminal.m",
  "sources/TerminalView/iTermRootTerminalView.m",
  "sources/TerminalView/iTermWorkspaceRailView.m",
  "sources/TerminalView/iTermWorkspaceFilesTreeModel.m",
  "sources/TerminalView/iTermWorkspaceFilesTreeView.m",
  "sources/TerminalView/iTermWorkspaceMainHeaderView.m",
  "sources/TerminalView/iTermWorkspaceOpenTarget.m",
];

test("main-thread UI code never starts or waits on a process", () => {
  for (const path of mainThreadFiles) {
    const source = read(path);
    for (const pattern of [/\bNSTask\b/, /readDataToEndOfFile/, /waitUntilExit/, /\blaunchPath\b/]) {
      assert.doesNotMatch(source, pattern, `${path} must not use ${pattern}`);
    }
  }
});

test("the one git runner refuses the main thread and cannot hang", () => {
  const runner = slice(repo, "static NSData *iTermWorkspaceRunGit(", "\n}\n");
  assert.match(runner, /NSCAssert\(!NSThread\.isMainThread/);
  // stderr is never a pipe nobody reads, and a slow git is terminated, then killed.
  assert.match(runner, /task\.standardError = \[NSFileHandle fileHandleWithNullDevice\];/);
  assert.match(runner, /\[task terminate\];[\s\S]*kill\(pid, SIGKILL\);/);
});

test("no full untracked scan: untracked directories are listed once", () => {
  for (const path of [...mainThreadFiles, "sources/TerminalView/iTermWorkspaceRepoStatus.m"]) {
    assert.doesNotMatch(read(path), /@"-uall"|--untracked-files=all/, path);
  }
  const refresh = slice(repo, "- (void)refreshRootIfDue:(NSString *)root {", "\n@end");
  assert.match(refresh, /@"--untracked-files=normal"/);
});

test("the Files rail and tree read git status from the cache, never git", () => {
  const read = slice(repo, "- (nullable NSArray<NSDictionary<NSString *, id> *> *)entriesUnderDirectory:", "- (void)invalidateDirectory:");
  assert.doesNotMatch(read, /iTermWorkspaceRunGit/, "a read answers from the cache");
  assert.match(read, /NSAssert\(NSThread\.isMainThread/);
  assert.match(terminal, /\[\[iTermWorkspaceGitStatusCache sharedInstance\] entriesUnderDirectory:directory repoRoot:outRoot\]/);
  assert.match(treeModel, /\[\[iTermWorkspaceGitStatusCache sharedInstance\] entriesUnderDirectory:_rootPath repoRoot:NULL\]/);
  // A refreshed answer reaches both without a reload of everything.
  assert.match(terminal, /selector:@selector\(workspaceGitStatusDidChange:\)\s+name:iTermWorkspaceGitStatusCacheDidChangeNotification/);
  assert.match(treeModel, /selector:@selector\(gitStatusDidChange:\)\s+name:iTermWorkspaceGitStatusCacheDidChangeNotification/);
});

test("git refreshes are one at a time per repository and spaced by their cost", () => {
  const refresh = slice(repo, "- (void)refreshRootIfDue:(NSString *)root {", "\n@end");
  assert.match(refresh, /if \(record\.inFlight\) \{\n\s+return;/);
  assert.match(refresh, /MAX\(kGitStatusMinimumInterval, kGitStatusCostMultiple \* record\.lastDuration\)/);
  assert.match(refresh, /!iTermWorkspaceRepoConfiguresFilters\(root\)/);
  assert.match(refresh, /iTermWorkspaceRepoDirectoryIsLocal\(root\)/);
  // The repository line's own monitor follows the same rule.
  assert.match(repo, /MAX\(kRepoRefreshMinimumInterval, kRepoRefreshCostMultiple \* _lastRefreshDuration\)/);
});

test("a hidden Files tree stops watching its folder", () => {
  assert.match(treeView, /- \(void\)viewDidHide \{\n\s+\[super viewDidHide\];\n\s+_model\.watching = NO;/);
  assert.match(treeView, /- \(void\)viewDidUnhide \{\n\s+\[super viewDidUnhide\];\n\s+_model\.watching = YES;/);
  assert.match(treeModel, /if \(_watching\) \{\n\s+\[self startWatching\];/);
  // File events mark the repository stale instead of running git themselves.
  assert.match(treeModel, /- \(void\)fileSystemDidChange \{[\s\S]*invalidateDirectory:_rootPath\][\s\S]*\[self scheduleReload\];/);
});

test("sidebar pushes coalesce and skip unchanged states", () => {
  const schedule = slice(rail, "- (void)pushSidebarState {", "- (void)flushSidebarState {");
  assert.doesNotMatch(schedule, /evaluateJavaScript|NSJSONSerialization/, "asking for a push does no work");
  assert.match(schedule, /if \(self\.sidebarPushScheduled\) \{\n\s+return;/);
  assert.match(rail, /static const CFTimeInterval kSidebarPushMinimumInterval = 0\.1;/);
  const push = slice(rail, "- (void)pushSidebarStateNow {", "\n}\n");
  assert.match(push, /if \(\[content isEqualToDictionary:self\.lastPushedSidebarContent\]\) \{\n\s+return;/);
  // A reloaded page gets everything again; a rename focuses only once its row exists.
  assert.equal(rail.split("self.lastPushedSidebarContent = nil;").length - 1, 2);
  assert.match(slice(rail, "- (void)focusSidebarRenameField {", "\n}\n"), /\[self flushSidebarState\];/);
  // The Files-rail push targeted window.FilesRail, which no page defines.
  assert.doesNotMatch(rail, /pushFilesRailState|window\.FilesRail/);
});
