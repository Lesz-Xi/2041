// Hybrid engine display guard. A Rust grid that missed content the host shows
// (a restored session, tmux history, injected data, output parsed before the
// engine existed) disagrees with the host buffer and cursor; if hybrid Metal
// drew from it, every resize (when the flicker fixer shows the host's saved
// grid) would flash between the two pictures.
// Run: node --test tests/aurelian_engine_sync_guard_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const engine = read("sources/RustCore/AurelianEngine.swift");
const bridge = read("sources/RustCore/AurelianMetalBridge.swift");
const mutable = read("sources/VT100Screen/VT100ScreenMutableState.m");

const methodBody = (source, signature) => {
  const start = source.indexOf(signature);
  assert.ok(start >= 0, `missing ${signature}`);
  const next = source.indexOf("\n- (", start + signature.length);
  return source.slice(start, next < 0 ? undefined : next);
};

test("the engine records that its grid missed host content", () => {
  assert.match(engine, /@objc public var missedHostContent = false/);
});

test("engine creation on the PTY thread never walks the grid or line buffer", () => {
  const read = methodBody(mutable, "- (void)threadedReadTask:(char *)buffer length:(int)length {");
  const creation = read.slice(read.indexOf("if (!engine) {"), read.indexOf("} else {"));
  assert.doesNotMatch(creation, /numberOfNonEmptyLines|numberOfScrollbackLines|linebuffer/);
  assert.match(creation, /const BOOL missed = \(_ptyBytesParsedWithoutAurelianEngine \|\|\s*atomic_load\(&_hostContentBypassedAurelianEngine\)\);\s*engine\.missedHostContent = missed;\s*self\.aurelianEngine = engine;/);
  // Re-checked after publishing, so a racing host-only write is not lost.
  assert.match(creation, /if \(!missed && atomic_load\(&_hostContentBypassedAurelianEngine\)\) \{\s*engine\.missedHostContent = YES;/);
});

test("output parsed with no engine fed marks the session", () => {
  const read = methodBody(mutable, "- (void)threadedReadTask:(char *)buffer length:(int)length {");
  assert.match(read, /\} else \{[^}]*_ptyBytesParsedWithoutAurelianEngine = YES;\s*self\.aurelianEngine\.missedHostContent = YES;\s*\}/);
});

test("every host-only write marks the session and any existing engine", () => {
  assert.match(mutable, /- \(void\)noteHostContentBypassingAurelianEngine \{\s*atomic_store\(&_hostContentBypassedAurelianEngine, true\);\s*self\.aurelianEngine\.missedHostContent = YES;\s*\}/);
  for (const signature of [
    "- (void)injectData:(NSData *)data {",
    "- (void)setHistory:(TmuxHistory *)history {",
    "- (void)setAltScreen:(NSArray<NSData *> *)lines {",
    "         largeContentProvider:(id<iTermLargeContentProvider>)largeContentProvider {\n    [self noteHostContentBypassingAurelianEngine];",
  ]) {
    const start = mutable.indexOf(signature);
    assert.ok(start >= 0, `missing ${signature}`);
    const head = mutable.slice(start, start + signature.length + 80);
    assert.match(head, /\[self noteHostContentBypassingAurelianEngine\];/, signature);
  }
});

test("hybrid display falls back to the host buffer for such a grid, cutover does not", () => {
  const packed = bridge.slice(bridge.indexOf("public static func packedCells(forLine"), bridge.indexOf("public static func shouldComposite"));
  assert.match(packed, /if engine\.missedHostContent && !AurelianEngine\.shouldUseRustAsMutator\(\) \{\s*return nil\s*\}/);
  // The guard sits before any grid read.
  assert.ok(packed.indexOf("missedHostContent") < packed.indexOf("engine.copyLine"));
});
