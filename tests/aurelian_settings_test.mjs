// Settings (plan 2026-12-15, Phase 3): the page, the sidebar's index, the
// Plugins & MCP inventory that moved into it, and how native wires them.
// Run: node --test tests/aurelian_settings_test.mjs
// The table's checks (types, options, ranges, one line of text) are tested
// natively: tests/aurelian_settings_native.swift.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const plain = (value) => JSON.parse(JSON.stringify(value));
const pageJs = read("sources/Browser/WorkspaceSettings/workspace-settings.js");

/** The body of one Objective-C method or C function, from its signature to the next. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const pattern = /\n(?:[-+] \(|[A-Za-z][^\n]*\(void\) \{|#pragma)/g;
  pattern.lastIndex = start + signature.length;
  const next = pattern.exec(source);
  return source.slice(start, next ? next.index : undefined);
}

function model() {
  const context = vm.createContext({});
  vm.runInContext(pageJs, context, { filename: "workspace-settings.js" });
  return context.AurelianSettingsModel;
}

const row = (key, extra = {}) => ({ key, page: "appearance", section: "", title: key, detail: "", control: "info", meta: "", ...extra });

function state(extra = {}) {
  return {
    pages: [
      { id: "appearance", group: "You", title: "Appearance", detail: "How 2041 looks." },
      { id: "terminal", group: "You", title: "Terminal", detail: "The terminal." },
      { id: "plugins", group: "Work", title: "Plugins & MCP", detail: "MCP." },
    ],
    rows: [
      row("appearance.look", { title: "Theme", control: "looks", value: "graphite",
        options: [{ value: "light", title: "Light" }, { value: "graphite", title: "Graphite" }, { value: "carbon", title: "Carbon" }] }),
      row("appearance.sidebar", { title: "Sidebar theme", control: "choice", value: "carbon",
        options: [{ value: "auto", title: "Auto" }, { value: "carbon", title: "Carbon" }] }),
      row("appearance.zoom", { title: "App zoom", detail: "Scales the rail.", control: "slider", min: 80, max: 140, step: 1, unit: "%", value: 100 }),
      row("appearance.hairlines", { title: "Hairlines", control: "toggle", value: false }),
      row("appearance.next", { title: "Terminal colours and font", control: "link", link: "terminal" }),
      row("terminal.cursor", { page: "terminal", title: "Cursor", control: "segments", value: "bar",
        options: [{ value: "bar", title: "Bar" }, { value: "block", title: "Block" }] }),
      row("terminal.scroll", { page: "terminal", title: "Scroll speed", control: "slider", min: 1, max: 10, step: 1, unit: " lines", value: 3 }),
      row("plugins.refresh", { page: "plugins", section: "MCP connections", title: "Configuration", control: "action", actionTitle: "Refresh" }),
      row("plugins.mcp.exa", { page: "plugins", section: "MCP connections", title: "exa", detail: "User-wide", meta: "listed" }),
    ],
    page: "appearance",
    query: "",
    ...extra,
  };
}

// ── The page's model ──────────────────────────────────────────────────────

test("native's table is held to its shape", () => {
  const m = model();
  const s = plain(m.sanitizeState({
    pages: [{ id: "a", title: "A", group: "You" }, { title: "no id" }, null],
    rows: [
      row("ok", { page: "a", control: "slider", min: "0", max: 10, step: -1, value: Number.NaN }),
      row("bad-control", { page: "a", control: "script" }),
      { key: "", page: "a", control: "info" },
      row("value", { page: "a", control: "choice", value: { x: 1 } }),
      "not a row",
    ],
    page: "missing",
    query: "  zoom  ",
  }));
  assert.deepEqual(s.pages.map((p) => p.id), ["a"]);
  assert.deepEqual(s.rows.map((r) => r.key), ["ok", "value"]);
  assert.equal(s.rows[0].min, 0, "a range that isn't a number falls back");
  assert.equal(s.rows[0].step, 1, "a step is positive");
  assert.equal(s.rows[0].value, null, "NaN is no value");
  assert.equal(s.rows[1].value, null, "an object is no value");
  assert.equal(s.page, "a", "an unknown page falls back to the first");
  assert.equal(s.query, "zoom");
  assert.deepEqual(plain(m.sanitizeState(null)), { pages: [], rows: [], page: "", query: "" });
});

test("search finds every word, across pages, in the index's order", () => {
  const m = model();
  const s = m.sanitizeState(state());
  assert.deepEqual(m.searchRows(s, "zoom").map((r) => r.key), ["appearance.zoom"]);
  assert.deepEqual(m.searchRows(s, "SCALES rail").map((r) => r.key), ["appearance.zoom"], "details, any case");
  assert.deepEqual(m.searchRows(s, "carbon").map((r) => r.key), ["appearance.look", "appearance.sidebar"], "choices' names");
  assert.deepEqual(m.searchRows(s, "terminal").map((r) => r.key), ["terminal.cursor", "terminal.scroll"],
    "a page's name; a link is not a result");
  assert.deepEqual(m.searchRows(s, "listed").map((r) => r.key), ["plugins.mcp.exa"], "a row's data");
  assert.deepEqual(m.searchRows(s, "zoom hairlines").map((r) => r.key), [], "every word must be there");
  assert.equal(m.searchRows(s, "   ").length, 0);
});

test("a slider says its value as it is read", () => {
  const m = model();
  const s = m.sanitizeState(state());
  const zoom = s.rows.find((r) => r.key === "appearance.zoom");
  const scroll = s.rows.find((r) => r.key === "terminal.scroll");
  assert.equal(m.formatValue(zoom, 112), "112%");
  assert.equal(m.formatValue(scroll, 3), "3 lines");
  assert.equal(m.formatValue(scroll, 1), "1 line");
  assert.equal(m.fillPercent(zoom, 110), 50);
  assert.equal(m.fillPercent(zoom, 400), 100);
  assert.equal(m.settingsThemeToken("carbon"), "carbon");
  assert.equal(m.settingsThemeToken("neon"), "dark");
});

test("keys: Esc closes, ⌘F finds, nothing else is taken", () => {
  const m = model();
  const key = (key, mods = {}) => m.keyIntent({ key, metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, ...mods });
  assert.equal(key("Escape"), "close");
  assert.equal(key("f", { metaKey: true }), "search");
  assert.equal(key("F", { metaKey: true }), "search");
  assert.equal(key("f"), null);
  assert.equal(key("f", { metaKey: true, shiftKey: true }), null);
  assert.equal(key("Escape", { isComposing: true }), null);
});

test("the structure ignores values, so a value changing never rebuilds the page", () => {
  const m = model();
  const a = m.sanitizeState(state());
  const b = m.sanitizeState({ ...state(), rows: state().rows.map((r) => (r.key === "appearance.zoom" ? { ...r, value: 120 } : r)) });
  assert.equal(m.structureOf(a), m.structureOf(b));
  assert.notEqual(m.structureOf(a), m.structureOf(m.sanitizeState(state({ page: "terminal" }))));
  assert.notEqual(m.structureOf(a), m.structureOf(m.sanitizeState(state({ query: "zoom" }))));
});

// ── The page, booted in a small DOM ───────────────────────────────────────

class FakeElement {
  constructor(tag, doc) {
    this.tagName = tag.toUpperCase();
    this.doc = doc;
    this.id = "";
    this.className = "";
    this.children = [];
    this.listeners = {};
    this.attributes = {};
    this.dataset = {};
    this.style = { setProperty: (k, v) => { this.style[k] = v; } };
    this.textContent = "";
    this.innerHTML = "";
    this.hidden = false;
    this.value = "";
    this.scrollTop = 0;
  }
  addEventListener(type, fn) { (this.listeners[type] ??= []).push(fn); }
  dispatch(type, event = {}) {
    const full = { target: this, preventDefault() { this.defaultPrevented = true; }, stopPropagation() {}, defaultPrevented: false, ...event };
    for (const fn of this.listeners[type] ?? []) fn(full);
    return full;
  }
  setAttribute(k, v) { this.attributes[k] = String(v); }
  getAttribute(k) { return this.attributes[k] ?? null; }
  append(...nodes) { this.children.push(...nodes); }
  appendChild(node) { this.children.push(node); return node; }
  replaceChildren(...nodes) { this.children = nodes; }
  focus() { this.doc.activeElement = this; }
  blur() { if (this.doc.activeElement === this) this.doc.activeElement = null; }
  all() { return [this, ...this.children.flatMap((c) => (c instanceof FakeElement ? c.all() : []))]; }
  find(predicate) { return this.all().find(predicate); }
  text() { return [this.textContent, ...this.children.map((c) => (c instanceof FakeElement ? c.text() : ""))].join(""); }
}

function bootPage() {
  const doc = { activeElement: null, listeners: {} };
  const make = (tag) => new FakeElement(tag, doc);
  const page = make("div");
  const well = make("main");
  Object.assign(doc, {
    documentElement: make("html"),
    getElementById: (id) => ({ page, well })[id] ?? null,
    createElement: make,
    addEventListener(type, fn) { (doc.listeners[type] ??= []).push(fn); },
    dispatch(type, event) {
      const full = { preventDefault() { this.defaultPrevented = true; }, defaultPrevented: false, ...event };
      for (const fn of doc.listeners[type] ?? []) fn(full);
      return full;
    },
  });
  const posted = [];
  const window = { webkit: { messageHandlers: { settings: { postMessage: (m) => posted.push(plain(m)) } } } };
  const context = vm.createContext({ document: doc, window });
  vm.runInContext(pageJs, context, { filename: "workspace-settings.js" });
  return { api: window.AurelianSettings, page, well, doc, posted };
}

const byClass = (root, name) => root.all().filter((n) => n.className.split(" ").includes(name));
const rowTitled = (root, title) => byClass(root, "row").find((r) => r.find((n) => n.className === "row-title" && n.textContent === title));

test("the page says it is ready, then draws the page the index chose", () => {
  const { api, page, posted } = bootPage();
  assert.deepEqual(posted, [{ action: "ready" }]);
  api.setState(state());
  assert.equal(page.find((n) => n.className === "page-title").textContent, "Appearance");
  assert.equal(page.find((n) => n.className === "page-detail").textContent, "How 2041 looks.");
  assert.ok(rowTitled(page, "Theme") && rowTitled(page, "Hairlines"));
  assert.equal(rowTitled(page, "Cursor"), undefined, "another page's rows are not drawn");
});

test("every control asks native; none sets a value itself", () => {
  const { api, page, posted } = bootPage();
  api.setState(state());
  posted.length = 0;
  const looks = byClass(page, "look");
  assert.deepEqual(looks.map((t) => t.getAttribute("aria-pressed")), ["false", "true", "false"]);
  looks[2].dispatch("click");
  assert.deepEqual(posted.at(-1), { action: "set", key: "appearance.look", value: "carbon" });
  assert.deepEqual(looks.map((t) => t.getAttribute("aria-pressed")), ["false", "true", "false"], "unchanged until native says");

  const select = page.find((n) => n.tagName === "SELECT");
  assert.equal(select.value, "carbon");
  select.value = "auto";
  select.dispatch("change");
  assert.deepEqual(posted.at(-1), { action: "set", key: "appearance.sidebar", value: "auto" });

  const slider = page.find((n) => n.tagName === "INPUT" && n.type === "range");
  slider.value = "121";
  slider.dispatch("input");
  assert.deepEqual(posted.at(-1), { action: "set", key: "appearance.zoom", value: 121 });

  const toggle = page.find((n) => n.className === "switch");
  assert.equal(toggle.getAttribute("aria-checked"), "false");
  toggle.dispatch("click");
  assert.deepEqual(posted.at(-1), { action: "set", key: "appearance.hairlines", value: true });

  const link = byClass(page, "link")[0];
  link.dispatch("click");
  assert.deepEqual(posted.at(-1), { action: "showPage", page: "terminal" });
});

test("native's echo updates values in place, and never moves a control in hand", () => {
  const { api, page, doc } = bootPage();
  api.setState(state());
  const slider = page.find((n) => n.tagName === "INPUT" && n.type === "range");
  const toggle = page.find((n) => n.className === "switch");
  const next = (zoom, hairlines) => ({ ...state(), rows: state().rows.map((r) =>
    r.key === "appearance.zoom" ? { ...r, value: zoom } : r.key === "appearance.hairlines" ? { ...r, value: hairlines } : r) });
  api.setState(next(120, true));
  assert.equal(page.find((n) => n.tagName === "INPUT" && n.type === "range"), slider, "the same slider, not a new one");
  assert.equal(slider.value, "120");
  assert.equal(toggle.getAttribute("aria-checked"), "true");
  slider.focus();
  slider.value = "131";
  api.setState(next(125, true));
  assert.equal(slider.value, "131", "a slider being dragged keeps the pointer's value");
  slider.blur();
  api.setState(next(125, true));
  assert.equal(slider.value, "125");
  assert.equal(doc.activeElement, null);
});

test("a refused value is said under its row, and clears on the next draw", () => {
  const { api, page } = bootPage();
  api.setState(state());
  api.notice("appearance.zoom", "That is outside this setting’s range.");
  const notice = rowTitled(page, "App zoom").find((n) => n.className === "row-notice");
  assert.equal(notice.hidden, false);
  assert.equal(notice.getAttribute("role"), "status");
  assert.match(notice.textContent, /outside this setting/);
  api.setState(state());
  assert.equal(notice.hidden, true);
  api.notice("no.such.key", "x");
  api.notice(3, {});
});

test("text is sent once, when it is done; Esc puts it back and does not close Settings", () => {
  const { api, page, posted, doc } = bootPage();
  api.setState(state({ page: "agents", pages: [{ id: "agents", group: "Work", title: "Agents" }],
    rows: [row("agents.claude", { page: "agents", title: "Claude Code", control: "text", placeholder: "claude", maxLength: 300, value: "" })] }));
  const input = page.find((n) => n.tagName === "INPUT");
  assert.equal(input.placeholder, "claude");
  assert.equal(input.maxLength, 300);
  assert.ok(input.className.includes("mono"), "a command is data, in mono");
  posted.length = 0;
  input.focus();
  input.value = "claude --model opus";
  input.dispatch("input");
  assert.equal(posted.length, 0, "nothing while typing");
  input.dispatch("keydown", { key: "Enter" });
  assert.deepEqual(posted, [{ action: "set", key: "agents.claude", value: "claude --model opus" }]);
  assert.equal(doc.activeElement, null);
  input.focus();
  input.value = "oops";
  const esc = input.dispatch("keydown", { key: "Escape" });
  assert.equal(esc.defaultPrevented, true);
  assert.equal(input.value, "", "back to what native last said");
  assert.equal(posted.length, 1, "Esc in a field neither sets nor closes");
});

test("actions are performed natively, by key", () => {
  const { api, page, posted } = bootPage();
  api.setState(state({ page: "plugins" }));
  const button = page.find((n) => n.className === "action-button");
  assert.equal(button.textContent, "Refresh");
  button.dispatch("click");
  assert.deepEqual(posted.at(-1), { action: "perform", key: "plugins.refresh" });
  assert.equal(page.find((n) => n.className === "section-title").textContent, "MCP connections");
});

test("a search draws what it finds, headed by each row's page", () => {
  const { api, page } = bootPage();
  api.setState(state({ query: "terminal" }));
  assert.equal(page.find((n) => n.className === "page-title").textContent, "Search");
  assert.equal(page.find((n) => n.className === "page-detail").textContent, "2 settings match “terminal”.");
  assert.deepEqual(byClass(page, "section-title").map((n) => n.textContent), ["Terminal"]);
  api.setState(state({ query: "nothing-here" }));
  assert.equal(page.find((n) => n.className === "page-detail").textContent, "Nothing matches “nothing-here”.");
});

test("Esc closes and ⌘F goes to the index's search", () => {
  const { doc, posted } = bootPage();
  doc.dispatch("keydown", { key: "Escape", metaKey: false, ctrlKey: false, altKey: false, shiftKey: false });
  assert.equal(posted.at(-1).action, "close");
  doc.dispatch("keydown", { key: "f", metaKey: true, ctrlKey: false, altKey: false, shiftKey: false });
  assert.equal(posted.at(-1).action, "search");
});

test("appearance: theme, zoom, lane and hairlines", () => {
  const { api, doc } = bootPage();
  api.setAppearance({ theme: "graphite", zoom: 1.2, hairlines: true, lane: 46 });
  assert.equal(doc.documentElement.dataset.theme, "graphite");
  assert.equal(doc.documentElement.dataset.hairlines, "on");
  assert.equal(doc.documentElement.style["--sb-zoom"], "1.2");
  assert.equal(doc.documentElement.style["--settings-lane"], "46px");
  api.setAppearance({ theme: "<x>", zoom: -1 });
  assert.equal(doc.documentElement.dataset.theme, "dark");
  assert.equal(doc.documentElement.style["--sb-zoom"], "1");
});

test("the page is external files only, on the shared tokens", () => {
  const html = read("sources/Browser/WorkspaceSettings/workspace-settings.html");
  assert.match(html, /<script src="workspace-settings\.js"><\/script>/);
  assert.equal((html.match(/<script/g) ?? []).length, 1);
  assert.doesNotMatch(html, /\son[a-z]+=/i);
  assert.match(html, /<link rel="stylesheet" href="tokens\.css" \/>\s*<link rel="stylesheet" href="papers\.css" \/>\s*<link rel="stylesheet" href="workspace-settings\.css" \/>/);
  const css = read("sources/Browser/WorkspaceSettings/workspace-settings.css");
  assert.match(css, /font-family: var\(--sb-mono\)/, "mono for data");
  assert.match(css, /\.page-title \{[^}]*font-size: calc\(40px \* var\(--z\)\);[^}]*font-weight: 400;[^}]*letter-spacing: -0\.02em;/);
  assert.match(css, /border-top: 1px solid var\(--sb-rule, transparent\)/, "rows apart by hairlines only when Hairlines is on");
  assert.match(css, /@media \(prefers-reduced-motion: reduce\)/);
});

// ── The sidebar's index ───────────────────────────────────────────────────

class SidebarElement {
  constructor(tag) {
    this.tagName = tag.toUpperCase();
    this.className = "";
    this.children = [];
    this.listeners = new Map();
    this.attributes = new Map();
    this.dataset = {};
    this.style = { setProperty() {} };
    this.classList = { add() {}, remove() {}, contains: () => false, toggle() {} };
    this.textContent = "";
    this.innerHTML = "";
    this.value = "";
    this.clientWidth = 0;
  }
  addEventListener(type, fn) { this.listeners.set(type, [...(this.listeners.get(type) ?? []), fn]); }
  dispatch(type, event = {}) {
    const full = { target: this, preventDefault() { this.defaultPrevented = true; }, stopPropagation() {}, ...event };
    for (const fn of this.listeners.get(type) ?? []) fn(full);
    return full;
  }
  appendChild(child) { this.children.push(child); return child; }
  append(...nodes) { this.children.push(...nodes); }
  replaceChildren() { this.children = []; }
  querySelectorAll() { return []; }
  querySelector() { return null; }
  setAttribute(k, v) { this.attributes.set(k, String(v)); }
  getAttribute(k) { return this.attributes.get(k) ?? null; }
  getBoundingClientRect() { return { left: 0, top: 0, width: 200, height: 10, bottom: 10 }; }
  closest() { return null; }
  focus() { sidebarDocument.activeElement = this; }
  select() {}
  all() { return [this, ...this.children.flatMap((c) => (c instanceof SidebarElement ? c.all() : []))]; }
}

let sidebarDocument = null;

function loadSidebar() {
  const messages = [];
  const listeners = new Map();
  const scroll = new SidebarElement("div");
  const document = {
    activeElement: null,
    documentElement: new SidebarElement("html"),
    addEventListener(type, fn) { listeners.set(type, [...(listeners.get(type) ?? []), fn]); },
    createElement: (tag) => new SidebarElement(tag),
    createTextNode: (text) => ({ textContent: text }),
    getElementById: (id) => (id === "scroll" ? scroll : null),
    querySelectorAll: () => [],
  };
  sidebarDocument = document;
  const window = { webkit: { messageHandlers: { sidebar: { postMessage: (m) => messages.push(plain(m)) } } } };
  const context = vm.createContext({
    console, document, window,
    requestAnimationFrame: (fn) => fn(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} },
    setTimeout: () => 0, clearTimeout: () => {},
  });
  vm.runInContext(read("sources/Browser/Sidebar/sidebar.js"), context, { filename: "sidebar.js" });
  messages.length = 0;
  const fire = (type, event) => { for (const fn of listeners.get(type) ?? []) fn(event); };
  return { context, document, scroll, messages, fire, api: window.AurelianSidebar };
}

const sidebarState = (extra = {}) => ({
  theme: "dark", primaryActions: [], projects: [], unfiled: [], nodesFilter: "all", ...extra,
});
const index = (extra = {}) => ({
  open: true,
  page: "appearance",
  pages: [
    { id: "general", group: "You", title: "General", glyph: "sliders" },
    { id: "appearance", group: "You", title: "Appearance", glyph: "palette" },
    { id: "rooms", group: "Work", title: "Rooms", glyph: "door" },
    { id: "project:p1", group: "Projects", title: "Aurelian_v2", glyph: "prompt" },
    { id: "advanced", group: "More", title: "Advanced", glyph: "dots" },
  ],
  ...extra,
});

test("while Settings is open, the rail is its index: back, search, then the pages by group", () => {
  const { api, scroll, document } = loadSidebar();
  api.setState(sidebarState({ settings: index() }));
  assert.equal(document.documentElement.getAttribute("data-settings"), "open");
  const [back, search, ...groups] = scroll.children;
  assert.equal(back.className, "settings-back");
  assert.match(back.all().map((n) => n.textContent).join(""), /Back to work/);
  assert.equal(search.className, "settings-search");
  const input = search.all().find((n) => n.tagName === "INPUT");
  assert.equal(input.placeholder, "Search settings");
  const labels = groups.map((g) => g.all().find((n) => n.className === "title").textContent);
  assert.deepEqual(labels, ["You", "Work", "Projects", "More"]);
  const nav = scroll.all().filter((n) => n.className === "settings-nav");
  assert.deepEqual(nav.map((n) => n.getAttribute("aria-current")), ["false", "page", "false", "false", "false"]);
});

test("the index asks native: a page, a search, back to work", () => {
  const { api, scroll, messages } = loadSidebar();
  api.setState(sidebarState({ settings: index() }));
  const nav = scroll.all().filter((n) => n.className === "settings-nav");
  nav[2].dispatch("click");
  assert.deepEqual(messages.at(-1), { action: "settingsShowPage", page: "rooms" });
  const input = scroll.all().find((n) => n.tagName === "INPUT");
  input.value = "zoom";
  input.dispatch("input");
  assert.deepEqual(messages.at(-1), { action: "settingsSearch", query: "zoom" });
  const esc = input.dispatch("keydown", { key: "Escape" });
  assert.equal(esc.defaultPrevented, true);
  assert.equal(input.value, "", "the first Esc clears the search");
  assert.deepEqual(messages.at(-1), { action: "settingsSearch", query: "" });
  input.dispatch("keydown", { key: "Escape" });
  assert.deepEqual(messages.at(-1), { action: "settingsClose" }, "the second goes back to work");
  scroll.children[0].dispatch("click");
  assert.deepEqual(messages.at(-1), { action: "settingsClose" });
});

test("choosing a page ends the search; the search keeps its text across native's pushes", () => {
  const { api, scroll, document } = loadSidebar();
  api.setState(sidebarState({ settings: index() }));
  let input = scroll.all().find((n) => n.tagName === "INPUT");
  input.focus();
  input.value = "theme";
  api.setState(sidebarState({ settings: index(), revision: 2 }));
  const again = scroll.all().find((n) => n.tagName === "INPUT");
  assert.equal(again, input, "one field, kept");
  assert.equal(again.value, "theme");
  assert.equal(document.activeElement, again, "and its focus");
  scroll.all().filter((n) => n.className === "settings-nav")[0].dispatch("click");
  assert.equal(input.value, "");
  input.value = "left over";
  api.setState(sidebarState({ revision: 3 }));
  assert.equal(input.value, "", "closing Settings empties it for next time");
});

test("⌘F and Esc in the sidebar while Settings is open", () => {
  const { api, fire, messages, document, scroll } = loadSidebar();
  api.setState(sidebarState({ settings: index() }));
  const f = { key: "f", metaKey: true, ctrlKey: false, altKey: false, shiftKey: false, target: null, preventDefault() { this.prevented = true; } };
  fire("keydown", f);
  assert.equal(f.prevented, true);
  assert.equal(document.activeElement, scroll.all().find((n) => n.tagName === "INPUT"));
  fire("keydown", { key: "Escape", target: null, preventDefault() {} });
  assert.deepEqual(messages.at(-1), { action: "settingsClose" });
  api.focusSettingsSearch();
});

test("native's index is held to its shape; closed, the rail is the rail again", () => {
  const { api, scroll, document } = loadSidebar();
  api.setState(sidebarState({ settings: { open: true, page: 3, pages: [null, { title: "no id" },
    { id: "x", group: "Elsewhere", title: "", glyph: 7 }] } }));
  const nav = scroll.all().filter((n) => n.className === "settings-nav");
  assert.equal(nav.length, 1);
  assert.equal(nav[0].all().find((n) => n.className === "settings-nav-title").textContent, "x", "no title shows the id");
  const label = scroll.children[2].all().find((n) => n.className === "title").textContent;
  assert.equal(label, "More", "an unknown group is More");
  api.setState(sidebarState({ settings: { open: false, pages: [] }, revision: 5 }));
  assert.equal(document.documentElement.getAttribute("data-settings"), "closed");
  assert.equal(scroll.all().filter((n) => n.className === "settings-nav").length, 0);
});

test("the Plugins destination is gone from the sidebar; Settings has it", () => {
  const html = read("sources/Browser/Sidebar/sidebar.html");
  const ts = read("sources/Browser/Sidebar/sidebar.ts");
  assert.doesNotMatch(html, /pluginsDest/);
  assert.doesNotMatch(ts, /renderPluginsIndex|setDestination|RailDestination|mcpConnections/);
  assert.match(read("sources/Browser/Sidebar/sidebar.js"), /function renderSettingsIndex\(scroll\)/, "sidebar.js is rebuilt from sidebar.ts");
  const css = read("sources/Browser/Sidebar/sidebar.css");
  assert.match(css, /html\[data-settings="open"\] \.topbar,\nhtml\[data-settings="open"\] #toprail \{\n {2}display: none;/);
  assert.doesNotMatch(css, /\.rail-rule[^{]*\{[^}]*display:\s*none/, "the rule keeps its place");
});

// ── Plugins & MCP, now in Settings: the same truthful words ───────────────

const controller = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");
const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");

test("MCP rows say scope and configuration; sign-in state comes from Twin-Sparrow, never a token", () => {
  const plugins = controller.slice(controller.indexOf("private func pluginRows()"), controller.indexOf("private static let projectColours"));
  for (const word of ['"This folder"', '"User-wide"', '"Not in MCP config"', '"disabled"', '"invalid"', '"not listed"', '"listed"',
    '"key saved"', '"no saved key"', '"key unavailable"']) {
    assert.ok(plugins.includes(word), word);
  }
  // States are what Twin-Sparrow's `mcp status` reports (tests/aurelian_mcp_sign_in_test.mjs),
  // not a claim that a session is connected.
  assert.doesNotMatch(plugins, /connected|authorized|online/i);
  assert.match(plugins, /Sign in here; a running session picks it up on \/mcp reload\./);
  assert.match(plugins, /let issue = source\.settingsMcpIssue\(\)\n\s*if !issue\.isEmpty \{\n\s*note \+= " " \+ issue/, "a configuration error is said");
  assert.match(plugins, /key: "plugins\.mcp\.firecrawl"[\s\S]{0,200}control: \.action\("Manage Key…"\)/);
  assert.match(plugins, /key: "plugins\.mcp\.\\\(id\)"[\s\S]{0,160}control: \.info/,
    "a connection with nothing to sign in to is a fact, not a button");
  assert.match(plugins, /section: "TUI integrations",\s*title: "Pinterest",[\s\S]{0,200}\/pinterest status[\s\S]{0,80}control: \.info, meta: "TUI"/);
  assert.match(plugins, /control: \.action\("Run"\),\s*perform: \{ \[weak source\] in source\?\.settingsRunScript\(atPath: path\) \}/);
});

test("the rail keeps the inventory, reads no secrets, and runs only a listed script", () => {
  const inventory = method(rail, "- (NSArray<NSDictionary *> *)sidebarMcpConnections {");
  assert.doesNotMatch(inventory, /@"headers"|@"url"|kSecValueData/);
  assert.match(inventory, /iTermMcpMergeConfigAtPath\([\s\S]*@"user"[\s\S]*iTermMcpMergeConfigAtPath\([\s\S]*@"directory"/);
  assert.doesNotMatch(inventory, /sidebarPluginsSelected/, "read on demand, for Settings");
  assert.match(rail, /NSSecureTextField/);
  const state = method(rail, "- (void)pushSidebarStateNow {");
  assert.doesNotMatch(state, /mcpConnections|@"plugins"|@"destination"|kSecValueData/);
  assert.match(state, /@"settings": self\.sidebarSettings \?: @\{\},/);
  const run = method(rail, "- (void)settingsRunScriptAtPath:(NSString *)path {");
  assert.match(run, /for \(NSDictionary \*plugin in \[self sidebarDerivedPlugins\]\) \{\n\s*if \(\[plugin\[@"id"\] isEqual:path\] && \[plugin\[@"kind"\] isEqual:@"script"\]\)/);
  assert.match(rail, /@interface iTermWorkspaceRailView \(\) <WKScriptMessageHandler, WKNavigationDelegate, iTermWorkspaceSettingsPluginSource>/);
  assert.match(read("sources/TerminalView/PseudoTerminal.m"), /rail\.sidebarMcpDirectory = self\.currentSession\.currentLocalWorkingDirectory/);
});

// ── Native wiring ─────────────────────────────────────────────────────────

test("the rail takes only Settings' three requests, each bounded", () => {
  assert.match(rail, /\[action isEqualToString:@"settingsShowPage"\]\) \{[\s\S]{0,300}if \(page\.length && page\.length <= 300\) \{\n\s*\[self\.settingsDelegate workspaceRailView:self didRequestSettingsPage:page\];/);
  assert.match(rail, /\[action isEqualToString:@"settingsSearch"\]\) \{[\s\S]{0,300}if \(query\.length > 200\) \{\n\s*query = \[query substringToIndex:200\];/);
  assert.match(rail, /\[action isEqualToString:@"settingsClose"\]\) \{\n\s*\[self\.settingsDelegate workspaceRailViewDidRequestSettingsClose:self\];/);
  assert.doesNotMatch(rail, /isEqualToString:@"setDestination"\]|isEqualToString:@"pluginClick"\]|isEqualToString:@"refreshMcpConnections"\]/);
});

test("the gear opens Settings; its right-click keeps a short menu", () => {
  // The rail's own, after its right-click (the file has other views' mouseDown).
  const mouse = rail.slice(rail.indexOf("#pragma mark - Mouse\n\n- (void)rightMouseDown:(NSEvent *)event {"));
  const down = method(mouse, "- (void)mouseDown:(NSEvent *)event {");
  assert.match(down, /if \(event\.modifierFlags & NSEventModifierFlagControl\) \{\n\s*\[self showWorkspaceSettingsMenu\];\n\s*\} else \{[\s\S]{0,120}\[NSApp sendAction:@selector\(showWorkspaceSettings:\) to:nil from:self\];/);
  assert.match(method(mouse, "- (void)rightMouseDown:(NSEvent *)event {"), /NSPointInRect\(point, \[self settingsButtonFrame\]\)\) \{\n\s*\[self showWorkspaceSettingsMenu\];/);
  const menu = method(rail, "- (NSMenu *)workspaceSettingsMenu {");
  assert.match(menu, /for \(NSString \*look in iTermWorkspaceSettingsWindowLooks\(\)\)/);
  assert.match(menu, /\[menu addItem:\[self workspaceChromeZoomMenuItem\]\];/);
  assert.match(menu, /initWithTitle:@"Settings…"\s*action:@selector\(showWorkspaceSettings:\)\s*keyEquivalent:@","/);
  assert.doesNotMatch(rail, /workspaceHairlinesMenuItem|workspaceTransparencyMenuItem|workspaceScrollSpeedMenuItem|workspaceCursorStyleMenuItem/,
    "the long menu's rows live in Settings now");
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(method(pt, "- (IBAction)showWorkspaceSettings:(id)sender {"), /\[_contentView toggleWorkspaceSettingsAtPage:nil\];/);
  assert.match(pt, /\[_contentView hideWorkspaceLibrary\];\n\s*\[_contentView hideWorkspaceCreate\];\n\s*\[_contentView hideWorkspaceSettings\];/, "a chosen tab closes it");
  // ⌘, reaches it through the app delegate, which opens iTerm2's own when no window is open.
  assert.match(read("sources/MainMenu/MainMenu.xib"), /<menuItem title="Settings\.\.\." keyEquivalent="," identifier="Settings\.\.\." id="129">\s*<connections>\s*<action selector="showWorkspaceSettings:"/);
});

test("Settings, the Library and the brief never show at once; a page must be Settings' own", () => {
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(method(root, "- (void)showWorkspaceLibraryInDirectory:"), /\[self hideWorkspaceSettings\];/);
  assert.match(method(root, "- (void)showWorkspaceCreateWithProjects:"), /\[self hideWorkspaceSettings\];/);
  const show = method(root, "- (void)showWorkspaceSettingsAtPage:(NSString *)page {");
  assert.match(show, /\[self hideWorkspaceLibrary\];\n\s*\[self hideWorkspaceCreate\];/);
  assert.match(show, /if \(page\.length && \[controller hasPage:page\]\)/);
  assert.match(show, /\[self railIconStripExpandLabeledRail\];/, "the index needs the labeled rail");
  for (const signature of ["- (void)settingsView:(iTermWorkspaceSettingsView *)view didRequestPage:(NSString *)page {",
    "- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didRequestSettingsPage:(NSString *)page {"]) {
    assert.match(method(root, signature), /hasPage:page\]\) \{\n\s*\[self showWorkspaceSettingsPage:page\];/, signature);
  }
  assert.match(method(root, "- (void)settingsViewDidRequestSearch:(iTermWorkspaceSettingsView *)view {"),
    /\[self\.window makeKeyWindow\];\n\s*\[self\.workspaceRailView focusSidebarSettingsSearch\];/);
  assert.match(method(root, "- (void)layoutWorkspaceSettings {"), /NSMakeRect\(\[self workspaceRailWidth\],/);
  assert.match(method(root, "- (void)railIconStripDidSelectPlugins:(NSView *)strip {"), /showWorkspaceSettingsAtPage:@"plugins"/);
  assert.match(method(root, "- (void)railIconStripDidRequestSettings:(NSView *)strip fromButton:(NSButton *)button {"), /toggleWorkspaceSettingsAtPage:@"appearance"/);
});

test("the page may only ask; each message is checked before anything acts", () => {
  const view = read("sources/Aurelian/Settings/iTermWorkspaceSettingsView.swift");
  const actions = [...view.matchAll(/case "([a-zA-Z]+)":/g)].map((m) => m[1]);
  assert.deepEqual(actions, ["ready", "close", "showPage", "search", "set", "perform"]);
  assert.match(view, /guard let id = body\["page"\] as\? String, controller\.hasPage\(id\)/);
  assert.match(view, /decisionHandler\(isPage \? \.allow : \.cancel\)/, "the panel never navigates");
  assert.match(view, /message\.frameInfo\.isMainFrame/);
  assert.match(view, /flags == \.command, event\.charactersIgnoringModifiers\?\.lowercased\(\) == "f"/, "⌘F finds a setting, not text");
  assert.match(controller, /let refusal = iTermWorkspaceSettingsModel\.apply\(value, key: key, in: rows\(\)\)/);
  assert.match(controller, /let refusal = iTermWorkspaceSettingsModel\.perform\(key: key, in: rows\(\)\)/);
});

test("every value keeps its one owner", () => {
  const access = read("sources/TerminalView/iTermWorkspaceSettingsAccess.h");
  const names = [...access.matchAll(/^[A-Za-z][^\n(]*\b(iTermWorkspaceSettings\w+)\(/gm)].map((m) => m[1]);
  assert.ok(names.length >= 15, `${names.length} accessors`);
  for (const name of names) {
    assert.match(rail, new RegExp(`\\b${name}\\([^)]*\\) \\{`), `${name} is defined beside its owner`);
  }
  assert.match(method(rail, "void iTermWorkspaceSettingsSetWindowLook(NSString *look) {"), /iTermWorkspaceSetPairedTheme\(look\);/);
  assert.match(method(rail, "NSString *iTermWorkspaceSettingsWindowLook(void) {"),
    /\[appearance isEqualToString:iTermWorkspaceChromeThemeMaterialLight\] &&\s*\[terminal isEqualToString:iTermWorkspaceMainViewThemeWhite\]/);
  assert.match(read("sources/iTerm2SharedARC-Bridging-Header.h"), /#import "iTermWorkspaceSettingsAccess\.h"/);
  // The brief's agent and each agent's command are the keys the brief and the rail already read.
  assert.match(controller, /briefAgentDefaultsKey = "NoSyncAurelianBriefAgent"/);
  assert.match(controller, /let key = "NoSyncAurelianAgentCommand\.\\\(agent\.id\)"/);
  assert.match(read("sources/TerminalView/PseudoTerminal.m"), /@"NoSyncAurelianAgentCommand\.%@"/);
  const brief = read("sources/Browser/Create/iTermCreateBriefView.swift");
  assert.match(brief, /forName: iTermWorkspaceSettingsController\.briefAgentDidChangeNotification/, "an open brief follows");
  // Only what works: no row for a setting nothing reads.
  assert.doesNotMatch(controller, /completion notification|base branch|setup script/i);
});

test("Settings' files are built and bundled", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["workspace-settings.html", "workspace-settings.css", "workspace-settings.js"]) {
    assert.equal(project.split(`/* ${name} in Resources */,`).length - 1, 3, `${name} in three resource phases`);
  }
  for (const name of ["iTermWorkspaceSettingsModel.swift", "iTermWorkspaceSettingsController.swift", "iTermWorkspaceSettingsView.swift"]) {
    assert.equal(project.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled once`);
  }
  assert.match(project, /A6F1SET00000000000000021 \/\* Settings \*\/ = \{\s*isa = PBXGroup;/);
});

test("Background: the chat's papers as tiles, each wearing its own grain, under the row's words", () => {
  const { api, page, posted } = bootPage();
  const papers = ["none", "stipple", "felt", "washi", "inkstone"];
  api.setState(state({ rows: [
    row("appearance.background", { title: "Background", control: "papers", value: "washi",
      options: papers.map((value) => ({ value, title: value === "none" ? "None" : value[0].toUpperCase() + value.slice(1) })) }),
  ] }));
  const background = rowTitled(page, "Background");
  assert.ok(background.className.split(" ").includes("row-stacked"), "the tiles want the page's width");
  const tiles = byClass(page, "paper-tile");
  assert.deepEqual(tiles.map((t) => t.find((n) => n.className === "paper-label").textContent), ["None", "Stipple", "Felt", "Washi", "Inkstone"]);
  assert.deepEqual(tiles.map((t) => t.find((n) => n.className.startsWith("paper-plate")).dataset.paper), [undefined, "stipple", "felt", "washi", "inkstone"],
    "None wears no paper");
  assert.deepEqual(tiles.map((t) => t.getAttribute("aria-pressed")), ["false", "false", "false", "true", "false"]);
  posted.length = 0;
  tiles[4].dispatch("click");
  assert.deepEqual(posted, [{ action: "set", key: "appearance.background", value: "inkstone" }], "native sets it");
  const css = read("sources/Browser/WorkspaceSettings/workspace-settings.css");
  assert.match(css, /\.look-sumi \.look-plate \{ background: #f0f0f0; border-color: #d9d9d9; \}/);
  assert.match(read("sources/Browser/WorkspaceSettings/workspace-settings.ts"), /case "papers": control\.appendChild\(papersControl\(row\)\); break;/);
});
