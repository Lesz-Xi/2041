import { describe, expect, it } from "vitest";
import { createDesignStore } from "../../state/store.js";
import type { DesignState } from "../../state/store.js";
import { buildNativePackage } from "../packageBuilder.js";

function stateWith(overrides: Partial<DesignState>): DesignState {
	return { ...createDesignStore().getSnapshot(), ...overrides };
}

/**
 * Regression guards for D-3/05 §1: `importHtml` is NOT an upload discriminator —
 * native delivers an import event on the URL path too — so `sectionCount` and
 * `source.kind` must key off the native-stated `sourceKind`, never off adjacent
 * state. The edge that caught it: a URL capture that ran and produced zero
 * sections must report 0, not null.
 */
describe("buildNativePackage section/source facts", () => {
	it("reports 0 (ran, found none) for a zero-section URL capture even with importHtml set", () => {
		const pkg = buildNativePackage(
			stateWith({
				sourceKind: "url",
				importHtml: "<html><body>extracted dom</body></html>",
				capturedSections: [],
			}),
		);
		expect((pkg.evidence as Record<string, unknown>).sectionCount).toBe(0);
	});

	it("reports null (no scroll capture ran) for an HTML upload", () => {
		const pkg = buildNativePackage(
			stateWith({
				sourceKind: "upload",
				importHtml: "<html><body>uploaded</body></html>",
				capturedSections: [],
			}),
		);
		expect((pkg.evidence as Record<string, unknown>).sectionCount).toBeNull();
	});

	it("reports the real count for a URL capture with sections", () => {
		const pkg = buildNativePackage(
			stateWith({
				sourceKind: "url",
				importHtml: "<html></html>",
				capturedSections: ["data:image/png;base64,a", "data:image/png;base64,b"],
			}),
		);
		expect((pkg.evidence as Record<string, unknown>).sectionCount).toBe(2);
	});

	it("no longer claims every capture came from a file", () => {
		const url = buildNativePackage(stateWith({ sourceKind: "url" }));
		const upload = buildNativePackage(stateWith({ sourceKind: "upload" }));
		expect((url.source as Record<string, unknown>).kind).toBe("url");
		expect((upload.source as Record<string, unknown>).kind).toBe("file");
	});
});
