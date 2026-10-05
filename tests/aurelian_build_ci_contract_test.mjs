import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";

const root = new URL("../", import.meta.url);
const project = readFileSync(new URL("iTerm2.xcodeproj/project.pbxproj", root), "utf8");
const workflow = readFileSync(new URL(".github/workflows/test.yml", root), "utf8");
const stamp = readFileSync(new URL("last-xcode-version", root), "utf8");
const agentIcons = ["grok.svg", "codex.svg", "clude.svg", "cherries-light.svg"];

test("native resource references do not depend on local-only agent assets", () => {
  for (const name of agentIcons) {
    if (project.includes(name)) {
      assert.ok(existsSync(new URL(`agent_icon/${name}`, root)), `Missing declared resource: ${name}`);
    }
  }
});

test("native Agent menu retains its system-symbol fallback without optional SVGs", () => {
  const native = readFileSync(new URL("sources/TerminalView/iTermWorkspaceRailView.m", root), "utf8");
  assert.match(native, /if \(!glyph\)\s*\{\s*glyph = \[NSImage imageWithSystemSymbolName:item\[@"symbol"\]/);
  for (const symbol of ["sparkles", "chevron.left.forwardslash.chevron.right", "cube", "hexagon"]) {
    assert.ok(native.includes(`@"symbol": @"${symbol}"`), `Missing Agent fallback: ${symbol}`);
  }
});

test("CI covers main and stacked PRs on the stamped arm64 toolchain", () => {
  assert.match(workflow, /push:\s*\n\s+branches:\s*\[[^\]]*\bmain\b[^\]]*\]/);
  assert.match(workflow, /^  pull_request:\s*\n  workflow_dispatch:/m);
  assert.match(workflow, /runs-on: macos-26\b/);
  const version = /^Xcode (\d+\.\d+)$/m.exec(stamp)?.[1];
  assert.ok(version, "Expected an exact Xcode version stamp");
  assert.ok(workflow.includes(`/Applications/Xcode_${version}.app/Contents/Developer`));
  assert.match(workflow, /diff last-xcode-version/);
  assert.match(workflow, /test "\$\(uname -m\)" = arm64/);
  assert.match(workflow, /CODE_SIGNING_ALLOWED=YES/);
  assert.doesNotMatch(workflow, /CODE_SIGNING_ALLOWED=NO/);
});
