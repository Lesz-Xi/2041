/**
 * `tokens.css` emitter — the captured system as CSS custom properties, one
 * declaration per value, every declaration carrying its provenance as a
 * trailing comment. The seam is the point: a value the classifier reasoned to
 * (or a stock stand-in) must never read as equally certain as one measured off
 * the page (Design/D-2, "honesty that travels").
 *
 * Emitters format provenance; they never assign it. If a value arrives here
 * without a provenance the classifier determined, that is an upstream bug —
 * nothing in this file defaults, infers, or upgrades a tag.
 */

import type { DesignSystem } from "./system.js";
import { COLOR_ROLE_ORDER, SPACING_ORDER, TYPE_ROLE_ORDER } from "./system.js";
import type { Honesty } from "./packageSchema.js";
import { ROUNDED_ORDER } from "./system.js";

/** camelCase role keys → css-custom-property segments. */
export function kebab(key: string): string {
	return key.replace(/([a-z0-9])([A-Z])/g, "$1-$2").toLowerCase();
}

/** The one rendering of each honesty word. Canonical states what it is. */
export function provenanceSeam(tag: Honesty): string {
	return tag === "canonical"
		? "/* canonical — stock value, not from this page */"
		: `/* ${tag} */`;
}

function header(system: DesignSystem): string {
	return [
		"/*",
		` * tokens.css — captured design tokens · ${system.meta.name}`,
		" * Emitted by Aurelian Design Lab. Every value carries its provenance:",
		" *   observed  — read directly from the page's computed styles",
		" *   inferred  — reasoned from evidence by the classifier",
		" *   manual    — set by the operator",
		" *   canonical — stock value, NOT from this page",
		" */",
	].join("\n");
}

export function designSystemToCssVars(system: DesignSystem): string {
	const lines: string[] = [header(system), "", ":root {"];

	lines.push("\t/* colors */");
	for (const { key } of COLOR_ROLE_ORDER) {
		const role = system.colors[key];
		lines.push(
			`\t--color-${kebab(key)}: ${role.value}; ${provenanceSeam(role.provenance)}`,
		);
	}

	lines.push("", "\t/* typography */");
	for (const { key } of TYPE_ROLE_ORDER) {
		const role = system.typography[key];
		const seam = provenanceSeam(role.provenance);
		const slug = kebab(key);
		lines.push(`\t--font-${slug}: ${role.fontFamily}; ${seam}`);
		lines.push(`\t--text-${slug}-size: ${role.fontSize}; ${seam}`);
		lines.push(`\t--text-${slug}-weight: ${role.fontWeight}; ${seam}`);
		if (role.lineHeight) {
			lines.push(`\t--text-${slug}-line-height: ${role.lineHeight}; ${seam}`);
		}
		if (role.letterSpacing) {
			lines.push(
				`\t--text-${slug}-letter-spacing: ${role.letterSpacing}; ${seam}`,
			);
		}
	}

	lines.push("", "\t/* spacing */");
	for (const { key } of SPACING_ORDER) {
		const scale = system.spacing[key];
		lines.push(
			`\t--space-${kebab(key)}: ${scale.value}; ${provenanceSeam(scale.provenance)}`,
		);
	}

	lines.push("", "\t/* radius */");
	for (const { key } of ROUNDED_ORDER) {
		const scale = system.rounded[key];
		lines.push(
			`\t--radius-${kebab(key)}: ${scale.value}; ${provenanceSeam(scale.provenance)}`,
		);
	}

	lines.push("}", "");
	return lines.join("\n");
}
