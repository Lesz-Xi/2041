// The header's repository line: where the shell stands (repository, branch,
// changed paths, ahead/behind), read-only and local. Source-level checks that
// pin the wiring and the runner's safety rules; nothing here runs git.
// Run: node --test tests/aurelian_repo_line_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const model = read("sources/TerminalView/iTermWorkspaceRepoStatus.m");
const header = read("sources/TerminalView/iTermWorkspaceMainHeaderView.m");
const root = read("sources/TerminalView/iTermRootTerminalView.m");
const project = read("iTerm2.xcodeproj/project.pbxproj");

test("git runs read-only: no optional locks, no fsmonitor, no prompts, no submodule recursion", () => {
  assert.match(model, /@\[ @"--no-optional-locks", @"-c", @"core\.fsmonitor=false", @"-C", directory \]/);
  assert.match(model, /environment\[@"GIT_TERMINAL_PROMPT"\] = @"0";/);
  assert.match(model, /@"--ignore-submodules=all"/);
  assert.doesNotMatch(model, /@"\/usr\/bin\/git"/);
});

test("status never runs where the repository configures its own filter", () => {
  // Regression: `git status` ran a clean filter from the repository's own
  // .git/config (filter.x.clean = <any command>) as soon as the shell cd'd in.
  const check = model.slice(model.indexOf("static BOOL iTermWorkspaceRepoConfiguresFilters("), model.indexOf("static BOOL iTermWorkspaceRepoDirectoryIsLocal("));
  assert.match(check, /@\[ @"config", @"--show-scope", @"--get-regexp", @"\^filter\\\\\.\.\*\\\\\.\(clean\|smudge\|process\)\$" \]/);
  // Exit 1 is "no match"; any other non-zero answer fails closed.
  assert.match(check, /if \(status == 1\) \{[\s\S]*?return NO;\s*\}\s*if \(status != 0\) \{\s*return YES;\s*\}/);
  // Only the user's own and the system config are trusted.
  assert.match(check, /if \(!\[scope isEqualToString:@"global"\] && !\[scope isEqualToString:@"system"\]\) \{\s*return YES;/);
  const refresh = model.slice(model.indexOf("- (void)queue_refresh {"), model.indexOf("- (void)queue_publish:"));
  assert.ok(refresh.indexOf("iTermWorkspaceRepoConfiguresFilters(root)") >= 0);
  assert.ok(refresh.indexOf("iTermWorkspaceRepoConfiguresFilters(root)") < refresh.indexOf('@"status"'));
});

test("a git that ignores SIGTERM is killed, so it cannot hold the queue", () => {
  const runner = model.slice(model.indexOf("static NSData *iTermWorkspaceRunGit("), model.indexOf("static NSArray<NSString *> *iTermWorkspaceGitLines("));
  assert.match(runner, /\[task terminate\];\s*dispatch_after\([\s\S]*?if \(task\.isRunning\) \{\s*kill\(pid, SIGKILL\);/);
});

test("only a definite answer about a directory is remembered; network volumes run no git", () => {
  const follow = model.slice(model.indexOf("- (void)queue_followDirectory:"), model.indexOf("- (void)queue_fileSystemDidChange {"));
  assert.match(follow, /if \(directory && iTermWorkspaceRepoDirectoryIsLocal\(directory\)\) \{/);
  // A timeout or a missing git leaves the directory unrecorded, so the next tick asks again.
  assert.match(follow, /if \(status != 0 && status != 128\) \{[\s\S]*?_directory = nil;[\s\S]*?return;\s*\}\s*\}\s*_directory = directory;/);
  assert.match(model, /return \(info\.f_flags & MNT_LOCAL\) != 0;/);
});

test("the remote's web page never carries credentials", () => {
  assert.match(model, /\/\/ Only host and path survive: never a user name, token or port\.\s*host = components\.host;\s*path = components\.path;/);
});

test("the header follows the shell's directory and shows the line without squeezing", () => {
  assert.match(header, /\[_repoMonitor followDirectory:\[self currentDirectory\]\];/);
  assert.match(header, /_repoLine\.hidden = \(_repoLine\.status == nil \|\| width < kRepoLineMinimumWidth\);/);
  assert.match(header, /\[self presentMenuWithItems:items anchorRect:_repoLine\.frame alignTrailing:NO\];/);
  assert.match(root, /_workspaceMainHeaderView\.leadingInset = inset;/);
});

test("the repository line draws inside its own bounds", () => {
  const draw = header.slice(header.indexOf("@implementation iTermWorkspaceRepoLineView"), header.indexOf("@interface iTermWorkspaceMainHeaderView ()"));
  assert.doesNotMatch(draw, /NSRectFill\(dirtyRect\)/);
  assert.match(draw, /bezierPathWithRoundedRect:self\.bounds/);
});

test("the module is compiled into the app", () => {
  const match = project.match(/(\w+) \/\* iTermWorkspaceRepoStatus\.m in Sources \*\/ = \{isa = PBXBuildFile/);
  assert.ok(match);
  assert.match(project, new RegExp(`\\t\\t\\t\\t${match[1]} /\\* iTermWorkspaceRepoStatus\\.m in Sources \\*/,`));
});

test("status glyphs: orange accent for changes and conflicts, green for ahead/behind; counts in quiet ink", () => {
  assert.match(header, /configurationWithPointSize:pointSize weight:NSFontWeightRegular/);
  assert.doesNotMatch(header, /NSFontWeightThin/);
  for (const [symbol, size, colour] of [["exclamationmark\\.triangle", 10, "accent"], ["circle\\.fill", 4, "accent"], ["arrow\\.up", 10, "sync"], ["arrow\\.down", 10, "sync"]]) {
    assert.match(header, new RegExp(`token\\(@"${symbol}", ${size}, status\\.\\w+, ${colour}\\);`));
  }
  assert.match(header, /_repoLine\.syncColor = \[self\.delegate workspaceMainHeaderSyncColor\];/);
  assert.match(root, /- \(NSColor \*\)workspaceMainHeaderSyncColor \{/);
  assert.match(root, /colorWithSRGBRed:0xF0 \/ 255\.0 green:0x88 \/ 255\.0 blue:0x3E \/ 255\.0/);
  assert.match(header, /append\(\[NSString stringWithFormat:@"%ld", \(long\)count\], digits, secondary\);/);
});

test("the line shows the host's mark and the status only; name and branch stay one hover away", () => {
  const line = header.slice(header.indexOf("- (NSAttributedString *)attributedLine {"), header.indexOf("- (CGFloat)fittingWidth {"));
  assert.match(line, /NSImage \*mark = iTermWorkspaceRepoMark\(iTermWorkspaceRepoHostName\(status\), secondary\);/);
  assert.doesNotMatch(line, /append\(status\.branch/);
  assert.match(header, /self\.toolTip = status \? \[NSString stringWithFormat:@"%@ \\u00B7 %@", status\.name,/);
  // Phosphor duotone marks, attributed, with an SF Symbol fallback before macOS 13.
  assert.match(header, /Phosphor Icons duotone, v2\.1\.1 \(MIT, Copyright \(c\) 2020 Phosphor Icons/);
  for (const name of ["kRepoMarkGitHubSVG", "kRepoMarkGitLabSVG", "kRepoMarkGitSVG"]) {
    assert.match(header, new RegExp(`static NSString \\*const ${name} = @"<svg `));
  }
  assert.match(header, /if \(!image\.isValid\) \{\s*image = \[NSImage imageWithSystemSymbolName:@"arrow\.triangle\.branch"/);
});

test("the Open-in split button is drawn thin: an outline, no plate", () => {
  const draw = header.slice(header.indexOf("    // The split button is drawn thin"), header.indexOf("#pragma mark - Actions"));
  assert.doesNotMatch(draw, /\[plate fill\]/);
  assert.match(draw, /\[plate stroke\];/);
});

test("the Open-in split button keeps Conductor's proportions: two square cells, a full wall, a light chevron", () => {
  assert.match(header, /static const CGFloat kSegmentWidth = 28;/);
  assert.match(header, /static const CGFloat kSplitHeight = 24;/);
  assert.match(header, /icon\.size = NSMakeSize\(kSplitIconSize, kSplitIconSize\);/);
  assert.match(header, /configurationWithPointSize:9\s+weight:NSFontWeightRegular\]/);
  const draw = header.slice(header.indexOf("    // The split button is drawn thin"), header.indexOf("#pragma mark - Actions"));
  // The wall between the halves spans the button's full inner height.
  assert.match(draw, /NSMinY\(split\) \+ pixel \/ 2,\s+pixel,\s+NSHeight\(split\) - pixel\)/);
  assert.doesNotMatch(draw, /NSHeight\(split\) - 8/);
});
