import { postNative } from "../bridge/native.js";
import { buildExportBundle } from "../bridge/packageBuilder.js";
import { useDesignPanel } from "../state/DesignPanelContext.js";
import { useStoreSelector } from "../state/useStoreSelector.js";
import { ColorsCard } from "./ColorsCard.js";
import { ComponentsCard } from "./ComponentsCard.js";
import { DesignMdView } from "./DesignMdView.js";
import { InputBar } from "./InputBar.js";
import { InteractionsCard } from "./InteractionsCard.js";
import { PanelStatusBar } from "./PanelStatusBar.js";
import { PreviewCard } from "./PreviewCard.js";
import { SectionsCard } from "./SectionsCard.js";
import { SpacingCard } from "./SpacingCard.js";
import { TrustCard } from "./TrustCard.js";
import { TypographyCard } from "./TypographyCard.js";

export function InspectorApp() {
	const { store } = useDesignPanel();
	const captured = useStoreSelector(store, (s) => s.captured);
	const analyzing = useStoreSelector(store, (s) => s.analyzing);
	const system = useStoreSelector(store, (s) => s.system);
	const importHtml = useStoreSelector(store, (s) => s.importHtml);
	const sections = useStoreSelector(store, (s) => s.capturedSections);
	const sourceName = useStoreSelector(store, (s) => s.sourceName);
	const sourceKind = useStoreSelector(store, (s) => s.sourceKind);
	const captureId = useStoreSelector(store, (s) => s.captureId);
	const lastExtraction = useStoreSelector(store, (s) => s.lastExtraction);
	const status = useStoreSelector(store, (s) => s.status);

	const reveal = () => {
		if (status?.status === "exported" && status.detail) {
			postNative({ action: "revealPath", path: status.detail });
		}
	};

	// `computeTrustReport` never derives this itself — callers resolve it, from
	// `sourceKind` (Coms D-3/05 §1), never from `importHtml` presence, which a
	// URL capture also sets (that inference is the defect §1 fixed).
	const trustSections = sourceKind === "url" ? sections.length : null;

	// Optimistic: flip the input into its analyzing state immediately, before the
	// first native "analyzing" status lands (native then owns the lifecycle).
	const analyzeUrl = (url: string) => {
		store.dispatch({ type: "setAnalyzing", analyzing: true });
		postNative({ action: "requestAnalyzeUrl", url });
	};

	// Optimistic here too: native's own "canceled" status confirms the teardown
	// once it lands, but the wait shouldn't outlive the click that ended it.
	const cancelAnalyze = () => {
		store.dispatch({ type: "setAnalyzing", analyzing: false });
		postNative({ action: "cancelAnalyze" });
	};

	// Reset drops the loaded reference entirely (store "reset" restores the
	// pre-import defaults). If a run is in flight, cancel it natively first so
	// its late import/extraction events can't repopulate the panel we just
	// cleared. Native's retained capture needs no message: the next import
	// replaces it, and export is unreachable with captureId null.
	const resetReference = () => {
		if (store.getSnapshot().analyzing) postNative({ action: "cancelAnalyze" });
		store.dispatch({ type: "reset" });
	};

	const download = () => {
		const md = store.getSnapshot().designMd;
		if (!md) return;
		postNative({
			action: "downloadDesignMd",
			name: `${system.meta.name || "design"}`,
			markdown: md,
		});
	};
	const exportPkg = () => {
		const bundle = buildExportBundle(store.getSnapshot());
		if (!bundle) return;
		postNative({ action: "exportBundle", bundle });
	};

	return (
		<div className="panel">
			<PanelStatusBar />

			<div className="scroll">
				<InputBar
					analyzing={analyzing}
					canReset={captured || analyzing}
					onAnalyze={analyzeUrl}
					onCancel={cancelAnalyze}
					onReset={resetReference}
					statusDetail={status?.status === "analyzing" ? status.detail : undefined}
				/>

				{captured ? (
					<div className="cards">
						<TrustCard
							system={system}
							extraction={lastExtraction}
							sections={trustSections}
						/>
						<ColorsCard system={system} />
						<TypographyCard system={system} />
						<SpacingCard system={system} />
						<ComponentsCard system={system} />
						<InteractionsCard system={system} />
						<SectionsCard sections={sections} captureId={captureId} />
						<PreviewCard html={importHtml} name={sourceName} sections={sections} />
						<DesignMdView system={system} />
					</div>
				) : (
					<div className="empty">
						<p className="empty-lead">
							Capture a design system you admire.
						</p>
						<p className="empty-sub">
							Import an HTML reference and Aurelian extracts its palette,
							type, spacing, and components as observed evidence — then hands
							you a downloadable DESIGN.md.
						</p>
					</div>
				)}
			</div>

			<footer className="footer">
				<span className="footer-status label" title={status?.detail ?? ""}>
					{status?.status === "exported" && status.detail ? (
						// "Reveal in Finder" already implies success — repeating
						// "exported" ahead of it just eats the narrow sidecar's
						// room and pushes the actionable word toward the ellipsis.
						<button type="button" className="footer-reveal" onClick={reveal}>
							Reveal in Finder
						</button>
					) : (
						(status?.status ?? "")
					)}
				</span>
				<div className="footer-actions">
					<button
						type="button"
						className="btn-ghost"
						onClick={exportPkg}
						disabled={!captured}
					>
						Export
					</button>
					<button
						type="button"
						className="btn-primary"
						onClick={download}
						disabled={!captured}
					>
						Download DESIGN.md
					</button>
				</div>
			</footer>
		</div>
	);
}
