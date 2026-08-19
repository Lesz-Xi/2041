import { EMPTY_SYSTEM } from "@design-core";
import { describe, expect, it } from "vitest";
import { createDesignStore } from "../store.js";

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
			extraction: {
				extractedAt: 1753112520,
				observedEvidenceRows: 40,
				regions: [],
				components: [],
			},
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
