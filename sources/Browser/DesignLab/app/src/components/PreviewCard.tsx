import { RECONSTRUCTION_LABEL } from "@design-core";
import { useEffect, useRef, useState } from "react";
import { Card, Glyph } from "./Card.js";
import { FullscreenOverlay } from "./FullscreenOverlay.js";

/**
 * HTML Preview: leads with the captured stills, stacked in capture order —
 * observed, JS-executed, faithful — and demotes the live `srcdoc`
 * reconstruction to a second, clearly labeled tab, one toggle away.
 *
 * Why stills lead: `sandbox=""` means no scripts run in the reconstruction,
 * ever — deliberate, not a gap to close (Note-for-Fable's traps §3). Most
 * sources tolerate that fine; some don't — JS-managed overlay/animation state
 * can resolve to a resting value that never matched what the page actually
 * looked like (Audit/Coms 01). Stills capture with JS running, which is
 * usually the more faithful artifact — except when the snapshot lands before
 * the page settles (isidor.ai captured 3 of 10 stills as a loading screen,
 * D-3/32); the readiness gate addresses that and is unverified (D-3/35).
 *
 * Why *all* of them, not the first: showing only `sections[0]` (this file's
 * behavior through D-3/31) answered "what does the hero look like," never
 * "what does this page look like" — the question Chief kept asking across
 * three rounds while every fix improved the single still's delivery instead
 * of showing the rest (D-3/36, `work-backward`). The capture already has the
 * whole page, one section per viewport height, sequential; this stacks them
 * in the same scroller the crop fix built, inline and fullscreen alike.
 *
 * The one known gap: native indexes sections by requested scroll offset, not
 * the browser's actual (clamped) position, so the final section can overlap
 * its predecessor by a band (D-3/28 §3). Shipped labeled, not fixed — ten
 * sections with a duplicate band at the bottom beats one section, and hiding
 * the seam would just be a quieter version of the thing this product refuses
 * to do.
 *
 * A URL capture has both stills and reconstruction; an HTML upload has only
 * the reconstruction (no scroll-through pass ran), so the tab toggle appears
 * only when there's an actual choice — no chrome for a decision that doesn't
 * exist.
 *
 * Fullscreen respects whichever tab is active: the same stack if stills are
 * showing, the iframe if reconstruction is. `sandbox=""` is identical inline
 * and fullscreen — the overlay never loosens origin safety.
 */
export function PreviewCard({
	html,
	name,
	sections,
	captureId,
}: {
	html: string | null;
	name: string | null;
	sections: string[];
	captureId: string | null;
}) {
	const hasStill = sections.length > 0;
	const [view, setView] = useState<"captured" | "reconstruction">(
		hasStill ? "captured" : "reconstruction",
	);
	// `useState` seeds once, at mount — but stills land AFTER the card mounts
	// (sections arrive between import and extraction), and a new capture must
	// not inherit the previous one's tab. Re-derive the leading tab whenever the
	// capture changes or stills first appear: when stills exist, captured leads.
	useEffect(() => {
		setView(hasStill ? "captured" : "reconstruction");
	}, [captureId, hasStill]);
	const [fullscreen, setFullscreen] = useState(false);
	const summary = html ? (name ? `${name}.html` : "source.html") : "no reference loaded";
	// Restoring focus here (not via a body-refocus fallback) is what keeps a
	// keyboard user's place: on close, the DOM removes the fullscreen close
	// button while it's focused, and the browser default is to drop focus to
	// <body> — losing tab position entirely rather than resuming at the trigger.
	const expandBtnRef = useRef<HTMLButtonElement>(null);
	const closeFullscreen = () => {
		setFullscreen(false);
		expandBtnRef.current?.focus();
	};

	const showingStill = view === "captured" && hasStill;

	return (
		<>
			<Card
				icon="browser"
				label="HTML Preview"
				sectionId="preview"
				summary={summary}
				flush
				headerActions={
					html ? (
						<button
							type="button"
							className="card-icon-btn"
							onClick={() => setFullscreen(true)}
							aria-label="View preview fullscreen"
							title="Fullscreen"
							ref={expandBtnRef}
						>
							<Glyph name="expand" />
						</button>
					) : null
				}
			>
				<div className="preview">
					{hasStill ? (
						<div className="preview-tabs" role="tablist" aria-label="Preview source">
							<button
								type="button"
								role="tab"
								aria-selected={view === "captured"}
								className={`preview-tab${view === "captured" ? " preview-tab--active" : ""}`}
								onClick={() => setView("captured")}
							>
								Captured
							</button>
							<button
								type="button"
								role="tab"
								aria-selected={view === "reconstruction"}
								className={`preview-tab${view === "reconstruction" ? " preview-tab--active" : ""}`}
								onClick={() => setView("reconstruction")}
							>
								Reconstruction
							</button>
						</div>
					) : null}
					<div className="preview-chrome">
						<span className="preview-dot" style={{ background: "#e0655a" }} />
						<span className="preview-dot" style={{ background: "#e3b64f" }} />
						<span className="preview-dot" style={{ background: "#63c163" }} />
						<span className="preview-file label">
							{name ? `${name}.html` : "source.html"}
						</span>
					</div>
					{!showingStill && html ? (
						<p className="preview-note label">{RECONSTRUCTION_LABEL}</p>
					) : null}
					<div className="preview-viewport">
						{showingStill ? (
							<>
								{sections.map((src, i) => (
									<img
										key={i}
										className="preview-still"
										src={src}
										alt={`captured section ${i + 1} of ${sections.length}`}
										draggable={false}
									/>
								))}
								{sections.length > 1 ? (
									<p className="preview-seam-note label">
										last section may overlap the one above — capture offset not corrected yet
									</p>
								) : null}
							</>
						) : html ? (
							// The srcdoc keeps the native-injected <base href>, so relative
							// asset URLs re-resolve against the capture origin — a deliberate
							// privacy tradeoff (the origin sees image/font fetches), KEPT
							// because stripping it renders most reconstructions broken, and
							// scripts stay blocked by sandbox="" either way.
							<iframe
								className="preview-frame"
								title="reconstructed source"
								sandbox=""
								srcDoc={html}
								tabIndex={-1}
							/>
						) : (
							<div className="preview-empty label">no reference loaded</div>
						)}
					</div>
				</div>
			</Card>
			{fullscreen && html ? (
				<FullscreenOverlay
					ariaLabel={
						showingStill
							? "Captured sections, fullscreen"
							: "HTML preview reconstruction, fullscreen"
					}
					onClose={closeFullscreen}
					viewportVariant={showingStill ? "dark" : "light"}
					headerLeft={
						<>
							<span className="preview-dot" style={{ background: "#e0655a" }} />
							<span className="preview-dot" style={{ background: "#e3b64f" }} />
							<span className="preview-dot" style={{ background: "#63c163" }} />
							<span className="preview-file label">
								{name ? `${name}.html` : "source.html"}
							</span>
							{!showingStill ? (
								<span className="preview-file label">{RECONSTRUCTION_LABEL}</span>
							) : null}
						</>
					}
				>
					{showingStill ? (
						<div className="preview-fullscreen-stack">
							{sections.map((src, i) => (
								<img
									key={i}
									className="preview-still"
									src={src}
									alt={`captured section ${i + 1} of ${sections.length}, fullscreen`}
									draggable={false}
								/>
							))}
							{sections.length > 1 ? (
								<p className="preview-seam-note label">
									last section may overlap the one above — capture offset not corrected yet
								</p>
							) : null}
						</div>
					) : (
						<iframe
							className="preview-fullscreen-frame"
							title="reconstructed source, fullscreen"
							sandbox=""
							srcDoc={html}
							tabIndex={-1}
						/>
					)}
				</FullscreenOverlay>
			) : null}
		</>
	);
}
