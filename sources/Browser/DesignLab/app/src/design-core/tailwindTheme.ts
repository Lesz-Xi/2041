/**
 * `tailwind.theme.js` emitter — the captured system as a Tailwind theme
 * fragment. Emitted as a JavaScript module, not JSON, for one load-bearing
 * reason: JSON cannot carry comments, and the provenance seam is not
 * decoration — a format that can't carry the seam doesn't ship (Design/D-2).
 *
 * Same discipline as `cssVars.ts`: this file formats provenance, never
 * assigns it.
 */

import type { DesignSystem } from "./system.js";
import { COLOR_ROLE_ORDER, SPACING_ORDER, TYPE_ROLE_ORDER } from "./system.js";
import type { Honesty } from "./packageSchema.js";
import { ROUNDED_ORDER } from "./system.js";
import { kebab } from "./cssVars.js";

/** Trailing-comment form of the seam for JS lines. */
function seam(tag: Honesty): string {
	return tag === "canonical"
		? "// canonical — stock value, not from this page"
		: `// ${tag}`;
}

function entry(key: string, value: string, tag: Honesty): string {
	return `\t\t\t${JSON.stringify(kebab(key))}: ${JSON.stringify(value)}, ${seam(tag)}`;
}

export function designSystemToTailwindTheme(system: DesignSystem): string {
	const lines: string[] = [
		"/**",
		` * tailwind.theme.js — captured design tokens · ${system.meta.name}`,
		" * Emitted by Aurelian Design Lab.",
		" * Provenance per value: observed (measured off the page) · inferred (reasoned",
		" * from evidence) · manual (operator-set) · canonical (stock, NOT from this page).",
		" *",
		" * Usage: `theme: { extend: (await import('./tailwind.theme.js')).default.extend }`",
		" */",
		"",
		"export default {",
		"\textend: {",
	];

	lines.push("\t\tcolors: {");
	for (const { key } of COLOR_ROLE_ORDER) {
		const role = system.colors[key];
		lines.push(entry(key, role.value, role.provenance));
	}
	lines.push("\t\t},");

	lines.push("\t\tfontFamily: {");
	for (const { key } of TYPE_ROLE_ORDER) {
		const role = system.typography[key];
		lines.push(entry(key, role.fontFamily, role.provenance));
	}
	lines.push("\t\t},");

	lines.push("\t\tfontSize: {");
	for (const { key } of TYPE_ROLE_ORDER) {
		const role = system.typography[key];
		lines.push(entry(key, role.fontSize, role.provenance));
	}
	lines.push("\t\t},");

	lines.push("\t\tspacing: {");
	for (const { key } of SPACING_ORDER) {
		const scale = system.spacing[key];
		lines.push(entry(key, scale.value, scale.provenance));
	}
	lines.push("\t\t},");

	lines.push("\t\tborderRadius: {");
	for (const { key } of ROUNDED_ORDER) {
		const scale = system.rounded[key];
		lines.push(entry(key, scale.value, scale.provenance));
	}
	lines.push("\t\t},");

	lines.push("\t},", "};", "");
	return lines.join("\n");
}
