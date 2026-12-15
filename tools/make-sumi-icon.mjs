#!/usr/bin/env node
// Draws Sumi's app icon, One breath in halftone, from the mark's one source
// (sources/Browser/Shared/mark.js, compiled from mark.ts), so the icon and the
// mark in the pages can't drift (docs/plans/2026-12-15-chat-mode.md, Phase 6).
//
// Writes aurelian_icon/one-breath.svg: the 1024 px layer of the three Icon
// Composer packages in images/AppIcon, whose icon.json gives the white ground.
// With --png it also renders that layer into each package's Assets, and onto
// white as images/AppIcon.png, the bundle's fallback copy. Rendering needs
// rsvg-convert (brew install librsvg); Xcode's actool makes every size.
//
// Run from anywhere: node tools/make-sumi-icon.mjs [--png]
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

/** The icon's canvas, and how much of it the mark spans: enough to read at 16 px. */
const CANVAS = 1024;
const SPAN = 0.64;
/** The light theme's ink, rgb(20, 20, 20) at 0.92, as it lands on white: one solid colour. */
const INK = "rgb(39,39,39)";

export const PACKAGES = ["Release", "Beta", "Nightly"].map((name) => `images/AppIcon/iTerm2 App Icon for ${name}.icon`);
export const LAYER = "one-breath.png";

/** The layer as SVG, from mark.js as it stands. */
export function iconSVG(markSource = readFileSync(join(root, "sources/Browser/Shared/mark.js"), "utf8")) {
  const context = vm.createContext({});
  vm.runInContext(`${markSource}\nthis.SumiMark = SumiMark;`, context);
  const size = 2 * Math.round((CANVAS * SPAN) / 2); // even, so it sits on whole pixels
  const at = (CANVAS - size) / 2;
  const mark = context.SumiMark.svg(size)
    .replace(/^<svg class="mark"/, `<svg x="${at}" y="${at}"`)
    .replace(/ aria-hidden="true"/, "");
  return (
    `<svg xmlns="http://www.w3.org/2000/svg" width="${CANVAS}" height="${CANVAS}" viewBox="0 0 ${CANVAS} ${CANVAS}">` +
    `<g fill="${INK}">${mark}</g></svg>\n`
  );
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const svgPath = join(root, "aurelian_icon/one-breath.svg");
  writeFileSync(svgPath, iconSVG());
  console.log(`wrote ${svgPath}`);
  if (process.argv.includes("--png")) {
    const render = (out, ground) => {
      mkdirSync(dirname(out), { recursive: true });
      execFileSync("rsvg-convert", ["-w", String(CANVAS), "-h", String(CANVAS), ...ground, "-o", out, svgPath]);
    };
    for (const pkg of PACKAGES) {
      const out = join(root, pkg, "Assets", LAYER);
      render(out, []);
      console.log(`wrote ${out}`);
    }
    const fallback = join(root, "images/AppIcon.png");
    render(fallback, ["-b", "white"]);
    console.log(`wrote ${fallback}`);
  }
}
