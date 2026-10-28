// The header's repository line: where the shell stands (repository, branch,
// changed paths, ahead/behind), read-only and local. The model itself is
// exercised natively (parser, remote URLs, a live repository, and a hostile
// core.fsmonitor that must never run); these checks pin the wiring.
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

test("status facts are thin glyphs in their own muted colours, with a light-chrome cut", () => {
  assert.match(header, /configurationWithPointSize:pointSize weight:NSFontWeightThin/);
  for (const [symbol, kind] of [["circle.fill", "Changed"], ["arrow.up", "Ahead"], ["arrow.down", "Behind"], ["exclamationmark.triangle", "Conflicted"]]) {
    assert.match(header, new RegExp(`token\\(@"${symbol.replace(".", "\\.")}", \\d+, status\\.\\w+, iTermWorkspaceRepoTokenColor\\(iTermWorkspaceRepoToken${kind}, self\\.dark\\)\\);`));
  }
  const palette = header.slice(header.indexOf("static NSColor *iTermWorkspaceRepoTokenColor"), header.indexOf("// Where the shell is standing"));
  assert.equal((palette.match(/return dark \?/g) ?? []).length, 4);
});
