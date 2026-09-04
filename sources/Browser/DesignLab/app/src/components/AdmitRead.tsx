export type ReadPhase = "load" | "capture" | "extract";

const YIELDS = ["Palette", "Type", "Spacing", "Components"] as const;

export function phaseFor(
	analyzing: boolean,
	status?: string,
	detail?: string,
): ReadPhase | null {
	if (status === "extracting") return "extract";
	if (!analyzing) return null;
	if (detail && /capturing section/i.test(detail)) return "capture";
	return "load";
}

/**
 * The Read: idle yield words become the URL-analyze loader.
 * A hairline travels the row the way the inspector travels the page.
 */
export function AdmitRead({
	phase,
	detail,
}: {
	phase: ReadPhase;
	detail?: string;
}) {
	return (
		<div className={`admit-read admit-read--${phase}`}>
			<div className="admit-read-track" aria-hidden>
				{YIELDS.map((word) => (
					<span key={word} className="admit-read-word">
						{word}
					</span>
				))}
				<span className="admit-read-scan-rail">
					<span className="admit-read-scan" />
				</span>
			</div>
			<p className="admit-read-detail label" role="status">
				{detail || (phase === "extract" ? "extracting…" : "Reading the page…")}
			</p>
		</div>
	);
}
