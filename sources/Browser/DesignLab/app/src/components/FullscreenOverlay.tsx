import { useEffect, useRef } from "react";
import { Glyph } from "./Card.js";

/**
 * Shared fullscreen dialog chrome — Preview and the Capture strip both promote
 * to this, not to two separate lightbox implementations. Owns only what's
 * generic: the overlay surface, Esc, and close-button focus management.
 * `headerLeft` carries whatever identifies the content (traffic-light dots +
 * filename for Preview; "Section N of M" for a still); `children` is the
 * content itself, styled per-consumer.
 *
 * Focus handling is deliberate: on close, whoever renders this must refocus
 * its own trigger element (see `PreviewCard`/`SectionsCard`) — the close
 * button is removed from the DOM while it holds focus, and without an
 * explicit refocus a keyboard user's tab position is lost to <body>.
 */
export function FullscreenOverlay({
	ariaLabel,
	headerLeft,
	onClose,
	children,
	viewportVariant,
}: {
	ariaLabel: string;
	headerLeft: React.ReactNode;
	onClose: () => void;
	children: React.ReactNode;
	/** "light" (default) matches web-page convention for Preview; "dark" letterboxes
	 * a captured still against ink instead of stark white. */
	viewportVariant?: "light" | "dark";
}) {
	const closeRef = useRef<HTMLButtonElement>(null);

	useEffect(() => {
		closeRef.current?.focus();
		const onKey = (e: KeyboardEvent) => {
			if (e.key === "Escape") onClose();
		};
		window.addEventListener("keydown", onKey);
		return () => window.removeEventListener("keydown", onKey);
	}, [onClose]);

	return (
		<div className="fullscreen-overlay" role="dialog" aria-modal="true" aria-label={ariaLabel}>
			<div className="fullscreen-overlay-chrome">
				{headerLeft}
				<button
					type="button"
					className="fullscreen-overlay-close"
					onClick={onClose}
					ref={closeRef}
					aria-label="Close"
					title="Close (Esc)"
				>
					<Glyph name="close" />
				</button>
			</div>
			<div
				className={`fullscreen-overlay-viewport${
					viewportVariant === "dark" ? " fullscreen-overlay-viewport--dark" : ""
				}`}
			>
				{children}
			</div>
		</div>
	);
}
