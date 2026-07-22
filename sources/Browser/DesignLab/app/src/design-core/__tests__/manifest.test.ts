import { describe, expect, it } from "vitest";
import { parseCanvasArtifact, parseSourceManifest } from "../index.js";

describe("parseSourceManifest (defensive)", () => {
	// Shape taken verbatim from a real .aurelian/canvas/sources/*/source-manifest.json
	const real = {
		assetRoot: "/Users/lesz/…/kujira-html-1782227615576",
		importedAt: 1782227615,
		originalPath: "/Users/lesz/Documents/lesz-core-design/Kujira.html",
		schemaVersion: "aurelian.design-source.v1",
		sourcePath: "/Users/lesz/…/kujira-html-1782227615576/source.html",
	};

	it("maps a valid manifest and converts seconds to ms", () => {
		const res = parseSourceManifest(real, "kujira-html-1782227615576");
		expect(res.ok).toBe(true);
		if (res.ok) {
			expect(res.value.slug).toBe("kujira-html-1782227615576");
			expect(res.value.importedAt).toBe(1782227615);
			expect(res.value.importedAtMs).toBe(1782227615000);
			expect(res.value.schemaVersion).toBe("aurelian.design-source.v1");
		}
	});

	it("rejects a non-object", () => {
		expect(parseSourceManifest(null, "x").ok).toBe(false);
		expect(parseSourceManifest("str", "x").ok).toBe(false);
	});

	it("rejects a manifest missing sourcePath", () => {
		const res = parseSourceManifest({ importedAt: 1 }, "x");
		expect(res.ok).toBe(false);
	});

	it("tolerates a missing importedAt (defaults to 0)", () => {
		const res = parseSourceManifest({ sourcePath: "/a/source.html" }, "x");
		expect(res.ok).toBe(true);
		if (res.ok) {
			expect(res.value.importedAt).toBe(0);
		}
	});
});

describe("parseCanvasArtifact", () => {
	const canvas = [
		"---",
		"artifact_type: CanvasArtifact",
		"design_system_id: aurelian",
		"status: draft",
		"review_status: needs-review",
		"source_origin: sidecar",
		"---",
		"",
		"# Canvas Artifact",
	].join("\n");

	it("extracts normalized frontmatter fields", () => {
		const meta = parseCanvasArtifact(canvas);
		expect(meta.artifactType).toBe("CanvasArtifact");
		expect(meta.designSystemId).toBe("aurelian");
		expect(meta.sourceOrigin).toBe("sidecar");
		expect(meta.reviewStatus).toBe("needs-review");
	});
});
