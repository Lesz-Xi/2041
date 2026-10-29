// An unknown git status is never "nothing changed". The status cache answers
// later, off the main thread, and in a repository that configures its own
// filters it never answers at all. Read as empty, that gap made the Context
// panel's Code changes card say "0 changed" with the clean tree's digest, ready
// to be admitted. Source-level checks; nothing here runs git.
// Run: node --test tests/aurelian_git_status_unknown_test.mjs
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
const refresh = slice(repo, "- (void)refreshRootIfDue:(NSString *)root {", "\n@end");

test("no answer leaves the status unknown instead of empty", () => {
  assert.doesNotMatch(refresh, /entries \?: \(current\.entries \?: @\[\]\)/);
  assert.match(refresh, /if \(entries && !\[entries isEqualToArray:current\.entries\]\) \{\n\s+current\.entries = entries;/);
  // Spacing follows whether a refresh ran, not whether it answered, so a
  // repository where status never runs is not asked again on every read.
  assert.match(refresh, /if \(record\.refreshed && !record\.stale && age < kGitStatusMaximumAge\)/);
  assert.match(refresh, /const NSTimeInterval wait = record\.refreshed \? MAX\(0, spacing - age\) : 0;/);
  assert.match(refresh, /current\.refreshed = YES;/);
});

test("files that change while git runs get a trailing refresh", () => {
  assert.match(refresh, /if \(current\.stale\) \{\n\s+\[self refreshRootIfDue:root\];/);
});

test("the Code changes card is built only from a known status", () => {
  const artifact = slice(terminal, "- (nullable iTermWorkspaceArtifact *)workspaceCodeChangeArtifactForDirectory:", "\n}\n");
  assert.match(artifact, /if \(!root\.length \|\| !entries\) \{\n\s+return nil;/);
});

test("a status change rebuilds the Context card, not the unrendered rail list", () => {
  const handler = slice(terminal, "- (void)workspaceGitStatusDidChange:(NSNotification *)notification {", "\n}\n");
  assert.match(handler, /\[self pushWorkspaceArtifactsForDirectory:directory\];/);
  assert.match(handler, /\[self workspaceSidecarActiveDirectory\]/);
  assert.match(handler, /!_contentView\.shouldShowWorkspaceSidecar \|\| \[iTermUserDefaults contextWorkRecordsEnabled\]/);
  assert.doesNotMatch(handler, /workspaceSidecarFileItemsForDirectory|updateWorkspaceFilesRailWithDirectory/);
});
