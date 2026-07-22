/**
 * Pure color math — no DOM, no fs, no theme system.
 *
 * `parseColor` / `getLuminance` / `adjustBrightness` / `deriveSurfaceColors` are a
 * behavior-preserving lift of the previously module-private helpers in
 * `packages/coding-agent/src/core/export-html/index.ts` (which cannot be imported
 * directly because that module pulls in `fs` and the terminal theme system).
 * `characterization` tests assert identical output for shared inputs.
 *
 * `contrastRatio` is new, built on the same `getLuminance` primitive.
 */

export interface Rgb {
	r: number;
	g: number;
	b: number;
}

/** Parse a color string to RGB. Supports `#RRGGBB` and `rgb(r,g,b)`. */
export function parseColor(color: string): Rgb | undefined {
	const hexMatch = color.match(
		/^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$/,
	);
	if (hexMatch?.[1] && hexMatch[2] && hexMatch[3]) {
		return {
			r: Number.parseInt(hexMatch[1], 16),
			g: Number.parseInt(hexMatch[2], 16),
			b: Number.parseInt(hexMatch[3], 16),
		};
	}
	const rgbMatch = color.match(
		/^rgb\s*\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$/,
	);
	if (rgbMatch?.[1] && rgbMatch[2] && rgbMatch[3]) {
		return {
			r: Number.parseInt(rgbMatch[1], 10),
			g: Number.parseInt(rgbMatch[2], 10),
			b: Number.parseInt(rgbMatch[3], 10),
		};
	}
	return undefined;
}

/** WCAG relative luminance (0–1, higher = lighter). Input channels are 0–255. */
export function getLuminance(r: number, g: number, b: number): number {
	const toLinear = (c: number): number => {
		const s = c / 255;
		return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
	};
	return 0.2126 * toLinear(r) + 0.7152 * toLinear(g) + 0.0722 * toLinear(b);
}

/** Relative luminance of a color string, or `undefined` if unparseable. */
export function relativeLuminance(color: string): number | undefined {
	const parsed = parseColor(color);
	return parsed ? getLuminance(parsed.r, parsed.g, parsed.b) : undefined;
}

/**
 * WCAG contrast ratio between two colors (1–21), or `undefined` if either is
 * unparseable. Symmetric: order does not matter.
 */
export function contrastRatio(a: string, b: string): number | undefined {
	const la = relativeLuminance(a);
	const lb = relativeLuminance(b);
	if (la === undefined || lb === undefined) {
		return undefined;
	}
	const lighter = Math.max(la, lb);
	const darker = Math.min(la, lb);
	return (lighter + 0.05) / (darker + 0.05);
}

/** Adjust brightness. `factor > 1` lightens, `< 1` darkens. Returns `rgb(...)`. */
export function adjustBrightness(color: string, factor: number): string {
	const parsed = parseColor(color);
	if (!parsed) {
		return color;
	}
	const adjust = (c: number): number =>
		Math.min(255, Math.max(0, Math.round(c * factor)));
	return `rgb(${adjust(parsed.r)}, ${adjust(parsed.g)}, ${adjust(parsed.b)})`;
}

export interface SurfaceColors {
	pageBg: string;
	cardBg: string;
	infoBg: string;
}

/**
 * Derive page / card / info background tones from a single base color, branching
 * on whether the base is light (`luminance > 0.5`) or dark. Faithful port of
 * `deriveExportColors`.
 */
export function deriveSurfaceColors(baseColor: string): SurfaceColors {
	const parsed = parseColor(baseColor);
	if (!parsed) {
		return {
			pageBg: "rgb(24, 24, 30)",
			cardBg: "rgb(30, 30, 36)",
			infoBg: "rgb(60, 55, 40)",
		};
	}

	const isLight = getLuminance(parsed.r, parsed.g, parsed.b) > 0.5;
	if (isLight) {
		return {
			pageBg: adjustBrightness(baseColor, 0.96),
			cardBg: baseColor,
			infoBg: `rgb(${Math.min(255, parsed.r + 10)}, ${Math.min(255, parsed.g + 5)}, ${Math.max(0, parsed.b - 20)})`,
		};
	}
	return {
		pageBg: adjustBrightness(baseColor, 0.7),
		cardBg: adjustBrightness(baseColor, 0.85),
		infoBg: `rgb(${Math.min(255, parsed.r + 20)}, ${Math.min(255, parsed.g + 15)}, ${parsed.b})`,
	};
}

/**
 * Linear interpolation between two colors in sRGB space, `t` clamped to [0,1].
 * Returns `#rrggbb`. Used by token derivation; falls back to `a` if unparseable.
 */
export function mixColors(a: string, b: string, t: number): string {
	const ca = parseColor(a);
	const cb = parseColor(b);
	if (!ca || !cb) {
		return a;
	}
	const clamped = Math.min(1, Math.max(0, t));
	const lerp = (x: number, y: number): number =>
		Math.round(x + (y - x) * clamped);
	const hex = (n: number): string => n.toString(16).padStart(2, "0");
	return `#${hex(lerp(ca.r, cb.r))}${hex(lerp(ca.g, cb.g))}${hex(lerp(ca.b, cb.b))}`;
}
