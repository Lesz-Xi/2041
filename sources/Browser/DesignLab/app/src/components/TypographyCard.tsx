import { type DesignSystem, TYPE_ROLE_ORDER } from "@design-core";
import { Card } from "./Card.js";

/** Typography card: per role a live "Aa" specimen in the captured font + specs. */
export function TypographyCard({ system }: { system: DesignSystem }) {
	const display = system.typography.displayLg;
	const summary = `${TYPE_ROLE_ORDER.length} roles · ${
		display.fontFamily.split(",")[0]
	} ${display.fontSize}`;

	return (
		<Card icon="type" label="Typography" sectionId="typography" summary={summary}>
			<div className="type-rows">
				{TYPE_ROLE_ORDER.map(({ key, label }) => {
					const t = system.typography[key];
					return (
						<div key={key} className="type-row">
							<div
								className="type-specimen"
								style={{ fontFamily: t.fontFamily }}
							>
								Aa
							</div>
							<div className="type-meta">
								<span className="type-role label">{label}</span>
								<span className="type-family">
									{t.fontFamily.split(",")[0]}
								</span>
								<span className="type-spec">
									{t.fontSize} / w{t.fontWeight}
								</span>
							</div>
						</div>
					);
				})}
			</div>
		</Card>
	);
}
