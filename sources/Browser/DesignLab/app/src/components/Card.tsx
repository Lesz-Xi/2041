import type { ReactNode } from "react";
import { useDesignPanel } from "../state/DesignPanelContext.js";
import type { SectionId } from "../state/store.js";
import { useStoreSelector } from "../state/useStoreSelector.js";

/** Tiny inline glyphs — offline, no icon-font network fetch (a native panel). */
export function Glyph({ name }: { name: string }) {
	const common = {
		width: 13,
		height: 13,
		viewBox: "0 0 16 16",
		fill: "none",
		stroke: "currentColor",
		strokeWidth: 1.4,
		strokeLinecap: "round" as const,
		strokeLinejoin: "round" as const,
	};
	switch (name) {
		case "colors":
			return (
				<svg {...common} aria-hidden>
					<circle cx="8" cy="8" r="6" />
					<circle cx="8" cy="5" r="0.8" fill="currentColor" stroke="none" />
					<circle cx="5.2" cy="8.5" r="0.8" fill="currentColor" stroke="none" />
					<circle cx="10.8" cy="8.5" r="0.8" fill="currentColor" stroke="none" />
				</svg>
			);
		case "type":
			return (
				<svg {...common} aria-hidden>
					<path d="M3 4h10" />
					<path d="M8 4v9" />
				</svg>
			);
		case "ruler":
			return (
				<svg {...common} aria-hidden>
					<rect x="2" y="5" width="12" height="6" rx="1" />
					<path d="M5 5v2M8 5v3M11 5v2" />
				</svg>
			);
		case "layers":
			return (
				<svg {...common} aria-hidden>
					<path d="M8 2l6 3-6 3-6-3 6-3z" />
					<path d="M2 8l6 3 6-3" />
				</svg>
			);
		case "browser":
			return (
				<svg {...common} aria-hidden>
					<rect x="2" y="3" width="12" height="10" rx="1" />
					<path d="M2 6h12" />
				</svg>
			);
		case "doc":
			return (
				<svg {...common} aria-hidden>
					<path d="M4 2h5l3 3v9H4z" />
					<path d="M9 2v3h3" />
				</svg>
			);
		case "film":
			return (
				<svg {...common} aria-hidden>
					<rect x="2.5" y="3" width="11" height="10" rx="1" />
					<path d="M2.5 6.2h11M2.5 9.8h11M6 3v10M10 3v10" />
				</svg>
			);
		case "pulse":
			return (
				<svg {...common} aria-hidden>
					<circle cx="8" cy="8" r="2.2" fill="currentColor" stroke="none" />
					<circle cx="8" cy="8" r="6" strokeDasharray="1.6 2.4" />
				</svg>
			);
		case "chevron":
			return (
				<svg {...common} aria-hidden>
					<path d="M6 4l4 4-4 4" />
				</svg>
			);
		case "expand":
			// Phosphor "corners-out" (design_system_icon/corners-out-light.svg),
			// rescaled 256→16: corner brackets at (3,3)/(13,13), arm length 2.5.
			return (
				<svg {...common} aria-hidden>
					<path d="M3 5.5V3h2.5M13 5.5V3h-2.5M3 10.5V13h2.5M13 10.5V13h-2.5" />
				</svg>
			);
		case "reset":
			// Phosphor "arrow-counter-clockwise" (light), rescaled 256→16 as
			// stroke centerlines: arc with the gap at left, L-arrowhead at
			// top-left pointing into the gap.
			return (
				<svg {...common} aria-hidden>
					<path d="M4.48 11.73A5.125 5.125 0 1 0 4.38 4.38" />
					<path d="M4.38 4.38L1.5 5.65" />
					<path d="M1.5 3.5V6.5H4.5" />
				</svg>
			);
		case "close":
			return (
				<svg {...common} aria-hidden>
					<path d="M4 4l8 8M12 4l-8 8" />
				</svg>
			);
		case "receipt":
			return (
				<svg {...common} aria-hidden>
					<path d="M4 2h8v12l-1.5-1-1.5 1-1.5-1-1.5 1-1.5-1L4 14z" />
					<path d="M6 5.5h4M6 8h4M6 10.5h2.5" />
				</svg>
			);
		case "download":
			return (
				<svg {...common} aria-hidden>
					<path d="M8 2.5v7.5M4.5 7l3.5 3 3.5-3" />
					<path d="M3 13h10" />
				</svg>
			);
		default:
			return null;
	}
}

/**
 * A collapsible inspector-rack row: mono icon + LABEL + (collapsed) one-line
 * summary + chevron, body below when open. Collapse state lives in the store
 * (`openSections`) so re-analyzing never resets what the operator has open —
 * only an explicit toggle does. The body stays mounted and the rack interpolates
 * height (grid 0fr/1fr) so open/close is a motion, not a layout snap.
 * `headerActions` renders extra controls (e.g. a fullscreen trigger) between
 * the toggle and the chevron, visible only while open.
 */
export function Card({
	icon,
	label,
	sectionId,
	summary,
	headerActions,
	children,
	flush,
}: {
	icon: string;
	label: string;
	sectionId: SectionId;
	summary?: string;
	headerActions?: ReactNode;
	children: ReactNode;
	flush?: boolean;
}) {
	const { store } = useDesignPanel();
	const open = useStoreSelector(store, (s) => s.openSections[sectionId]);
	const toggle = () => store.dispatch({ type: "toggleSection", sectionId });

	return (
		<section className={`card${open ? "" : " card--collapsed"}`}>
			<div className="card-head">
				<button
					type="button"
					className="card-head-toggle"
					onClick={toggle}
					aria-expanded={open}
				>
					<span className="card-icon">
						<Glyph name={icon} />
					</span>
					<span className="card-label label">{label}</span>
					{summary ? (
						<span className="card-summary">{summary}</span>
					) : null}
				</button>
				{headerActions ? (
					<div className="card-head-actions">{headerActions}</div>
				) : null}
				<button
					type="button"
					className="card-chevron"
					onClick={toggle}
					aria-expanded={open}
					aria-label={open ? `Collapse ${label}` : `Expand ${label}`}
				>
					<Glyph name="chevron" />
				</button>
			</div>
			<div className="card-reveal">
				<div
					className="card-reveal-clip"
					aria-hidden={!open}
					{...(!open ? { inert: "" } : {})}
				>
					<div className={flush ? "card-body card-body--flush" : "card-body"}>
						{children}
					</div>
				</div>
			</div>
		</section>
	);
}
