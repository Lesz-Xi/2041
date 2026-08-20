import { describe, expect, it } from "vitest";
import type { DesignEvidenceV1 } from "../../bridge/native.js";
import { classifyDesignSystem } from "../classify.js";

/** A realistic dark editorial page: near-black bg, off-white text, orange accent. */
const DARK: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1789000000,
	url: "file:///lexicon.html",
	title: "Lexicon",
	document: { width: 1440, height: 5200 },
	evidence: [
		{ role: "section", tag: "section", area: 1440 * 2400, style: { backgroundColor: "rgb(0, 0, 0)", padding: "80px" } },
		{ role: "section", tag: "div", area: 600 * 400, style: { backgroundColor: "rgb(25, 28, 33)", padding: "24px", borderRadius: "8px" } },
		{ role: "heading", tag: "h1", area: 800 * 80, style: { color: "rgb(255, 255, 255)", fontFamily: "Inter", fontSize: "64px", fontWeight: "500" } },
		{ role: "element", tag: "p", area: 700 * 200, style: { color: "rgb(161, 161, 170)", fontFamily: "Playfair Display", fontSize: "16px", fontWeight: "400", padding: "16px" } },
		{ role: "action", tag: "button", area: 160 * 44, style: { backgroundColor: "rgb(249, 115, 22)", color: "rgb(0,0,0)", borderRadius: "9999px", padding: "10px 20px" } },
		{ role: "element", tag: "span", area: 120 * 20, style: { color: "rgb(249, 115, 22)", fontFamily: "JetBrains Mono", fontSize: "12px", fontWeight: "600" } },
	],
	tokens: {
		colors: {
			"observed-color-1": { value: "rgb(0, 0, 0)", count: 400, provenance: "observed" },
			"observed-color-2": { value: "rgb(255, 255, 255)", count: 200, provenance: "observed" },
			"observed-color-3": { value: "rgb(249, 115, 22)", count: 60, provenance: "observed" },
			"observed-color-4": { value: "rgb(25, 28, 33)", count: 90, provenance: "observed" },
			"observed-color-5": { value: "rgb(161, 161, 170)", count: 140, provenance: "observed" },
		},
		typography: {
			"observed-type-1": { fontFamily: "Playfair Display", fontSize: "16px", fontWeight: "400", lineHeight: "24px", letterSpacing: "normal", count: 120, provenance: "observed" },
			"observed-type-2": { fontFamily: "Inter", fontSize: "64px", fontWeight: "500", lineHeight: "64px", letterSpacing: "-1px", count: 8, provenance: "observed" },
			"observed-type-3": { fontFamily: "JetBrains Mono", fontSize: "12px", fontWeight: "600", lineHeight: "16px", letterSpacing: "0.1em", count: 40, provenance: "observed" },
		},
	},
};

describe("classifyDesignSystem — dark editorial", () => {
	const s = classifyDesignSystem(DARK);

	it("detects dark appearance from the dominant background", () => {
		expect(s.appearance).toBe("dark");
	});

	it("assigns background from the largest painted area", () => {
		expect(s.colors.background.value).toBe("#000000");
		expect(s.colors.background.provenance).toBe("observed");
	});

	it("assigns surface from the secondary background", () => {
		expect(s.colors.surface.value).toBe("#191c21");
	});

	it("assigns the accent as the most chromatic color", () => {
		expect(s.colors.accent.value).toBe("#f97316");
		expect(s.colors.primary.value).toBe("#f97316");
	});

	it("assigns text roles by contrast against the background", () => {
		expect(s.colors.textPrimary.value).toBe("#ffffff");
		expect(s.colors.textSecondary.value).toBe("#a1a1aa");
	});

	it("classifies typography: display=largest, body=most frequent, label=smallest", () => {
		expect(s.typography.displayLg.fontFamily).toBe("Inter");
		expect(s.typography.displayLg.fontSize).toBe("64px");
		expect(s.typography.bodyMd.fontFamily).toBe("Playfair Display");
		expect(s.typography.labelMd.fontFamily).toBe("JetBrains Mono");
	});

	it("captures spacing and a pill radius", () => {
		// smallest observed padding (button's 10px) → base; largest → section
		expect(s.spacing.base.value).toBe("10px");
		expect(s.spacing.sectionPadding.value).toBe("80px");
		expect(s.rounded.pill.value).toBe("9999px");
		// Measured off the page — must not be reported as reasoned or as a stock value.
		expect(s.spacing.base.provenance).toBe("observed");
		expect(s.spacing.sectionPadding.provenance).toBe("observed");
		expect(s.rounded.pill.provenance).toBe("observed");
	});

	it("builds component descriptors from observed styles", () => {
		expect(s.components.button.background).toBe("#f97316");
		expect(s.components.card.background).toBe(s.colors.surface.value);
	});
});

describe("classifyDesignSystem — light + empty", () => {
	it("detects light appearance", () => {
		const light = classifyDesignSystem({
			...DARK,
			evidence: [
				{ role: "section", tag: "section", area: 999999, style: { backgroundColor: "rgb(248, 245, 236)", padding: "40px" } },
				{ role: "element", tag: "p", area: 5000, style: { color: "rgb(20, 18, 15)", fontFamily: "Inter", fontSize: "16px", fontWeight: "400" } },
			],
			tokens: {},
		});
		expect(light.appearance).toBe("light");
		expect(light.colors.background.value).toBe("#f8f5ec");
	});

	// Regression: a light reference came back `appearance: dark` with a blue canvas because
	// a saturated hero outvoted the real page background on painted area.
	it("does not let a vivid hero become the page canvas", () => {
		const s = classifyDesignSystem({
			...DARK,
			evidence: [
				{ role: "section", tag: "section", area: 1440 * 1800, style: { backgroundColor: "rgb(34, 0, 204)", padding: "120px" } },
				{ role: "section", tag: "section", area: 1440 * 900, style: { backgroundColor: "rgb(255, 255, 255)", padding: "80px" } },
				{ role: "element", tag: "p", area: 700 * 220, style: { color: "rgb(32, 32, 32)", fontFamily: "Fira Code", fontSize: "16px", fontWeight: "400" } },
			],
			tokens: {},
		});
		expect(s.colors.background.value).toBe("#ffffff");
		expect(s.appearance).toBe("light");
		// The vivid plane is still reported — as the brand colour, not the canvas.
		expect(s.colors.primary.value).toBe("#2200cc");
	});

	it("prefers an explicit root background over any panel", () => {
		const s = classifyDesignSystem({
			...DARK,
			evidence: [
				{ role: "section", tag: "section", area: 1440 * 3000, style: { backgroundColor: "rgb(10, 80, 200)", padding: "60px" } },
				{ role: "region", tag: "body", area: 1440 * 200, style: { backgroundColor: "rgb(250, 250, 248)" } },
				{ role: "element", tag: "p", area: 700 * 220, style: { color: "rgb(20, 20, 20)", fontFamily: "Inter", fontSize: "16px", fontWeight: "400" } },
			],
			tokens: {},
		});
		expect(s.colors.background.value).toBe("#fafaf8");
		expect(s.appearance).toBe("light");
	});

	// Honesty: one observed ink/plane must not be reported twice as two observed roles.
	it("marks a duplicated secondary ink and surface as inferred, not observed", () => {
		const s = classifyDesignSystem({
			...DARK,
			evidence: [
				{ role: "section", tag: "section", area: 1440 * 2000, style: { backgroundColor: "rgb(255, 255, 255)", padding: "48px" } },
				{ role: "element", tag: "p", area: 700 * 220, style: { color: "rgb(17, 17, 17)", fontFamily: "Inter", fontSize: "16px", fontWeight: "400" } },
			],
			tokens: {},
		});
		expect(s.colors.textSecondary.provenance).toBe("inferred");
		expect(s.colors.textSecondary.value).not.toBe(s.colors.textPrimary.value);
		expect(s.colors.surface.provenance).toBe("inferred");
		expect(s.colors.surface.value).not.toBe(s.colors.background.value);
	});

	it("tolerates empty evidence without throwing", () => {
		const empty = classifyDesignSystem({
			schemaVersion: "aurelian.design-evidence.v1",
			extractedAt: 0,
			url: "",
			title: "",
		});
		expect(empty.colors.background.provenance).toBe("canonical");
		expect(empty.typography.bodyMd.fontFamily).toContain("system-ui");
	});
});

// The defect this round exists to close: the serializer used to stamp every spacing and
// radius entry `inferred`, which BOTH demoted values measured off the page AND promoted
// stock fallbacks — and `handleDesignLabExportPackage:` writes that block verbatim to
// disk as `design-tokens.json`. Provenance is now assigned in the classifier.
describe("scale provenance — observed vs canonical", () => {
	it("marks stock fallbacks canonical when the page painted nothing to measure", () => {
		const s = classifyDesignSystem({
			...DARK,
			// No padding and no border-radius anywhere → nothing measurable.
			evidence: [
				{ role: "section", tag: "section", area: 1440 * 900, style: { backgroundColor: "rgb(0,0,0)" } },
				{ role: "element", tag: "p", area: 700 * 200, style: { color: "rgb(255,255,255)", fontFamily: "Inter", fontSize: "16px", fontWeight: "400" } },
			],
			tokens: {},
		});
		for (const key of ["base", "gap", "cardPadding", "sectionPadding"] as const) {
			expect(s.spacing[key].provenance).toBe("canonical");
		}
		for (const key of ["card", "control", "pill"] as const) {
			expect(s.rounded[key].provenance).toBe("canonical");
		}
		// Never "inferred" — nothing was reasoned to; these are stock stand-ins.
		expect(s.spacing.base.provenance).not.toBe("inferred");
	});

	it("does not claim a pill radius the page never painted", () => {
		const s = classifyDesignSystem({
			...DARK,
			evidence: [
				{ role: "section", tag: "div", area: 600 * 400, style: { backgroundColor: "rgb(25,28,33)", padding: "24px", borderRadius: "8px" } },
			],
			tokens: {},
		});
		expect(s.rounded.control.value).toBe("8px");
		expect(s.rounded.control.provenance).toBe("observed");
		// No 9999px anywhere in the source → the pill is a stock value, and says so.
		expect(s.rounded.pill.provenance).toBe("canonical");
	});
});

/** One dark plane and nothing else — the thinnest evidence that still classifies. */
const THIN: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1789000000,
	url: "https://thin.test",
	title: "Thin",
	evidence: [
		{ role: "section", tag: "body", area: 1440 * 900, style: { backgroundColor: "rgb(10, 10, 12)" } },
	],
};

describe("cssVariables — enrichment only", () => {
	it("mines variable colors as inferred candidates when DOM colors are thin", () => {
		const s = classifyDesignSystem({
			...THIN,
			cssVariables: [
				{ name: "--brand", value: "#ff5500" },
				{ name: "--accent-2", value: "oklch(0.7 0.15 250)" },
			],
		});
		// One observed color (< 4) → variables blend in, tagged inferred.
		expect(s.colors.accent.value).toBe("#ff5500");
		expect(s.colors.accent.provenance).toBe("inferred");
		// The one painted plane stays observed and stays the canvas.
		expect(s.colors.background.value).toBe("#0a0a0c");
		expect(s.colors.background.provenance).toBe("observed");
	});

	it("never lets variables outrank a full observed palette", () => {
		const s = classifyDesignSystem({
			...DARK,
			cssVariables: [{ name: "--brand", value: "#00ff00" }],
		});
		expect(s.colors.accent.value).toBe("#f97316");
		expect(s.colors.accent.provenance).toBe("observed");
	});

	it("mines spacing variables (px and rem) when the observed scale is thin", () => {
		const s = classifyDesignSystem({
			...THIN,
			cssVariables: [
				{ name: "--gap", value: "8px" },
				{ name: "--card-pad", value: "24px" },
				{ name: "--space-section", value: "2rem" },
			],
		});
		expect(s.spacing.base.value).toBe("8px");
		expect(s.spacing.base.provenance).toBe("inferred");
		expect(s.spacing.cardPadding.value).toBe("24px");
		expect(s.spacing.sectionPadding.value).toBe("32px");
	});

	it("ignores spacing variables when the observed scale is full", () => {
		const s = classifyDesignSystem({
			...DARK, // observed paddings: 10, 16, 20, 24, 80
			cssVariables: [{ name: "--gap", value: "4px" }],
		});
		expect(s.spacing.base.value).toBe("10px");
		expect(s.spacing.base.provenance).toBe("observed");
	});

	it("mines font-family variables as inferred candidates when groups are thin", () => {
		const s = classifyDesignSystem({
			...THIN,
			cssVariables: [{ name: "--font-body", value: "Inter, sans-serif" }],
		});
		expect(s.typography.bodyMd.fontFamily).toContain("Inter");
		expect(s.typography.bodyMd.provenance).toBe("inferred");
	});
});

describe("screenshot evidence — thin-DOM blend, gated", () => {
	const SHOT = {
		palette: [
			{ hex: "#ff5500", coverage: 0.4 },
			{ hex: "#2266ff", coverage: 0.2 },
		],
		text: [
			{ content: "Title", pixelHeight: 48 },
			{ content: "paragraph one", pixelHeight: 16 },
			{ content: "paragraph two", pixelHeight: 16 },
			{ content: "caption", pixelHeight: 10 },
		],
	};

	it("blends palette colors and derives a type scale when the DOM went thin", () => {
		const s = classifyDesignSystem(THIN, undefined, SHOT);
		expect(s.colors.accent.value).toBe("#ff5500");
		expect(s.colors.accent.provenance).toBe("inferred");
		// The observed canvas is untouched by the blend.
		expect(s.colors.background.value).toBe("#0a0a0c");
		expect(s.colors.background.provenance).toBe("observed");
		// Type scale clustered from pixel heights: 3 ranks, all inferred.
		expect(s.typography.displayLg.fontSize).toBe("48px");
		expect(s.typography.bodyMd.fontSize).toBe("16px");
		expect(s.typography.labelMd.fontSize).toBe("10px");
		expect(s.typography.displayLg.provenance).toBe("inferred");
		expect(s.typography.labelMd.provenance).toBe("inferred");
	});

	it("does not alter classification when the DOM evidence was rich", () => {
		const withShot = classifyDesignSystem(DARK, undefined, SHOT);
		const without = classifyDesignSystem(DARK);
		expect(withShot.colors).toEqual(without.colors);
		expect(withShot.typography).toEqual(without.typography);
	});

	it("tolerates a missing screenshot entirely", () => {
		const s = classifyDesignSystem(THIN);
		expect(s.colors.background.value).toBe("#0a0a0c");
	});
});
