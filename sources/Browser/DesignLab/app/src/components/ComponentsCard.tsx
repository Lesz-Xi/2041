import type { DesignSystem } from "@design-core";
import { Card } from "./Card.js";

/** Components card: mini rendered card + button chips from captured descriptors. */
export function ComponentsCard({ system }: { system: DesignSystem }) {
	const { card, button } = system.components;
	const summary = `card ${card.radius} · button ${button.radius}`;

	return (
		<Card
			icon="layers"
			label="Components"
			sectionId="components"
			summary={summary}
		>
			<div className="comp-grid">
				<div className="comp-cell">
					<div
						className="comp-card"
						style={{
							background: card.background,
							borderColor: card.border,
							borderRadius: card.radius,
							color: card.color,
						}}
					>
						<span className="comp-card-line" style={{ background: card.color }} />
						<span
							className="comp-card-line comp-card-line--short"
							style={{ background: card.color }}
						/>
					</div>
					<span className="comp-tag label">Card · {card.radius}</span>
				</div>
				<div className="comp-cell">
					<div className="comp-btn-wrap">
						<span
							className="comp-btn"
							style={{
								background: button.background,
								color: button.color,
								borderRadius: button.radius,
							}}
						>
							Button
						</span>
					</div>
					<span className="comp-tag label">Button · {button.radius}</span>
				</div>
			</div>
		</Card>
	);
}
