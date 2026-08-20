import { describe, expect, it } from "vitest";
import { getLuminance, mixColors, parseColor } from "../index.js";

describe("parseColor — hex and rgb()", () => {
	it("parses hex", () => {
		expect(parseColor("#AFB9A7")).toEqual({ r: 175, g: 185, b: 167, a: 1 });
	});
	it("parses comma rgb() and rgba()", () => {
		expect(parseColor("rgb(1, 2, 3)")).toEqual({ r: 1, g: 2, b: 3, a: 1 });
		expect(parseColor("rgba(1,2,3,0.5)")).toEqual({ r: 1, g: 2, b: 3, a: 0.5 });
	});
	it("parses space-slash rgb()", () => {
		expect(parseColor("rgb(255 0 0 / .5)")).toEqual({
			r: 255,
			g: 0,
			b: 0,
			a: 0.5,
		});
		expect(parseColor("rgb(100% 0% 0%)")).toEqual({ r: 255, g: 0, b: 0, a: 1 });
		expect(parseColor("rgb(255 0 0 / 50%)")?.a).toBe(0.5);
	});
	it("returns undefined for garbage", () => {
		expect(parseColor("not-a-color")).toBeUndefined();
		expect(parseColor("#fff")).toBeUndefined();
		expect(parseColor("rgb(1,2)")).toBeUndefined();
		expect(parseColor("rgb(1 2 3 4)")).toBeUndefined();
	});
});

describe("parseColor — hsl()/hsla()", () => {
	it("parses comma syntax", () => {
		expect(parseColor("hsl(120, 100%, 25%)")).toEqual({
			r: 0,
			g: 128,
			b: 0,
			a: 1,
		});
		expect(parseColor("hsla(0, 100%, 50%, 0.5)")?.a).toBe(0.5);
	});
	it("parses space-slash syntax with hue units", () => {
		expect(parseColor("hsl(0.5turn 100% 50%)")).toEqual({
			r: 0,
			g: 255,
			b: 255,
			a: 1,
		});
		expect(parseColor("hsl(3.14159265rad 100% 50%)")).toEqual({
			r: 0,
			g: 255,
			b: 255,
			a: 1,
		});
	});
	it("round-trips: hsl of a known hex returns the same channels", () => {
		// #f97316 is hsl(25, 95%, 53%)
		const parsed = parseColor("hsl(25 95% 53%)");
		const direct = parseColor("#f97316");
		expect(parsed).toBeDefined();
		expect(direct).toBeDefined();
		expect(Math.abs((parsed?.r ?? 0) - (direct?.r ?? 0))).toBeLessThanOrEqual(2);
		expect(Math.abs((parsed?.g ?? 0) - (direct?.g ?? 0))).toBeLessThanOrEqual(2);
		expect(Math.abs((parsed?.b ?? 0) - (direct?.b ?? 0))).toBeLessThanOrEqual(2);
	});
});

describe("parseColor — oklch/oklab/lab/lch", () => {
	it("anchors: oklch white and black", () => {
		expect(parseColor("oklch(1 0 0)")).toEqual({ r: 255, g: 255, b: 255, a: 1 });
		expect(parseColor("oklch(0 0 0)")).toEqual({ r: 0, g: 0, b: 0, a: 1 });
	});
	it("oklch(0.7 0.15 250) lands in-gamut and reads blue", () => {
		const c = parseColor("oklch(0.7 0.15 250)");
		expect(c).toBeDefined();
		expect(c?.b).toBeGreaterThan(c?.r ?? 255);
		expect(c?.b).toBeGreaterThan(c?.g ?? 255);
		for (const ch of [c?.r, c?.g, c?.b]) {
			expect(ch).toBeGreaterThanOrEqual(0);
			expect(ch).toBeLessThanOrEqual(255);
		}
		expect(c?.a).toBe(1);
	});
	it("oklch supports percentages and slash alpha", () => {
		const c = parseColor("oklch(70% 0.15 250 / 50%)");
		expect(c?.a).toBe(0.5);
		expect(c?.b).toBeGreaterThan(c?.r ?? 255);
	});
	it("oklab reads red for positive a", () => {
		const c = parseColor("oklab(0.7 0.15 0.05)");
		expect(c?.r).toBeGreaterThan(c?.b ?? 255);
	});
	it("lab mid-grey is neutral", () => {
		const c = parseColor("lab(50 0 0)");
		expect(c).toBeDefined();
		expect(Math.abs((c?.r ?? 0) - (c?.g ?? 0))).toBeLessThanOrEqual(2);
		expect(Math.abs((c?.g ?? 0) - (c?.b ?? 0))).toBeLessThanOrEqual(2);
		// CIE L=50 is ~ sRGB 119.
		expect(c?.r).toBeGreaterThan(105);
		expect(c?.r).toBeLessThan(135);
	});
	it("lch chroma/hue steers the hue", () => {
		const c = parseColor("lch(50 60 30)");
		expect(c?.r).toBeGreaterThan(c?.b ?? 255);
	});
	it("round-trips: oklch of a known hex returns roughly the same channels", () => {
		// sRGB red is oklch(0.62796 0.25768 29.234)
		const c = parseColor("oklch(0.62796 0.25768 29.234)");
		expect(c).toBeDefined();
		expect(Math.abs((c?.r ?? 0) - 255)).toBeLessThanOrEqual(2);
		expect(c?.g).toBeLessThanOrEqual(4);
		expect(c?.b).toBeLessThanOrEqual(4);
	});
	it("clamps out-of-gamut instead of failing", () => {
		expect(parseColor("oklch(0.7 0.4 250)")).toBeDefined();
	});
	it("rejects malformed", () => {
		expect(parseColor("oklch(0.7)")).toBeUndefined();
		expect(parseColor("lab(50 0)")).toBeUndefined();
	});
});

describe("parseColor — color()", () => {
	it("color(srgb …) channels are 0–1", () => {
		expect(parseColor("color(srgb 1 0 0)")).toEqual({
			r: 255,
			g: 0,
			b: 0,
			a: 1,
		});
		expect(parseColor("color(srgb 50% 0% 0% / 0.5)")).toEqual({
			r: 128,
			g: 0,
			b: 0,
			a: 0.5,
		});
	});
	it("color(display-p3 …) converts into sRGB", () => {
		const c = parseColor("color(display-p3 0.9 0.3 0.2)");
		expect(c).toBeDefined();
		// Wider-gamut red dominant; stays red-dominant after conversion.
		expect(c?.r).toBeGreaterThan(c?.g ?? 255);
		expect(c?.r).toBeGreaterThan(c?.b ?? 255);
		expect(c?.r).toBeGreaterThan(200);
	});
	it("rejects unknown spaces", () => {
		expect(parseColor("color(rec2020 1 0 0)")).toBeUndefined();
	});
});

describe("getLuminance (characterization)", () => {
	it("white = 1, black = 0", () => {
		expect(getLuminance(255, 255, 255)).toBeCloseTo(1, 10);
		expect(getLuminance(0, 0, 0)).toBeCloseTo(0, 10);
	});
});

describe("mixColors", () => {
	it("midpoint of black and white is #808080", () => {
		expect(mixColors("#000000", "#ffffff", 0.5)).toBe("#808080");
	});
	it("clamps t", () => {
		expect(mixColors("#000000", "#ffffff", 5)).toBe("#ffffff");
		expect(mixColors("#000000", "#ffffff", -5)).toBe("#000000");
	});
	it("accepts modern syntax on either side", () => {
		expect(mixColors("oklch(1 0 0)", "#000000", 0.5)).toBe("#808080");
	});
	it("falls back to `a` when unparseable", () => {
		expect(mixColors("nope", "#ffffff", 0.5)).toBe("nope");
	});
});
