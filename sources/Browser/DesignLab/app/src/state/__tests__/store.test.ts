import { EMPTY_SYSTEM } from "@design-core";
import { describe, expect, it } from "vitest";
import type { DesignEvidenceV1 } from "../../bridge/native.js";
import { createDesignStore } from "../store.js";

const EVIDENCE: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1753112520,
	url: "https://letta.com",
	title: "letta.com",
};

const EXTRACTION = {
	extractedAt: 1753112520,
	observedEvidenceRows: 40,
	regions: [],
	components: [],
	captureId: "letta.com-1753112520-3",
};

describe("design store reset", () => {
	it("restores the pre-import reference state, preserving operator-owned state", () => {
		const store = createDesignStore();
		store.dispatch({
			type: "beginImport",
			name: "letta.com",
			importHtml: "<html><body>dom</body></html>",
			sourceKind: "url",
			captureId: "letta.com-1753112520-3",
		});
		store.dispatch({
			type: "setSections",
			sections: ["data:image/png;base64,a"],
		});
		store.dispatch({
			type: "captured",
			system: EMPTY_SYSTEM,
			designMd: "# letta.com",
			extraction: EXTRACTION,
			evidence: EVIDENCE,
		});
		store.dispatch({
			type: "setScreenshotEvidence",
			evidence: { captureId: "letta.com-1753112520-3", palette: [], text: [] },
			merged: false,
		});
		store.dispatch({ type: "setAnalyzing", analyzing: true });
		store.dispatch({
			type: "setStatus",
			status: { status: "extracted", detail: "letta.com" },
		});
		store.dispatch({ type: "toggleSection", sectionId: "typography" });

		store.dispatch({ type: "reset" });

		const s = store.getSnapshot();
		// Reference state: back to the pre-import defaults.
		expect(s.captured).toBe(false);
		expect(s.importHtml).toBeNull();
		expect(s.capturedSections).toEqual([]);
		expect(s.sourceName).toBeNull();
		expect(s.sourceKind).toBeNull();
		expect(s.captureId).toBeNull();
		expect(s.designMd).toBe("");
		expect(s.lastExtraction).toBeNull();
		expect(s.lastEvidence).toBeNull();
		expect(s.screenshotEvidence).toBeNull();
		expect(s.screenshotMerged).toBe(false);
		expect(s.analyzing).toBe(false);
		// Operator/native-owned state survives: rack layout and the status log.
		expect(s.openSections.typography).toBe(true);
		expect(s.openSections.colors).toBe(true);
		expect(s.status).toEqual({ status: "extracted", detail: "letta.com" });
	});

	it("makes the state unexportable (no captureId, not captured)", () => {
		const store = createDesignStore();
		store.dispatch({
			type: "beginImport",
			name: "source",
			importHtml: "<html></html>",
			sourceKind: "upload",
			captureId: "source-1-1",
		});
		store.dispatch({ type: "reset" });
		const s = store.getSnapshot();
		expect(s.captured).toBe(false);
		expect(s.captureId).toBeNull();
	});
});

describe("design store beginImport", () => {
	it("clears every capture-derived value, so the panel shows a capturing state and export is disabled", () => {
		const store = createDesignStore();
		store.dispatch({
			type: "beginImport",
			name: "letta.com",
			importHtml: "<html><body>dom</body></html>",
			sourceKind: "url",
			captureId: "letta.com-1753112520-3",
		});
		store.dispatch({
			type: "setSections",
			sections: ["data:image/png;base64,a"],
		});
		store.dispatch({
			type: "captured",
			system: EMPTY_SYSTEM,
			designMd: "# letta.com",
			extraction: EXTRACTION,
			evidence: EVIDENCE,
		});
		store.dispatch({
			type: "setScreenshotEvidence",
			evidence: { captureId: "letta.com-1753112520-3", palette: [], text: [] },
			merged: true,
		});

		// A new import begins: nothing from the old capture may survive.
		store.dispatch({
			type: "beginImport",
			name: "next",
			importHtml: "<html><body>next</body></html>",
			sourceKind: "upload",
			captureId: "next-1-1",
		});

		const s = store.getSnapshot();
		expect(s.captureId).toBe("next-1-1");
		expect(s.captured).toBe(false);
		expect(s.system).toBe(EMPTY_SYSTEM);
		expect(s.designMd).toBe("");
		expect(s.capturedSections).toEqual([]);
		expect(s.lastExtraction).toBeNull();
		expect(s.lastEvidence).toBeNull();
		expect(s.screenshotEvidence).toBeNull();
		expect(s.screenshotMerged).toBe(false);
	});
});
