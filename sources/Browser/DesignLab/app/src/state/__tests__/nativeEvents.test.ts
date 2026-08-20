import { describe, expect, it, vi } from "vitest";
import type { DesignEvidenceV1 } from "../../bridge/native.js";
import { applyNativeEvent } from "../DesignPanelContext.js";
import { createDesignStore } from "../store.js";

/** Thin DOM evidence — the case screenshot evidence exists for. */
const THIN: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1753112520,
	url: "https://thin.test",
	title: "Thin",
	evidence: [
		{ role: "section", tag: "body", area: 1440 * 900, style: { backgroundColor: "rgb(10, 10, 12)" } },
	],
};

/** Rich DOM evidence — screenshot data must not alter classification. */
const RICH: DesignEvidenceV1 = {
	...THIN,
	title: "Rich",
	evidence: [
		{ role: "section", tag: "body", area: 1440 * 2000, style: { backgroundColor: "rgb(10, 10, 12)", padding: "80px" } },
		{ role: "section", tag: "div", area: 600 * 400, style: { backgroundColor: "rgb(24, 27, 32)", padding: "24px", borderRadius: "8px" } },
		{ role: "heading", tag: "h1", area: 800 * 80, style: { color: "rgb(244, 240, 230)", fontFamily: "Inter", fontSize: "64px", fontWeight: "500" } },
		{ role: "element", tag: "p", area: 700 * 200, style: { color: "rgb(154, 160, 168)", fontFamily: "Manrope", fontSize: "16px", fontWeight: "400" } },
		{ role: "action", tag: "a", area: 160 * 44, style: { backgroundColor: "rgb(143, 181, 133)", color: "rgb(11,13,16)" } },
	],
	tokens: {
		typography: {
			"observed-type-1": { fontFamily: "Manrope", fontSize: "16px", fontWeight: "400", lineHeight: "24px", letterSpacing: "normal", count: 120, provenance: "observed" },
			"observed-type-2": { fontFamily: "Inter", fontSize: "64px", fontWeight: "500", lineHeight: "64px", letterSpacing: "-1px", count: 8, provenance: "observed" },
			"observed-type-3": { fontFamily: "JetBrains Mono", fontSize: "12px", fontWeight: "600", lineHeight: "16px", letterSpacing: "0.1em", count: 40, provenance: "observed" },
		},
	},
};

const SHOT = {
	palette: [{ hex: "#ff5500", coverage: 0.4 }],
	text: [
		{ content: "Title", pixelHeight: 48 },
		{ content: "para", pixelHeight: 16 },
		{ content: "para two", pixelHeight: 16 },
		{ content: "caption", pixelHeight: 10 },
	],
};

function storeWithCapture(captureId = "cap-1") {
	const store = createDesignStore();
	applyNativeEvent(store, {
		kind: "import",
		payload: {
			name: "thin.test",
			html: "<html></html>",
			sourcePath: "https://thin.test",
			assetRoot: "",
			sourceKind: "url",
			captureId,
		},
	});
	return store;
}

describe("captureId correlation", () => {
	it("drops sections/extraction/screenshotEvidence from a superseded capture", () => {
		const debug = vi.spyOn(console, "debug").mockImplementation(() => {});
		const store = storeWithCapture("cap-1");
		applyNativeEvent(store, {
			kind: "sections",
			payload: { captureId: "cap-old", sections: ["data:image/png;base64,a"] },
		});
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-old", evidence: THIN },
		});
		applyNativeEvent(store, {
			kind: "screenshotEvidence",
			payload: { captureId: "cap-old", ...SHOT },
		});
		const s = store.getSnapshot();
		expect(s.capturedSections).toEqual([]);
		expect(s.captured).toBe(false);
		expect(s.screenshotEvidence).toBeNull();
		expect(debug).toHaveBeenCalled();
		debug.mockRestore();
	});

	it("accepts events for the current capture", () => {
		const store = storeWithCapture("cap-1");
		applyNativeEvent(store, {
			kind: "sections",
			payload: { captureId: "cap-1", sections: ["data:image/png;base64,a"] },
		});
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-1", evidence: THIN },
		});
		const s = store.getSnapshot();
		expect(s.capturedSections).toEqual(["data:image/png;base64,a"]);
		expect(s.captured).toBe(true);
		expect(s.lastExtraction?.captureId).toBe("cap-1");
		expect(s.lastEvidence).toBe(THIN);
	});
});

describe("screenshot evidence merge", () => {
	it("blends into classification when DOM evidence was thin", () => {
		const store = storeWithCapture("cap-1");
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-1", evidence: THIN },
		});
		applyNativeEvent(store, {
			kind: "screenshotEvidence",
			payload: { captureId: "cap-1", ...SHOT },
		});
		const s = store.getSnapshot();
		expect(s.screenshotMerged).toBe(true);
		expect(s.screenshotEvidence?.palette[0]?.hex).toBe("#ff5500");
		expect(s.system.colors.accent.value).toBe("#ff5500");
		expect(s.system.colors.accent.provenance).toBe("inferred");
		expect(s.system.typography.displayLg.fontSize).toBe("48px");
		expect(s.system.typography.displayLg.provenance).toBe("inferred");
		// The DESIGN.md receipt is recomputed with the merged system.
		expect(s.designMd).toContain("#ff5500");
	});

	it("retains but does not apply screenshot data when DOM evidence was rich", () => {
		const store = storeWithCapture("cap-1");
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-1", evidence: RICH },
		});
		const before = store.getSnapshot().system;
		applyNativeEvent(store, {
			kind: "screenshotEvidence",
			payload: { captureId: "cap-1", ...SHOT },
		});
		const s = store.getSnapshot();
		expect(s.screenshotMerged).toBe(false);
		expect(s.screenshotEvidence).not.toBeNull();
		expect(s.system).toBe(before);
	});

	it("never requires screenshot evidence — capture works without it", () => {
		const store = storeWithCapture("cap-1");
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-1", evidence: THIN },
		});
		const s = store.getSnapshot();
		expect(s.captured).toBe(true);
		expect(s.screenshotEvidence).toBeNull();
		expect(s.screenshotMerged).toBe(false);
	});
});

describe("sink error containment", () => {
	it("a throwing payload surfaces an error status and releases analyzing", () => {
		const err = vi.spyOn(console, "error").mockImplementation(() => {});
		const store = storeWithCapture("cap-1");
		store.dispatch({ type: "setAnalyzing", analyzing: true });
		// A getter that throws when the handler reads `evidence.evidence`.
		const evil: DesignEvidenceV1 = {
			schemaVersion: "aurelian.design-evidence.v1",
			extractedAt: 1,
			url: "",
			title: "",
			get evidence(): unknown[] {
				throw new Error("boom");
			},
		};
		applyNativeEvent(store, {
			kind: "extraction",
			payload: { captureId: "cap-1", evidence: evil },
		});
		const s = store.getSnapshot();
		expect(s.status?.status).toBe("error");
		expect(s.analyzing).toBe(false);
		expect(s.captured).toBe(false);
		err.mockRestore();
	});
});
