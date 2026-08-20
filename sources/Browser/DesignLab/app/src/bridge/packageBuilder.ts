import {
	computeTrustReport,
	designSystemToCssVars,
	designSystemToMarkdown,
	designSystemToPackageTokens,
	designSystemToTailwindTheme,
	HONESTY_CONTRACT,
	resolveSectionCount,
} from "@design-core";
import type { DesignState } from "../state/store.js";
import type { ExportBundle } from "./native.js";

/**
 * Build the native design-package dict for savePackage/exportBundle from the
 * captured `DesignSystem`. Shape satisfies the native readers (save writer,
 * history reader, export writer): token groups are ARRAYS, `evidence` is a dict
 * with `observedEvidenceRows`, sub-objects carry their own schemaVersion strings.
 */
export function buildNativePackage(state: DesignState): Record<string, unknown> {
	const ex = state.lastExtraction;
	return {
		name: state.system.meta.name,
		schemaVersion: "aurelian.design-model.v1",
		createdAt: Math.floor(Date.now() / 1000),
		source: {
			// Was hardcoded "file", so every URL capture's package claimed it came from a
			// file. `sourceKind` is stated by native at import delivery (D-3/05 §1).
			kind: state.sourceKind === "url" ? "url" : "file",
			origin: "design-lab-panel",
			locator: state.sourceName ?? "",
			format: state.sourceKind === "url" ? "dom" : "html",
			renderState: "captured",
		},
		tokens: designSystemToPackageTokens(state.system),
		regions: ex?.regions ?? [],
		components: ex?.components ?? [],
		evidence: {
			observedEvidenceRows: ex?.observedEvidenceRows ?? 0,
			extractedAt: ex?.extractedAt ?? 0,
			// `null` = no scroll-through capture happened (an HTML upload), which is a
			// different fact from a URL capture that ran and produced zero sections. This
			// used to key off `importHtml`, which is NOT an upload discriminator — a URL
			// capture also delivers an import event — so the ran-and-found-none edge
			// reported `null` and the three-way distinction collapsed (D-3/05 §1).
			sectionCount: resolveSectionCount(
				state.sourceKind,
				state.capturedSections,
			),
		},
		// The whole interaction block was previously absent from the package, so
		// `coverage.sheetsBlocked` — a primary trust-report input — was unrecoverable.
		interactions: {
			observed: state.system.interactions.observed,
			states: state.system.interactions.states,
			coverage: state.system.interactions.coverage,
		},
		appearance: state.system.appearance,
		provenance: {
			honestyContract: [...HONESTY_CONTRACT],
			modelState: "captured",
			...(ex?.viewport ? { lastViewport: ex.viewport } : {}),
			...(ex?.overlays ? { overlays: ex.overlays } : {}),
		},
	};
}

const FOLDER_UNSAFE = /[\\/:*?"<>|]/g;

/**
 * `"<slug>--YYYY-MM-DD-HHmm"` — carries source and moment, per the direction
 * doc and Opus's D-3/04 example (`letta.com--2026-07-21-1642`). `slug` is
 * `sourceName`, which is already the right label on both paths: the capture's
 * host for a URL, the import filename (sans extension) for an upload.
 */
function exportFolderName(slug: string): string {
	const safeSlug = (slug || "design").replace(FOLDER_UNSAFE, "-");
	const d = new Date();
	const pad = (n: number) => String(n).padStart(2, "0");
	const date = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
	const time = `${pad(d.getHours())}${pad(d.getMinutes())}`;
	return `${safeSlug}--${date}-${time}`;
}

/**
 * Assemble the export bundle — text documents only. Native supplies the
 * stills and source HTML from the capture it retained (produced there,
 * never re-encoded through the web); this function assembles everything the
 * *web* alone produces: the spec, both token emitters, and the trust
 * report — the same `computeTrustReport` call the panel's Trust card renders,
 * so the bundle's receipt can't drift from what the panel showed (Coms
 * D-2/07 §3(c), D-3/09).
 *
 * Returns `null` if the state isn't actually a captured reference with an
 * identity to export against — callers should treat that as "nothing to
 * export," not silently build a bundle for an empty system.
 */
export function buildExportBundle(state: DesignState): ExportBundle | null {
	if (!state.captured || !state.captureId) return null;
	// The extraction must belong to THIS capture: between a new import and its
	// extraction the store carries no extraction at all (beginImport clears it),
	// and a stale one from a superseded capture must never ship either.
	if (state.lastExtraction?.captureId !== state.captureId) return null;

	const sectionCount =
		state.sourceKind === "url" ? state.capturedSections.length : 0;
	const trust = computeTrustReport(
		state.system,
		state.lastExtraction,
		resolveSectionCount(state.sourceKind, state.capturedSections),
	);

	return {
		schemaVersion: "aurelian.design-bundle.v1",
		captureId: state.captureId,
		folderName: exportFolderName(state.sourceName ?? state.system.meta.name),
		documents: {
			"DESIGN.md": designSystemToMarkdown(state.system, trust),
			"tokens.css": designSystemToCssVars(state.system),
			"tailwind.theme.js": designSystemToTailwindTheme(state.system),
			"design-tokens.json": JSON.stringify(
				designSystemToPackageTokens(state.system),
				null,
				2,
			),
			"aurelian-design-package.json": JSON.stringify(
				buildNativePackage(state),
				null,
				2,
			),
			"trust-report.json": JSON.stringify(trust, null, 2),
		},
		expects: {
			sections: sectionCount,
			sourceHtml: state.importHtml !== null,
		},
	};
}
