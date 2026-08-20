import {
	computeTrustReport,
	HONESTY_CONTRACT,
	trustCoverageFacts,
	trustInteractionFact,
	trustSectionFact,
	trustSheetsFact,
	trustOverlaysFact,
	type DesignSystem,
} from "@design-core";
import type { ExtractionMeta } from "../state/store.js";
import { Card } from "./Card.js";

const HONESTY_LABEL: Record<string, string> = {
	observed: "Observed",
	inferred: "Inferred",
	manual: "Manual",
	canonical: "Canonical",
};

/**
 * Trust: the capture's receipts — one `computeTrustReport` call, rendered once
 * here and once (verbatim, same function) in the export bundle's
 * `trust-report.json`, so the two can never drift apart in a refactor. This
 * component formats the report for display; it never derives a coverage fact
 * of its own — the three-facts lines render through `trustSectionFact` /
 * `trustInteractionFact` / `trustSheetsFact`, the same helpers `summary` is
 * built from, so the collapsed line and the open body cannot disagree about
 * the same capture (Coms D-3/09).
 *
 * `sections` is resolved by the caller (`InspectorApp.tsx`) from `sourceKind`
 * — this component never guesses it from adjacent state.
 */
export function TrustCard({
	system,
	extraction,
	sections,
	screenshotAvailable,
	screenshotMerged,
}: {
	system: DesignSystem;
	extraction: ExtractionMeta | null;
	sections: number | null;
	/** Screenshot evidence arrived for this capture (post-extraction, thin-DOM fallback). */
	screenshotAvailable: boolean;
	/** The screenshot evidence actually changed the classification. */
	screenshotMerged: boolean;
}) {
	const report = computeTrustReport(system, extraction, sections);
	const sheetsFact = trustSheetsFact(report.interactions);
	const overlaysFact = trustOverlaysFact(report.overlays);
	const coverageFacts = trustCoverageFacts(report.coverage);

	return (
		<Card icon="receipt" label="Trust" sectionId="trust" summary={report.summary}>
			<dl className="trust-rows">
				{HONESTY_CONTRACT.map((word) => (
					<div key={word} className="trust-row">
						<dt>{HONESTY_LABEL[word]}</dt>
						<dd>{report.roles[word]}</dd>
					</div>
				))}
				<div className="trust-row">
					<dt>Total values</dt>
					<dd>{report.roles.total}</dd>
				</div>
				<div className="trust-row">
					<dt>Evidence rows</dt>
					<dd>{report.evidenceRows}</dd>
				</div>
			</dl>
			<p className="trust-fact label">{trustSectionFact(report.sections)}</p>
			<p className="trust-fact label">
				{trustInteractionFact(report.interactions)}
			</p>
			{sheetsFact ? <p className="trust-fact label">{sheetsFact}</p> : null}
			{overlaysFact ? <p className="trust-fact label">{overlaysFact}</p> : null}
			{coverageFacts.map((fact) => (
				<p key={fact} className="trust-fact label">
					{fact}
				</p>
			))}
			{report.lowConfidence ? (
				<p className="trust-fact trust-fact--warn label">
					low confidence — unreadable content dominates this capture
				</p>
			) : null}
			{screenshotMerged ? (
				<p className="trust-fact label">
					palette/type supplemented from screenshot stills (inferred)
				</p>
			) : screenshotAvailable ? (
				<p className="trust-fact label">
					screenshot evidence available — not needed, DOM evidence was rich
				</p>
			) : null}
		</Card>
	);
}
