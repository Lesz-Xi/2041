import { useDesignPanel } from "../state/DesignPanelContext.js";
import { useStoreSelector } from "../state/useStoreSelector.js";

type Chip = "error" | "analyzing" | "extracting" | "captured" | "capturing" | "ready";

const CHIP_TEXT: Record<Chip, string> = {
	error: "error",
	analyzing: "analyzing…",
	extracting: "extracting…",
	captured: "captured",
	capturing: "capturing…",
	ready: "ready",
};

function chipFor(
	captured: boolean,
	status: string | null,
	analyzing: boolean,
	captureId: string | null,
): Chip {
	if (status === "error") return "error";
	if (analyzing || status === "analyzing") return "analyzing";
	if (status === "extracting") return "extracting";
	if (captured) return "captured";
	// Import landed but extraction hasn't yet — the in-between state beginImport
	// guarantees (prior capture cleared, nothing classified yet).
	if (captureId) return "capturing";
	return "ready";
}

/** Brand + capture-status chip. Reads only tiny slices, so it stays quiet. */
export function PanelStatusBar() {
	const { store } = useDesignPanel();
	const captured = useStoreSelector(store, (s) => s.captured);
	const status = useStoreSelector(store, (s) => s.status?.status ?? null);
	const analyzing = useStoreSelector(store, (s) => s.analyzing);
	const captureId = useStoreSelector(store, (s) => s.captureId);
	const chip = chipFor(captured, status, analyzing, captureId);

	return (
		<div className="statusbar">
			<span className="brand">
				Design <span className="brand-sep">/</span>
				<span className="brand-sub label"> system inspector</span>
			</span>
			<span className={`chip chip--${chip}`}>{CHIP_TEXT[chip]}</span>
		</div>
	);
}
