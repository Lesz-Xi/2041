import { useEffect, useRef, useState } from "react";
import { postNative } from "../bridge/native.js";
import { Card, Glyph } from "./Card.js";
import { FullscreenOverlay } from "./FullscreenOverlay.js";

/**
 * Capture: a contact sheet, not a gallery. Thumbnails at strip scale, hairline
 * gaps, no shadow/hover-lift/rounded-card treatment — the captured page provides
 * the visual interest, our chrome stays paper-quiet around it. Aspect ratio is
 * preserved, never cropped to square.
 *
 * Click promotes a still to the same `FullscreenOverlay` Preview uses — one
 * pattern, reused. Left/Right (or the on-screen arrows) traverse the strip
 * without closing the overlay. A quiet per-item save button (native holds the
 * bytes; the bridge takes an index, not a data URI — see `saveCapturedSection`)
 * appears on each thumbnail and again in the fullscreen header for the section
 * currently in view.
 *
 * Always rendered as a rack row, even with zero sections (an HTML upload never
 * produces a scroll-through capture) — the row states plainly why it's empty
 * rather than vanishing. Same honesty rule the engine's Interactions block runs
 * on: "not observed," never a silent absence.
 */
export function SectionsCard({
	sections,
	captureId,
}: {
	sections: string[];
	captureId: string | null;
}) {
	const [openIndex, setOpenIndex] = useState<number | null>(null);
	const triggerRefs = useRef<(HTMLButtonElement | null)[]>([]);

	const summary =
		sections.length > 0
			? `${sections.length} section${sections.length === 1 ? "" : "s"} captured`
			: "not captured — HTML upload";

	const close = () => {
		const i = openIndex;
		setOpenIndex(null);
		if (i !== null) triggerRefs.current[i]?.focus();
	};
	const step = (delta: number) => {
		setOpenIndex((i) => {
			if (i === null) return i;
			const next = i + delta;
			return next >= 0 && next < sections.length ? next : i;
		});
	};
	const save = (index: number) => {
		if (!captureId) return;
		postNative({ action: "saveCapturedSection", captureId, index });
	};

	// Arrow-key traversal while the overlay is open — additive to the shared
	// overlay's own Esc handling, not a replacement for it.
	useEffect(() => {
		if (openIndex === null) return;
		const onKey = (e: KeyboardEvent) => {
			if (e.key === "ArrowRight") step(1);
			else if (e.key === "ArrowLeft") step(-1);
		};
		window.addEventListener("keydown", onKey);
		return () => window.removeEventListener("keydown", onKey);
		// eslint-disable-next-line react-hooks/exhaustive-deps
	}, [openIndex, sections.length]);

	return (
		<>
			<Card
				icon="film"
				label="Capture"
				sectionId="capture"
				summary={summary}
				flush={sections.length > 0}
			>
				{sections.length > 0 ? (
					<div className="strip">
						{sections.map((src, i) => (
							<div key={i} className="strip-item">
								<button
									type="button"
									className="strip-item-trigger"
									onClick={() => setOpenIndex(i)}
									aria-label={`Preview section ${i + 1} of ${sections.length}`}
									ref={(el) => {
										triggerRefs.current[i] = el;
									}}
								>
									<img
										className="strip-thumb"
										src={src}
										alt={`captured section ${i + 1}`}
										loading="lazy"
										draggable={false}
									/>
								</button>
								{captureId ? (
									<button
										type="button"
										className="strip-item-save"
										onClick={() => save(i)}
										aria-label={`Save section ${i + 1} to disk`}
										title="Save this still"
									>
										<Glyph name="download" />
									</button>
								) : null}
							</div>
						))}
					</div>
				) : (
					<p className="card-empty-note label">
						not captured — reference was an HTML upload, not a URL analyze
					</p>
				)}
			</Card>

			{openIndex !== null ? (
				<FullscreenOverlay
					ariaLabel={`Captured section ${openIndex + 1} of ${sections.length}, fullscreen`}
					onClose={close}
					viewportVariant="dark"
					headerLeft={
						<>
							<button
								type="button"
								className="fullscreen-overlay-nav fullscreen-overlay-nav--prev"
								onClick={() => step(-1)}
								disabled={openIndex === 0}
								aria-label="Previous section"
							>
								<Glyph name="chevron" />
							</button>
							<span className="preview-file label">
								Section {openIndex + 1} of {sections.length}
							</span>
							<button
								type="button"
								className="fullscreen-overlay-nav"
								onClick={() => step(1)}
								disabled={openIndex === sections.length - 1}
								aria-label="Next section"
							>
								<Glyph name="chevron" />
							</button>
							{captureId ? (
								<button
									type="button"
									className="card-icon-btn"
									onClick={() => save(openIndex)}
									aria-label="Save this section to disk"
									title="Save this still"
								>
									<Glyph name="download" />
								</button>
							) : null}
						</>
					}
				>
					<img
						className="strip-fullscreen-image"
						src={sections[openIndex]}
						alt={`captured section ${openIndex + 1}, fullscreen`}
						draggable={false}
					/>
				</FullscreenOverlay>
			) : null}
		</>
	);
}
