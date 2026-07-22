import { COLOR_ROLE_ORDER, type DesignSystem } from "@design-core";
import { Card } from "./Card.js";

/**
 * Colors card: a thin hairline-bounded specimen strip + role rows (swatch · name ·
 * hex · provenance). The strip is a single glance-read of the palette; the role
 * rows carry the actual data. Kept open by default — see Coms 02 §1/§2.
 */
export function ColorsCard({ system }: { system: DesignSystem }) {
	const roles = COLOR_ROLE_ORDER.map((r) => ({
		...r,
		role: system.colors[r.key],
	}));
	const primary = system.colors.primary;
	const summary = `${COLOR_ROLE_ORDER.length} roles · ${primary.value} primary`;

	return (
		<Card icon="colors" label="Colors" sectionId="colors" summary={summary}>
			<div className="color-strip">
				{roles.slice(0, 6).map(({ key, role }) => (
					<span
						key={key}
						className="color-strip-seg"
						style={{ background: role.value }}
						title={role.value}
					/>
				))}
			</div>
			<dl className="role-rows">
				{roles.map(({ key, label, role }) => (
					<div key={key} className="role-row">
						<dt className="role-name">
							<span
								className="swatch-dot"
								style={{ background: role.value }}
								aria-hidden
							/>
							{label}
						</dt>
						<dd className="role-val">
							<span className="role-hex">{role.value}</span>
							<span
								className={`prov prov--${role.provenance}`}
								title={`provenance: ${role.provenance}`}
							>
								{role.provenance[0]}
							</span>
						</dd>
					</div>
				))}
			</dl>
		</Card>
	);
}
