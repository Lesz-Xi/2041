/**
 * The trust report — the capture's receipts, computed once and rendered twice:
 * the rack's trust line and the export bundle's `trust-report.json` both format
 * this object and never recompute its numbers (Coms D-2/08 §3(c), D-2/09).
 *
 * `roles` is counted over EVERY value that carries provenance — 8 color roles,
 * 3 typography roles, 4 spacing values, 3 radius values (18 total) — because
 * that is the set the exported artifacts make claims about. All four words of
 * the honesty contract are countable here; a report that could only say
 * `observed | inferred` would misfile stock `canonical` values, recreating the
 * exact masquerade the D-3 schema fix removed (Coms D-3/03 §4(i)).
 */

import type { DesignSystem } from "./system.js";
import {
	COLOR_ROLE_ORDER,
	ROUNDED_ORDER,
	SPACING_ORDER,
	TYPE_ROLE_ORDER,
} from "./system.js";
import type { Honesty } from "./packageSchema.js";

export const TRUST_REPORT_SCHEMA = "aurelian.trust-report.v1";

export interface TrustReport {
	schemaVersion: typeof TRUST_REPORT_SCHEMA;
	roles: Record<Honesty, number> & { total: number };
	/**
	 * `null` = no scroll-through capture ran (an HTML source) — a different fact
	 * from a capture that ran and produced zero sections. Callers resolve this
	 * from the source kind; this module never guesses it from adjacent state
	 * (that inference is exactly the defect flagged in Coms D-3/05 §1).
	 */
	sections: number | null;
	interactions: {
		/** false = the pass never ran. Distinct from ran-and-found-nothing. */
		ran: boolean;
		states: number;
		sheetsRead: number;
		sheetsBlocked: number;
	};
	evidenceRows: number;
	/**
	 * Present only on URL captures that ran overlay dismiss. `null` / omitted =
	 * the pass did not dismiss anything (upload, or no known vendor).
	 */
	overlays: OverlayDismissal | null;
	/** Deterministic one-line summary, safe to render directly. */
	summary: string;
}

export interface OverlayDismissal {
	dismissed: boolean;
	vendors: string[];
}

/** Every provenance tag the system carries, in stable display order. */
function collectProvenances(system: DesignSystem): Honesty[] {
	return [
		...COLOR_ROLE_ORDER.map(({ key }) => system.colors[key].provenance),
		...TYPE_ROLE_ORDER.map(({ key }) => system.typography[key].provenance),
		...SPACING_ORDER.map(({ key }) => system.spacing[key].provenance),
		...ROUNDED_ORDER.map(({ key }) => system.rounded[key].provenance),
	];
}

/**
 * The three-facts strings, exported so every surface that renders them — the
 * summary line here and any card body — formats them through ONE function per
 * fact. Two independent renderings of these strings is the drift the
 * one-source rule exists to prevent (Coms D-3/09).
 */
export function trustSectionFact(sections: number | null): string {
	if (sections === null) return "no scroll capture (HTML source)";
	if (sections === 0) return "0 sections captured";
	return `${sections} section${sections === 1 ? "" : "s"}`;
}

export function trustInteractionFact(
	interactions: TrustReport["interactions"],
): string {
	if (!interactions.ran) return "interaction pass not run";
	if (interactions.states === 0) return "no interaction states found";
	return `${interactions.states} interaction state${interactions.states === 1 ? "" : "s"}`;
}

/** Empty string when nothing was blocked — callers render it only when non-empty. */
export function trustSheetsFact(
	interactions: TrustReport["interactions"],
): string {
	if (interactions.sheetsBlocked <= 0) return "";
	return `${interactions.sheetsBlocked} stylesheet${interactions.sheetsBlocked === 1 ? "" : "s"} unreadable`;
}

/** Empty when no overlay was dismissed — callers render it only when non-empty. */
export function trustOverlaysFact(
	overlays: OverlayDismissal | null | undefined,
): string {
	if (!overlays?.dismissed) return "";
	const names = overlays.vendors.filter(Boolean);
	if (names.length === 0) return "legal overlay dismissed";
	return `legal overlay dismissed (${names.join(", ")})`;
}

function buildSummary(report: Omit<TrustReport, "summary">): string {
	const parts: string[] = [];
	const { roles, interactions } = report;

	parts.push(`${roles.observed} of ${roles.total} values observed`);
	if (roles.inferred > 0) parts.push(`${roles.inferred} inferred`);
	if (roles.manual > 0) parts.push(`${roles.manual} manual`);
	if (roles.canonical > 0) parts.push(`${roles.canonical} canonical`);

	parts.push(trustSectionFact(report.sections));
	parts.push(trustInteractionFact(interactions));
	const sheets = trustSheetsFact(interactions);
	if (sheets) parts.push(sheets);
	const overlays = trustOverlaysFact(report.overlays);
	if (overlays) parts.push(overlays);

	return parts.join(" · ");
}

export function computeTrustReport(
	system: DesignSystem,
	extraction: {
		observedEvidenceRows: number;
		overlays?: OverlayDismissal | null;
	} | null,
	sections: number | null,
): TrustReport {
	const counts: Record<Honesty, number> = {
		observed: 0,
		inferred: 0,
		manual: 0,
		canonical: 0,
	};
	const tags = collectProvenances(system);
	for (const tag of tags) counts[tag] += 1;

	const partial: Omit<TrustReport, "summary"> = {
		schemaVersion: TRUST_REPORT_SCHEMA,
		roles: { ...counts, total: tags.length },
		sections,
		interactions: {
			ran: system.interactions.observed,
			states: system.interactions.states.length,
			sheetsRead: system.interactions.coverage.sheetsRead,
			sheetsBlocked: system.interactions.coverage.sheetsBlocked,
		},
		evidenceRows: extraction?.observedEvidenceRows ?? 0,
		overlays: extraction?.overlays?.dismissed ? extraction.overlays : null,
	};

	return { ...partial, summary: buildSummary(partial) };
}
