import { describe, expect, it } from "vitest";
import { EMPTY_SYSTEM } from "../system.js";
import type { DesignSystem } from "../system.js";
import { designSystemToCssVars, kebab } from "../cssVars.js";
import { designSystemToTailwindTheme } from "../tailwindTheme.js";

function clone(system: DesignSystem): DesignSystem {
	return JSON.parse(JSON.stringify(system)) as DesignSystem;
}

function observedSystem(): DesignSystem {
	const s = clone(EMPTY_SYSTEM);
	s.meta.name = "letta.com";
	s.colors.primary = { value: "#2200cc", provenance: "observed" };
	s.colors.textSecondary = { value: "#5f5f68", provenance: "inferred" };
	s.spacing.base = { value: "12px", provenance: "observed" };
	return s;
}

const HONESTY_WORDS = ["observed", "inferred", "manual", "canonical"];

describe("designSystemToCssVars", () => {
	it("gives every declaration exactly one provenance seam", () => {
		const css = designSystemToCssVars(observedSystem());
		const declarations = css
			.split("\n")
			.filter((line) => line.trimStart().startsWith("--"));
		expect(declarations.length).toBeGreaterThanOrEqual(18);
		for (const line of declarations) {
			const words = HONESTY_WORDS.filter((w) => line.includes(`/* ${w}`));
			expect(words, line).toHaveLength(1);
		}
	});

	it("marks observed and inferred values with their own tags, not each other's", () => {
		const css = designSystemToCssVars(observedSystem());
		expect(css).toContain("--color-primary: #2200cc; /* observed */");
		expect(css).toContain("--color-text-secondary: #5f5f68; /* inferred */");
		expect(css).toContain("--space-base: 12px; /* observed */");
	});

	it("names canonical values as stock, never as inferred", () => {
		const css = designSystemToCssVars(clone(EMPTY_SYSTEM));
		expect(css).toContain("canonical — stock value, not from this page");
		expect(css).not.toContain("/* inferred */");
		expect(css).not.toContain("/* observed */");
	});

	it("is deterministic", () => {
		const s = observedSystem();
		expect(designSystemToCssVars(s)).toEqual(designSystemToCssVars(s));
	});

	it("kebab-cases compound role names", () => {
		expect(kebab("textPrimary")).toBe("text-primary");
		expect(kebab("sectionPadding")).toBe("section-padding");
		expect(kebab("displayLg")).toBe("display-lg");
	});
});

describe("designSystemToTailwindTheme", () => {
	it("emits a JS module whose every token line carries one seam comment", () => {
		const js = designSystemToTailwindTheme(observedSystem());
		expect(js).toContain("export default {");
		const tokenLines = js
			.split("\n")
			.filter((line) => line.includes('": '));
		expect(tokenLines.length).toBeGreaterThanOrEqual(18);
		for (const line of tokenLines) {
			const words = HONESTY_WORDS.filter((w) => line.includes(`// ${w}`));
			expect(words, line).toHaveLength(1);
		}
	});

	it("carries the seam JSON cannot: canonical named as stock", () => {
		const js = designSystemToTailwindTheme(clone(EMPTY_SYSTEM));
		expect(js).toContain("// canonical — stock value, not from this page");
		expect(js).not.toContain("// inferred");
	});

	it("places captured values under the right Tailwind namespaces", () => {
		const js = designSystemToTailwindTheme(observedSystem());
		expect(js).toMatch(/colors: \{[\s\S]*"primary": "#2200cc", \/\/ observed/);
		expect(js).toMatch(/spacing: \{[\s\S]*"base": "12px", \/\/ observed/);
		expect(js).toMatch(/borderRadius: \{[\s\S]*"card":/);
	});

	it("is deterministic", () => {
		const s = observedSystem();
		expect(designSystemToTailwindTheme(s)).toEqual(
			designSystemToTailwindTheme(s),
		);
	});
});
