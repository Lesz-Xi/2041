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
	withProse,
} from "@design-core";
import {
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

function applyNativeEvent(store: DesignStore, event: NativeEvent): void {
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
			const { result } = event.payload;
			const system = withProse(
				classifyDesignSystem(result, {
					name:
						store.getSnapshot().sourceName ??
						result.title ??
						"Captured system",
				}),
			);
			const extraction: ExtractionMeta = {
				extractedAt: result.extractedAt ?? 0,
				observedEvidenceRows: Array.isArray(result.evidence)
					? result.evidence.length
					: 0,
				regions: Array.isArray(result.regions) ? result.regions : [],
				components: Array.isArray(result.components) ? result.components : [],
				...(result.viewport ? { viewport: result.viewport } : {}),
				...(result.overlays ? { overlays: result.overlays } : {}),
			};
			// The DOWNLOADED DESIGN.md must carry the same receipts the bundle's copy does.
			// `designSystemToMarkdown`'s trust argument is optional, so omitting it compiled
			// happily and silently produced the product's primary artifact with no Capture
			// Coverage section — the artifact that travels furthest having the least
			// provenance, which inverts the whole blast-radius argument (Coms D-3/11).
			//
			// `import` and `sections` both land before `extraction`, so the snapshot can
			// resolve the section fact now. Resolved from `sourceKind`, never from
			// `importHtml` presence — a URL capture sets that too (D-3/05 §1).
			const snapshot = store.getSnapshot();
			const trust = computeTrustReport(
				system,
				extraction,
				snapshot.sourceKind === "url" ? snapshot.capturedSections.length : null,
			);
			// Computed once, here, because nothing feeding it changes after capture. If a
			// "recompute on X" path is ever added, it must re-resolve `trust` too — the
			// markdown and the receipt have to move together.
			const designMd = designSystemToMarkdown(system, trust);
			store.dispatch({ type: "captured", system, designMd, extraction });
			break;
		}

		case "sections":
			store.dispatch({
				type: "setSections",
				sections: event.payload.sections,
			});
			break;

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
