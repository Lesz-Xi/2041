/**
 * Defensive mappers for the on-disk Aurelian data contract:
 *   - `.aurelian/canvas/sources/<slug>/source-manifest.json` (schema
 *     `aurelian.design-source.v1`) — note `importedAt` is Unix **seconds** and the
 *     file is written by an external Swift host (NSJSONSerialization escapes `/`,
 *     which `JSON.parse` already normalizes, but field presence is not guaranteed).
 *   - `CanvasArtifact` markdown with YAML frontmatter.
 *
 * Every parser treats input as untrusted and returns a discriminated result rather
 * than throwing, so one malformed source never breaks the panel.
 * (DESIGN.md parsing now lives in `designMd.ts`, keyed to the captured
 * `DesignSystem` schema.)
 */

import { parseFrontmatter } from "./frontmatter.js";

export const DESIGN_SOURCE_SCHEMA = "aurelian.design-source.v1";

export interface ReferenceSource {
	/** Directory name under `canvas/sources/`, e.g. `kujira-html-1782227615576`. */
	slug: string;
	assetRoot: string;
	sourcePath: string;
	originalPath: string;
	/** Unix seconds, as written on disk. */
	importedAt: number;
	/** Convenience: `importedAt * 1000`, for `new Date(...)`. */
	importedAtMs: number;
	schemaVersion: string;
}

export type ParseResult<T> =
	| { ok: true; value: T }
	| { ok: false; error: string };

const isRecord = (v: unknown): v is Record<string, unknown> =>
	typeof v === "object" && v !== null && !Array.isArray(v);

const asString = (v: unknown): string | undefined =>
	typeof v === "string" ? v : undefined;

/**
 * Map a parsed `source-manifest.json` object to a normalized `ReferenceSource`.
 * `raw` is the already-JSON-parsed value; `slug` is the containing directory name.
 */
export function parseSourceManifest(
	raw: unknown,
	slug: string,
): ParseResult<ReferenceSource> {
	if (!isRecord(raw)) {
		return { ok: false, error: "manifest is not an object" };
	}
	const sourcePath = asString(raw.sourcePath);
	if (!sourcePath) {
		return { ok: false, error: "manifest missing sourcePath" };
	}
	const importedAtRaw = raw.importedAt;
	const importedAt =
		typeof importedAtRaw === "number" && Number.isFinite(importedAtRaw)
			? importedAtRaw
			: 0;

	return {
		ok: true,
		value: {
			slug,
			sourcePath,
			assetRoot: asString(raw.assetRoot) ?? "",
			originalPath: asString(raw.originalPath) ?? "",
			importedAt,
			importedAtMs: importedAt * 1000,
			schemaVersion: asString(raw.schemaVersion) ?? DESIGN_SOURCE_SCHEMA,
		},
	};
}

export interface CanvasArtifactMeta {
	artifactType?: string | undefined;
	designSystemId?: string | undefined;
	status?: string | undefined;
	reviewStatus?: string | undefined;
	workspace?: string | undefined;
	sourceOrigin?: string | undefined;
}

interface CanvasFrontmatter extends Record<string, unknown> {
	artifact_type?: string;
	design_system_id?: string;
	status?: string;
	review_status?: string;
	workspace?: string;
	source_origin?: string;
}

/** Parse a `CanvasArtifact` markdown file's frontmatter into a normalized shape. */
export function parseCanvasArtifact(content: string): CanvasArtifactMeta {
	const { frontmatter } = parseFrontmatter<CanvasFrontmatter>(content);
	return {
		artifactType: asString(frontmatter.artifact_type),
		designSystemId: asString(frontmatter.design_system_id),
		status: asString(frontmatter.status),
		reviewStatus: asString(frontmatter.review_status),
		workspace: asString(frontmatter.workspace),
		sourceOrigin: asString(frontmatter.source_origin),
	};
}
