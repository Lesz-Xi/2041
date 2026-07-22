import { describe, expect, it } from "vitest";
import {
	adjustBrightness,
	contrastRatio,
	deriveSurfaceColors,
	getLuminance,
	mixColors,
	parseColor,
	relativeLuminance,
} from "../index.js";

describe("parseColor", () => {
	it("parses hex", () => {
		expect(parseColor("#AFB9A7")).toEqual({ r: 175, g: 185, b: 167 });
	});
	it("parses rgb()", () => {
		expect(parseColor("rgb(1, 2, 3)")).toEqual({ r: 1, g: 2, b: 3 });
	});
	it("returns undefined for garbage", () => {
		expect(parseColor("not-a-color")).toBeUndefined();
		expect(parseColor("#fff")).toBeUndefined();
	});
});

describe("getLuminance (characterization)", () => {
	it("white = 1, black = 0", () => {
		expect(getLuminance(255, 255, 255)).toBeCloseTo(1, 10);
		expect(getLuminance(0, 0, 0)).toBeCloseTo(0, 10);
	});
});

describe("contrastRatio", () => {
	it("black vs white is 21:1", () => {
		expect(contrastRatio("#000000", "#ffffff")).toBeCloseTo(21, 6);
	});
	it("is symmetric", () => {
		expect(contrastRatio("#123456", "#abcdef")).toBe(
			contrastRatio("#abcdef", "#123456"),
		);
	});
	it("undefined on unparseable input", () => {
		expect(contrastRatio("#000000", "xxx")).toBeUndefined();
	});
});

describe("adjustBrightness / deriveSurfaceColors (behavior-preserving lift)", () => {
	it("adjustBrightness matches original math", () => {
		expect(adjustBrightness("#F8F5EC", 0.96)).toBe("rgb(238, 235, 227)");
	});
	it("returns input unchanged when unparseable", () => {
		expect(adjustBrightness("nope", 2)).toBe("nope");
	});
	it("light base branch", () => {
		expect(deriveSurfaceColors("#F8F5EC")).toEqual({
			pageBg: "rgb(238, 235, 227)",
			cardBg: "#F8F5EC",
			infoBg: "rgb(255, 250, 216)",
		});
	});
	it("falls back for unparseable base", () => {
		expect(deriveSurfaceColors("nope")).toEqual({
			pageBg: "rgb(24, 24, 30)",
			cardBg: "rgb(30, 30, 36)",
			infoBg: "rgb(60, 55, 40)",
		});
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
	it("relativeLuminance parses then measures", () => {
		expect(relativeLuminance("#ffffff")).toBeCloseTo(1, 10);
		expect(relativeLuminance("bad")).toBeUndefined();
	});
});
