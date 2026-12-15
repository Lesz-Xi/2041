// Sumi's app icon is One breath, drawn from the mark's one source (plan
// 2026-12-15-chat-mode, Phase 6), so the icon and the pages' mark can't drift.
// Run: node --test tests/aurelian_icon_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { iconSVG, LAYER, PACKAGES } from "../tools/make-sumi-icon.mjs";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url));

/** A PNG's width and height, from its header. */
function pngSize(bytes) {
  assert.equal(bytes.subarray(1, 4).toString("latin1"), "PNG");
  return [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
}

test("the icon is drawn from mark.js as it stands", () => {
  assert.equal(read("aurelian_icon/one-breath.svg").toString("utf8"), iconSVG(), "run node tools/make-sumi-icon.mjs --png");
  const svg = iconSVG();
  assert.match(svg, /<svg x="184" y="184" viewBox="11 11 78 78" width="656" height="656">/, "the mark spans 64% of the canvas, centred on whole pixels");
  assert.equal((svg.match(/<circle cx=/g) ?? []).length, 87 + 1, "all 87 dots, and the brush's end");
  assert.match(svg, /<g fill="rgb\(39,39,39\)">/, "one solid ink");
});

test("every build's icon package is One breath: ink on white, and light ink in dark", () => {
  assert.equal(PACKAGES.length, 3);
  for (const pkg of PACKAGES) {
    const json = JSON.parse(read(`${pkg}/icon.json`).toString("utf8"));
    const layers = json.groups.flatMap((group) => group.layers);
    assert.deepEqual(layers.map((layer) => layer["image-name"]), [LAYER], pkg);
    assert.deepEqual(json.fill["linear-gradient"], ["display-p3:1.00000,1.00000,1.00000,1.00000", "display-p3:1.00000,1.00000,1.00000,1.00000"]);
    // Found live: in dark, macOS darkens the white fill and the ink sank into
    // it. The mark takes the dark theme's ink (rgb(231,226,216) at 0.94 on
    // carbon), and white when the system tints it.
    const ink = Object.fromEntries(layers[0]["fill-specializations"].map((s) => [s.appearance, s.value.solid]));
    assert.deepEqual(ink, { dark: "srgb:0.85490,0.83922,0.80000,1.00000", tinted: "extended-gray:1.00000,1.00000" }, pkg);
    assert.deepEqual(pngSize(read(`${pkg}/Assets/${LAYER}`)), [1024, 1024]);
  }
  assert.deepEqual(pngSize(read("images/AppIcon.png")), [1024, 1024], "the bundle's fallback copy");
});

test("each build names its package, as Xcode compiles it", () => {
  // plists/iTerm2.plist is made by the build from one of these (and ignored by git).
  const named = {
    "plists/dev-iTerm2.plist": "Nightly",
    "plists/nightly-iTerm2.plist": "Nightly",
    "plists/beta-iTerm2.plist": "Beta",
    "plists/preview-iTerm2.plist": "Beta",
    "plists/release-iTerm2.plist": "Release",
  };
  for (const [plist, name] of Object.entries(named)) {
    assert.match(read(plist).toString("utf8"), new RegExp(`<key>CFBundleIconName</key>\\s*<string>iTerm2 App Icon for ${name}</string>`), plist);
  }
});
