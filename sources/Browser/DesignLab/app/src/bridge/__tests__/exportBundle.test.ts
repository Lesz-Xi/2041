import { describe, expect, it } from "vitest";
import { createDesignStore } from "../../state/store.js";
import type { DesignState } from "../../state/store.js";
import { buildExportBundle } from "../packageBuilder.js";

function stateWith(overrides: Partial<DesignState>): DesignState {
	return { ...createDesignStore().getSnapshot(), ...overrides };
}

function capturedUrlState(overrides: Partial<DesignState> = {}): DesignState {
	const captureId =
		overrides.captureId === undefined
			? "letta.com-1753112520-3"
			: overrides.captureId;
	return stateWith({
		captured: true,
		captureId,
		sourceKind: "url",
		sourceName: "letta.com",
		importHtml: "<html><body>extracted dom</body></html>",
		capturedSections: ["data:image/png;base64,a", "data:image/png;base64,b"],
		lastExtraction: {
			extractedAt: 1753112520,
			observedEvidenceRows: 40,
			regions: [],
			components: [],
			...(captureId ? { captureId } : {}),
		},
		...overrides,
	});
}

const EXPECTED_DOCUMENTS = [
	"DESIGN.md",
	"tokens.css",
	"tailwind.theme.js",
	"design-tokens.json",
	"aurelian-design-package.json",
	"trust-report.json",
];

describe("buildExportBundle", () => {
	it("refuses to build a bundle for an uncaptured or identity-less state", () => {
		expect(buildExportBundle(stateWith({}))).toBeNull();
		expect(
			buildExportBundle(capturedUrlState({ captureId: null })),
		).toBeNull();
		expect(buildExportBundle(capturedUrlState({ captured: false }))).toBeNull();
	});

	it("ships exactly the agreed document set — no more, no fewer", () => {
		const bundle = buildExportBundle(capturedUrlState());
		expect(Object.keys(bundle!.documents).sort()).toEqual(
			[...EXPECTED_DOCUMENTS].sort(),
		);
	});

	it("names the folder <slug>--YYYY-MM-DD-HHmm with unsafe characters stripped", () => {
		const bundle = buildExportBundle(
			capturedUrlState({ sourceName: 'a/b:c*d?"<>|' }),
		);
		expect(bundle!.folderName).toMatch(/^[^\\/:*?"<>|]+--\d{4}-\d{2}-\d{2}-\d{4}$/);
	});

	it("computes expects from state, honestly per source kind", () => {
		const url = buildExportBundle(capturedUrlState());
		expect(url!.expects).toEqual({ sections: 2, sourceHtml: true });

		const upload = buildExportBundle(
			capturedUrlState({
				sourceKind: "upload",
				capturedSections: [],
				captureId: "brief-1753112520-4",
			}),
		);
		expect(upload!.expects).toEqual({ sections: 0, sourceHtml: true });
	});

	it("keeps the bundle's two receipt surfaces in agreement — trust-report.json's summary appears verbatim in DESIGN.md's coverage section", () => {
		const bundle = buildExportBundle(capturedUrlState());
		const report = JSON.parse(bundle!.documents["trust-report.json"]!);
		expect(bundle!.documents["DESIGN.md"]).toContain("## Capture Coverage");
		expect(bundle!.documents["DESIGN.md"]).toContain(report.summary);
	});

	it("keeps the three-way section fact in the receipt: upload reads null, zero-section URL reads 0", () => {
		const upload = buildExportBundle(
			capturedUrlState({ sourceKind: "upload", capturedSections: [] }),
		);
		expect(
			JSON.parse(upload!.documents["trust-report.json"]!).sections,
		).toBeNull();

		const ranEmpty = buildExportBundle(
			capturedUrlState({ capturedSections: [] }),
		);
		expect(
			JSON.parse(ranEmpty!.documents["trust-report.json"]!).sections,
		).toBe(0);
	});

	it("carries the captureId it was given, unaltered", () => {
		const bundle = buildExportBundle(capturedUrlState());
		expect(bundle!.captureId).toBe("letta.com-1753112520-3");
	});

	it("refuses when the extraction belongs to a different capture (export race)", () => {
		// Between a new import and its extraction, beginImport cleared
		// lastExtraction entirely — and a superseded capture's extraction must
		// never ship against the new captureId either.
		expect(
			buildExportBundle(capturedUrlState({ lastExtraction: null })),
		).toBeNull();
		expect(
			buildExportBundle(
				capturedUrlState({
					lastExtraction: {
						extractedAt: 1753112520,
						observedEvidenceRows: 40,
						regions: [],
						components: [],
						captureId: "letta.com-1753112520-2", // prior capture
					},
				}),
			),
		).toBeNull();
	});
});
