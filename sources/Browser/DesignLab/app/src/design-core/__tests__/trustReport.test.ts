import { describe, expect, it } from "vitest";
import { EMPTY_SYSTEM, EMPTY_INTERACTIONS } from "../system.js";
import type { DesignSystem } from "../system.js";
import { computeTrustReport } from "../trustReport.js";

function clone(system: DesignSystem): DesignSystem {
	return JSON.parse(JSON.stringify(system)) as DesignSystem;
}

/** A capture where some values were genuinely measured. */
function observedSystem(): DesignSystem {
	const s = clone(EMPTY_SYSTEM);
	s.colors.primary.provenance = "observed";
	s.colors.background.provenance = "observed";
	s.colors.textSecondary.provenance = "inferred";
	s.typography.bodyMd.provenance = "observed";
	s.spacing.base = { value: "12px", provenance: "observed" };
	s.rounded.card = { value: "10px", provenance: "observed" };
	return s;
}

describe("computeTrustReport", () => {
	it("counts all four honesty words over the full 18-value set", () => {
		const report = computeTrustReport(observedSystem(), null, 3);
		expect(report.roles.total).toBe(18);
		expect(report.roles.observed).toBe(5);
		expect(report.roles.inferred).toBe(1);
		expect(report.roles.manual).toBe(0);
		expect(report.roles.canonical).toBe(12);
		expect(
			report.roles.observed +
				report.roles.inferred +
				report.roles.manual +
				report.roles.canonical,
		).toBe(report.roles.total);
	});

	it("never files canonical stock values as inferred (the D-3 schema-fix regression)", () => {
		const report = computeTrustReport(clone(EMPTY_SYSTEM), null, null);
		expect(report.roles.canonical).toBe(18);
		expect(report.roles.inferred).toBe(0);
		expect(report.summary).toContain("18 canonical");
		expect(report.summary).not.toContain("inferred");
	});

	it("keeps the three section facts as three distinct strings", () => {
		const base = observedSystem();
		const upload = computeTrustReport(base, null, null).summary;
		const ranEmpty = computeTrustReport(base, null, 0).summary;
		const ranFull = computeTrustReport(base, null, 12).summary;
		expect(upload).toContain("no scroll capture (HTML source)");
		expect(ranEmpty).toContain("0 sections captured");
		expect(ranFull).toContain("12 sections");
		expect(new Set([upload, ranEmpty, ranFull]).size).toBe(3);
	});

	it("keeps pass-never-ran distinct from ran-and-found-nothing", () => {
		const neverRan = clone(EMPTY_SYSTEM);
		neverRan.interactions = { ...EMPTY_INTERACTIONS };

		const ranAndEmpty = clone(EMPTY_SYSTEM);
		ranAndEmpty.interactions = {
			states: [],
			coverage: { sheetsRead: 3, sheetsBlocked: 0, rulesFound: 0, targetsMatched: 0 },
			observed: true,
		};

		const a = computeTrustReport(neverRan, null, 2).summary;
		const b = computeTrustReport(ranAndEmpty, null, 2).summary;
		expect(a).toContain("interaction pass not run");
		expect(b).toContain("no interaction states found");
		expect(a).not.toEqual(b);
	});

	it("surfaces unreadable stylesheets", () => {
		const s = clone(EMPTY_SYSTEM);
		s.interactions = {
			states: [],
			coverage: { sheetsRead: 4, sheetsBlocked: 2, rulesFound: 9, targetsMatched: 3 },
			observed: true,
		};
		const report = computeTrustReport(s, null, 2);
		expect(report.interactions.sheetsBlocked).toBe(2);
		expect(report.summary).toContain("2 stylesheets unreadable");
	});

	it("surfaces a dismissed legal overlay without scoring the source", () => {
		const report = computeTrustReport(
			observedSystem(),
			{
				observedEvidenceRows: 12,
				overlays: { dismissed: true, vendors: ["onetrust"] },
			},
			3,
		);
		expect(report.overlays?.dismissed).toBe(true);
		expect(report.summary).toContain("legal overlay dismissed (onetrust)");
		expect(report.summary.toLowerCase()).not.toContain("score");
	});

	it("omits overlay wording when nothing was dismissed", () => {
		const report = computeTrustReport(observedSystem(), { observedEvidenceRows: 12 }, 3);
		expect(report.overlays).toBeNull();
		expect(report.summary).not.toContain("overlay");
	});

	it("is deterministic and never derives sections from adjacent state", () => {
		const s = observedSystem();
		const first = computeTrustReport(s, { observedEvidenceRows: 40 }, 7);
		const second = computeTrustReport(s, { observedEvidenceRows: 40 }, 7);
		expect(first).toEqual(second);
		expect(first.sections).toBe(7);
		expect(first.evidenceRows).toBe(40);
	});

	it("explains thin evidence with honest coverage facts", () => {
		const report = computeTrustReport(
			clone(EMPTY_SYSTEM),
			{
				observedEvidenceRows: 5,
				coverage: {
					elementsScanned: 10,
					shadowRoots: 12,
					iframesSameOrigin: 0,
					iframesCrossOrigin: 2,
					canvasElements: 1,
					webglCanvases: 0,
					sheetsRead: 1,
					sheetsBlocked: 4,
					adoptedSheetsRead: 0,
					extractionPasses: 3,
				},
			},
			2,
		);
		expect(report.summary).toContain("12 shadow roots not traversed");
		expect(report.summary).toContain("4 cross-origin stylesheets unreadable");
		expect(report.summary).toContain(
			"canvas/WebGL content detected — DOM evidence partial",
		);
		expect(report.summary).toContain("evidence merged from 3 scroll passes");
		expect(report.lowConfidence).toBe(true);
		expect(report.summary).toContain("low confidence");
	});

	it("marks low confidence when blocked sheets outnumber read ones", () => {
		const coverage = {
			elementsScanned: 40,
			shadowRoots: 0,
			iframesSameOrigin: 0,
			iframesCrossOrigin: 0,
			canvasElements: 0,
			webglCanvases: 0,
			sheetsRead: 1,
			sheetsBlocked: 3,
			adoptedSheetsRead: 0,
			extractionPasses: 1,
		};
		expect(
			computeTrustReport(clone(EMPTY_SYSTEM), { observedEvidenceRows: 5, coverage }, 2)
				.lowConfidence,
		).toBe(true);
		expect(
			computeTrustReport(
				clone(EMPTY_SYSTEM),
				{
					observedEvidenceRows: 5,
					coverage: { ...coverage, sheetsRead: 4, sheetsBlocked: 1 },
				},
				2,
			).lowConfidence,
		).toBe(false);
	});

	it("omits coverage facts when the evidence predates the coverage ledger", () => {
		const report = computeTrustReport(
			clone(EMPTY_SYSTEM),
			{ observedEvidenceRows: 5 },
			2,
		);
		expect(report.coverage).toBeNull();
		expect(report.lowConfidence).toBe(false);
		expect(report.summary).not.toContain("shadow");
		expect(report.summary).not.toContain("low confidence");
	});
});
