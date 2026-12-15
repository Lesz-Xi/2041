// Drag-to-reorder (Projects, Recents) and the paired Graphite/Carbon themes in
// the sidebar page, plus the native invariants they rely on.
// Run: node --test tests/aurelian_sidebar_reorder_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

class FakeClassList {
  constructor() { this.names = new Set(); }
  add(name) { this.names.add(name); }
  remove(name) { this.names.delete(name); }
  contains(name) { return this.names.has(name); }
}

class FakeElement {
  constructor(tagName) {
    this.tagName = tagName.toUpperCase();
    this.className = "";
    this.dataset = {};
    this.style = {
      transform: "",
      values: new Map(),
      setProperty(name, value) { this.values.set(name, value); },
    };
    this.classList = new FakeClassList();
    this.listeners = new Map();
    this.children = [];
    this.attributes = new Map();
    this.clientWidth = 0;
    this.textContent = "";
    this.rect = { left: 0, top: 0, width: 200, height: 10, bottom: 10 };
  }
  addEventListener(type, listener) {
    const listeners = this.listeners.get(type) ?? [];
    listeners.push(listener);
    this.listeners.set(type, listeners);
  }
  dispatch(type, event) {
    for (const listener of this.listeners.get(type) ?? []) listener(event);
  }
  appendChild(child) { this.children.push(child); return child; }
  replaceChildren() { this.children = []; }
  querySelectorAll() { return []; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  getBoundingClientRect() { return this.rect; }
  setPointerCapture() {}
  closest() { return null; }
  focus() {}
  select() {}
}

function loadSidebar() {
  const messages = [];
  const documentListeners = new Map();
  const scroll = new FakeElement("div");
  scroll.scrollTop = 0;
  scroll.rect = { left: 0, top: 0, width: 240, height: 800, bottom: 800 };
  const document = {
    activeElement: null,
    documentElement: new FakeElement("html"),
    addEventListener(type, listener) {
      const listeners = documentListeners.get(type) ?? [];
      listeners.push(listener);
      documentListeners.set(type, listeners);
    },
    createElement: (tagName) => new FakeElement(tagName),
    getElementById: (id) => (id === "scroll" ? scroll : null),
    querySelectorAll: () => [],
  };
  const timers = [];
  const window = {
    webkit: { messageHandlers: { sidebar: { postMessage: (message) => messages.push(message) } } },
  };
  const context = vm.createContext({
    console,
    document,
    window,
    requestAnimationFrame: (callback) => callback(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} },
    setTimeout: (callback) => { timers.push(callback); return timers.length; },
    clearTimeout: () => {},
  });
  vm.runInContext(
    readFileSync(new URL("../sources/Browser/Sidebar/sidebar.js", import.meta.url), "utf8"),
    context,
    { filename: "sidebar.js" },
  );
  messages.length = 0;
  const fire = (type, event) => {
    for (const listener of documentListeners.get(type) ?? []) listener(event);
  };
  return { context, document, scroll, messages, fire, timers };
}

function row(id, extra = {}) {
  return { id, title: id, subtitle: `~/${id}`, kind: "shell", live: true, ...extra };
}

function project(id, extra = {}) {
  return { id, title: id, collapsed: true, pinned: false, kind: "local", items: [], ...extra };
}

function state(overrides = {}) {
  return {
    theme: "dark",
    primaryActions: [],
    projects: [project("alpha"), project("beta"), project("gamma")],
    unfiled: [row("s1"), row("s2"), row("s3")],
    nodesFilter: "all",
    ...overrides,
  };
}

// Project sections are direct children of #scroll; Recents rows live inside
// the last section. Each unit gets a 40px slot so midpoints are predictable.
function layout(scroll) {
  const projects = scroll.children.filter((node) => node.getAttribute("data-reorder") === "projects");
  const recentsSection = scroll.children[scroll.children.length - 1];
  const recents = recentsSection.children.filter((node) => node.getAttribute("data-reorder") === "recents");
  projects.forEach((node, i) => { node.rect = { left: 0, top: 100 + i * 40, width: 200, height: 36, bottom: 136 + i * 40 }; });
  recents.forEach((node, i) => { node.rect = { left: 0, top: 400 + i * 40, width: 200, height: 36, bottom: 436 + i * 40 }; });
  return { projects, recents };
}

function titleOf(unit) {
  // Project section → header → title span; Recents row → .rtext → .rtitle.
  const header = unit.children[0];
  const titleNode = header.children.find((child) => child.className === "title")
    ?? unit.children.find((child) => child.className === "rtext")?.children[0];
  return titleNode?.textContent;
}

function pointer(clientY, extra = {}) {
  return { button: 0, pointerId: 7, clientY, target: null, preventDefault() {}, ...extra };
}

test("pure ordering helpers", () => {
  const { context } = loadSidebar();
  assert.deepEqual([...context.movedIds(["a", "b", "c"], 0, 2)], ["b", "c", "a"]);
  assert.deepEqual([...context.movedIds(["a", "b", "c"], 2, 0)], ["c", "a", "b"]);
  // Midpoints 18, 58, 98: a centre past 58 but short of 98 lands at index 1.
  assert.equal(context.reorderTargetIndex([18, 58, 98], 0, 70), 1);
  assert.equal(context.reorderTargetIndex([18, 58, 98], 0, 120), 2);
  assert.equal(context.reorderTargetIndex([18, 58, 98], 2, 0), 0);
  const ordered = context.rowsInOrder([{ id: "a" }, { id: "b" }, { id: "new" }], ["b", "a"]);
  assert.deepEqual(ordered.map((r) => r.id), ["b", "a", "new"]);
  assert.equal(context.sharesOrder([{ id: "b" }, { id: "x" }, { id: "a" }], ["b", "a", "gone"]), true);
  assert.equal(context.sharesOrder([{ id: "a" }, { id: "b" }], ["b", "a"]), false);
});

test("dragging a project header reports the new unpinned order once and shows it at once", () => {
  const { context, document, scroll, messages, fire } = loadSidebar();
  context.window.AurelianSidebar.setState(state());
  const { projects } = layout(scroll);
  assert.equal(projects.length, 3);

  const header = projects[0].children[0];
  header.dispatch("pointerdown", pointer(118, { target: header }));
  fire("pointermove", pointer(120)); // under the 4px threshold: still a click
  assert.equal(document.documentElement.classList.contains("reordering"), false);
  fire("pointermove", pointer(208)); // centre 118+90 passes gamma's midpoint (198)
  assert.equal(document.documentElement.classList.contains("reordering"), true);
  assert.equal(projects[0].style.transform, "translateY(90px)");
  assert.equal(projects[1].style.transform, "translateY(-40px)");

  // A background push mid-drag must not rebuild the list under the pointer.
  context.window.AurelianSidebar.setState(state({ revision: 2 }));
  assert.equal(scroll.children.includes(projects[0]), true);

  fire("pointerup", pointer(208));
  assert.deepEqual(messages.map((m) => m.action), ["reorderSidebar"]);
  assert.equal(messages[0].section, "projects");
  assert.deepEqual([...messages[0].ids], ["beta", "gamma", "alpha"]);
  assert.equal(document.documentElement.classList.contains("reordering"), false);

  // Re-rendered optimistically in the new order before native echoes it.
  const rendered = scroll.children.filter((n) => n.getAttribute("data-reorder") === "projects");
  assert.deepEqual(rendered.map(titleOf), ["beta", "gamma", "alpha"]);

  // The click that ends the drag is swallowed, so the header does not collapse.
  let stopped = false;
  fire("click", { stopPropagation() { stopped = true; }, preventDefault() {} });
  assert.equal(stopped, true);
});

test("a press without movement stays a click; Escape cancels a drag without reporting", () => {
  const { context, scroll, messages, fire } = loadSidebar();
  context.window.AurelianSidebar.setState(state());
  let { recents } = layout(scroll);
  assert.equal(recents.length, 3);

  recents[0].dispatch("pointerdown", pointer(418, { target: recents[0] }));
  fire("pointerup", pointer(419));
  recents[0].dispatch("click", {});
  assert.deepEqual(messages.map((m) => m.action), ["rowClick"]);

  messages.length = 0;
  ({ recents } = layout(scroll));
  recents[2].dispatch("pointerdown", pointer(498, { target: recents[2] }));
  fire("pointermove", pointer(420));
  fire("keydown", { key: "Escape", preventDefault() {} });
  fire("pointerup", pointer(420));
  assert.deepEqual(messages, []);
  assert.equal(recents[2].style.transform, "");
});

test("dragging a Recents row reports session GUIDs in the new order", () => {
  const { context, scroll, messages, fire } = loadSidebar();
  context.window.AurelianSidebar.setState(state());
  const { recents } = layout(scroll);
  recents[2].dispatch("pointerdown", pointer(498, { target: recents[2] }));
  fire("pointermove", pointer(410)); // centre 498-88 = 410, above s1's midpoint (418)
  fire("pointerup", pointer(410));
  assert.deepEqual(messages.map((m) => [m.action, m.section, [...m.ids]]),
    [["reorderSidebar", "recents", ["s3", "s1", "s2"]]]);
});

test("pinned projects and a single row are not draggable", () => {
  const { context, scroll } = loadSidebar();
  context.window.AurelianSidebar.setState(state({
    projects: [project("pinned", { pinned: true }), project("solo")],
    unfiled: [row("only")],
  }));
  const all = [];
  const walk = (node) => { all.push(node); node.children.forEach(walk); };
  scroll.children.forEach(walk);
  assert.ok(all.some((n) => n.className === "rtext"), "the single Recents row rendered");
  assert.deepEqual(all.filter((n) => n.getAttribute("data-reorder")), []);
});

test("paired themes reach the page and keep the dark contrast floor", () => {
  const { context, document } = loadSidebar();
  for (const theme of ["graphite", "carbon", "light", "dark"]) {
    context.window.AurelianSidebar.setState(state({ theme }));
    assert.equal(document.documentElement.getAttribute("data-theme"), theme);
  }
  context.window.AurelianSidebar.setState(state({ theme: "sepia" }));
  assert.equal(document.documentElement.getAttribute("data-theme"), "dark");
  for (const color of ["#000000", "#5fa3f8", "#787878"]) {
    assert.equal(context.markerColorForTheme(color, "graphite"), context.markerColorForTheme(color, "dark"));
    assert.equal(context.markerColorForTheme(color, "carbon"), context.markerColorForTheme(color, "dark"));
  }
  const css = readFileSync(new URL("../sources/Browser/Shared/tokens.css", import.meta.url), "utf8") +
    readFileSync(new URL("../sources/Browser/Sidebar/sidebar.css", import.meta.url), "utf8");
  assert.match(css, /\[data-theme="graphite"\]\s*\{[^}]*--sb-ink: rgba\(221, 220, 218/);
  // Carbon follows Conductor's sidebar: warm quiet ink and a #2E2B28-tone plate.
  assert.match(css, /\[data-theme="carbon"\]\s*\{[^}]*--sb-ink: rgba\(225, 222, 218, 0\.87\)/);
  assert.match(css, /\[data-theme="carbon"\]\s*\{[^}]*--sb-selected: rgba\(255, 250, 244, 0\.05\)/);
  const paired = readFileSync(new URL("../sources/TerminalView/iTermWorkspacePairedTheme.m", import.meta.url), "utf8");
  assert.match(paired, /CarbonRamp = \{[^}]*\.rail = 0x23211E,[^}]*\.card = 0x2E2B28,/);
  assert.match(css, /@media \(prefers-reduced-motion: reduce\)\s*\{\s*html\.reordering \[data-reorder\]/);
});

const NATIVE_THEME_FILES = [
  "sources/TerminalView/iTermWorkspaceRailView.m",
  "sources/TerminalView/iTermRootTerminalView.m",
  "sources/TerminalView/iTermWorkspaceFilesTreeView.m",
  "sources/PTYSession/PTYSession.m",
  "sources/SessionCreation/iTermSessionFactory.m",
];

test("every copied dark/valid theme predicate also accepts the paired themes", () => {
  // Each file keeps its own copy of these predicates. A copy that misses the
  // paired themes would draw Graphite or Carbon as a light theme.
  for (const path of NATIVE_THEME_FILES) {
    const source = readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
    const disjunctions = [
      ...source.matchAll(/\|\|\s*\[theme isEqualToString:(?:iTermWorkspaceMainViewThemeBlack|iTermWorkspaceChromeThemeMaterialDark|@"material-dark")\]/g),
    ];
    assert.ok(disjunctions.length > 0, `${path}: no theme predicates found`);
    for (const match of disjunctions) {
      const after = source.slice(match.index + match[0].length, match.index + match[0].length + 60);
      assert.match(after, /^\s*\|\|\s*iTermWorkspaceThemeIsPaired\(theme\)/,
        `${path}: predicate at offset ${match.index} omits the paired themes`);
    }
  }
});

test("native bridge validates reorder input and applies the stored Recents order", () => {
  const rail = readFileSync(new URL("../sources/TerminalView/iTermWorkspaceRailView.m", import.meta.url), "utf8");
  assert.match(rail, /\[action isEqualToString:@"reorderSidebar"\]\) \{\s*\[self handleSidebarReorderMessage:msg\];/);
  assert.match(rail, /!\[section isEqualToString:@"projects"\] &&\s*!\[section isEqualToString:@"recents"\] &&\s*!\[section isEqualToString:@"rooms"\]/);
  assert.match(rail, /identifiers\.count != ids\.count/);
  assert.match(rail, /ids\.count < 2 \|\| ids\.count > kMaxReorderIdentifiers/);

  const terminal = readFileSync(new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url), "utf8");
  assert.match(terminal, /unfiledItems:\[self workspaceSidebarRowsInRecentsOrder:unfiled\]/);
  assert.match(terminal, /if \(\[controller sessionWithGUID:guid\]\) \{/);
  assert.match(terminal, /reorderProjectsWithIdentifiers:identifiers/);
});
