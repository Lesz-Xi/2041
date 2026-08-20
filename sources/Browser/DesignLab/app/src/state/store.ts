import { type DesignSystem, EMPTY_SYSTEM } from "@design-core";
import type {
	DesignEvidenceV1,
	EvidenceCoverage,
	NativeScreenshotEvidencePayload,
	NativeThemePayload,
} from "../bridge/native.js";

/**
 * Tier A — committed application state as a tiny vanilla observable store, read
 * through selector subscriptions (`useStoreSelector`) so a component re-renders
 * only when its slice changes. There is no high-frequency input anymore (posture /
 * intensity are gone), so there is no Tier-B live channel; theme CSS vars are
 * applied imperatively to :root in the provider, outside React.
 */

export interface ExtractionMeta {
	extractedAt: number;
	observedEvidenceRows: number;
	regions: unknown[];
	components: unknown[];
	viewport?: Record<string, number>;
	overlays?: { dismissed: boolean; vendors: string[] } | null;
	/**
	 * The capture this extraction belongs to. Export is gated on it matching the
	 * state's current `captureId`, so a superseded capture's extraction can never
	 * ship against a newer one.
	 */
	captureId?: string;
	/** Structural extraction coverage (absent on older/mock evidence). */
	coverage?: EvidenceCoverage | null;
}

export interface NativeStatus {
	status: string;
	detail: string;
}

export interface PackageHistoryRow {
	name: string;
	meta: string;
	path: string;
	modifiedAtMs: number;
}

/** The rack sections that own their own collapse state (shell-owned, UI-only). */
export type SectionId =
	| "trust"
	| "colors"
	| "typography"
	| "spacing"
	| "components"
	| "interactions"
	| "capture"
	| "preview"
	| "designMd";

export interface DesignState {
	/** The captured system (EMPTY_SYSTEM until the first extraction lands). */
	system: DesignSystem;
	/** True once a real reference has been captured. */
	captured: boolean;
	/** Inlined HTML of the reference, for the Preview card (in memory only). */
	importHtml: string | null;
	/** Scroll-through section screenshots (PNG data URIs) from URL analyze; empty for HTML upload. */
	capturedSections: string[];
	sourceName: string | null;
	/**
	 * Which path produced the current reference. Stated by native at import
	 * delivery (see `NativeImportPayload.sourceKind`), never inferred from
	 * `importHtml` presence — a URL capture also delivers an import event (that's
	 * how Preview populates), so presence alone can't distinguish the two paths.
	 * `null` before the first import. See Coms D-3/05 §1.
	 */
	sourceKind: "upload" | "url" | null;
	/**
	 * Identity of the capture native is retaining (stills + source HTML past
	 * teardown). Carried on export so native can refuse to ship a superseded
	 * capture's stills against this system's tokens. `null` before the first
	 * import. See `NativeImportPayload.captureId`, Coms D-3/04 §2.
	 */
	captureId: string | null;
	/** Generated DESIGN.md markdown for the current system. */
	designMd: string;
	/**
	 * Raw evidence of the current extraction, retained so a late screenshot-
	 * evidence event can re-run the classifier against it (screenshots always
	 * arrive AFTER extraction). Cleared on the next import.
	 */
	lastEvidence: DesignEvidenceV1 | null;
	/**
	 * Screenshot-derived evidence for the current capture; `null` when native
	 * never sent it (the common case — it only ships when DOM evidence was thin).
	 */
	screenshotEvidence: NativeScreenshotEvidencePayload | null;
	/** True when the screenshot evidence actually changed the classification. */
	screenshotMerged: boolean;
	status: NativeStatus | null;
	history: PackageHistoryRow[];
	modelsPath: string | null;
	themeMode: "light" | "dark";
	lastExtraction: ExtractionMeta | null;
	/** Analyzing state for the URL mode (Phase 2). */
	analyzing: boolean;
	/**
	 * Rack collapse state per section. UI-only — no native round-trip. Deliberately
	 * untouched by "captured" so re-analyzing never resets the operator's rack.
	 */
	openSections: Record<SectionId, boolean>;
}

export type DesignAction =
	| {
			type: "beginImport";
			name: string;
			importHtml: string;
			sourceKind: "upload" | "url";
			captureId: string;
	  }
	| {
			type: "captured";
			system: DesignSystem;
			designMd: string;
			extraction: ExtractionMeta;
			evidence: DesignEvidenceV1;
	  }
	| { type: "setStatus"; status: NativeStatus }
	| { type: "setSections"; sections: string[] }
	| {
			type: "setScreenshotEvidence";
			evidence: NativeScreenshotEvidencePayload;
			merged: boolean;
	  }
	| { type: "setHistory"; rows: PackageHistoryRow[]; modelsPath: string }
	| { type: "setTheme"; payload: NativeThemePayload }
	| { type: "setAnalyzing"; analyzing: boolean }
	| { type: "toggleSection"; sectionId: SectionId }
	| { type: "reset" };

export interface DesignStore {
	getSnapshot(): DesignState;
	subscribe(listener: () => void): () => void;
	dispatch(action: DesignAction): void;
}

function reduce(state: DesignState, action: DesignAction): DesignState {
	switch (action.type) {
		case "beginImport":
			// A fresh reference: clear EVERYTHING derived from the prior capture —
			// system, markdown, sections, extraction, screenshot evidence. Until the
			// new extraction lands the panel shows a capturing state and export is
			// unreachable (`captured: false` disables it, and `buildExportBundle`
			// also refuses without an extraction matching the new captureId).
			return {
				...state,
				importHtml: action.importHtml,
				sourceName: action.name,
				sourceKind: action.sourceKind,
				captureId: action.captureId,
				system: EMPTY_SYSTEM,
				captured: false,
				designMd: "",
				capturedSections: [],
				lastExtraction: null,
				lastEvidence: null,
				screenshotEvidence: null,
				screenshotMerged: false,
			};
		case "setSections":
			return { ...state, capturedSections: action.sections };
		case "setScreenshotEvidence":
			return {
				...state,
				screenshotEvidence: action.evidence,
				screenshotMerged: action.merged,
			};
		case "captured":
			return {
				...state,
				system: action.system,
				designMd: action.designMd,
				captured: true,
				lastExtraction: action.extraction,
				lastEvidence: action.evidence,
				analyzing: false,
			};
		case "setStatus":
			return { ...state, status: action.status };
		case "setHistory":
			return { ...state, history: action.rows, modelsPath: action.modelsPath };
		case "setTheme":
			return { ...state, themeMode: action.payload.mode };
		case "setAnalyzing":
			return { ...state, analyzing: action.analyzing };
		case "toggleSection":
			return {
				...state,
				openSections: {
					...state.openSections,
					[action.sectionId]: !state.openSections[action.sectionId],
				},
			};
		case "reset":
			// Drop the loaded reference entirely, back to the pre-import default.
			// Deliberately preserved: `status` (native-owned — its last report is
			// still a true fact), `history`/`modelsPath` (native package data,
			// reference-independent), `themeMode`, and `openSections` (the rack
			// layout is the operator's, not the reference's — same argument as
			// "captured" not touching it). Export can't fire after this: with
			// `captured` false and `captureId` null, `buildExportBundle` returns
			// null, and native would refuse a stale captureId anyway.
			return {
				...state,
				system: EMPTY_SYSTEM,
				captured: false,
				importHtml: null,
				capturedSections: [],
				sourceName: null,
				sourceKind: null,
				captureId: null,
				designMd: "",
				lastExtraction: null,
				lastEvidence: null,
				screenshotEvidence: null,
				screenshotMerged: false,
				analyzing: false,
			};
	}
}

export function createDesignStore(initial?: Partial<DesignState>): DesignStore {
	let state: DesignState = {
		system: EMPTY_SYSTEM,
		captured: false,
		importHtml: null,
		capturedSections: [],
		sourceName: null,
		sourceKind: null,
		captureId: null,
		designMd: "",
		status: null,
		history: [],
		modelsPath: null,
		themeMode: "dark",
		lastExtraction: null,
		lastEvidence: null,
		screenshotEvidence: null,
		screenshotMerged: false,
		analyzing: false,
		// Colors + Preview stay the two-second pair (Coms D-2/02 §2): both need
		// their BODY open to answer their question — swatches to glance at, a
		// page to recognize. Trust is the opposite shape (Coms D-3/09, Fable's
		// argument, accepted): its collapsed summary line already IS the
		// two-second answer, one line, the whole receipt. Defaulting its body
		// open would spend real estate on a table nobody needs until a number
		// looks wrong. First position (coverage before content, applied to the
		// rack itself), default collapsed. Everything else opens on demand.
		openSections: {
			trust: false,
			colors: true,
			typography: false,
			spacing: false,
			components: false,
			interactions: false,
			capture: false,
			preview: true,
			designMd: false,
		},
		...initial,
	};

	const listeners = new Set<() => void>();

	return {
		getSnapshot: () => state,
		subscribe(listener) {
			listeners.add(listener);
			return () => listeners.delete(listener);
		},
		dispatch(action) {
			const next = reduce(state, action);
			if (next === state) return;
			state = next;
			for (const listener of listeners) listener();
		},
	};
}
