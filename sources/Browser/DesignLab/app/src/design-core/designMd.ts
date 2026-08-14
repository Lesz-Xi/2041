/**
 * DESIGN.md emitter + parser. Produces a faithful, human-readable design spec from
 * a captured `DesignSystem`: YAML frontmatter (the machine contract) followed by
 * narrated prose (Overview / Composition / Colors / Typography / Layout /
 * Components / Motion / Guardrails).
 *
 * The prose is generated deterministically and is parameterized entirely by the
 * observed values — it describes what was captured, it does not invent claims.
 */

import { parse, stringify } from "yaml";
import { type DesignSystem, EMPTY_INTERACTIONS } from "./system.js";
import {
	type TrustReport,
	trustInteractionFact,
	trustSectionFact,
	trustSheetsFact,
	trustOverlaysFact,
} from "./trustReport.js";

// ---- deterministic prose -----------------------------------------------------

/**
 * Motion prose from what the interaction pass actually read. When the pass never ran, or
 * read nothing, we say so — a design spec that invents "hover lift, staggered entrance"
 * for a source we never inspected is exactly the kind of confident lie this tool exists
 * to avoid.
 */
function describeMotion(s: DesignSystem): string {
	// A system built before the interaction pass existed simply has no field here.
	const { states, coverage, observed } = s.interactions ?? EMPTY_INTERACTIONS;
	if (!observed) {
		return "Interaction states were not captured for this reference, so no motion behaviour is claimed here. Re-analyze from a URL to record hover, focus, and press states.";
	}
	if (states.length === 0) {
		const blocked =
			coverage.sheetsBlocked > 0
				? ` ${coverage.sheetsBlocked} stylesheet(s) were cross-origin and could not be read, so this is partial coverage.`
				: "";
		return `No declared hover, focus, or press state changes were observed on this reference.${blocked} Treat interaction behaviour as unspecified rather than absent.`;
	}

	// Lead with the properties the source actually animates, and a real duration if present.
	const properties = [
		...new Set(states.flatMap((st) => st.changes.map((c) => c.property))),
	].slice(0, 5);
	const byState = [...new Set(states.map((st) => st.state))];
	const timing = states.map((st) => st.transition).find((t) => t && t !== "all 0s ease 0s");
	const partial =
		coverage.sheetsBlocked > 0
			? ` ${coverage.sheetsBlocked} cross-origin stylesheet(s) were unreadable, so some states may be missing.`
			: "";
	const easing = timing ? ` Match the source timing: ${timing}.` : "";
	return `Observed ${states.length} interaction state${states.length === 1 ? "" : "s"} across ${byState.join(", ")}, changing ${properties.join(", ")}. Preserve these transitions rather than substituting generic hover effects.${easing}${partial}`;
}

export function generateProse(s: DesignSystem): DesignSystem["prose"] {
	const c = s.colors;
	const t = s.typography;
	const sp = s.spacing;
	const cp = s.components;

	const overview = `${s.meta.name} is a ${s.appearance}-mode design system captured from a reference. ${s.meta.description}`;

	const composition =
		"Use the captured reference as the source of truth. Preserve the visible hierarchy, first-screen composition, section rhythm, density, and interaction tone before adapting copy or content.";

	const colors = `Anchor the palette in primary ${c.primary.value}, secondary ${c.secondary.value}, accent ${c.accent.value}, background ${c.background.value}, surface ${c.surface.value}, text ${c.textPrimary.value}. Keep background, surface, text, and border (${c.border.value}) roles distinct so generated layouts retain the same contrast pattern as the source.`;

	const typography = `Use ${t.displayLg.fontFamily} for display moments at ${t.displayLg.fontSize} / ${t.displayLg.fontWeight}, and ${t.bodyMd.fontFamily} for body copy at ${t.bodyMd.fontSize}. Labels and technical metadata use ${t.labelMd.fontFamily} at ${t.labelMd.fontSize}.`;

	const layout = `Keep spacing deliberate and stable: base ${sp.base}, gap ${sp.gap}, card padding ${sp.cardPadding}, section padding ${sp.sectionPadding}. Favor the same grid direction, max-width behavior, and card density seen in the source rather than generic sections.`;

	const components = `Cards use ${cp.card.radius} radius on ${cp.card.background} with ${cp.card.border} borders and ${cp.card.padding} padding. Buttons use ${cp.button.radius} radius on ${cp.button.background}. Preserve the source button hierarchy, input density, and focused conversion path.`;

	const motion = s.motion?.note ?? describeMotion(s);

	const guardrails = [
		"Do not flatten the source into a generic card grid.",
		`Do not swap the color mode (${s.appearance}) unless the source clearly supports it.`,
		"Preserve the first viewport signal, focal object, and visual density.",
		"Keep buttons, cards, and badges aligned to the same radius and border language.",
	];

	return { overview, composition, colors, typography, layout, components, motion, guardrails };
}

/** Return a copy of `system` with its prose filled in deterministically. */
export function withProse(system: DesignSystem): DesignSystem {
	return { ...system, prose: generateProse(system) };
}

// ---- frontmatter shape (kebab-case, matches the Preview "Prompt context" table)

interface TypeFrontmatter {
	"font-family": string;
	"font-size": string;
	"font-weight": string;
	"line-height"?: string;
	"letter-spacing"?: string;
}

function typeFm(t: DesignSystem["typography"][keyof DesignSystem["typography"]]): TypeFrontmatter {
	return {
		"font-family": t.fontFamily,
		"font-size": t.fontSize,
		"font-weight": t.fontWeight,
		...(t.lineHeight ? { "line-height": t.lineHeight } : {}),
		...(t.letterSpacing ? { "letter-spacing": t.letterSpacing } : {}),
	};
}

export function designSystemToFrontmatter(s: DesignSystem): Record<string, unknown> {
	const c = s.colors;
	return {
		version: s.meta.version,
		name: s.meta.name,
		description: s.meta.description,
		appearance: s.appearance,
		colors: {
			primary: c.primary.value,
			secondary: c.secondary.value,
			accent: c.accent.value,
			background: c.background.value,
			surface: c.surface.value,
			"text-primary": c.textPrimary.value,
			"text-secondary": c.textSecondary.value,
			border: c.border.value,
		},
		typography: {
			"display-lg": typeFm(s.typography.displayLg),
			"body-md": typeFm(s.typography.bodyMd),
			"label-md": typeFm(s.typography.labelMd),
		},
		spacing: {
			base: s.spacing.base.value,
			gap: s.spacing.gap.value,
			"card-padding": s.spacing.cardPadding.value,
			"section-padding": s.spacing.sectionPadding.value,
		},
		rounded: {
			card: s.rounded.card.value,
			control: s.rounded.control.value,
			pill: s.rounded.pill.value,
		},
		components: {
			card: s.components.card,
			button: s.components.button,
		},
	};
}

/**
 * Capture Coverage — how much of the source we actually saw, placed before the system
 * itself.
 *
 * Reading order is the whole point: a spec that leads with the palette and buries its
 * caveats is a spec whose caveats don't get read. This is also what justifies shipping no
 * `trust-report.md` — the human-readable receipts live in the artifact that already gets
 * read, and `trust-report.json` covers machines. Both render from one `computeTrustReport`,
 * including the fact strings, so the bundle and the panel can never word it differently.
 *
 * A ledger, not a scorecard: counts and named gaps, no percentage and no grade. A score
 * would be a judgment about someone else's page; we state what we saw and stop.
 */
function coverageLines(trust?: TrustReport): string[] {
	if (!trust) return [];
	const { roles } = trust;
	const rows: string[] = [
		`| Observed | ${roles.observed} of ${roles.total} values |`,
		`| Inferred | ${roles.inferred} |`,
		`| Canonical (stock) | ${roles.canonical} |`,
	];
	if (roles.manual > 0) rows.push(`| Manual | ${roles.manual} |`);
	rows.push(
		`| Sections | ${trustSectionFact(trust.sections)} |`,
		`| Interactions | ${trustInteractionFact(trust.interactions)} |`,
	);
	// Empty when nothing was blocked — omit the row rather than print a blank cell.
	const sheets = trustSheetsFact(trust.interactions);
	if (sheets) rows.push(`| Stylesheets | ${sheets} |`);
	const overlays = trustOverlaysFact(trust.overlays);
	if (overlays) rows.push(`| Overlays | ${overlays} |`);
	rows.push(`| Evidence rows | ${trust.evidenceRows} |`);
	return [
		"## Capture Coverage",
		"",
		trust.summary,
		"",
		"| | |",
		"| --- | --- |",
		...rows,
		"",
		"`observed` was read from the source. `inferred` was reasoned to from what was read. `canonical` is a stock value the source did not supply — treat it as a placeholder, not a measurement.",
		"",
	];
}

// ---- markdown emit -----------------------------------------------------------

export function designSystemToMarkdown(
	input: DesignSystem,
	trust?: TrustReport,
): string {
	const s = input.prose.overview ? input : withProse(input);
	const fm = stringify(designSystemToFrontmatter(s)).trimEnd();
	const p = s.prose;
	const lines: string[] = [
		"---",
		fm,
		"---",
		"",
		`# ${s.meta.name}`,
		"",
		"## Overview",
		"",
		p.overview,
		"",
		...coverageLines(trust),
		"## Composition",
		"",
		p.composition,
		"",
		"## Colors",
		"",
		p.colors,
		"",
		"## Typography",
		"",
		p.typography,
		"",
		"## Layout",
		"",
		p.layout,
		"",
		"## Components",
		"",
		p.components,
		"",
		"## Motion",
		"",
		p.motion,
		"",
		...interactionLines(s),
		"## Guardrails",
		"",
		...p.guardrails.map((g) => `- ${g}`),
		"",
	];
	return lines.join("\n");
}

/**
 * The observed interaction table. Emitted only when the pass actually ran, so a spec
 * never shows an empty "Interactions" heading that reads as "this design has none".
 */
function interactionLines(system: DesignSystem): string[] {
	const { states, coverage, observed } = system.interactions ?? EMPTY_INTERACTIONS;
	if (!observed || states.length === 0) return [];
	const rows = states.slice(0, 24).map((s) => {
		const label = s.text ? `${s.tag} "${s.text}"` : s.tag;
		const delta = s.changes
			.map((c) => `${c.property} ${c.from} → ${c.to}`)
			.join("; ");
		return `| \`:${s.state}\` | ${label} | ${delta} | ${s.transition || "—"} |`;
	});
	const note =
		coverage.sheetsBlocked > 0
			? [
					"",
					`> Partial coverage: ${coverage.sheetsBlocked} cross-origin stylesheet(s) could not be read, and JS-driven motion is not visible to this pass.`,
				]
			: [];
	return [
		"## Interactions",
		"",
		"Observed state changes, read from the source's own stylesheets and diffed against resting style.",
		"",
		"| State | Target | Change | Transition |",
		"| --- | --- | --- | --- |",
		...rows,
		...note,
		"",
	];
}

// ---- markdown parse (round-trip: reads frontmatter back) ---------------------

const isRecord = (v: unknown): v is Record<string, unknown> =>
	typeof v === "object" && v !== null && !Array.isArray(v);
const str = (v: unknown, fb: string): string =>
	typeof v === "string" ? v : fb;

/**
 * Parse the frontmatter of a DESIGN.md back into a partial system view (colors +
 * typography + spacing + rounded). Prose is regenerated on demand, so it is not
 * parsed here. Defensive: missing fields fall back to EMPTY.
 */
export function parseDesignFrontmatter(md: string): Record<string, unknown> {
	const m = md.replace(/\r\n?/g, "\n").match(/^---\n([\s\S]*?)\n---/);
	if (!m?.[1]) return {};
	try {
		const parsed = parse(m[1]);
		return isRecord(parsed) ? parsed : {};
	} catch {
		return {};
	}
}

/** Extract the 8 color role hexes from a DESIGN.md (for round-trip verification). */
export function parseColorsFromMarkdown(md: string): Record<string, string> {
	const fm = parseDesignFrontmatter(md);
	const colors = isRecord(fm.colors) ? fm.colors : {};
	const out: Record<string, string> = {};
	for (const [k, v] of Object.entries(colors)) out[k] = str(v, "");
	return out;
}
