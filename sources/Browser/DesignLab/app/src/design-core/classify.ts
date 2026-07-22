/**
 * Semantic role classifier: map raw `aurelian.design-evidence.v1` extraction onto
 * the 8-role `DesignSystem`. Deterministic and pure — same evidence → same system.
 *
 * Signals, in priority order: per-element `evidence[]` (has area + separate
 * text/background colors) is richer than the frequency-ranked `tokens.*` maps, so
 * we weight backgrounds by painted area and text by occurrence, and fall back to
 * `tokens` when `evidence[]` is thin. Everything the classifier could observe is
 * tagged `observed`; anything it had to reason to is tagged `inferred`.
 */

import { getLuminance, mixColors } from "./color.js";
import type { DesignEvidenceV1 } from "../bridge/native.js";
import {
	type ColorRole,
	type ComponentDescriptor,
	type DesignInteractions,
	type DesignSystem,
	EMPTY_INTERACTIONS,
	EMPTY_SYSTEM,
	type ScaleValue,
	type TypeRole,
} from "./system.js";

interface Rgba {
	r: number;
	g: number;
	b: number;
	a: number;
}

interface EvidenceStyle {
	color?: string;
	backgroundColor?: string;
	fontFamily?: string;
	fontSize?: string;
	fontWeight?: string;
	lineHeight?: string;
	letterSpacing?: string;
	padding?: string;
	borderRadius?: string;
	boxShadow?: string;
}

interface EvidenceElement {
	role?: string;
	tag?: string;
	area?: number;
	style?: EvidenceStyle;
}

// ---- color parsing -----------------------------------------------------------

/** Parse rgb()/rgba()/#rrggbb → normalized rgba. Returns undefined if unparseable. */
export function parseCss(color: string): Rgba | undefined {
	const s = color.trim();
	const hex = s.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i);
	if (hex?.[1] && hex[2] && hex[3]) {
		return {
			r: parseInt(hex[1], 16),
			g: parseInt(hex[2], 16),
			b: parseInt(hex[3], 16),
			a: 1,
		};
	}
	const m = s.match(
		/^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([0-9.]+)\s*)?\)$/i,
	);
	if (!m?.[1] || !m[2] || !m[3]) return undefined;
	const a = m[4] === undefined ? 1 : Number.parseFloat(m[4]);
	return {
		r: +m[1],
		g: +m[2],
		b: +m[3],
		a: Number.isFinite(a) ? a : 1,
	};
}

const hex = (c: Rgba): string => {
	const h = (n: number) =>
		Math.min(255, Math.max(0, Math.round(n)))
			.toString(16)
			.padStart(2, "0");
	return `#${h(c.r)}${h(c.g)}${h(c.b)}`;
};

const chroma = (c: Rgba): number =>
	Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b);
const lum = (c: Rgba): number => getLuminance(c.r, c.g, c.b);
const contrast = (a: Rgba, b: Rgba): number => {
	const la = lum(a);
	const lb = lum(b);
	return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
};

// ---- weighted tallies --------------------------------------------------------

interface Tally {
	rgba: Rgba;
	hex: string;
	weight: number;
}

function topTallies(map: Map<string, Tally>): Tally[] {
	return [...map.values()].sort((a, b) => b.weight - a.weight);
}

function add(map: Map<string, Tally>, color: string | undefined, weight: number) {
	if (!color) return;
	const rgba = parseCss(color);
	if (!rgba || rgba.a < 0.6) return; // ignore transparent / near-transparent
	const key = hex(rgba);
	const existing = map.get(key);
	if (existing) existing.weight += weight;
	else map.set(key, { rgba, hex: key, weight });
}

const asElements = (raw: unknown): EvidenceElement[] =>
	Array.isArray(raw) ? (raw as EvidenceElement[]) : [];

/** A plane this saturated is a hero/panel, not a page canvas. */
const VIVID_CHROMA = 60;
/** At or below this chroma a plane reads as neutral (white/grey/near-black). */
const NEUTRAL_CHROMA = 30;
/** A neutral plane only outranks a vivid one when it holds a real share of the paint. */
const NEUTRAL_AREA_SHARE = 0.25;

/**
 * Pick the page canvas, not the loudest panel.
 *
 * Largest-painted-area alone lets a saturated hero outvote the real background — observed
 * on a light reference that came back `appearance: dark` with a blue canvas because its
 * hero won on area. Preference order: an explicit root background, then a near-neutral
 * large plane when the area leader is vivid, then raw area.
 */
function pickBackground(
	bgByArea: Map<string, Tally>,
	els: EvidenceElement[],
): Tally | undefined {
	const ranked = topTallies(bgByArea);
	const leader = ranked[0];
	if (!leader) return undefined;

	// 1) A root element's own background is the canvas by definition.
	for (const el of els) {
		const tag = el.tag?.toLowerCase();
		if (tag !== "body" && tag !== "html") continue;
		const rgba = el.style?.backgroundColor
			? parseCss(el.style.backgroundColor)
			: undefined;
		if (rgba && rgba.a >= 0.6) {
			const key = hex(rgba);
			return bgByArea.get(key) ?? { rgba, hex: key, weight: el.area ?? 1 };
		}
	}

	// 2) Vivid leader + a neutral plane holding a real share → the neutral is the canvas.
	if (chroma(leader.rgba) >= VIVID_CHROMA) {
		const neutral = ranked.find(
			(t) =>
				chroma(t.rgba) < NEUTRAL_CHROMA &&
				t.weight >= leader.weight * NEUTRAL_AREA_SHARE,
		);
		if (neutral) return neutral;
	}
	return leader;
}

// ---- color classification ----------------------------------------------------

function classifyColors(result: DesignEvidenceV1): {
	colors: DesignSystem["colors"];
	appearance: "light" | "dark";
} {
	const els = asElements(result.evidence);

	const bgByArea = new Map<string, Tally>();
	const textByCount = new Map<string, Tally>();
	const anyColor = new Map<string, Tally>();

	for (const el of els) {
		const area = typeof el.area === "number" && el.area > 0 ? el.area : 1;
		add(bgByArea, el.style?.backgroundColor, area);
		add(textByCount, el.style?.color, 1);
		add(anyColor, el.style?.backgroundColor, 1);
		add(anyColor, el.style?.color, 1);
	}

	// Fallback to ranked tokens when evidence[] was thin.
	if (anyColor.size === 0 && result.tokens?.colors) {
		for (const t of Object.values(result.tokens.colors)) {
			add(anyColor, t.value, t.count ?? 1);
			add(bgByArea, t.value, t.count ?? 1);
			add(textByCount, t.value, t.count ?? 1);
		}
	}

	const observed = anyColor.size > 0;
	const bg = pickBackground(bgByArea, els);
	const background = bg?.rgba ?? parseCss(EMPTY_SYSTEM.colors.background.value)!;
	const appearance: "light" | "dark" = lum(background) > 0.5 ? "light" : "dark";
	const backgroundHex = hex(background);
	// Direction to push a derived plane/ink so it stays inside the source's own scheme.
	const away = appearance === "dark" ? "#ffffff" : "#000000";

	// surface = next distinct background. When the source paints only one plane we must
	// not report the canvas twice as "observed" — derive a raised plane and say inferred.
	const surfaceTally = topTallies(bgByArea).find((t) => t.hex !== bg?.hex);

	// text roles: most-used text colors with real contrast against background.
	const texts = topTallies(textByCount).filter(
		(t) => contrast(t.rgba, background) >= 1.6,
	);
	const textPrimary = texts[0] ?? topTallies(textByCount)[0];
	// Same honesty rule: a single observed ink does not make a secondary ink.
	const textSecondaryTally = texts.find((t) => t.hex !== textPrimary?.hex);

	// accent / primary: most chromatic non-neutral colors.
	const chromatic = topTallies(anyColor)
		.filter((t) => chroma(t.rgba) >= 20)
		.sort((a, b) => chroma(b.rgba) - chroma(a.rgba));
	const accent = chromatic[0];
	const secondaryChroma = chromatic.find((t) => t.hex !== accent?.hex);

	// border: a low-contrast plane divider near the background.
	const border = topTallies(anyColor).find(
		(t) =>
			t.hex !== bg?.hex &&
			contrast(t.rgba, background) >= 1.1 &&
			contrast(t.rgba, background) <= 2.2,
	);

	const mk = (t: Tally | undefined, fallback: string): ColorRole =>
		t
			? { value: t.hex, provenance: "observed" }
			: { value: fallback, provenance: "inferred" };
	/** A value we reasoned to rather than read — always tagged as such. */
	const derived = (value: string): ColorRole => ({
		value,
		provenance: "inferred",
	});

	const primaryTally = accent ?? chromatic[0] ?? topTallies(anyColor)[0];
	const textPrimaryHex = textPrimary?.hex ?? EMPTY_SYSTEM.colors.textPrimary.value;
	const surfaceRole = surfaceTally
		? mk(surfaceTally, EMPTY_SYSTEM.colors.surface.value)
		: derived(mixColors(backgroundHex, away, 0.06));
	const textSecondaryRole = textSecondaryTally
		? mk(textSecondaryTally, EMPTY_SYSTEM.colors.textSecondary.value)
		: derived(mixColors(textPrimaryHex, backgroundHex, 0.38));

	return {
		appearance,
		colors: {
			primary: mk(primaryTally, EMPTY_SYSTEM.colors.primary.value),
			secondary: secondaryChroma
				? mk(secondaryChroma, EMPTY_SYSTEM.colors.secondary.value)
				: textSecondaryRole,
			accent: mk(accent, EMPTY_SYSTEM.colors.accent.value),
			background: observed
				? { value: backgroundHex, provenance: "observed" }
				: EMPTY_SYSTEM.colors.background,
			surface: surfaceRole,
			textPrimary: mk(textPrimary, EMPTY_SYSTEM.colors.textPrimary.value),
			textSecondary: textSecondaryRole,
			// Border color is rarely captured directly → inferred plane divider.
			border: border
				? { value: border.hex, provenance: "inferred" }
				: derived(mixColors(backgroundHex, away, 0.14)),
		},
	};
}

// ---- typography classification -----------------------------------------------

const cleanFamily = (raw?: string): string | undefined => {
	if (!raw) return undefined;
	const v = raw.replace(/["']/g, "").split("!")[0]?.replace(/\s+/g, " ").trim();
	return v && /[a-z]/i.test(v) ? v : undefined;
};

const sizePx = (s?: string): number => (s ? Number.parseFloat(s) || 0 : 0);

function classifyTypography(result: DesignEvidenceV1): DesignSystem["typography"] {
	const groups = Object.values(result.tokens?.typography ?? {}).filter(
		(t) => cleanFamily(t.fontFamily),
	);
	const fallback = EMPTY_SYSTEM.typography;
	if (groups.length === 0) return fallback;

	const byCount = [...groups].sort((a, b) => (b.count ?? 0) - (a.count ?? 0));
	const bySize = [...groups].sort(
		(a, b) => sizePx(b.fontSize) - sizePx(a.fontSize),
	);

	const toRole = (
		t: (typeof groups)[number] | undefined,
		fb: TypeRole,
	): TypeRole =>
		t
			? {
					fontFamily: cleanFamily(t.fontFamily) ?? fb.fontFamily,
					fontSize: t.fontSize || fb.fontSize,
					fontWeight: t.fontWeight || fb.fontWeight,
					...(t.lineHeight ? { lineHeight: t.lineHeight } : {}),
					...(t.letterSpacing ? { letterSpacing: t.letterSpacing } : {}),
					provenance: "observed",
				}
			: fb;

	const display = bySize[0];
	const body = byCount.find((t) => t !== display) ?? byCount[0];
	// label = smallest, preferring a mono/label-ish family.
	const label =
		[...bySize].reverse().find((t) => t !== display && t !== body) ??
		[...bySize].reverse()[0];

	return {
		displayLg: toRole(display, fallback.displayLg),
		bodyMd: toRole(body, fallback.bodyMd),
		labelMd: toRole(label, fallback.labelMd),
	};
}

// ---- spacing / radius classification -----------------------------------------

/** Collect numeric px values from evidence padding + border-radius. */
function pxValues(els: EvidenceElement[], pick: (s: EvidenceStyle) => string | undefined): number[] {
	const set = new Set<number>();
	for (const el of els) {
		const raw = el.style ? pick(el.style) : undefined;
		if (!raw) continue;
		for (const part of raw.split(/\s+/)) {
			const n = Number.parseFloat(part);
			if (Number.isFinite(n) && n > 0) set.add(Math.round(n));
		}
	}
	return [...set].sort((a, b) => a - b);
}

/** Read straight off the page's own padding/radius values. */
const observedScale = (px: number): ScaleValue => ({
	value: `${px}px`,
	provenance: "observed",
});

/**
 * Provenance is assigned here, in the classifier — the last place that knows whether a
 * value came off the page or is a stock stand-in. Downstream serializers must read it
 * rather than assert one; the previous blanket `inferred` was wrong in both directions.
 */
function classifySpacing(result: DesignEvidenceV1): DesignSystem["spacing"] {
	const els = asElements(result.evidence);
	const vals = pxValues(els, (s) => s.padding);
	const fb = EMPTY_SYSTEM.spacing;
	if (vals.length === 0) return fb; // every value canonical — nothing was measured
	const n = vals.length;
	const pick = (i: number, fallback: ScaleValue): ScaleValue => {
		const px = vals[i];
		return px !== undefined ? observedScale(px) : fallback;
	};
	return {
		base: observedScale(vals[0] as number),
		gap: pick(Math.min(1, n - 1), fb.gap),
		cardPadding: pick(Math.floor(n / 2), fb.cardPadding),
		sectionPadding: observedScale(vals[n - 1] as number),
	};
}

function classifyRounded(result: DesignEvidenceV1): DesignSystem["rounded"] {
	const els = asElements(result.evidence);
	const radii = pxValues(els, (s) => s.borderRadius);
	const fb = EMPTY_SYSTEM.rounded;
	const hasPill = radii.some((r) => r >= 500);
	const nonPill = radii.filter((r) => r < 500);
	const smallest = nonPill[0];
	const largest = nonPill[nonPill.length - 1];
	return {
		control: smallest !== undefined ? observedScale(smallest) : fb.control,
		card: largest !== undefined ? observedScale(largest) : fb.card,
		// A pill is observed only when the page actually paints one.
		pill: hasPill ? { value: "9999px", provenance: "observed" } : fb.pill,
	};
}

// ---- component descriptors ---------------------------------------------------

function classifyComponents(
	result: DesignEvidenceV1,
	colors: DesignSystem["colors"],
	rounded: DesignSystem["rounded"],
	spacing: DesignSystem["spacing"],
): DesignSystem["components"] {
	const els = asElements(result.evidence);
	const buttonEl = els.find(
		(e) => e.role === "action" || e.tag === "button" || e.tag === "a",
	);
	const cardEl = els.find(
		(e) =>
			e.style?.borderRadius &&
			Number.parseFloat(e.style.borderRadius) > 0 &&
			e.role !== "action",
	);

	const buttonBg =
		buttonEl?.style?.backgroundColor &&
		parseCss(buttonEl.style.backgroundColor)?.a
			? hex(parseCss(buttonEl.style.backgroundColor)!)
			: colors.accent.value;

	const card: ComponentDescriptor = {
		background: colors.surface.value,
		color: colors.textPrimary.value,
		border: colors.border.value,
		radius: cardEl?.style?.borderRadius || rounded.card.value,
		padding: spacing.cardPadding.value,
	};
	const button: ComponentDescriptor = {
		background: buttonBg,
		color: colors.background.value,
		border: "transparent",
		radius: buttonEl?.style?.borderRadius || rounded.control.value,
		padding: buttonEl?.style?.padding || "10px 18px",
	};
	return { card, button };
}

// ---- public entry ------------------------------------------------------------

/**
 * Pass the interaction pass through verbatim — it is already observed evidence and must
 * not be re-derived. `observed` distinguishes "the pass ran and found nothing" from "the
 * pass never ran" (an older capture), which the panel must not conflate.
 */
function classifyInteractions(result: DesignEvidenceV1): DesignInteractions {
	const coverage = result.interactionCoverage;
	if (!coverage) return EMPTY_INTERACTIONS;
	return {
		states: (result.interactions ?? []).map((s) => ({
			selector: s.selector,
			role: s.role,
			tag: s.tag,
			text: s.text,
			state: s.state,
			changes: s.changes ?? [],
			transition: s.transition ?? "",
		})),
		coverage,
		observed: true,
	};
}

export function classifyDesignSystem(
	result: DesignEvidenceV1,
	meta?: Partial<DesignSystem["meta"]>,
): DesignSystem {
	const { colors, appearance } = classifyColors(result);
	const typography = classifyTypography(result);
	const spacing = classifySpacing(result);
	const rounded = classifyRounded(result);
	const components = classifyComponents(result, colors, rounded, spacing);

	return {
		meta: {
			version: meta?.version ?? String(result.extractedAt ?? "unversioned"),
			name: meta?.name ?? result.title ?? "Captured system",
			description:
				meta?.description ??
				`Design system captured from ${result.title || result.url || "an imported reference"}.`,
		},
		colors,
		typography,
		spacing,
		rounded,
		components,
		interactions: classifyInteractions(result),
		appearance,
		prose: {
			overview: "",
			composition: "",
			colors: "",
			typography: "",
			layout: "",
			components: "",
			motion: "",
			guardrails: [],
		},
	};
}
