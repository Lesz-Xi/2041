// The Library (plan P4): the sidebar's search icon opens every Twin-Sparrow
// arc, read from Twin-Sparrow's session index, in a child window of its own.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
/** Values made inside the page's vm realm, as plain data for strict comparison. */
const plain = (value) => JSON.parse(JSON.stringify(value));
const libraryJs = read("sources/Browser/Library/library.js");

/** The body of one Objective-C method, from its signature to the next method. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const next = source.indexOf("\n- (", start + signature.length);
  return source.slice(start, next === -1 ? undefined : next);
}

function model() {
  const context = vm.createContext({});
  vm.runInContext(libraryJs, context, { filename: "library.js" });
  return context.AurelianLibraryModel;
}

const arc = (id, extra = {}) => ({
  id,
  path: `/s/--p--/${id}.jsonl`,
  cwd: "/Users/lesz/Developer/p",
  project: "p",
  created: "2026-10-30T05:00:00.000Z",
  modified: "2026-10-30T06:00:00.000Z",
  sizeBytes: 10,
  mtimeMs: 1,
  prompts: 2,
  messages: 4,
  kind: "arc",
  recall: { goal: `The goal of ${id}`, lastAsk: `Last ask of ${id}`, files: [] },
  searchText: "",
  ...extra,
});
const index = (entries, version = 1) => JSON.stringify({ version, generatedAt: "", entries });

test("reads the index: newest first, removed arcs out, malformed entries dropped and counted", () => {
  const { parseLibraryIndex } = model();
  const state = parseLibraryIndex(index([
    arc("old", { modified: "2026-10-28T06:00:00.000Z" }),
    arc("new", { modified: "2026-10-30T09:00:00.000Z" }),
    arc("held", { removedAt: "2026-10-30T10:00:00.000Z" }),
    { id: "broken" },
    arc("bad-kind", { kind: "chat" }),
    arc("bad-files", { recall: { files: [1] } }),
  ]));
  assert.equal(state.kind, "ready");
  assert.deepEqual(plain(state.arcs.map((a) => a.id)), ["new", "old"]);
  assert.equal(state.dropped, 3);
});

test("never guesses at an index it cannot read", () => {
  const { parseLibraryIndex } = model();
  assert.equal(parseLibraryIndex("{ not json").kind, "corrupt");
  assert.equal(parseLibraryIndex("null").kind, "corrupt");
  assert.equal(parseLibraryIndex(JSON.stringify({ version: 1 })).kind, "corrupt");
  assert.equal(parseLibraryIndex(index([], 0)).kind, "corrupt");
  assert.equal(parseLibraryIndex(index([arc("a")], 2)).kind, "newer");
});

test("names an arc by Chief's name, else its goal; its second line says where it left off", () => {
  const { arcTitle, arcRecallLine } = model();
  assert.equal(arcTitle(arc("a", { name: "Scroll bug" })), "Scroll bug");
  assert.equal(arcTitle(arc("a")), "The goal of a");
  assert.equal(arcTitle(arc("a", { recall: { files: [] } })), "No prompt");
  assert.equal(arcRecallLine(arc("a")), "Last ask of a");
  assert.equal(arcRecallLine(arc("a", { recall: { lastReply: "Done.", files: [] } })), "Done.");
  assert.equal(arcRecallLine(arc("a", { kind: "greeting" })), "Greeting only");
  assert.equal(arcRecallLine(arc("a", { kind: "command-only", prompts: 0 })), "No prompt");
});

test("ages read as /resume reads them", () => {
  const { arcAge } = model();
  const now = new Date("2026-10-30T12:00:00.000Z");
  const ago = (ms) => new Date(now.getTime() - ms).toISOString();
  assert.equal(arcAge(ago(10_000), now), "now");
  assert.equal(arcAge(ago(7 * 60_000), now), "7m");
  assert.equal(arcAge(ago(3 * 3_600_000), now), "3h");
  assert.equal(arcAge(ago(2 * 86_400_000), now), "2d");
  assert.equal(arcAge(ago(21 * 86_400_000), now), "3w");
  assert.equal(arcAge(ago(120 * 86_400_000), now), "4mo");
  assert.equal(arcAge(ago(400 * 86_400_000), now), "1y");
  assert.equal(arcAge("not a date", now), "");
});

test("each state says what it is, and none pretends", () => {
  const { statusText, countText } = model();
  assert.match(statusText({ kind: "missing" }), /twin-sparrow library index/);
  assert.match(statusText({ kind: "corrupt" }), /damaged/);
  assert.match(statusText({ kind: "newer" }), /newer Twin-Sparrow/);
  assert.equal(statusText({ kind: "unreadable", reason: "it is larger than 64 MB" }),
    "The library index could not be read: it is larger than 64 MB");
  assert.equal(statusText({ kind: "ready", arcs: [], dropped: 0 }), "No arcs yet.");
  assert.equal(statusText({ kind: "ready", arcs: [arc("a")], dropped: 0 }), "");
  assert.equal(statusText({ kind: "waiting" }), "");
  assert.equal(countText({ kind: "ready", arcs: [arc("a")], dropped: 0 }), "1 arc");
  assert.equal(countText({ kind: "ready", arcs: Array.from({ length: 1705 }, (_, i) => arc(`a${i}`)), dropped: 0 }), "1,705 arcs");
  assert.equal(countText({ kind: "missing" }), "");
});

/** library.js against a small stand-in DOM: what native would see and send. */
function page() {
  const messages = [];
  const listeners = new Map();
  const element = (id) => ({
    id, textContent: "", hidden: false, className: "", children: [],
    append(...nodes) { this.children.push(...nodes); },
    replaceChildren(fragment) { this.children = fragment ? [...fragment.children] : []; },
    focus() { this.focused = true; },
  });
  const elements = new Map(["library", "count", "status", "arcs"].map((id) => [id, element(id)]));
  const style = new Map();
  const document = {
    documentElement: { dataset: {}, style: { setProperty: (key, value) => style.set(key, value) } },
    getElementById: (id) => elements.get(id) ?? null,
    createDocumentFragment: () => element("fragment"),
    createElement: (tag) => ({ ...element(tag), tagName: tag }),
    addEventListener: (type, listener) => listeners.set(type, [...(listeners.get(type) ?? []), listener]),
  };
  const context = vm.createContext({
    document,
    webkit: { messageHandlers: { library: { postMessage: (message) => messages.push(message) } } },
  });
  context.window = context;
  vm.runInContext(libraryJs, context, { filename: "library.js" });
  const key = (event) => {
    let prevented = false;
    for (const listener of listeners.get("keydown") ?? []) {
      listener({ isComposing: false, preventDefault: () => { prevented = true; }, ...event });
    }
    return prevented;
  };
  return { api: context.AurelianLibrary, document, elements, messages, style, key };
}

test("the page says it is ready, and Esc asks native to close it", () => {
  const { messages, key } = page();
  assert.deepEqual(plain(messages), [{ action: "ready" }]);
  assert.equal(key({ key: "Escape", isComposing: true }), false, "an IME composition keeps its Esc");
  assert.equal(key({ key: "Escape" }), true);
  assert.equal(key({ key: "a" }), false);
  assert.deepEqual(plain(messages), [{ action: "ready" }, { action: "close" }]);
});

test("the page lists what the index holds and says what it cannot show", () => {
  const { api, elements } = page();
  api.setIndex(index([arc("a"), arc("hi", { kind: "greeting", modified: "2026-10-29T06:00:00.000Z" })]));
  const rows = elements.get("arcs").children;
  assert.equal(rows.length, 2);
  assert.equal(rows[0].className, "arc");
  assert.equal(rows[1].className, "arc arc--quiet");
  assert.equal(rows[0].children[0].textContent, "The goal of a");
  assert.equal(elements.get("count").textContent, "2 arcs");
  assert.equal(elements.get("status").hidden, true);

  api.setIndexState("missing");
  assert.equal(elements.get("arcs").children.length, 0);
  assert.equal(elements.get("status").hidden, false);
  assert.match(elements.get("status").textContent, /twin-sparrow library index/);
  api.setIndexState("unreadable", "it is not UTF-8 text");
  assert.match(elements.get("status").textContent, /it is not UTF-8 text$/);
  api.setIndex("{ torn");
  assert.match(elements.get("status").textContent, /damaged/);
});

test("the page takes the sidebar's four themes and nothing else", () => {
  const { api, document, style } = page();
  api.setAppearance({ theme: "carbon", zoom: 1.1, hairlines: true, lane: 52 });
  assert.equal(document.documentElement.dataset.theme, "carbon");
  assert.equal(document.documentElement.dataset.hairlines, "on");
  assert.equal(style.get("--sb-zoom"), "1.1");
  assert.equal(style.get("--lib-lane"), "52px");
  api.setAppearance({ theme: "<script>", zoom: -1, hairlines: false, lane: Number.NaN });
  assert.equal(document.documentElement.dataset.theme, "dark");
  assert.equal(style.get("--sb-zoom"), "1");
  assert.equal(style.get("--lib-lane"), "0px");
});

test("the search icon opens the Library; Open Quickly keeps ⌘⇧O", () => {
  const terminal = read("sources/TerminalView/PseudoTerminal.m");
  const search = method(terminal, "- (void)workspaceRailViewDidRequestSearch:(iTermWorkspaceRailView *)railView {");
  assert.match(search, /\[_contentView toggleWorkspaceLibrary\];/);
  assert.doesNotMatch(search, /OpenQuickly/);
  const menu = read("sources/MainMenu/MainMenu.xib");
  assert.match(menu, /<menuItem title="Open Quickly" keyEquivalent="O"[^>]*>\s*<connections>\s*<action selector="openQuickly:"/);
  // Choosing a terminal tab closes the Library, so the tab is what you see.
  assert.match(terminal, /restoreWorkspaceSidecarFromExpandedModeForTerminalTabSelection\];\n[^\n]*\n\s*\[_contentView hideWorkspaceLibrary\];/);
});

test("the Library takes the expanded sidecar's place in its own child window, and gives it back untouched", () => {
  // The root view's own methods: the sidecar view in the same file has some of the same names.
  const file = read("sources/TerminalView/iTermRootTerminalView.m");
  const root = file.slice(file.indexOf("@implementation iTermRootTerminalView {"));
  const layout = method(root, "- (void)layoutWorkspaceSidecar {");
  // While it shows, the sidecar's panel steps out and the column draws nothing.
  assert.match(layout, /if \(libraryShowing \|\| _workspaceDesignLabBackFaceActive \|\| sidecarWidth <= 0 \|\| !parentWindow\) \{\n\s*\[self detachWorkspaceSidecarWindow\];/);
  assert.match(layout, /\[self layoutWorkspaceLibrary\];/);
  const place = method(root, "- (void)layoutWorkspaceLibrary {");
  assert.match(place, /NSMakeRect\(\[self workspaceRailWidth\],\s*0,\s*\[self workspaceSidecarExpandedWidth\] \+ seamCoverWidth,\s*NSHeight\(self\.bounds\)\)/);
  assert.match(place, /addChildWindow:panel ordered:NSWindowAbove/);
  // Its own panel, of the sidecar's class, so menu shortcuts still reach the terminal window.
  assert.match(method(root, "- (NSWindow *)workspaceLibraryWindow {"), /\[iTermWorkspaceSidecarPanel alloc\]/);
  // Showing and hiding never touch the sidecar's mode, width or expansion.
  for (const signature of ["- (void)showWorkspaceLibrary {", "- (void)hideWorkspaceLibrary {"]) {
    assert.doesNotMatch(method(root, signature), /workspaceSidecarExpanded|selectedModeIndex|workspaceSidecarPreferredWidth/);
  }
  // Closing returns keyboard focus to what had it.
  assert.match(method(root, "- (void)hideWorkspaceLibrary {"), /makeFirstResponder:previous/);
  // The index is read only while the Library shows, and a closed window lets go.
  assert.match(method(root, "- (void)showWorkspaceLibrary {"), /startObservingIndex/);
  assert.match(method(root, "- (void)hideWorkspaceLibrary {"), /stopObservingIndex/);
  assert.match(method(root, "- (void)shutdown {"), /stopObservingIndex\];\n\s*\[self detachWorkspaceLibraryWindow\];/);
  // Theme and Transparency follow the sidebar's.
  assert.match(method(root, "- (void)workspaceMainViewThemeDidChange:(NSNotification *)notification {"), /updateWorkspaceLibraryAppearance/);
  assert.match(method(root, "- (void)workspaceTransparencyDidChange:(NSNotification *)notification {"), /updateWorkspaceLibraryAppearance/);
  // Opaque exactly as the sidecar's panel is: unless Transparency is on.
  assert.match(method(root, "- (void)updateWorkspaceLibraryAppearance {"), /opaque = \(iTermWorkspaceTransparencyPercentForWindow\(self\.window\) <= 0\.0\)/);
});

test("native reads the index off the main thread and trusts nothing the page sends", () => {
  const source = read("sources/Browser/Library/iTermSessionLibraryIndexSource.swift");
  assert.match(source, /private func readNow\(\) \{\n\s*dispatchPrecondition\(condition: \.onQueue\(queue\)\)/);
  assert.match(source, /qos: \.utility/);
  // The folder is watched, since the file is replaced, never edited.
  assert.match(source, /open\(folder, O_EVTONLY\)/);
  assert.match(source, /maximumBytes = 64 \* 1024 \* 1024/);
  const view = read("sources/Browser/Library/iTermSessionLibraryView.swift");
  // Two messages only: ready and close. Nothing the page sends acts on a session.
  const receive = view.slice(view.indexOf("fileprivate func receive"), view.indexOf("private func apply"));
  assert.deepEqual([...receive.matchAll(/case "([a-z]+)":/g)].map((m) => m[1]), ["ready", "close"]);
  assert.match(receive, /message\.frameInfo\.isMainFrame/);
  // The page never navigates the panel anywhere else.
  assert.match(view, /decisionHandler\(isPage \? \.allow : \.cancel\)/);
  // The index text is an argument, never spliced into script source.
  assert.match(view, /setIndex\(text\)", arguments: \["text": text\]/);
  // The view is not its own message handler, so a closed window frees it.
  assert.match(view, /weak var view: iTermSessionLibraryView\?/);
});

test("one token source for the sidebar and the Library, loaded first", () => {
  const tokens = read("sources/Browser/Shared/tokens.css");
  for (const theme of ["light", "dark", "graphite", "carbon"]) {
    assert.match(tokens, new RegExp(`\\[data-theme="${theme}"\\]`));
  }
  assert.doesNotMatch(read("sources/Browser/Sidebar/sidebar.css"), /\[data-theme="/);
  assert.match(read("sources/Browser/Sidebar/sidebar.html"),
    /<link rel="stylesheet" href="tokens\.css" \/>\n\s*<link rel="stylesheet" href="sidebar\.css" \/>/);
  assert.match(read("sources/Browser/Library/library.html"),
    /<link rel="stylesheet" href="tokens\.css" \/>\n\s*<link rel="stylesheet" href="library\.css" \/>/);
});

test("the bundle carries the Library wherever it carries the sidebar", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  const count = (pattern) => project.split(pattern).length - 1;
  const sidebarPhases = count("/* sidebar.js in Resources */,");
  assert.equal(sidebarPhases, 3);
  for (const name of ["library.html", "library.css", "library.js", "tokens.css"]) {
    assert.equal(count(`/* ${name} in Resources */,`), sidebarPhases, name);
  }
  // The Swift sources build where the sidecar's own Swift does.
  for (const name of ["iTermSessionLibraryView.swift", "iTermSessionLibraryIndexSource.swift"]) {
    assert.match(project, new RegExp(`iTermSidecarBrowserAdapter\\.swift in Sources \\*/,\\n(?:\\t+\\w+ /\\* \\w+\\.swift in Sources \\*/,\\n)*\\t+\\w+ /\\* ${name.replace(".", "\\.")} in Sources \\*/,`), name);
  }
});
