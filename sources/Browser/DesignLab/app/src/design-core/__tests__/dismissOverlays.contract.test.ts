import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const dismissPath = join(
	dirname(fileURLToPath(import.meta.url)),
	"../../../../design-lab-dismiss-overlays.js",
);
const src = readFileSync(dismissPath, "utf8");

describe("design-lab-dismiss-overlays contract", () => {
	it("targets known consent vendors only", () => {
		expect(src).toContain("onetrust");
		expect(src).toContain("cookiebot");
		expect(src).toContain("quantcast");
		expect(src).toContain("didomi");
		expect(src).toContain("trustarc");
		expect(src).toContain("sourcepoint");
		expect(src).not.toContain("[role=dialog]");
	});

	it("prefers reject over accept, then removes the painted root", () => {
		expect(src.indexOf("reject")).toBeLessThan(src.indexOf("accept"));
		expect(src).toContain("el.remove()");
	});

	it("returns dismissed / vendors / remaining", () => {
		expect(src).toContain("dismissed");
		expect(src).toContain("vendors");
		expect(src).toContain("remaining");
	});
});
