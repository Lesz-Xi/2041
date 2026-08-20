/**
 * Dev-only fake host so `vite dev` works in a plain browser (no WKWebView).
 * Installs a fake `webkit.messageHandlers.aurelianDesignLab` answering each action
 * with canned payloads shaped exactly like the native ones, plus a theme push and a
 * `window.__mockTheme('light'|'dark')` toggle for verifying chrome theming.
 * Installed only when no real handler exists.
 */

import type { DesignEvidenceV1, NativeThemePayload } from "./native.js";

const PREVIEW_HTML = `<!doctype html><html><head><meta charset="utf-8"><style>
  body{margin:0;background:#0b0d10;color:#f4f0e6;font-family:Manrope,system-ui,sans-serif}
  header{display:flex;justify-content:space-between;align-items:center;padding:20px 32px;border-bottom:1px solid #1c2026}
  .hero{padding:80px 32px}
  h1{font-family:Gloock,serif;font-size:64px;font-weight:500;margin:0 0 16px}
  p{color:#9aa0a8;max-width:40ch;line-height:1.5}
  .cta{display:inline-block;margin-top:24px;background:#8fb585;color:#0b0d10;padding:10px 20px;border-radius:9999px;text-decoration:none}
</style></head><body>
  <header><strong>AURA</strong><nav>Work · Studio · Journal</nav></header>
  <div class="hero"><h1>Quiet elegance,<br>captured faithfully.</h1>
  <p>A reference page whose design system Aurelian reads back for you.</p>
  <a class="cta" href="#">Get started</a></div>
</body></html>`;

/**
 * Stand-in scroll-through stills for the dev harness. Native delivers PNG data
 * URIs from `takeSnapshotWithConfiguration:`; here we use small labeled SVG data
 * URIs (any image data URI exercises the SectionsCard identically).
 */
const mockSection = (label: string, bg: string, fg: string): string => {
	const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="600" height="360"><rect width="600" height="360" fill="${bg}"/><rect x="40" y="40" width="220" height="26" rx="6" fill="${fg}" opacity="0.85"/><rect x="40" y="88" width="360" height="14" rx="4" fill="${fg}" opacity="0.4"/><rect x="40" y="112" width="300" height="14" rx="4" fill="${fg}" opacity="0.4"/><text x="40" y="330" font-family="monospace" font-size="18" fill="${fg}" opacity="0.7">${label}</text></svg>`;
	return `data:image/svg+xml,${encodeURIComponent(svg)}`;
};

const MOCK_SECTIONS: string[] = [
	mockSection("section 1 · hero", "#0b0d10", "#f4f0e6"),
	mockSection("section 2 · features", "#12151a", "#8fb585"),
	mockSection("section 3 · footer", "#181b20", "#9aa0a8"),
];

const el = (
	role: string,
	tag: string,
	area: number,
	style: Record<string, string>,
) => ({ role, tag, area, style, provenance: "observed" });

const CANNED_EVIDENCE: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1783600000,
	url: "file:///mock/source.html",
	title: "Aura Studio",
	viewport: { width: 1440, height: 1600, devicePixelRatio: 2 },
	document: { width: 1440, height: 4200 },
	evidence: [
		el("section", "section", 1440 * 2200, { backgroundColor: "rgb(11, 13, 16)", padding: "80px" }),
		el("section", "div", 620 * 380, { backgroundColor: "rgb(24, 27, 32)", padding: "24px", borderRadius: "12px" }),
		el("heading", "h1", 820 * 90, { color: "rgb(244, 240, 230)", fontFamily: "Gloock", fontSize: "64px", fontWeight: "500" }),
		el("element", "p", 700 * 220, { color: "rgb(154, 160, 168)", fontFamily: "Manrope", fontSize: "16px", fontWeight: "400", padding: "16px" }),
		el("action", "a", 160 * 44, { backgroundColor: "rgb(143, 181, 133)", color: "rgb(11,13,16)", borderRadius: "9999px", padding: "10px 20px" }),
		el("element", "span", 120 * 18, { color: "rgb(143, 181, 133)", fontFamily: "JetBrains Mono", fontSize: "12px", fontWeight: "600" }),
	],
	tokens: {
		colors: {
			"observed-color-1": { value: "rgb(11, 13, 16)", count: 300, provenance: "observed" },
			"observed-color-2": { value: "rgb(244, 240, 230)", count: 180, provenance: "observed" },
			"observed-color-3": { value: "rgb(143, 181, 133)", count: 50, provenance: "observed" },
			"observed-color-4": { value: "rgb(24, 27, 32)", count: 90, provenance: "observed" },
			"observed-color-5": { value: "rgb(154, 160, 168)", count: 140, provenance: "observed" },
		},
		typography: {
			"observed-type-1": { fontFamily: "Manrope, sans-serif", fontSize: "16px", fontWeight: "400", lineHeight: "24px", letterSpacing: "normal", count: 130, provenance: "observed" },
			"observed-type-2": { fontFamily: "Gloock, serif", fontSize: "64px", fontWeight: "500", lineHeight: "68px", letterSpacing: "-0.5px", count: 10, provenance: "observed" },
			"observed-type-3": { fontFamily: "JetBrains Mono", fontSize: "12px", fontWeight: "600", lineHeight: "16px", letterSpacing: "0.1em", count: 30, provenance: "observed" },
		},
	},
	regions: [{ selector: "header", role: "banner" }],
	components: [{ id: "inferred-component-1", role: "action", tag: "a" }],
	coverage: {
		elementsScanned: 6,
		shadowRoots: 0,
		iframesSameOrigin: 0,
		iframesCrossOrigin: 1,
		canvasElements: 0,
		webglCanvases: 0,
		sheetsRead: 3,
		sheetsBlocked: 1,
		adoptedSheetsRead: 0,
		extractionPasses: 3,
	},
	cssVariables: [
		{ name: "--brand-accent", value: "oklch(0.72 0.12 145)" },
		{ name: "--space-card", value: "24px" },
		{ name: "--font-display", value: "Gloock, serif" },
	],
};

/**
 * Stand-in screenshot evidence (palette clustered from stills, text runs in
 * pixels). Native sends it only when DOM evidence was thin; the mock sends it
 * after every capture so DEV exercises both paths — against the rich canned
 * evidence the merge must be a no-op (availability note only), while
 * `window.__mockThinAnalyze(url)` runs the same flow with thin DOM evidence so
 * the blend actually lands.
 */
const MOCK_SCREENSHOT_EVIDENCE = {
	palette: [
		{ hex: "#8fb585", coverage: 0.12 },
		{ hex: "#f4f0e6", coverage: 0.3 },
	],
	text: [
		{ content: "Quiet elegance, captured faithfully.", pixelHeight: 64 },
		{ content: "A reference page whose design system Aurelian reads back.", pixelHeight: 16 },
		{ content: "Get started", pixelHeight: 14 },
	],
};

/** Thin DOM evidence — the case screenshot evidence exists for. */
const THIN_EVIDENCE: DesignEvidenceV1 = {
	schemaVersion: "aurelian.design-evidence.v1",
	extractedAt: 1783600000,
	url: "file:///mock/thin.html",
	title: "Thin Canvas App",
	evidence: [
		el("section", "body", 1440 * 900, { backgroundColor: "rgb(11, 13, 16)" }),
	],
	coverage: {
		elementsScanned: 3,
		shadowRoots: 2,
		iframesSameOrigin: 0,
		iframesCrossOrigin: 0,
		canvasElements: 1,
		webglCanvases: 1,
		sheetsRead: 1,
		sheetsBlocked: 4,
		adoptedSheetsRead: 0,
		extractionPasses: 2,
	},
};

const DARK_THEME: NativeThemePayload = {
	mode: "dark",
	vars: {
		ink: "#0f0f0e",
		paper: "#18181b",
		hairline: "rgba(233,229,216,0.12)",
		hairlineStrong: "rgba(233,229,216,0.22)",
		accent: "#afb9a7",
		text: "#e9e5d8",
		textDim: "#8a8578",
		field: "#0c0c0b",
	},
};

const LIGHT_THEME: NativeThemePayload = {
	mode: "light",
	vars: {
		ink: "#e8e8e4",
		paper: "#f4f4f0",
		hairline: "rgba(24,24,23,0.12)",
		hairlineStrong: "rgba(24,24,23,0.22)",
		accent: "#6d7a63",
		text: "#1c1c1a",
		textDim: "#6b6a63",
		field: "#ffffff",
	},
};

export function installMockNativeHost(): void {
	const w = window as unknown as {
		webkit?: { messageHandlers?: Record<string, { postMessage(b: unknown): void }> };
		__mockTheme?: (mode: "light" | "dark") => void;
		__mockThinAnalyze?: (url: string) => void;
	};
	if (w.webkit?.messageHandlers?.aurelianDesignLab) return;

	w.__mockTheme = (mode) =>
		window.aurelianDesignLabReceiveNativeTheme?.(
			mode === "light" ? LIGHT_THEME : DARK_THEME,
		);
	setTimeout(() => window.aurelianDesignLabReceiveNativeTheme?.(DARK_THEME), 30);

	// Thin-DOM variant: routes through the real analyze flow with THIN_EVIDENCE
	// so the screenshot blend, coverage warnings, and low-confidence note fire.
	w.__mockThinAnalyze = (url) =>
		w.webkit?.messageHandlers?.aurelianDesignLab?.postMessage({
			action: "requestAnalyzeUrl",
			url,
			thin: true,
		});

	let n = 0;
	// Mirrors native's generation counter in spirit: cancel just has to stop the
	// one in-flight analyze from delivering, not model every async hop.
	let pendingAnalyze: ReturnType<typeof setTimeout> | null = null;
	const handler = {
		postMessage(body: unknown): void {
			const action = (body as { action?: string })?.action;
			setTimeout(() => {
				switch (action) {
					case "requestImport": {
						n += 1;
						const sourcePath = `/mock/.aurelian/canvas/sources/mock-${n}/source.html`;
						const captureId = `mock-upload-${n}`;
						window.aurelianDesignLabReceiveNativeImport?.({
							name: "Aura-Studio.html",
							html: PREVIEW_HTML,
							sourcePath,
							assetRoot: `/mock/.aurelian/canvas/sources/mock-${n}`,
							sourceKind: "upload",
							captureId,
						});
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "extracting", detail: "rendering source" });
						setTimeout(() => {
							window.aurelianDesignLabReceiveNativeExtraction?.({ captureId, evidence: CANNED_EVIDENCE });
							window.aurelianDesignLabReceiveNativeStatus?.({ status: "extracted", detail: "6 observed evidence rows" });
						}, 300);
						break;
					}
					case "requestAnalyzeUrl": {
						// Mimic the native flow: analyzing status → import (Preview) →
						// section stills → extraction (classify → captured) → extracted →
						// screenshot evidence (post-extraction, thin-DOM fallback).
						const host =
							(() => {
								try {
									return new URL((body as { url?: string }).url ?? "").host;
								} catch {
									return "captured";
								}
							})() || "captured";
						const captureId = `mock-${host}-${Date.now()}`;
						const evidence = (body as { thin?: boolean }).thin
							? THIN_EVIDENCE
							: CANNED_EVIDENCE;
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "analyzing", detail: host });
						pendingAnalyze = setTimeout(() => {
							pendingAnalyze = null;
							window.aurelianDesignLabReceiveNativeStatus?.({ status: "analyzing", detail: "capturing section 3" });
							window.aurelianDesignLabReceiveNativeImport?.({
								name: host,
								html: PREVIEW_HTML,
								sourcePath: (body as { url?: string }).url ?? "",
								assetRoot: "",
								sourceKind: "url",
								captureId,
							});
							window.aurelianDesignLabReceiveNativeSections?.({ captureId, sections: MOCK_SECTIONS });
							window.aurelianDesignLabReceiveNativeExtraction?.({ captureId, evidence });
							window.aurelianDesignLabReceiveNativeStatus?.({ status: "extracted", detail: "3 sections · 6 evidence rows" });
							setTimeout(() => {
								window.aurelianDesignLabReceiveNativeScreenshotEvidence?.({
									captureId,
									...MOCK_SCREENSHOT_EVIDENCE,
								});
							}, 200);
						}, 700);
						break;
					}
					case "cancelAnalyze":
						if (pendingAnalyze) {
							clearTimeout(pendingAnalyze);
							pendingAnalyze = null;
						}
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "canceled", detail: "Analysis canceled" });
						break;
					case "loadPackages":
						window.aurelianDesignLabReceiveNativePackages?.({ packages: [], modelsPath: "/mock/.aurelian/canvas/models" });
						break;
					case "savePackage":
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "saved", detail: "models/mock.json" });
						break;
					case "exportBundle":
						// The real writer refuses on captureId/expects mismatch; the mock
						// reports the success path only. Detail is a path so the footer's
						// Reveal affordance has something to render against.
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "exported", detail: "/mock/Projects/letta.com--2026-07-21-1642" });
						break;
					case "saveArtifact":
					case "saveCapturedSection":
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "saved", detail: "/mock/Downloads/artifact" });
						break;
					case "downloadDesignMd":
						window.aurelianDesignLabReceiveNativeStatus?.({ status: "saved", detail: "DESIGN.md (mock download)" });
						break;
				}
			}, 100);
		},
	};

	w.webkit = { messageHandlers: { aurelianDesignLab: handler } };
}
