"use strict";
/**
 * A Document tab's page (docs/plans/2026-12-15-chat-mode.md, Phase 1): one
 * file, Rendered or as Source, re-drawn in place whenever it changes on disk.
 *
 * Bridge: inbound  window.SumiDocument.load(payload), .images(map), .copied(what)
 *         outbound window.webkit.messageHandlers[handler].postMessage(
 *                    {action, sessionSecret, ...})
 * The host writes the handler's name and a secret into the page
 * (SUMI_DOCUMENT_BRIDGE); it ignores any message without the secret.
 * Links never navigate the page: they go to the host, which opens web links in
 * the browser and other Markdown files as documents.
 */
const DOCUMENT_STATES = ["ok", "missing", "tooLarge", "binary", "unreadable"];
function byId(id) {
    const element = document.getElementById(id);
    if (!element) {
        throw new Error(`Document page is missing #${id}`);
    }
    return element;
}
const nameEl = byId("sumi-name");
const pathEl = byId("sumi-path");
const renderedTab = byId("sumi-rendered");
const sourceTab = byId("sumi-source");
const openButton = byId("sumi-open");
const askButton = byId("sumi-ask");
const docEl = byId("sumi-doc");
const sourceEl = byId("sumi-src");
const stateEl = byId("sumi-state");
let current = null;
let mode = "rendered";
let copyButton = null;
const copyTimers = new Map();
function post(action, extra = {}) {
    const handlers = window.webkit
        ?.messageHandlers;
    handlers?.[SUMI_DOCUMENT_BRIDGE.handler]?.postMessage({
        action,
        sessionSecret: SUMI_DOCUMENT_BRIDGE.secret,
        ...extra,
    });
}
// ── Theme: the web view follows the window's appearance ──
const darkQuery = window.matchMedia("(prefers-color-scheme: dark)");
function applyTheme() {
    document.documentElement.dataset.theme = darkQuery.matches ? "dark" : "light";
}
darkQuery.addEventListener("change", applyTheme);
applyTheme();
// ── Payload ──
function asPayload(value) {
    if (!value || typeof value !== "object") {
        return null;
    }
    const v = value;
    const state = DOCUMENT_STATES.find((s) => s === v.state);
    if (typeof v.path !== "string" || typeof v.name !== "string" || !state) {
        return null;
    }
    return {
        path: v.path,
        name: v.name,
        state,
        markdown: v.markdown === true,
        text: typeof v.text === "string" ? v.text : "",
        size: typeof v.size === "number" ? v.size : 0,
    };
}
function megabytes(size) {
    return `${(size / (1024 * 1024)).toFixed(1)} MB`;
}
function stateMessage(payload) {
    switch (payload.state) {
        case "missing":
            return { title: "This file isn't there any more.", detail: "It was moved or deleted." };
        case "tooLarge":
            return {
                title: "This file is too large to show here.",
                detail: `It is ${megabytes(payload.size)}. Open it in your editor instead.`,
            };
        case "binary":
            return { title: "This file isn't text.", detail: "Open it in your editor instead." };
        case "unreadable":
            return { title: "Sumi can't read this file.", detail: "Check that you're allowed to open it." };
        case "ok":
            return { title: "", detail: "" };
    }
}
function showState(payload) {
    const { title, detail } = stateMessage(payload);
    stateEl.replaceChildren();
    const strong = document.createElement("strong");
    strong.textContent = title;
    const line = document.createElement("div");
    line.textContent = detail;
    const path = document.createElement("code");
    path.textContent = payload.path;
    stateEl.append(strong, line, path);
    stateEl.hidden = false;
    docEl.hidden = true;
    sourceEl.hidden = true;
    renderedTab.disabled = true;
    sourceTab.disabled = true;
}
function decorateCode() {
    for (const block of Array.from(docEl.querySelectorAll(".code"))) {
        const bar = document.createElement("div");
        bar.className = "code-bar";
        const label = block.querySelector(".code-lang");
        if (label) {
            bar.append(label);
        }
        const copy = document.createElement("button");
        copy.type = "button";
        copy.className = "code-copy";
        copy.textContent = "Copy";
        copy.addEventListener("click", () => {
            copyButton = copy;
            post("copyText", { text: block.querySelector("code")?.textContent ?? "" });
        });
        bar.append(copy);
        block.prepend(bar);
    }
}
function render(payload, keepScroll) {
    const y = window.scrollY;
    stateEl.hidden = true;
    renderedTab.disabled = !payload.markdown;
    sourceTab.disabled = false;
    if (!payload.markdown) {
        mode = "source";
    }
    sourceEl.textContent = payload.text;
    if (payload.markdown) {
        const result = SumiMarkdown.render(payload.text);
        docEl.innerHTML = result.html;
        decorateCode();
        if (result.images.length) {
            post("images", { sources: result.images });
        }
    }
    else {
        docEl.replaceChildren();
    }
    showMode();
    window.scrollTo(0, keepScroll ? y : 0);
}
function load(value) {
    const payload = asPayload(value);
    if (!payload) {
        return;
    }
    const samePath = current?.path === payload.path;
    current = payload;
    document.title = payload.name;
    nameEl.textContent = payload.name;
    pathEl.textContent = payload.path;
    pathEl.title = `${payload.path} (click to copy)`;
    if (payload.state !== "ok") {
        showState(payload);
        return;
    }
    render(payload, samePath);
}
// ── Rendered / Source ──
function showMode() {
    const rendered = mode === "rendered";
    renderedTab.setAttribute("aria-selected", String(rendered));
    sourceTab.setAttribute("aria-selected", String(!rendered));
    docEl.hidden = !rendered;
    sourceEl.hidden = rendered;
}
function setMode(next) {
    if (next === mode || !current || current.state !== "ok") {
        return;
    }
    if (next === "rendered" && !current.markdown) {
        return;
    }
    mode = next;
    showMode();
    window.scrollTo(0, 0);
}
renderedTab.addEventListener("click", () => setMode("rendered"));
sourceTab.addEventListener("click", () => setMode("source"));
for (const tab of [renderedTab, sourceTab]) {
    tab.addEventListener("keydown", (event) => {
        if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
            event.preventDefault();
            setMode(mode === "rendered" ? "source" : "rendered");
            (mode === "rendered" ? renderedTab : sourceTab).focus();
        }
    });
}
// ── Actions ──
openButton.addEventListener("click", () => post("openInEditor"));
// The document, as an @mention in a chat's message box, for a question about it.
askButton.addEventListener("click", () => post("ask"));
pathEl.addEventListener("click", () => {
    copyButton = null;
    post("copyPath");
});
function flash(element, text, restore) {
    window.clearTimeout(copyTimers.get(element));
    element.textContent = text;
    element.dataset.copied = "true";
    copyTimers.set(element, window.setTimeout(() => {
        element.textContent = restore;
        delete element.dataset.copied;
    }, 1200));
}
/** The host copied something: say so where it was asked for, briefly. */
function copied(what) {
    if (what === "path" && current) {
        flash(pathEl, "Copied", current.path);
    }
    else if (what === "text" && copyButton) {
        flash(copyButton, "Copied", "Copy");
    }
}
function images(value) {
    const sources = value && typeof value === "object" ? value : {};
    for (const img of Array.from(docEl.querySelectorAll("img.local"))) {
        const src = img.dataset.src ?? "";
        const url = sources[src];
        if (typeof url === "string" && url.startsWith("data:image/")) {
            img.src = url;
        }
        else {
            const missing = document.createElement("span");
            missing.className = "image-missing";
            missing.textContent = img.alt || src;
            missing.title = `${src} couldn't be shown`;
            img.replaceWith(missing);
        }
    }
}
// ── Links: in-page anchors scroll; everything else goes to the host ──
function scrollToAnchor(id) {
    const target = docEl.querySelector(`[id="${CSS.escape(id)}"]`);
    target?.scrollIntoView({ block: "start" });
}
function handleLink(event) {
    const target = event.target instanceof Element ? event.target : null;
    const anchor = target?.closest("a");
    if (!anchor || !docEl.contains(anchor)) {
        return;
    }
    event.preventDefault();
    if (event.type !== "click") {
        return;
    }
    const href = anchor.getAttribute("href") ?? "";
    if (href.startsWith("#")) {
        let id = href.slice(1);
        try {
            id = decodeURIComponent(id);
        }
        catch {
            // Keep it as written.
        }
        scrollToAnchor(id);
        return;
    }
    if (href) {
        post("openLink", { href });
    }
}
docEl.addEventListener("click", handleLink);
docEl.addEventListener("auxclick", handleLink);
const api = { load, images, copied };
window.SumiDocument = api;
post("ready");
