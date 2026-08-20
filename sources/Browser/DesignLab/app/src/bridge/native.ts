/**
 * Typed contract for the `aurelianDesignLab` WKWebView bridge
 * (native side: iTermRootTerminalView.m — dispatch ~:3561, payloads ~:3227–3448).
 *
 * CRITICAL ORDERING: native fires `window.fn && window.fn(json)` — a missing
 * global is a SILENT drop. `installNativeReceivers()` runs as a module
 * side-effect (imported first in main.tsx), so the globals exist as soon as the
 * bundle evaluates. Events arriving before the app subscribes are buffered and
 * replayed when `setNativeSink` is called.
 */

export interface NativeImportPayload {
	name: string;
	/** Fully asset-inlined HTML. Kept in memory only; never rendered directly. */
	html: string;
	sourcePath: string;
	assetRoot: string;
	/**
	 * Which path produced this reference. Stated by native rather than inferred from
	 * `sourcePath`, because native is the side that knows — and because `importHtml` is
	 * NOT an upload discriminator: a URL capture also delivers an `import` event (that is
	 * how Preview populates). Inferring from presence collapsed the three-way section
	 * fact on the ran-and-found-none edge.
	 */
	sourceKind: "upload" | "url";
	/**
	 * Identity of the capture native is retaining (stills + source HTML). Carried back on
	 * export so a superseded capture can never be shipped with a newer system's tokens.
	 */
	captureId: string;
}

export type NativeStatusValue =
	| "error"
	| "canceled"
	| "analyzing"
	| "extracting"
	| "extracted"
	| "saved"
	| "exported";

export interface NativeStatusPayload {
	status: NativeStatusValue;
	detail: string;
}

/** One ranked token from `aurelian.design-evidence.v1` (rank-keyed objects). */
export interface EvidenceColorToken {
	value: string; // computed-style color: "rgb(…)" / "rgba(…)"
	count: number;
	provenance: string;
}

export interface EvidenceTypographyToken {
	fontFamily: string;
	fontSize: string;
	fontWeight: string;
	lineHeight: string;
	letterSpacing: string;
	count: number;
	provenance: string;
}

export interface EvidenceValueToken {
	value: string;
	count: number;
	provenance: string;
}

/** One declared state change on a real element, diffed against its resting style. */
export interface EvidenceInteraction {
	selector: string;
	role: string;
	tag: string;
	text: string;
	state: "hover" | "focus" | "focus-visible" | "active" | string;
	changes: Array<{ property: string; from: string; to: string }>;
	transition: string;
	provenance: string;
}

/** What the interaction pass could and could not read — the honesty ledger. */
export interface EvidenceInteractionCoverage {
	sheetsRead: number;
	/** Cross-origin stylesheets are unreadable by design; > 0 means partial coverage. */
	sheetsBlocked: number;
	rulesFound: number;
	targetsMatched: number;
}

/**
 * What the extraction pass could and could not see, structurally — distinct from
 * `EvidenceInteractionCoverage` (which scopes the interaction stylesheet pass).
 * Always present from the current extraction script; older/mock evidence may
 * lack it, so every consumer must tolerate absence.
 */
export interface EvidenceCoverage {
	elementsScanned: number;
	shadowRoots: number;
	iframesSameOrigin: number;
	iframesCrossOrigin: number;
	canvasElements: number;
	webglCanvases: number;
	sheetsRead: number;
	sheetsBlocked: number;
	adoptedSheetsRead: number;
	extractionPasses: number;
}

/** One mined CSS custom property (`--name`: computed value). */
export interface EvidenceCssVariable {
	name: string;
	value: string;
}

export interface DesignEvidenceV1 {
	schemaVersion: string; // "aurelian.design-evidence.v1"
	extractedAt: number; // unix seconds
	url: string;
	title: string;
	viewport?: Record<string, number>;
	document?: Record<string, number>;
	evidence?: unknown[];
	layerNodes?: unknown[];
	tokens?: {
		colors?: Record<string, EvidenceColorToken>;
		typography?: Record<string, EvidenceTypographyToken>;
		spacing?: Record<string, EvidenceValueToken>;
		radius?: Record<string, EvidenceValueToken>;
		effects?: Record<string, EvidenceValueToken>;
	};
	regions?: unknown[];
	components?: unknown[];
	interactions?: EvidenceInteraction[];
	interactionCoverage?: EvidenceInteractionCoverage;
	/** Structural coverage of the extraction pass itself (absent on older captures). */
	coverage?: EvidenceCoverage;
	/** Mined CSS custom properties (absent on older captures). */
	cssVariables?: EvidenceCssVariable[];
	overlays?: {
		dismissed: boolean;
		vendors: string[];
	};
}

export interface NativeExtractionPayload {
	captureId: string;
	evidence: DesignEvidenceV1;
}

/** Scroll-through section screenshots (PNG data URIs) from a URL analyze pass. */
export interface NativeSectionsPayload {
	captureId: string;
	sections: string[];
}

/**
 * Screenshot-derived evidence, sent AFTER extraction and only when the DOM
 * evidence was thin: palette clustered from the stills, text runs measured in
 * pixels. May never arrive for a capture — the panel must work without it.
 */
export interface NativeScreenshotEvidencePayload {
	captureId: string;
	palette: Array<{ hex: string; coverage: number }>;
	text: Array<{ content: string; pixelHeight: number }>;
}

export interface NativePackageRow {
	name: string;
	ver: string;
	meta: string;
	path: string;
	modifiedAt: number; // unix MILLISECONDS
	package: Record<string, unknown>;
	/** May embed multi-MB inlined HTML — never render, parse lazily. */
	sourceHtml?: string;
}

export interface NativePackagesPayload {
	packages: NativePackageRow[];
	modelsPath: string;
}

/** Aurelian chrome theme, pushed by native on load and on appearance change. */
export interface NativeThemePayload {
	mode: "light" | "dark";
	vars: {
		ink: string; // panel background
		paper: string; // raised surface (statusbar/footer/cards)
		hairline: string; // divider lines
		hairlineStrong: string;
		accent: string; // Aurelian chrome accent
		text: string;
		textDim: string;
		field: string; // inset field background (textarea/editor)
	};
}

export type NativeEvent =
	| { kind: "import"; payload: NativeImportPayload }
	| { kind: "status"; payload: NativeStatusPayload }
	| { kind: "packages"; payload: NativePackagesPayload }
	| { kind: "extraction"; payload: NativeExtractionPayload }
	| { kind: "sections"; payload: NativeSectionsPayload }
	| { kind: "screenshotEvidence"; payload: NativeScreenshotEvidencePayload }
	| { kind: "theme"; payload: NativeThemePayload };

/**
 * One export bundle. Text artifacts only — native supplies the stills and source HTML
 * from the capture it retained, because native produced them and the web's copy would be
 * a re-encoding round-trip of native's original.
 */
export interface ExportBundle {
	schemaVersion: "aurelian.design-bundle.v1";
	captureId: string;
	/** e.g. "letta.com--2026-07-21-1642" — carries source and moment. */
	folderName: string;
	/** filename → contents. All text; native formats nothing. */
	documents: Record<string, string>;
	/** What the web believes native holds. Mismatch → refuse, never a partial export. */
	expects: { sections: number; sourceHtml: boolean };
}

export type OutboundMessage =
	| { action: "requestImport" }
	| { action: "requestAnalyzeUrl"; url: string }
	| { action: "cancelAnalyze" }
	| { action: "loadPackages" }
	| { action: "savePackage"; package: Record<string, unknown> }
	| { action: "exportBundle"; bundle: ExportBundle }
	| { action: "saveArtifact"; fileName: string; text: string }
	| { action: "saveCapturedSection"; captureId: string; index: number }
	| { action: "revealPath"; path: string }
	| { action: "downloadDesignMd"; name: string; markdown: string };

interface WebKitHost {
	webkit?: {
		messageHandlers?: {
			aurelianDesignLab?: { postMessage(body: unknown): void };
		};
	};
}

export function isNativeHost(): boolean {
	return Boolean(
		(window as unknown as WebKitHost).webkit?.messageHandlers?.aurelianDesignLab,
	);
}

/** NSJSONSerialization rejects NaN/Infinity/undefined — sanitize via JSON round-trip. */
export function postNative(msg: OutboundMessage): void {
	const handler = (window as unknown as WebKitHost).webkit?.messageHandlers
		?.aurelianDesignLab;
	if (!handler) return;
	handler.postMessage(JSON.parse(JSON.stringify(msg)));
}

type NativeSink = (event: NativeEvent) => void;

let sink: NativeSink | null = null;
const buffer: NativeEvent[] = [];

const deliver = (event: NativeEvent): void => {
	if (sink) {
		sink(event);
	} else {
		buffer.push(event);
	}
};

/** Attach the app's handler; replays anything buffered before mount. */
export function setNativeSink(next: NativeSink): () => void {
	sink = next;
	while (buffer.length > 0) {
		const event = buffer.shift();
		if (event) next(event);
	}
	return () => {
		if (sink === next) sink = null;
	};
}

declare global {
	interface Window {
		aurelianDesignLabReceiveNativeImport?: (p: NativeImportPayload) => void;
		aurelianDesignLabReceiveNativeStatus?: (p: NativeStatusPayload) => void;
		aurelianDesignLabReceiveNativePackages?: (p: NativePackagesPayload) => void;
		aurelianDesignLabReceiveNativeExtraction?: (
			p: NativeExtractionPayload,
		) => void;
		aurelianDesignLabReceiveNativeSections?: (
			p: NativeSectionsPayload,
		) => void;
		aurelianDesignLabReceiveNativeScreenshotEvidence?: (
			p: NativeScreenshotEvidencePayload,
		) => void;
		aurelianDesignLabReceiveNativeTheme?: (p: NativeThemePayload) => void;
		/** Native may set this synchronously before the bundle evaluates. */
		__aurelianInitialTheme?: NativeThemePayload;
	}
}

/** Must run at module-eval time, before React mounts. Idempotent. */
export function installNativeReceivers(): void {
	window.aurelianDesignLabReceiveNativeImport = (payload) =>
		deliver({ kind: "import", payload });
	window.aurelianDesignLabReceiveNativeStatus = (payload) =>
		deliver({ kind: "status", payload });
	window.aurelianDesignLabReceiveNativePackages = (payload) =>
		deliver({ kind: "packages", payload });
	window.aurelianDesignLabReceiveNativeExtraction = (payload) =>
		deliver({ kind: "extraction", payload });
	window.aurelianDesignLabReceiveNativeSections = (payload) =>
		deliver({ kind: "sections", payload });
	window.aurelianDesignLabReceiveNativeScreenshotEvidence = (payload) =>
		deliver({ kind: "screenshotEvidence", payload });
	window.aurelianDesignLabReceiveNativeTheme = (payload) =>
		deliver({ kind: "theme", payload });
	// A theme set before the bundle evaluated (WKUserScript) is replayed now.
	if (window.__aurelianInitialTheme) {
		deliver({ kind: "theme", payload: window.__aurelianInitialTheme });
	}
}
