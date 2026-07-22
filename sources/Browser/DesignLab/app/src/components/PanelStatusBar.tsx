import { useDesignPanel } from "../state/DesignPanelContext.js";
import type { DesignState } from "../state/store.js";
import { useStoreSelector } from "../state/useStoreSelector.js";

const chipText = (s: DesignState): string => {
	if (s.status?.status === "extracting") return "extracting…";
	if (s.status?.status === "error") return "error";
	if (s.captured) return "captured";
	return "ready";
};

/** Brand + capture-status chip. Reads only tiny slices, so it stays quiet. */
export function PanelStatusBar() {
	const { store } = useDesignPanel();
	const captured = useStoreSelector(store, (s) => s.captured);
	const status = useStoreSelector(store, (s) => s.status?.status ?? null);
	const chip = chipText({ captured, status: status ? { status, detail: "" } : null } as DesignState);

	return (
		<div className="statusbar">
			<span className="brand">
				Design <span className="brand-sep">/</span>
				<span className="brand-sub label"> system inspector</span>
			</span>
			<span className={`chip chip--${chip.replace("…", "")}`}>{chip}</span>
		</div>
	);
}
