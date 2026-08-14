import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const serializePath = join(
	dirname(fileURLToPath(import.meta.url)),
	"../../../../design-lab-serialize-source.js",
);
const src = readFileSync(serializePath, "utf8");

/**
 * The serializer is evaluated inside the extraction WKWebView, not here.
 * These assertions lock the contract the native host depends on: clone
 * before mutate, drop script-like fetches, keep a reconstruction base.
 */
describe("design-lab-serialize-source contract", () => {
	it("clones the document before stripping", () => {
		expect(src).toContain("cloneNode(true)");
	});

	it("removes scripts and script-like link fetches", () => {
		expect(src).toContain('querySelectorAll("script")');
		expect(src).toContain("modulepreload");
		expect(src).toContain("SCRIPT_AS");
		expect(src).toContain("script-src 'none'");
	});

	it("neutralizes meta refresh so export cannot bounce back to the origin", () => {
		expect(src).toContain("refresh");
		expect(src).toContain("http-equiv");
	});

	it("keeps a reconstruction base so CSS and images still resolve", () => {
		expect(src).toContain('createElement("base")');
		expect(src).toContain("document.baseURI");
	});

	it("strips known consent overlay roots from the reconstruction", () => {
		expect(src).toContain("#onetrust-consent-sdk");
		expect(src).toContain("#CybotCookiebotDialog");
	});
});
