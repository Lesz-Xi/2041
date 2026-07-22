import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { installMockNativeHost } from "./bridge/mockNative.js";
import { installNativeReceivers, isNativeHost } from "./bridge/native.js";
import { App } from "./App.js";
import "./styles.css";

// ORDER MATTERS: native fires `window.fn && window.fn(...)` — receivers must
// exist the moment this bundle finishes evaluating, before React mounts.
installNativeReceivers();

// Plain-browser dev only (vite dev): fake the WKWebView host.
if (import.meta.env.DEV && !isNativeHost()) {
	installMockNativeHost();
}

const rootEl = document.getElementById("root");
if (!rootEl) {
	throw new Error("missing #root");
}

createRoot(rootEl).render(
	<StrictMode>
		<App />
	</StrictMode>,
);
