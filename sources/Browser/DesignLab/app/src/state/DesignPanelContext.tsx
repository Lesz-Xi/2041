import {
	createContext,
	type ReactNode,
	useContext,
	useEffect,
	useMemo,
} from "react";
import {
	classifyDesignSystem,
	computeTrustReport,
	designSystemToMarkdown,
	resolveSectionCount,
	type ScreenshotEvidenceLike,
	withProse,
} from "@design-core";
import {
	type DesignEvidenceV1,
	type NativeEvent,
	type NativePackageRow,
	type NativeThemePayload,
	postNative,
	setNativeSink,
} from "../bridge/native.js";
import {
	createDesignStore,
	type DesignStore,
	type ExtractionMeta,
	type PackageHistoryRow,
} from "./store.js";

interface DesignPanelContextValue {
	store: DesignStore;
}

const DesignPanelContext = createContext<DesignPanelContextValue | null>(null);

/** Apply theme CSS custom properties imperatively — no React render. */
function applyTheme(payload: NativeThemePayload): void {
	const root = document.documentElement;
	root.dataset.theme = payload.mode;
	const v = payload.vars;
	root.style.setProperty("--ink", v.ink);
	root.style.setProperty("--paper", v.paper);
	root.style.setProperty("--hairline", v.hairline);
	root.style.setProperty("--hairline-strong", v.hairlineStrong);
	root.style.setProperty("--accent", v.accent);
	root.style.setProperty("--text", v.text);
	root.style.setProperty("--text-dim", v.textDim);
	root.style.setProperty("--field", v.field);
}

function historyRow(row: NativePackageRow): PackageHistoryRow {
	return {
		name: row.name,
		meta: row.meta,
		path: row.path,
		modifiedAtMs: row.modifiedAt,
	};
}

/**
 * captureId correlation: events that belong to a specific capture (sections,
 * extraction, screenshot evidence) are dropped when their captureId is not the
 * state's current one — a superseded capture's late events must not repopulate
 * the panel that replaced it.
 */
function captureMatches(store: DesignStore, captureId: unknown): boolean {
	if (typeof captureId !== "string" || captureId.length === 0) return false;
	return store.getSnapshot().captureId === captureId;
}

/** Classify + receipts for one evidence payload (extraction or screenshot re-run). */
function buildCaptureArtifacts(
	store: DesignStore,
	evidence: DesignEvidenceV1,
	extraction: ExtractionMeta,
	screenshot?: ScreenshotEvidenceLike,
): { system: ReturnType<typeof withProse>; designMd: string } {
	const snapshot = store.getSnapshot();
	const system = withProse(
		classifyDesignSystem(
			evidence,
			{ name: snapshot.sourceName ?? evidence.title ?? "Captured system" },
			screenshot,
		),
	);
	// The DOWNLOADED DESIGN.md must carry the same receipts the bundle's copy does.
	// `designSystemToMarkdown`'s trust argument is optional, so omitting it compiled
	// happily and silently produced the product's primary artifact with no Capture
	// Coverage section — the artifact that travels furthest having the least
	// provenance, which inverts the whole blast-radius argument (Coms D-3/11).
	//
	// `import` and `sections` both land before `extraction`, so the snapshot can
	// resolve the section fact now — via `resolveSectionCount`, the one resolver
	// (D-3/05 §1), never from `importHtml` presence, which a URL capture sets too.
	//
	// Computed once, here, because nothing feeding it changes after capture. If a
	// "recompute on X" path is ever added, it must re-resolve `trust` too — the
	// markdown and the receipt have to move together.
	const trust = computeTrustReport(
		system,
		extraction,
		resolveSectionCount(snapshot.sourceKind, snapshot.capturedSections),
	);
	return { system, designMd: designSystemToMarkdown(system, trust) };
}

export function applyNativeEvent(store: DesignStore, event: NativeEvent): void {
	// The payloads are untrusted (parsed page data over the bridge). A malformed
	// event must never wedge the panel — on failure surface an error status and
	// release the analyzing flag so the InputBar can't stick in "Cancel".
	try {
		switch (event.kind) {
			case "theme":
				applyTheme(event.payload);
				store.dispatch({ type: "setTheme", payload: event.payload });
				break;

			case "import":
				store.dispatch({
					type: "beginImport",
					name: event.payload.name.replace(/\.html?$/i, "") || event.payload.name,
					importHtml: event.payload.html,
					sourceKind: event.payload.sourceKind,
					captureId: event.payload.captureId,
				});
				break;

			case "extraction": {
				if (!captureMatches(store, event.payload.captureId)) {
					console.debug(
						"[design-lab] dropping extraction for superseded capture",
						event.payload.captureId,
					);
					break;
				}
				const evidence = event.payload.evidence;
				const extraction: ExtractionMeta = {
					extractedAt:
						typeof evidence.extractedAt === "number" ? evidence.extractedAt : 0,
					observedEvidenceRows: Array.isArray(evidence.evidence)
						? evidence.evidence.length
						: 0,
					regions: Array.isArray(evidence.regions) ? evidence.regions : [],
					components: Array.isArray(evidence.components)
						? evidence.components
						: [],
					captureId: event.payload.captureId,
					...(evidence.viewport ? { viewport: evidence.viewport } : {}),
					...(evidence.overlays ? { overlays: evidence.overlays } : {}),
					...(evidence.coverage ? { coverage: evidence.coverage } : {}),
				};
				const { system, designMd } = buildCaptureArtifacts(
					store,
					evidence,
					extraction,
				);
				store.dispatch({ type: "captured", system, designMd, extraction, evidence });
				break;
			}

			case "sections":
				if (!captureMatches(store, event.payload.captureId)) {
					console.debug(
						"[design-lab] dropping sections for superseded capture",
						event.payload.captureId,
					);
					break;
				}
				store.dispatch({
					type: "setSections",
					sections: Array.isArray(event.payload.sections)
						? event.payload.sections.filter(
								(s): s is string => typeof s === "string",
							)
						: [],
				});
				break;

			case "screenshotEvidence": {
				if (!captureMatches(store, event.payload.captureId)) {
					console.debug(
						"[design-lab] dropping screenshot evidence for superseded capture",
						event.payload.captureId,
					);
					break;
				}
				const snapshot = store.getSnapshot();
				const evidence = snapshot.lastEvidence;
				let merged = false;
				if (evidence && snapshot.lastExtraction) {
					// Re-run the classifier with the screenshot blend; the thinness gates
					// inside the classifier decide whether anything changes. When the DOM
					// evidence was rich the system comes back identical and we only record
					// availability (TrustCard notes it; classification untouched).
					const { system, designMd } = buildCaptureArtifacts(
						store,
						evidence,
						snapshot.lastExtraction,
						event.payload,
					);
					merged =
						JSON.stringify(system.colors) !==
							JSON.stringify(snapshot.system.colors) ||
						JSON.stringify(system.typography) !==
							JSON.stringify(snapshot.system.typography);
					if (merged) {
						store.dispatch({
							type: "captured",
							system,
							designMd,
							extraction: snapshot.lastExtraction,
							evidence,
						});
					}
				}
				store.dispatch({
					type: "setScreenshotEvidence",
					evidence: event.payload,
					merged,
				});
				break;
			}

			case "status":
				store.dispatch({ type: "setStatus", status: event.payload });
				// URL-analyze lifecycle: native drives the flag via status transitions.
				if (event.payload.status === "analyzing") {
					store.dispatch({ type: "setAnalyzing", analyzing: true });
				} else if (
					event.payload.status === "error" ||
					event.payload.status === "canceled"
				) {
					store.dispatch({ type: "setAnalyzing", analyzing: false });
				}
				if (
					event.payload.status === "saved" ||
					event.payload.status === "exported"
				) {
					postNative({ action: "loadPackages" });
				}
				break;

			case "packages":
				store.dispatch({
					type: "setHistory",
					rows: event.payload.packages.map(historyRow),
					modelsPath: event.payload.modelsPath,
				});
				break;
		}
	} catch (err) {
		console.error(`[design-lab] failed to apply ${event.kind} event`, err);
		store.dispatch({
			type: "setStatus",
			status: {
				status: "error",
				detail: `panel failed to process ${event.kind} evidence`,
			},
		});
		store.dispatch({ type: "setAnalyzing", analyzing: false });
	}
}

export function DesignPanelProvider({ children }: { children: ReactNode }) {
	const value = useMemo<DesignPanelContextValue>(
		() => ({ store: createDesignStore() }),
		[],
	);

	useEffect(() => {
		const detach = setNativeSink((event) =>
			applyNativeEvent(value.store, event),
		);
		postNative({ action: "loadPackages" });
		return detach;
	}, [value]);

	return (
		<DesignPanelContext.Provider value={value}>
			{children}
		</DesignPanelContext.Provider>
	);
}

export function useDesignPanel(): DesignPanelContextValue {
	const ctx = useContext(DesignPanelContext);
	if (!ctx) {
		throw new Error("useDesignPanel must be used within DesignPanelProvider");
	}
	return ctx;
}
