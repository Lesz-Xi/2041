import { describe, expect, it } from "vitest";
import {
	designSystemToMarkdown,
	EMPTY_SYSTEM,
	generateProse,
	parseColorsFromMarkdown,
	withProse,
	type DesignSystem,
} from "../index.js";

const SYSTEM: DesignSystem = {
	...EMPTY_SYSTEM,
	meta: { version: "2026-05-22", name: "Lexicon", description: "A pricing section." },
	appearance: "dark",
	colors: {
		primary: { value: "#f97316", provenance: "observed" },
		secondary: { value: "#a1a1aa", provenance: "observed" },
		accent: { value: "#f97316", provenance: "observed" },
		background: { value: "#000000", provenance: "observed" },
		surface: { value: "#191c21", provenance: "observed" },
		textPrimary: { value: "#ffffff", provenance: "observed" },
		textSecondary: { value: "#a1a1aa", provenance: "observed" },
		border: { value: "#27272a", provenance: "inferred" },
	},
};

describe("generateProse", () => {
	const prose = generateProse(SYSTEM);
	it("parameterizes color prose with the real values", () => {
		expect(prose.colors).toContain("#f97316");
		expect(prose.colors).toContain("#000000");
	});
	it("names the appearance in guardrails", () => {
		expect(prose.guardrails.join(" ")).toContain("dark");
	});
});

describe("designSystemToMarkdown", () => {
	const md = designSystemToMarkdown(SYSTEM);

	it("emits frontmatter + all prose section headers", () => {
		expect(md.startsWith("---\n")).toBe(true);
		for (const h of ["## Overview", "## Composition", "## Colors", "## Typography", "## Layout", "## Components", "## Motion", "## Guardrails"]) {
			expect(md).toContain(h);
		}
	});

	it("frontmatter round-trips the 8 color roles (kebab-case)", () => {
		const colors = parseColorsFromMarkdown(md);
		expect(colors.primary).toBe("#f97316");
		expect(colors.background).toBe("#000000");
		expect(colors["text-primary"]).toBe("#ffffff");
		expect(colors["text-secondary"]).toBe("#a1a1aa");
		expect(colors.border).toBe("#27272a");
	});

	it("includes the display font family in the body", () => {
		expect(md).toContain(SYSTEM.typography.displayLg.fontFamily);
	});

	it("withProse fills prose without mutating input", () => {
		const filled = withProse(SYSTEM);
		expect(filled.prose.overview.length).toBeGreaterThan(0);
		expect(SYSTEM.prose.overview).toBe("");
	});
});

describe("interaction states in DESIGN.md", () => {
	it("says the pass never ran rather than claiming generic motion", () => {
		// EMPTY_SYSTEM.interactions.observed === false
		const md = designSystemToMarkdown(SYSTEM);
		expect(md).toContain("were not captured");
		expect(md).not.toContain("## Interactions");
		// The old canned sentence must not reappear for an uninspected source.
		expect(md).not.toContain("masked reveals, staggered entrance");
	});

	it("distinguishes 'ran and found nothing' from 'never ran'", () => {
		const md = designSystemToMarkdown({
			...SYSTEM,
			interactions: {
				states: [],
				coverage: { sheetsRead: 3, sheetsBlocked: 2, rulesFound: 0, targetsMatched: 0 },
				observed: true,
			},
		});
		expect(md).toContain("No declared hover, focus, or press state changes were observed");
		expect(md).toContain("2 stylesheet(s) were cross-origin");
		expect(md).not.toContain("## Interactions");
	});

	it("tabulates observed states with their real transitions", () => {
		const md = designSystemToMarkdown({
			...SYSTEM,
			interactions: {
				states: [
					{
						selector: "a.cta",
						role: "action",
						tag: "a",
						text: "Get started",
						state: "hover",
						changes: [
							{ property: "background-color", from: "rgb(255, 90, 31)", to: "rgb(255, 122, 69)" },
							{ property: "transform", from: "none", to: "translateY(-2px)" },
						],
						transition: "background-color 0.24s cubic-bezier(0.2, 0.8, 0.2, 1)",
					},
				],
				coverage: { sheetsRead: 1, sheetsBlocked: 0, rulesFound: 1, targetsMatched: 1 },
				observed: true,
			},
		});
		expect(md).toContain("## Interactions");
		expect(md).toContain("`:hover`");
		expect(md).toContain('a "Get started"');
		expect(md).toContain("translateY(-2px)");
		expect(md).toContain("cubic-bezier(0.2, 0.8, 0.2, 1)");
		// Motion prose is now derived from the evidence, not canned.
		expect(md).toContain("Observed 1 interaction state");
		expect(md).toContain("background-color, transform");
	});
});

// Coverage-first is what justifies shipping no `trust-report.md`: the human-readable
// receipts have to live in the artifact that actually gets read (Coms D-3/02, D-3/08).
describe("Capture Coverage section", () => {
	const TRUST = {
		schemaVersion: "aurelian.trust-report.v1" as const,
		roles: { observed: 14, inferred: 3, canonical: 1, manual: 0, total: 18 },
		sections: 12,
		interactions: { ran: true, states: 3, sheetsRead: 4, sheetsBlocked: 2 },
		evidenceRows: 148,
		coverage: null,
		lowConfidence: false,
		overlays: null,
		summary: "14 of 18 observed · 12 sections · 2 stylesheets unreadable",
	};

	it("places coverage before the system it describes", () => {
		const md = designSystemToMarkdown(SYSTEM, TRUST);
		const coverage = md.indexOf("## Capture Coverage");
		expect(coverage).toBeGreaterThan(-1);
		// Before every content section — a spec that buries its caveats doesn't get them read.
		for (const heading of ["## Colors", "## Typography", "## Layout", "## Components"]) {
			expect(coverage).toBeLessThan(md.indexOf(heading));
		}
	});

	it("reports counts and named gaps, never a score", () => {
		const md = designSystemToMarkdown(SYSTEM, TRUST);
		expect(md).toContain("14 of 18 values");
		expect(md).toContain("Canonical (stock)");
		expect(md).toContain("2 stylesheets unreadable");
		// A ledger, not a scorecard — a percentage would be a judgment about the source.
		expect(md).not.toMatch(/\d+\s?%/);
		expect(md.toLowerCase()).not.toContain("score");
	});

	it("names a dismissed overlay in coverage when the report carries one", () => {
		const md = designSystemToMarkdown(SYSTEM, {
			...TRUST,
			overlays: { dismissed: true, vendors: ["onetrust"] },
			summary: "14 of 18 observed · 12 sections · legal overlay dismissed (onetrust)",
		});
		expect(md).toContain("| Overlays | legal overlay dismissed (onetrust) |");
	});

	it("omits the stylesheets row when nothing was blocked", () => {
		const md = designSystemToMarkdown(SYSTEM, {
			...TRUST,
			interactions: { ran: true, states: 3, sheetsRead: 4, sheetsBlocked: 0 },
		});
		expect(md).not.toContain("| Stylesheets |");
	});

	it("emits no coverage section when no report was supplied", () => {
		expect(designSystemToMarkdown(SYSTEM)).not.toContain("## Capture Coverage");
	});
});
