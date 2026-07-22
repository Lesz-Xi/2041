import { type DesignSystem, SPACING_ORDER } from "@design-core";
import { Card } from "./Card.js";

const px = (v: string): number => Number.parseFloat(v) || 0;

/** Spacing card: proportional bars (accent fill) per scale step. */
export function SpacingCard({ system }: { system: DesignSystem }) {
	// Spacing values now carry provenance (`{value, provenance}`) — read `.value` to
	// display. `provenance` is one property away if this card ever shows the seam.
	const rows = SPACING_ORDER.map((r) => ({
		...r,
		value: system.spacing[r.key].value,
	}));
	const max = Math.max(1, ...rows.map((r) => px(r.value)));
	const summary = `${SPACING_ORDER.length} steps · ${system.spacing.base.value} → ${system.spacing.sectionPadding.value}`;

	return (
		<Card icon="ruler" label="Spacing" sectionId="spacing" summary={summary}>
			<div className="spacing-rows">
				{rows.map(({ key, label, value }) => (
					<div key={key} className="spacing-row">
						<span className="spacing-name">{label}</span>
						<span className="spacing-bar">
							<span
								className="spacing-fill"
								style={{ width: `${(px(value) / max) * 100}%` }}
							/>
						</span>
						<span className="spacing-val">{value}</span>
					</div>
				))}
			</div>
		</Card>
	);
}
