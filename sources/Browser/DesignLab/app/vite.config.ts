import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import type { Plugin } from "vite";
import { defineConfig } from "vite";

/**
 * Builds the Design Lab panel directly into sources/Browser/DesignLab/ as three
 * fixed-name files referenced by the Xcode project:
 *   aurelian-design-lab.html / aurelian-design-lab.js / aurelian-design-lab.css
 *
 * Load-bearing constraints (do not regress):
 * - IIFE classic-script output: the panel loads via loadFileURL: in a WKWebView;
 *   ES-module script tags are unreliable under file:// (unique-origin CORS on
 *   module fetches) and fail as a silent blank panel.
 * - No hashed filenames: pbxproj references the exact names above.
 * - emptyOutDir MUST stay false: design-lab-extract-evidence.js,
 *   design-lab-serialize-source.js, and design-lab-dismiss-overlays.js
 *   (used by the native offscreen extraction webview) live in the same
 *   output directory.
 * - build.target safari15: app deployment floor is macOS 12.4.
 */

/**
 * Vite emits `type="module" crossorigin` on the entry tag even for IIFE output,
 * and `crossorigin` on the stylesheet link — both hazardous under file:// in a
 * WKWebView. Rewrite to a plain deferred classic script + plain link.
 *
 * BUILD ONLY. `vite dev` serves the entry as a real ES module (`/src/main.tsx`);
 * stripping `type="module"` there makes the browser parse TSX as a classic script,
 * which is a syntax error that takes the whole dev harness down.
 */
function classicScriptTag(): Plugin {
	return {
		name: "classic-script-tag",
		apply: "build",
		transformIndexHtml(html) {
			return html
				.replace(/<script type="module" crossorigin /g, "<script defer ")
				.replace(/<script type="module" /g, "<script defer ")
				.replace(/ crossorigin(?=[ >])/g, "");
		},
	};
}

export default defineConfig({
	base: "./",
	plugins: [react(), classicScriptTag()],
	resolve: {
		alias: {
			"@design-core": fileURLToPath(
				new URL("./src/design-core/index.ts", import.meta.url),
			),
		},
	},
	build: {
		target: "safari15",
		outDir: "..",
		emptyOutDir: false,
		modulePreload: false,
		cssCodeSplit: false,
		rollupOptions: {
			input: fileURLToPath(
				new URL("./aurelian-design-lab.html", import.meta.url),
			),
			output: {
				format: "iife",
				inlineDynamicImports: true,
				entryFileNames: "aurelian-design-lab.js",
				assetFileNames: "aurelian-design-lab[extname]",
			},
		},
	},
});
