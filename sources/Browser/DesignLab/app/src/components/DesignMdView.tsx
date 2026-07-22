import type { DesignSystem } from "@design-core";
import { Card } from "./Card.js";

/**
 * DESIGN.md view — the narrated spec, rendered structured from the captured system
 * (the same content the Download button writes). Frontmatter summary + prose.
 */
export function DesignMdView({ system }: { system: DesignSystem }) {
	const p = system.prose;
	const sections: Array<[string, string]> = [
		["Overview", p.overview],
		["Composition", p.composition],
		["Colors", p.colors],
		["Typography", p.typography],
		["Layout", p.layout],
		["Components", p.components],
		["Motion", p.motion],
	];
	const summary = `${system.meta.name} · v${system.meta.version}`;
	return (
		<Card icon="doc" label="DESIGN.md" sectionId="designMd" summary={summary}>
			<div className="md">
				<h3 className="md-title">{system.meta.name}</h3>
				<dl className="md-fm">
					<div className="md-fm-row">
						<dt>version</dt>
						<dd>{system.meta.version}</dd>
					</div>
					<div className="md-fm-row">
						<dt>appearance</dt>
						<dd>{system.appearance}</dd>
					</div>
				</dl>
				{sections.map(([h, body]) =>
					body ? (
						<div key={h} className="md-section">
							<h4 className="md-h label">{h}</h4>
							<p className="md-p">{body}</p>
						</div>
					) : null,
				)}
				{p.guardrails.length > 0 ? (
					<div className="md-section">
						<h4 className="md-h label">Guardrails</h4>
						<ul className="md-list">
							{p.guardrails.map((g) => (
								<li key={g}>{g}</li>
							))}
						</ul>
					</div>
				) : null}
			</div>
		</Card>
	);
}
