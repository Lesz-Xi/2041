import type { DesignSystem, InteractionState } from "@design-core";
import { Card } from "./Card.js";

/**
 * Interactions card: declared `:hover` / `:focus` / `:active` state changes read
 * from the source's own stylesheets and diffed against resting computed style
 * (engine-side; see design-core/system.ts). `observed` is the honesty flag —
 * false means the pass never ran (an older/HTML-upload capture), which is a
 * different fact than "it ran and the source declares no state changes." The
 * empty states below say which one is true rather than showing one blank list
 * for both. Collapsed by default: this is a "look when I want proof" section,
 * same register as Capture.
 */
export function InteractionsCard({ system }: { system: DesignSystem }) {
	const { states, coverage, observed } = system.interactions;
	const summary = observed
		? `${states.length} state${states.length === 1 ? "" : "s"} · ${
				coverage.targetsMatched
			} target${coverage.targetsMatched === 1 ? "" : "s"}`
		: "not captured";

	return (
		<Card
			icon="pulse"
			label="Interactions"
			sectionId="interactions"
			summary={summary}
		>
			{!observed ? (
				<p className="card-empty-note label">
					not captured — analyze from a URL
				</p>
			) : states.length === 0 ? (
				<p className="card-empty-note label">no declared state changes</p>
			) : (
				<>
					{coverage.sheetsBlocked > 0 ? (
						<p className="interactions-coverage label">
							partial coverage — {coverage.sheetsBlocked} cross-origin
							stylesheet{coverage.sheetsBlocked === 1 ? "" : "s"} unreadable by
							design
						</p>
					) : null}
					<div className="interactions-rows">
						{states.map((s, i) => (
							<InteractionRow key={`${s.selector}·${s.state}·${i}`} state={s} />
						))}
					</div>
				</>
			)}
		</Card>
	);
}

function InteractionRow({ state }: { state: InteractionState }) {
	return (
		<div className="interaction-row">
			<div className="interaction-head">
				<span className="interaction-state-badge">{state.state}</span>
				<span className="interaction-target">
					<span className="interaction-tag">{state.tag}</span>
					{state.text ? (
						<span className="interaction-text">{state.text}</span>
					) : null}
				</span>
			</div>
			{state.changes.length > 0 ? (
				<ul className="interaction-changes">
					{state.changes.map((c) => (
						<li key={c.property}>
							<span className="interaction-prop">{c.property}</span>
							<span className="interaction-arrow" aria-hidden>
								→
							</span>
							<span className="interaction-to">{c.to}</span>
						</li>
					))}
				</ul>
			) : null}
			{state.transition ? (
				<span className="interaction-transition">{state.transition}</span>
			) : null}
		</div>
	);
}
