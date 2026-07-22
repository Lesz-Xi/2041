/**
 * Native design-package token shape + the honesty contract. `savePackage`
 * still sends this shape to native inside `package.tokens`, and the native
 * history reader scans it there (array-valued token groups,
 * `evidence.observedEvidenceRows`). Under `exportBundle`, this shape is
 * serialized web-side instead: `designSystemToPackageTokens` (packageBuilder.ts)
 * turns it into the finished `design-tokens.json` string shipped in
 * `bundle.documents`. Native writes the bytes it's handed for that document —
 * it no longer emits `package.tokens` verbatim or embeds the schemaVersion
 * itself; that provenance rule now lives here, not in Objective-C.
 *
 * Honesty is provenance, not semantic role: every emitted value carries one of
 * `['observed','inferred','manual','canonical']`.
 */

import type { DesignSystem } from "./system.js";

export type Honesty = "observed" | "inferred" | "manual" | "canonical";

export const HONESTY_CONTRACT: readonly Honesty[] = [
	"observed",
	"inferred",
	"manual",
	"canonical",
];

export interface NativeTokenEntry {
	id: string;
	value: string;
	provenance: Honesty;
}

export const DESIGN_TOKENS_SCHEMA = "aurelian.design-tokens.v1";

export interface NativePackageTokens {
	schemaVersion: typeof DESIGN_TOKENS_SCHEMA;
	colors: NativeTokenEntry[];
	typography: NativeTokenEntry[];
	spacing: NativeTokenEntry[];
	radius: NativeTokenEntry[];
	borders: NativeTokenEntry[];
	effects: NativeTokenEntry[];
	motion: NativeTokenEntry[];
}

/** Flatten a captured `DesignSystem` into the native array-group token shape. */
export function designSystemToPackageTokens(
	s: DesignSystem,
): NativePackageTokens {
	const colors: NativeTokenEntry[] = Object.entries(s.colors).map(
		([id, role]) => ({ id, value: role.value, provenance: role.provenance }),
	);
	const typography: NativeTokenEntry[] = Object.entries(s.typography).map(
		([id, role]) => ({
			id,
			value: `${role.fontFamily} · ${role.fontSize} · ${role.fontWeight}`,
			provenance: role.provenance,
		}),
	);
	// Read the provenance the classifier determined. This used to hardcode `inferred`,
	// which demoted genuinely observed padding/radius AND promoted stock canonical
	// fallbacks — and `handleDesignLabExportPackage:` writes this block verbatim as
	// `design-tokens.json`, so the fabricated claim reached disk.
	const spacing: NativeTokenEntry[] = Object.entries(s.spacing).map(
		([id, scale]) => ({
			id,
			value: scale.value,
			provenance: scale.provenance,
		}),
	);
	const radius: NativeTokenEntry[] = Object.entries(s.rounded).map(
		([id, scale]) => ({
			id,
			value: scale.value,
			provenance: scale.provenance,
		}),
	);
	return {
		schemaVersion: DESIGN_TOKENS_SCHEMA,
		colors,
		typography,
		spacing,
		radius,
		borders: [],
		effects: [],
		motion: [],
	};
}
