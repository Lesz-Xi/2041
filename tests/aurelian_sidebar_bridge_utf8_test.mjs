// The rail hands the sidebar page its state as base64 JSON
// (iTermWorkspaceRailView's push). atob alone yields one character per byte,
// so non-ASCII text arrived as Latin-1 mojibake: a room's subtitle read
// "live-check Â· room/…" in the live check (2026-12-15).
// This runs the exact line the rail evaluates.
// Run: node --test tests/aurelian_sidebar_bridge_utf8_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const rail = readFileSync(new URL("../sources/TerminalView/iTermWorkspaceRailView.m", import.meta.url), "utf8");

function bridgeLine() {
  const match = rail.match(/@"(try\{var s=JSON\.parse\([^"]*\}catch\(e\)\{throw e;\})"/);
  assert.ok(match, "the rail's state line");
  assert.equal(match[1].split("%@").length - 1, 1, "one placeholder, for the base64");
  return match[1];
}

function deliver(state) {
  const b64 = Buffer.from(JSON.stringify(state), "utf8").toString("base64");
  const received = [];
  const context = vm.createContext({ atob, TextDecoder, Uint8Array, JSON,
    window: { AurelianSidebar: { setState: (s) => received.push(s) } } });
  vm.runInContext(bridgeLine().replace("%@", b64), context);
  assert.equal(received.length, 1);
  return received[0];
}

test("non-ASCII text reaches the sidebar as it was sent", () => {
  const state = {
    rooms: [{ subtitle: "live-check · room/live-check · by an agent" }],
    projects: [{ title: "Café", path: "/Users/x/日本/🚀" }],
  };
  assert.deepEqual(deliver(state), state);
});

test("ASCII-only state is unchanged", () => {
  const state = { revision: 7, projects: [{ title: "2041", path: "/Users/x/2041" }] };
  assert.deepEqual(deliver(state), state);
});

test("no other page decodes base64 with atob alone", () => {
  assert.doesNotMatch(rail, /JSON\.parse\(atob\(/);
});
