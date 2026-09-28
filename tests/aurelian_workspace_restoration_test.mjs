import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const source = readFileSync(new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url), "utf8");

function method(signature, nextSignature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing ${signature}`);
  const end = source.indexOf(nextSignature, start + signature.length);
  assert.notEqual(end, -1, `missing boundary after ${signature}`);
  return source.slice(start, end);
}

test("window restoration gate includes restorable tabs hidden by workspace projection", () => {
  const collector = method("- (NSArray<PTYTab *> *)tabsToEncodeExcludingTmux:",
                           "- (NSDictionary *)arrangementExcludingTmuxTabs:");
  assert.match(collector, /\[self workspaceAllTabs\]/);
  assert.match(collector, /theTab\.sessions\.count == 0/);
  assert.match(collector, /excludeTmux && theTab\.isTmuxTab/);

  const gate = method("- (BOOL)shouldSaveRestorableStateLegacy:",
                      "- (void)window:(NSWindow *)window willEncodeRestorableState:");
  assert.match(gate, /\[self tabsToEncodeExcludingTmux:YES\]\.count == 0/);
  assert.doesNotMatch(gate, /\[self (?:tabs|allTabsAreTmuxTabs)\]/);
});

test("SQLite restoration records workspace membership in the same key as legacy arrangements", () => {
  const legacy = method("- (NSDictionary *)arrangementWithTabs:",
                        "// Creates an archive");
  assert.match(legacy, /arrangementDictionaryForTabs:tabs/);
  assert.match(legacy, /result\[TERMINAL_ARRANGEMENT_WORKSPACES\] = workspaceArrangement/);

  const graph = method("- (BOOL)encodeGraphWithEncoder:",
                       "#pragma mark - iTermUniquelyIdentifiable");
  assert.match(graph, /tabsToEncodeExcludingTmux:YES/);
  assert.match(graph, /arrangementDictionaryForTabs:tabs/);
  assert.match(graph, /adapter\[TERMINAL_ARRANGEMENT_WORKSPACES\] = workspaceArrangement/);
  assert.doesNotMatch(graph, /encodePropertyList:workspaceArrangement/);
});
