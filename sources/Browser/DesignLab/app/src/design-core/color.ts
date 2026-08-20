/**
 * Pure color math — no DOM, no fs, no theme system.
 *
 * `parseColor` is the single home of CSS color parsing for the panel (the
 * classifier previously carried its own half-parser, which meant extraction
 * evidence written in any modern syntax silently failed to tally). Supported:
 * `#rrggbb`, `rgb()/rgba()` in comma and space-slash form, `hsl()/hsla()` in
 * both forms, `oklch()/oklab()/lab()/lch()`, and `color(srgb …)` /
 * `color(display-p3 …)`. The CIE forms are converted to sRGB with the standard
 * matrices and clamped into gamut — classification needs a faithful-enough
 * 8-bit sRGB triple, not colorimetry.
 *
 * `getLuminance` / `mixColors` are the classifier's primitives on top of it.
 * `getLuminance` is a behavior-preserving lift of the module-private helper in
 * `packages/coding-agent/src/core/export-html/index.ts`; characterization tests
 * assert identical output for shared inputs.
 */

export interface Rgba {
	/** 0–255 */
	r: number;
	g: number;
	b: number;
	/** 0–1 */
	a: number;
}

const clamp01 = (n: number): number => Math.min(1, Math.max(0, n));

const linearToSrgb = (c: number): number =>
	c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055;

const srgbToLinear = (c: number): number =>
	c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;

/** Alpha token: bare number (0–1) or percentage. Defaults to opaque. */
function parseAlpha(token: string | undefined): number | undefined {
	if (token === undefined) return 1;
	const t = token.trim();
	if (t.endsWith("%")) {
		const n = Number.parseFloat(t);
		return Number.isFinite(n) ? clamp01(n / 100) : undefined;
	}
	const n = Number.parseFloat(t);
	return Number.isFinite(n) ? clamp01(n) : undefined;
}

/** Hue token: bare degrees, or deg/grad/rad/turn. Returns degrees. */
function parseHue(token: string): number | undefined {
	const m = token.trim().match(/^(-?(?:\d+(?:\.\d+)?|\.\d+))(deg|grad|rad|turn)?$/i);
	if (!m?.[1]) return undefined;
	const n = Number.parseFloat(m[1]);
	if (!Number.isFinite(n)) return undefined;
	const unit = (m[2] ?? "deg").toLowerCase();
	if (unit === "grad") return n * 0.9;
	if (unit === "rad") return (n * 180) / Math.PI;
	if (unit === "turn") return n * 360;
	return n;
}

/** 0–255 channel: bare number or percentage (rgb() only). */
function parseByteChannel(token: string): number | undefined {
	const t = token.trim();
	if (t.endsWith("%")) {
		const n = Number.parseFloat(t);
		return Number.isFinite(n) ? clamp01(n / 100) * 255 : undefined;
	}
	const n = Number.parseFloat(t);
	return Number.isFinite(n) ? n : undefined;
}

/** 0–1 channel: bare number or percentage (color() only). */
function parseUnitChannel(token: string): number | undefined {
	const t = token.trim();
	if (t.endsWith("%")) {
		const n = Number.parseFloat(t);
		return Number.isFinite(n) ? clamp01(n / 100) : undefined;
	}
	const n = Number.parseFloat(t);
	return Number.isFinite(n) ? n : undefined;
}

/** Strict percentage → 0–1 (hsl saturation/lightness). */
function parsePercent(token: string): number | undefined {
	const t = token.trim();
	if (!t.endsWith("%")) return undefined;
	const n = Number.parseFloat(t);
	return Number.isFinite(n) ? n / 100 : undefined;
}

/** `<number>` or `<percentage>` scaled so 100% = `percentScale`. */
function parseScaled(token: string, percentScale: number): number | undefined {
	const t = token.trim();
	if (t.endsWith("%")) {
		const n = Number.parseFloat(t);
		return Number.isFinite(n) ? (n / 100) * percentScale : undefined;
	}
	const n = Number.parseFloat(t);
	return Number.isFinite(n) ? n : undefined;
}

interface SplitArgs {
	args: string[];
	/** Alpha from the `/` in space syntax; comma syntax carries it in args. */
	slashAlpha: string | undefined;
	/** Legacy comma form (rgb/hsl only). */
	comma: boolean;
}

/** Split a function body on commas (legacy) or whitespace with optional `/ alpha`. */
function splitArgs(body: string): SplitArgs | undefined {
	if (body.includes(",")) {
		const args = body.split(",").map((p) => p.trim());
		if (args.some((p) => p === "")) return undefined;
		return { args, slashAlpha: undefined, comma: true };
	}
	const slash = body.split("/");
	if (slash.length > 2) return undefined;
	const main = (slash[0] ?? "").trim();
	const args = main === "" ? [] : main.split(/\s+/);
	return { args, slashAlpha: slash[1]?.trim(), comma: false };
}

/** h in degrees, s/l in 0–1 → sRGB channels in 0–1. */
function hslToSrgb(h: number, s: number, l: number): [number, number, number] {
	const c = (1 - Math.abs(2 * l - 1)) * s;
	const hp = (((h % 360) + 360) % 360) / 60;
	const x = c * (1 - Math.abs((hp % 2) - 1));
	let rgb: [number, number, number];
	if (hp < 1) rgb = [c, x, 0];
	else if (hp < 2) rgb = [x, c, 0];
	else if (hp < 3) rgb = [0, c, x];
	else if (hp < 4) rgb = [0, x, c];
	else if (hp < 5) rgb = [x, 0, c];
	else rgb = [c, 0, x];
	const [r0, g0, b0] = rgb;
	const m = l - c / 2;
	return [r0 + m, g0 + m, b0 + m];
}

/** OKLab → linear sRGB (Björn Ottosson's matrices). */
function oklabToLinearSrgb(
	L: number,
	a: number,
	b: number,
): [number, number, number] {
	const l_ = L + 0.3963377774 * a + 0.2158037573 * b;
	const m_ = L - 0.1055613458 * a - 0.0638541728 * b;
	const s_ = L - 0.0894841775 * a - 1.291485548 * b;
	const l = l_ ** 3;
	const m = m_ ** 3;
	const s = s_ ** 3;
	return [
		+4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
	];
}

/** CIE Lab (D50) → linear sRGB, via XYZ and the Bradford-adapted matrix. */
function labToLinearSrgb(
	L: number,
	a: number,
	b: number,
): [number, number, number] {
	const fy = (L + 16) / 116;
	const fx = fy + a / 500;
	const fz = fy - b / 200;
	const eps = 216 / 24389;
	const kap = 24389 / 27;
	const f = (t: number): number => {
		const t3 = t ** 3;
		return t3 > eps ? t3 : (116 * t - 16) / kap;
	};
	// D50 white point.
	const x = f(fx) * 0.96422;
	const y = f(fy);
	const z = f(fz) * 0.82521;
	return [
		3.1338561 * x - 1.6168667 * y - 0.4906146 * z,
		-0.9787684 * x + 1.9161415 * y + 0.033454 * z,
		0.0719453 * x - 0.2289914 * y + 1.4052427 * z,
	];
}

const fromBytes = (r: number, g: number, b: number, a: number): Rgba => ({
	r: Math.min(255, Math.max(0, Math.round(r))),
	g: Math.min(255, Math.max(0, Math.round(g))),
	b: Math.min(255, Math.max(0, Math.round(b))),
	a: clamp01(a),
});

/** Linear sRGB triple → Rgba, gamma-encoded and clamped into gamut. */
const fromLinear = (linear: [number, number, number], a: number): Rgba => {
	const enc = (c: number): number =>
		Math.round(clamp01(linearToSrgb(Math.max(0, c))) * 255);
	const [r, g, b] = linear;
	return { r: enc(r), g: enc(g), b: enc(b), a: clamp01(a) };
};

/**
 * Parse a CSS color string to RGBA. Returns `undefined` when unparseable.
 * Runtime-guarded: the input is extraction evidence, i.e. untrusted strings.
 */
export function parseColor(color: string): Rgba | undefined {
	if (typeof color !== "string") return undefined;
	const s = color.trim().toLowerCase();

	const hexMatch = s.match(/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/);
	if (hexMatch?.[1] && hexMatch[2] && hexMatch[3]) {
		return {
			r: Number.parseInt(hexMatch[1], 16),
			g: Number.parseInt(hexMatch[2], 16),
			b: Number.parseInt(hexMatch[3], 16),
			a: 1,
		};
	}

	const fn = s.match(/^([a-z][a-z0-9-]*)\(\s*(.*?)\s*\)$/);
	const name = fn?.[1];
	const body = fn?.[2];
	if (!name || body === undefined) return undefined;
	const split = splitArgs(body);
	if (!split) return undefined;
	const { args, slashAlpha, comma } = split;
	/** Alpha from the slash, or (comma syntax only) from a trailing argument. */
	const alpha = (): number | undefined =>
		parseAlpha(slashAlpha ?? (comma ? args[args.length - 1] : undefined));
	/** Comma form allows 3–4 args (4th = alpha); space form exactly 3 + `/ alpha`. */
	const argCountOk = comma
		? args.length >= 3 && args.length <= 4
		: args.length === 3;

	switch (name) {
		case "rgb":
		case "rgba": {
			if (!argCountOk) return undefined;
			const r = parseByteChannel(args[0] ?? "");
			const g = parseByteChannel(args[1] ?? "");
			const b = parseByteChannel(args[2] ?? "");
			const a = comma && args.length === 4 ? alpha() : parseAlpha(slashAlpha);
			if (r === undefined || g === undefined || b === undefined || a === undefined) {
				return undefined;
			}
			return fromBytes(r, g, b, a);
		}
		case "hsl":
		case "hsla": {
			if (!argCountOk) return undefined;
			const h = parseHue(args[0] ?? "");
			const sat = parsePercent(args[1] ?? "");
			const lig = parsePercent(args[2] ?? "");
			const a = comma && args.length === 4 ? alpha() : parseAlpha(slashAlpha);
			if (h === undefined || sat === undefined || lig === undefined || a === undefined) {
				return undefined;
			}
			const [r, g, b] = hslToSrgb(h, clamp01(sat), clamp01(lig));
			return fromBytes(r * 255, g * 255, b * 255, a);
		}
		case "oklch": {
			if (args.length !== 3) return undefined;
			const L = parseScaled(args[0] ?? "", 1);
			const c = parseScaled(args[1] ?? "", 0.4);
			const h = parseHue(args[2] ?? "");
			const a = parseAlpha(slashAlpha);
			if (L === undefined || c === undefined || h === undefined || a === undefined) {
				return undefined;
			}
			const rad = (h * Math.PI) / 180;
			return fromLinear(
				oklabToLinearSrgb(L, c * Math.cos(rad), c * Math.sin(rad)),
				a,
			);
		}
		case "oklab": {
			if (args.length !== 3) return undefined;
			const L = parseScaled(args[0] ?? "", 1);
			const a_ = parseScaled(args[1] ?? "", 0.4);
			const b_ = parseScaled(args[2] ?? "", 0.4);
			const a = parseAlpha(slashAlpha);
			if (L === undefined || a_ === undefined || b_ === undefined || a === undefined) {
				return undefined;
			}
			return fromLinear(oklabToLinearSrgb(L, a_, b_), a);
		}
		case "lab": {
			if (args.length !== 3) return undefined;
			const L = parseScaled(args[0] ?? "", 100);
			const a_ = parseScaled(args[1] ?? "", 125);
			const b_ = parseScaled(args[2] ?? "", 125);
			const a = parseAlpha(slashAlpha);
			if (L === undefined || a_ === undefined || b_ === undefined || a === undefined) {
				return undefined;
			}
			return fromLinear(labToLinearSrgb(L, a_, b_), a);
		}
		case "lch": {
			if (args.length !== 3) return undefined;
			const L = parseScaled(args[0] ?? "", 100);
			const c = parseScaled(args[1] ?? "", 150);
			const h = parseHue(args[2] ?? "");
			const a = parseAlpha(slashAlpha);
			if (L === undefined || c === undefined || h === undefined || a === undefined) {
				return undefined;
			}
			const rad = (h * Math.PI) / 180;
			return fromLinear(
				labToLinearSrgb(L, c * Math.cos(rad), c * Math.sin(rad)),
				a,
			);
		}
		case "color": {
			if (args.length !== 4) return undefined;
			const space = args[0];
			const c0 = parseUnitChannel(args[1] ?? "");
			const c1 = parseUnitChannel(args[2] ?? "");
			const c2 = parseUnitChannel(args[3] ?? "");
			const a = parseAlpha(slashAlpha);
			if (c0 === undefined || c1 === undefined || c2 === undefined || a === undefined) {
				return undefined;
			}
			if (space === "srgb") {
				return fromBytes(c0 * 255, c1 * 255, c2 * 255, a);
			}
			if (space === "display-p3") {
				// P3 shares sRGB's transfer curve; convert through linear light.
				const lr = srgbToLinear(clamp01(c0));
				const lg = srgbToLinear(clamp01(c1));
				const lb = srgbToLinear(clamp01(c2));
				return fromLinear(
					[
						1.2249402 * lr - 0.2249403 * lg,
						-0.0420569 * lr + 1.0420571 * lg - 0.000021 * lb,
						-0.0196376 * lr - 0.078636 * lg + 1.0982736 * lb,
					],
					a,
				);
			}
			return undefined;
		}
		default:
			return undefined;
	}
}

/** WCAG relative luminance (0–1, higher = lighter). Input channels are 0–255. */
export function getLuminance(r: number, g: number, b: number): number {
	const toLinear = (c: number): number => {
		const s = c / 255;
		return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
	};
	return 0.2126 * toLinear(r) + 0.7152 * toLinear(g) + 0.0722 * toLinear(b);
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
