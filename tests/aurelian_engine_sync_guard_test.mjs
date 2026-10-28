// Hybrid engine display guard. A Rust grid created after the host screen
// already held content (a restored session) never received those lines; if
// hybrid Metal drew from it, the screen would disagree with the host buffer
// and cursor, and every resize (when the flicker fixer shows the host's saved
// grid) would flash between the two pictures.
// Run: node --test tests/aurelian_engine_sync_guard_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const engine = read("sources/RustCore/AurelianEngine.swift");
const bridge = read("sources/RustCore/AurelianMetalBridge.swift");
const mutable = read("sources/VT100Screen/VT100ScreenMutableState.m");

test("the engine records that it started after content was already on screen", () => {
  assert.match(engine, /@objc public var startedAfterHostContent = false/);
  assert.match(mutable, /engine\.startedAfterHostContent = \(self\.numberOfScrollbackLines > 0 \|\|\s*\[self\.currentGrid numberOfNonEmptyLinesIncludingWhitespaceAsEmpty:YES\] > 0\);\s*self\.aurelianEngine = engine;/);
});

test("hybrid display falls back to the host buffer for such a grid, cutover does not", () => {
  const packed = bridge.slice(bridge.indexOf("public static func packedCells(forLine"), bridge.indexOf("public static func shouldComposite"));
  assert.match(packed, /if engine\.startedAfterHostContent && !AurelianEngine\.shouldUseRustAsMutator\(\) \{\s*return nil\s*\}/);
  // The guard sits before any grid read.
  assert.ok(packed.indexOf("startedAfterHostContent") < packed.indexOf("engine.copyLine"));
});
