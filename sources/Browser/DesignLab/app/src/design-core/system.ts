/**
 * The captured Design System — the fidelity model that replaces the old
 * posture/derive `DesignTokens`. Mirrors Chief's DESIGN.md target: 8 color roles,
 * typographic groups, spacing scale, radii, component descriptors, narrated prose,
 * and per-value provenance (the honesty layer).
 *
 * This model is a faithful description of an *observed* reference, not a synthetic
 * derivation. Every value should be traceable to evidence or explicitly tagged
 * `inferred` when the classifier had to reason beyond what was directly observed.
 */

import type { Honesty } from "./packageSchema.js";

export interface ColorRole {
	value: string; // #rrggbb
	provenance: Honesty;
}

export interface DesignColors {
	primary: ColorRole;
	secondary: ColorRole;
	accent: ColorRole;
	background: ColorRole;
	surface: ColorRole;
	textPrimary: ColorRole;
	textSecondary: ColorRole;
	border: ColorRole;
}

export interface TypeRole {
	fontFamily: string;
	fontSize: string;
	fontWeight: string;
	lineHeight?: string;
	letterSpacing?: string;
	provenance: Honesty;
}

export interface DesignTypography {
	displayLg: TypeRole;
	bodyMd: TypeRole;
	labelMd: TypeRole;
}

/**
 * A scale value and how we arrived at it. Same shape as `ColorRole`/`TypeRole` so the
 * whole model speaks one idiom, and so a new scale key cannot be added without stating
 * its provenance — the serializer used to hardcode `inferred` for every one of these,
 * which both demoted genuinely observed values and promoted stock fallbacks.
 */
export interface ScaleValue {
	value: string;
	provenance: Honesty;
}

export interface SpacingScale {
	base: ScaleValue;
	gap: ScaleValue;
	cardPadding: ScaleValue;
	sectionPadding: ScaleValue;
}

export interface RoundedScale {
	card: ScaleValue;
	control: ScaleValue;
	pill: ScaleValue;
}

export interface ComponentDescriptor {
	background: string;
	color: string;
	border: string;
	radius: string;
	padding: string;
}

export interface DesignComponents {
	card: ComponentDescriptor;
	button: ComponentDescriptor;
}

export interface DesignProse {
	overview: string;
	composition: string;
	colors: string;
	typography: string;
	layout: string;
	components: string;
	motion: string;
	guardrails: string[];
}

/**
 * A design system lives as much in its hover/focus/press behaviour as in its resting
 * palette. `:hover` cannot be forced from script, so these are the *declared* state rules
 * read out of the source's own stylesheets and diffed against resting computed style.
 * `coverage` records what could not be read (cross-origin sheets, JS-driven motion) so the
 * panel can say "partially observed" rather than implying the source has no interactions.
 */
export interface InteractionState {
	selector: string;
	role: string;
	tag: string;
	text: string;
	state: string;
	changes: Array<{ property: string; from: string; to: string }>;
	transition: string;
}

export interface InteractionCoverage {
	sheetsRead: number;
	sheetsBlocked: number;
	rulesFound: number;
	targetsMatched: number;
}

export interface DesignInteractions {
	states: InteractionState[];
	coverage: InteractionCoverage;
	/** False when the pass never ran (an older capture) — distinct from "found none". */
	observed: boolean;
}

export interface DesignSystem {
	meta: { version: string; name: string; description: string };
	colors: DesignColors;
	typography: DesignTypography;
	spacing: SpacingScale;
	rounded: RoundedScale;
	components: DesignComponents;
	motion?: { note: string };
	interactions: DesignInteractions;
	prose: DesignProse;
	/** Whether the source reads as a light or dark theme. */
	appearance: "light" | "dark";
}

export const EMPTY_INTERACTIONS: DesignInteractions = {
	states: [],
	coverage: { sheetsRead: 0, sheetsBlocked: 0, rulesFound: 0, targetsMatched: 0 },
	observed: false,
};

const role = (value: string, provenance: Honesty = "canonical"): ColorRole => ({
	value,
	provenance,
});

/**
 * Neutral fallback used when there is no reference yet, and as the gap-filler for
 * roles the classifier could not observe. Deliberately theme-agnostic greys so an
 * empty inspector never implies a captured system that isn't there.
 */
export const EMPTY_SYSTEM: DesignSystem = {
	meta: {
		version: "unversioned",
		name: "No reference yet",
		description:
			"Import an HTML reference (or paste a URL) to capture its design system.",
	},
	colors: {
		primary: role("#8a8f98"),
		secondary: role("#5c616b"),
		accent: role("#8a8f98"),
		background: role("#0f1115"),
		surface: role("#171a1f"),
		textPrimary: role("#e8e8ea"),
		textSecondary: role("#9aa0a8"),
		border: role("#272a30"),
	},
	typography: {
		displayLg: {
			fontFamily: "system-ui, sans-serif",
			fontSize: "48px",
			fontWeight: "600",
			provenance: "canonical",
		},
		bodyMd: {
			fontFamily: "system-ui, sans-serif",
			fontSize: "16px",
			fontWeight: "400",
			provenance: "canonical",
		},
		labelMd: {
			fontFamily: "ui-monospace, monospace",
			fontSize: "12px",
			fontWeight: "500",
			provenance: "canonical",
		},
	},
	// Stock values, not measurements — `canonical` is the honest word for them.
	spacing: {
		base: { value: "8px", provenance: "canonical" },
		gap: { value: "16px", provenance: "canonical" },
		cardPadding: { value: "24px", provenance: "canonical" },
		sectionPadding: { value: "80px", provenance: "canonical" },
	},
	rounded: {
		card: { value: "12px", provenance: "canonical" },
		control: { value: "8px", provenance: "canonical" },
		pill: { value: "9999px", provenance: "canonical" },
	},
	components: {
		card: {
			background: "#171a1f",
			color: "#e8e8ea",
			border: "#272a30",
			radius: "12px",
			padding: "24px",
		},
		button: {
			background: "#8a8f98",
			color: "#0f1115",
			border: "transparent",
			radius: "8px",
			padding: "10px 18px",
		},
	},
	interactions: EMPTY_INTERACTIONS,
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
	appearance: "dark",
};

/** Color roles in canonical display order (matches the Preview Colors card). */
export const COLOR_ROLE_ORDER: Array<{ key: keyof DesignColors; label: string }> =
	[
		{ key: "primary", label: "Primary" },
		{ key: "secondary", label: "Secondary" },
		{ key: "accent", label: "Accent" },
		{ key: "background", label: "Background" },
		{ key: "surface", label: "Surface" },
		{ key: "textPrimary", label: "Text Primary" },
		{ key: "textSecondary", label: "Text Secondary" },
		{ key: "border", label: "Border" },
	];

export const TYPE_ROLE_ORDER: Array<{
	key: keyof DesignTypography;
	label: string;
}> = [
	{ key: "displayLg", label: "Display LG" },
	{ key: "bodyMd", label: "Body MD" },
	{ key: "labelMd", label: "Label MD" },
];

export const ROUNDED_ORDER: Array<{ key: keyof RoundedScale; label: string }> = [
	{ key: "card", label: "Card" },
	{ key: "control", label: "Control" },
	{ key: "pill", label: "Pill" },
];

export const SPACING_ORDER: Array<{ key: keyof SpacingScale; label: string }> = [
	{ key: "base", label: "Base" },
	{ key: "gap", label: "Gap" },
	{ key: "cardPadding", label: "Card Padding" },
	{ key: "sectionPadding", label: "Section Padding" },
];

/**
 * The disclosure carried by the `srcdoc` reconstruction wherever it is shown.
 *
 * Honesty vocabulary, not chrome copy: the reconstruction renders under
 * `sandbox=""`, so scripts never execute, and a JS-painted page can resolve to
 * a state it never actually had (Audit/Coms 01). Any surface that shows that
 * view owes the viewer the same fact in the same words — a second phrasing
 * elsewhere reads as a second, weaker claim about the same artifact.
 *
 * One consumer today (`PreviewCard`). It lives here so the next one cannot
 * quietly invent its own wording.
 */
export const RECONSTRUCTION_LABEL = "Reconstruction — scripts not run";
