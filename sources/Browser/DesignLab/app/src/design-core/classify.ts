/**
 * Semantic role classifier: map raw `aurelian.design-evidence.v1` extraction onto
 * the 8-role `DesignSystem`. Deterministic and pure — same evidence → same system.
 *
 * Signals, in priority order: per-element `evidence[]` (has area + separate
 * text/background colors) is richer than the frequency-ranked `tokens.*` maps, so
 * we weight backgrounds by painted area and text by occurrence, and fall back to
 * `tokens` when `evidence[]` is thin. Below those sit two enrichment-only signals
 * — mined `cssVariables` and the optional screenshot palette/text runs — merged
 * strictly under a thinness gate so a declaration or a pixel can never outrank
 * painted DOM evidence. Everything the classifier could observe is tagged
 * `observed`; anything it had to reason to is tagged `inferred`.
 */

import { getLuminance, mixColors, parseColor, type Rgba } from "./color.js";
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

/**
 * Screenshot-derived evidence (palette from stills, text runs measured in
 * pixels). Fields are `unknown` because it arrives over the bridge untrusted;
 * the merge sites value-guard each entry. Structural superset of the bridge
 * payload (`NativeScreenshotEvidencePayload` minus `captureId`).
 */
export interface ScreenshotEvidenceLike {
	palette?: Array<{ hex?: unknown; coverage?: unknown }>;
	text?: Array<{ content?: unknown; pixelHeight?: unknown }>;
}

// ---- color tallying ----------------------------------------------------------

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
	if (typeof color !== "string" || !color) return;
	const rgba = parseColor(color);
	if (!rgba || rgba.a < 0.6) return; // ignore transparent / near-transparent
	const key = hex(rgba);
	const existing = map.get(key);
	if (existing) existing.weight += weight;
	else map.set(key, { rgba, hex: key, weight });
}

const asElements = (raw: unknown): EvidenceElement[] =>
	Array.isArray(raw) ? (raw as EvidenceElement[]) : [];

/** Runtime-guarded cssVariables entries (evidence arrives over the bridge untrusted). */
const asCssVariables = (
	raw: DesignEvidenceV1["cssVariables"],
): Array<{ name: string; value: string }> => {
	if (!Array.isArray(raw)) return [];
	return raw.filter(
		(v): v is { name: string; value: string } =>
			typeof v === "object" &&
			v !== null &&
			typeof v.name === "string" &&
			typeof v.value === "string",
	);
};

/** Synthetic weight for a mined CSS variable — present, but never outweighs paint. */
const CSS_VAR_WEIGHT = 2;
/** Below this many distinct observed colors, variables/screenshot may enrich. */
const THIN_COLOR_GROUPS = 4;
/** Below this many distinct observed colors, the screenshot palette may blend. */
const THIN_SCREENSHOT_COLORS = 3;
/** Below this many observed spacing values, spacing variables may enrich. */
const THIN_SPACING_VALUES = 4;
/** Below this many observed typography groups, variables/screenshot may enrich. */
const THIN_TYPE_GROUPS = 2;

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
		const rgba =
			typeof el.style?.backgroundColor === "string"
				? parseColor(el.style.backgroundColor)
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

function classifyColors(
	result: DesignEvidenceV1,
	screenshot?: ScreenshotEvidenceLike,
): {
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

	// Everything tallied so far came off the page (paint or ranked tokens).
	// Anything merged below this line is enrichment, tagged `inferred` via `mk`.
	const observed = anyColor.size > 0;
	const observedKeys = new Set(anyColor.keys());

	// CSS custom properties: mined as enrichment only, never above the observed
	// tally — a declaration the page never painted must not become its palette.
	if (anyColor.size < THIN_COLOR_GROUPS) {
		for (const v of asCssVariables(result.cssVariables)) {
			add(anyColor, v.value, CSS_VAR_WEIGHT);
		}
	}

	// Screenshot palette: same treatment — low-weight inferred candidates, blended
	// only when the DOM evidence went thin (native sends it only in that case).
	if (screenshot && anyColor.size < THIN_SCREENSHOT_COLORS) {
		const palette = Array.isArray(screenshot.palette) ? screenshot.palette : [];
		for (const p of palette) {
			if (typeof p !== "object" || p === null) continue;
			if (typeof p.hex !== "string") continue;
			const coverage =
				typeof p.coverage === "number" && p.coverage > 0 ? p.coverage : 0.5;
			add(anyColor, p.hex, coverage);
		}
	}

	const bg = pickBackground(bgByArea, els);
	const background =
		bg?.rgba ??
		parseColor(EMPTY_SYSTEM.colors.background.value) ?? { r: 15, g: 17, b: 21, a: 1 };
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
			? // A tally key that only variables/screenshot contributed is enrichment,
				// not observation — it must not wear the `observed` tag.
				{
					value: t.hex,
					provenance: observedKeys.has(t.hex) ? "observed" : "inferred",
				}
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
	if (typeof raw !== "string" || !raw) return undefined;
	const v = raw.replace(/["']/g, "").split("!")[0]?.replace(/\s+/g, " ").trim();
	return v && /[a-z]/i.test(v) ? v : undefined;
};

const sizePx = (s?: string): number =>
	typeof s === "string" && s ? Number.parseFloat(s) || 0 : 0;

/** Variable names that read as font declarations: `--font-body`, `--type-display`. */
const FONT_VAR_NAME = /font|type|family/i;

/**
 * Cluster text-run pixel heights into up to 3 size ranks (descending). Runs
 * within 25% of a cluster's mean join it — OCR-ish heights are never exact.
 */
interface SizeCluster {
	mean: number;
	n: number;
}

function clusterHeights(heights: number[]): SizeCluster[] {
	const sorted = heights
		.filter((h) => Number.isFinite(h) && h > 0)
		.sort((a, b) => b - a);
	const clusters: SizeCluster[] = [];
	for (const h of sorted) {
		const c = clusters.find((cl) => Math.abs(cl.mean - h) / cl.mean <= 0.25);
		if (c) {
			c.mean = (c.mean * c.n + h) / (c.n + 1);
			c.n += 1;
		} else {
			clusters.push({ mean: h, n: 1 });
		}
	}
	return clusters.slice(0, 3);
}

/**
 * Fill roles still carrying `canonical` (i.e. stock) provenance with a size
 * scale measured off the screenshot stills. Observed and variable-mined roles
 * are never displaced — stills fill gaps, they don't outrank the DOM.
 */
function fillTypeRolesFromScreenshot(
	text: ScreenshotEvidenceLike["text"],
	base: DesignSystem["typography"],
): DesignSystem["typography"] {
	const runs = Array.isArray(text) ? text : [];
	const heights: number[] = [];
	for (const run of runs) {
		if (typeof run !== "object" || run === null) continue;
		if (typeof run.pixelHeight === "number") heights.push(run.pixelHeight);
	}
	const clusters = clusterHeights(heights);
	if (clusters.length === 0) return base;

	const display = clusters[0]?.mean;
	const body = [...clusters].sort((a, b) => b.n - a.n)[0]?.mean;
	const label = clusters[clusters.length - 1]?.mean;

	const fill = (role: TypeRole, px: number | undefined): TypeRole =>
		px !== undefined && role.provenance === "canonical"
			? { ...role, fontSize: `${Math.round(px)}px`, provenance: "inferred" }
			: role;

	return {
		displayLg: fill(base.displayLg, clusters.length >= 2 ? display : undefined),
		bodyMd: fill(base.bodyMd, body),
		labelMd: fill(base.labelMd, clusters.length >= 3 ? label : undefined),
	};
}

function classifyTypography(
	result: DesignEvidenceV1,
	screenshot?: ScreenshotEvidenceLike,
): DesignSystem["typography"] {
	const observedGroups = Object.values(result.tokens?.typography ?? {}).filter(
		(t) => cleanFamily(t.fontFamily),
	);
	const groups = [...observedGroups];
	// Font variables enrich a thin group list as family-only candidates; they
	// carry no size, so they can never displace an observed display/body rank.
	if (observedGroups.length < THIN_TYPE_GROUPS) {
		for (const v of asCssVariables(result.cssVariables)) {
			if (!FONT_VAR_NAME.test(v.name)) continue;
			if (!cleanFamily(v.value)) continue;
			groups.push({
				fontFamily: v.value,
				fontSize: "",
				fontWeight: "",
				lineHeight: "",
				letterSpacing: "",
				count: CSS_VAR_WEIGHT,
				provenance: "inferred",
			});
		}
	}
	const fallback = EMPTY_SYSTEM.typography;
	if (groups.length === 0) {
		return observedGroups.length < THIN_TYPE_GROUPS
			? fillTypeRolesFromScreenshot(screenshot?.text, fallback)
			: fallback;
	}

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
					// A group mined from a CSS variable is enrichment, not observation.
					provenance: t.provenance === "observed" ? "observed" : "inferred",
				}
			: fb;

	const display = bySize[0];
	const body = byCount.find((t) => t !== display) ?? byCount[0];
	// label = smallest, preferring a mono/label-ish family.
	const label =
		[...bySize].reverse().find((t) => t !== display && t !== body) ??
		[...bySize].reverse()[0];

	const typography = {
		displayLg: toRole(display, fallback.displayLg),
		bodyMd: toRole(body, fallback.bodyMd),
		labelMd: toRole(label, fallback.labelMd),
	};
	return observedGroups.length < THIN_TYPE_GROUPS
		? fillTypeRolesFromScreenshot(screenshot?.text, typography)
		: typography;
}

// ---- spacing / radius classification -----------------------------------------

/** Collect numeric px values from evidence padding + border-radius. */
function pxValues(els: EvidenceElement[], pick: (s: EvidenceStyle) => string | undefined): number[] {
	const set = new Set<number>();
	for (const el of els) {
		const raw = el.style ? pick(el.style) : undefined;
		if (typeof raw !== "string" || !raw) continue;
		for (const part of raw.split(/\s+/)) {
			const n = Number.parseFloat(part);
			if (Number.isFinite(n) && n > 0) set.add(Math.round(n));
		}
	}
	return [...set].sort((a, b) => a - b);
}

/** Variable names that read as spacing declarations: `--gap`, `--card-pad`. */
const SPACING_VAR_NAME = /gap|space|pad|margin|inset/i;

/** px values mined from spacing-named CSS variables (rem resolved at 16px). */
function spacingVarPx(vars: Array<{ name: string; value: string }>): number[] {
	const set = new Set<number>();
	for (const v of vars) {
		if (!SPACING_VAR_NAME.test(v.name)) continue;
		const m = v.value.trim().match(/^(\d+(?:\.\d+)?)(px|rem)$/);
		if (!m?.[1]) continue;
		const n = Number.parseFloat(m[1]);
		const px = m[2] === "rem" ? n * 16 : n;
		if (Number.isFinite(px) && px > 0) set.add(Math.round(px));
	}
	return [...set].sort((a, b) => a - b);
}

/** Read straight off the page's own padding/radius values. */
const observedScale = (px: number): ScaleValue => ({
	value: `${px}px`,
	provenance: "observed",
});

/** Mined from a CSS variable declaration — enrichment, not a measurement. */
const inferredScale = (px: number): ScaleValue => ({
	value: `${px}px`,
	provenance: "inferred",
});

/**
 * Provenance is assigned here, in the classifier — the last place that knows whether a
 * value came off the page or is a stock stand-in. Downstream serializers must read it
 * rather than assert one; the previous blanket `inferred` was wrong in both directions.
 */
function classifySpacing(result: DesignEvidenceV1): DesignSystem["spacing"] {
	const els = asElements(result.evidence);
	const observed = pxValues(els, (s) => s.padding);
	const fb = EMPTY_SYSTEM.spacing;
	// CSS variables enrich a thin observed scale (fallback only — they never
	// outrank painted padding); a page with a full observed scale ignores them.
	const varPx =
		observed.length < THIN_SPACING_VALUES
			? spacingVarPx(asCssVariables(result.cssVariables)).filter(
					(px) => !observed.includes(px),
				)
			: [];
	const entries: ScaleValue[] = [
		...observed.map(observedScale),
		...varPx.map(inferredScale),
	].sort((a, b) => Number.parseFloat(a.value) - Number.parseFloat(b.value));
	if (entries.length === 0) return fb; // every value canonical — nothing was measured
	const n = entries.length;
	const pick = (i: number, fallback: ScaleValue): ScaleValue =>
		entries[i] ?? fallback;
	return {
		base: pick(0, fb.base),
		gap: pick(Math.min(1, n - 1), fb.gap),
		cardPadding: pick(Math.floor(n / 2), fb.cardPadding),
		sectionPadding: pick(n - 1, fb.sectionPadding),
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

	const buttonRgba =
		typeof buttonEl?.style?.backgroundColor === "string"
			? parseColor(buttonEl.style.backgroundColor)
			: undefined;
	const buttonBg =
		buttonRgba && buttonRgba.a > 0 ? hex(buttonRgba) : colors.accent.value;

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
	screenshot?: ScreenshotEvidenceLike,
): DesignSystem {
	const { colors, appearance } = classifyColors(result, screenshot);
	const typography = classifyTypography(result, screenshot);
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
