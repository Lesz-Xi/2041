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
  assert.equal(countText(1), "1 arc");
  assert.equal(countText(1705), "1,705 arcs");
});

test("a scope is a folder by path, never a name", () => {
  const { inFolder, folderName, displayPath } = model();
  const at = (cwd) => arc("a", { cwd });
  const root = "/Users/lesz/Developer/Twin-Sparrow";
  assert.equal(inFolder(at(root), root), true);
  assert.equal(inFolder(at(`${root}/packages/tui`), root), true);
  assert.equal(inFolder(at(root), `${root}/`), true);
  assert.equal(inFolder(at("/Users/lesz/Developer/Twin-Sparrow-old"), root), false);
  assert.equal(inFolder(at("/Users/lesz/Documents/Twin-Sparrow"), root), false);
  assert.equal(folderName(`${root}/`), "Twin-Sparrow");
  assert.equal(displayPath(root, "/Users/lesz"), "~/Developer/Twin-Sparrow");
  assert.equal(displayPath("/Users/lesz", "/Users/lesz/"), "~");
  assert.equal(displayPath("/tmp/x", "/Users/lesz"), "/tmp/x");
  assert.equal(displayPath("/tmp/x", "/"), "/tmp/x");
});

test("other folders with the scope's name are offered, largest first, counting what a click shows", () => {
  const { sameNameFolders } = model();
  const at = (cwd, n) => Array.from({ length: n }, (_, i) => arc(`${cwd}-${i}`, { cwd }));
  const arcs = [
    ...at("/Users/lesz/Developer/Twin-Sparrow", 3),
    ...at("/Users/lesz/Documents/Twin-Sparrow", 4),
    ...at("/Volumes/old/Twin-Sparrow", 1),
    // Inside the moved folder: counted with it, as choosing it would show.
    ...at("/Users/lesz/Documents/Twin-Sparrow/packages", 2),
    ...at("/Users/lesz/Documents/Twin-Sparrow/vendor/Twin-Sparrow", 1),
    ...at("/Users/lesz/Developer/other", 5),
  ];
  assert.deepEqual(plain(sameNameFolders(arcs, "/Users/lesz/Developer/Twin-Sparrow")), [
    { folder: "/Users/lesz/Documents/Twin-Sparrow", count: 7 },
    { folder: "/Volumes/old/Twin-Sparrow", count: 1 },
  ]);
});

test("days group the way you would say them, and quiet arcs fold apart", () => {
  const { dayGroups } = model();
  const now = new Date(2026, 9, 30, 12, 0);
  const on = (id, y, m, d, extra = {}) => arc(id, { modified: new Date(y, m, d, 9, 30).toISOString(), ...extra });
  const groups = dayGroups([
    on("today", 2026, 9, 30),
    on("hey", 2026, 9, 30, { kind: "greeting" }),
    on("wake", 2026, 9, 30, { kind: "command-only", prompts: 0 }),
    on("yesterday", 2026, 9, 29),
    on("tuesday", 2026, 9, 27),
    on("october", 2026, 9, 2),
    on("september", 2026, 8, 15),
    on("last-year", 2025, 11, 1),
  ], now);
  assert.deepEqual(plain(groups.map((g) => g.label)), ["Today", "Yesterday", "This week", "October", "September", "December 2025"]);
  assert.deepEqual(plain(groups[0].arcs.map((a) => a.id)), ["today"]);
  assert.deepEqual(plain(groups[0].quiet.map((a) => a.id)), ["hey", "wake"]);
});

/** library.js against a small stand-in DOM: what native would see and send. */
function page() {
  const messages = [];
  const listeners = new Map();
  // Timers run only when a test says so (flush), so a notice's life is checkable.
  let timers = [];
  let timerId = 0;
  const element = (tag) => {
    const node = {
      tagName: tag, id: "", textContent: "", hidden: false, className: "", type: "", dateTime: "", scrollTop: 0, tabIndex: 0,
      value: "", placeholder: "", maxLength: -1, disabled: false, title: "",
      children: [], attributes: {}, handlers: {}, dataset: {}, revealed: null,
      append(...nodes) { this.children.push(...nodes); },
      replaceChildren(...nodes) { this.children = nodes.flatMap((n) => (n.tagName === "fragment" ? n.children : [n])); },
      setAttribute(name, value) { this.attributes[name] = String(value); },
      addEventListener(type, handler) { (this.handlers[type] ??= []).push(handler); },
      dispatch(type, event = {}) { for (const handler of this.handlers[type] ?? []) handler(event); },
      click() { this.dispatch("click", {}); },
      focus() { document.activeElement = this; },
      scrollIntoView(options) { this.revealed = options.block; },
    };
    node.classList = {
      add: (c) => { if (!node.className.split(" ").includes(c)) node.className = `${node.className} ${c}`.trim(); },
      remove: (c) => { node.className = node.className.split(" ").filter((x) => x !== c).join(" "); },
      contains: (c) => node.className.split(" ").includes(c),
    };
    return node;
  };
  const ids = ["library", "list", "title", "path", "count", "hint", "notice", "status", "groups", "elsewhere", "reading"];
  const elements = new Map([...ids.map((id) => [id, element("div")]), ["query", element("input")], ["tidyAction", element("button")]]);
  const style = new Map();
  const document = {
    activeElement: null,
    // Whether the window has focus: blur from switching apps is not leaving an editor.
    windowFocused: true,
    hasFocus() { return this.windowFocused; },
    documentElement: { dataset: {}, style: { setProperty: (key, value) => style.set(key, value) } },
    getElementById: (id) => elements.get(id) ?? null,
    createDocumentFragment: () => element("fragment"),
    createElement: (tag) => element(tag),
    addEventListener: (type, listener) => listeners.set(type, [...(listeners.get(type) ?? []), listener]),
  };
  const context = vm.createContext({
    document,
    webkit: { messageHandlers: { library: { postMessage: (message) => messages.push(message) } } },
    setTimeout: (fn, ms) => { timers.push({ id: ++timerId, fn, ms }); return timerId; },
    clearTimeout: (id) => { timers = timers.filter((t) => t.id !== id); },
  });
  context.window = context;
  vm.runInContext(libraryJs, context, { filename: "library.js" });
  const key = (event) => {
    let prevented = false;
    for (const listener of listeners.get("keydown") ?? []) {
      listener({ isComposing: false, metaKey: false, ctrlKey: false, altKey: false, preventDefault: () => { prevented = true; }, ...event });
    }
    return prevented;
  };
  /** Runs the timers due by now: all of them, as if that much time passed. */
  const flush = () => {
    const due = timers;
    timers = [];
    for (const timer of due) timer.fn();
  };
  /** Types into the search box as a person would: the value, then its input event. */
  const type = (value) => {
    const query = elements.get("query");
    query.value = value;
    query.dispatch("input", {});
  };
  /** A key pressed in an element of its own (an editor), which keeps it from the page. */
  const keyIn = (node, keyName, extra = {}) => {
    let stopped = false;
    let prevented = false;
    node.dispatch("keydown", { key: keyName, isComposing: false, metaKey: false, preventDefault() { prevented = true; }, stopPropagation() { stopped = true; }, ...extra });
    return { stopped, prevented };
  };
  const text = (id) => elements.get(id).textContent;
  /** The notice: its words, whether it is an error, and its Undo button when it has one. */
  const notice = () => {
    const node = elements.get("notice");
    return { hidden: node.hidden, text: node.children[0]?.textContent ?? "", error: node.className.includes("--error"), undo: node.children[1] };
  };
  /** The reading pane's actions (the last child), by label. */
  const actions = () => {
    const foot = elements.get("reading").children.at(-1);
    return foot?.className === "reading-actions" ? foot.children : [];
  };
  const action = (label) => actions().find((button) => button.textContent.startsWith(label));
  /** The editor open in the pane, when one is. */
  const openEditor = () => elements.get("reading").children.flatMap((n) => [n, ...n.children]).find((n) => n.tagName === "input");
  /** The rendered day groups: label, row titles, the quiet line and its rows. */
  const days = () => elements.get("groups").children.map((section) => {
    const [label, ...rest] = section.children;
    const lists = rest.filter((n) => n.tagName === "ol");
    const toggle = rest.find((n) => n.tagName === "button");
    const titles = (list) => list.children.map((row) => row.children[0].textContent.trim());
    return {
      label: label.textContent,
      arcs: lists[0] && lists[0].className === "arcs" ? titles(lists[0]) : [],
      quiet: toggle ? toggle.textContent : "",
      expanded: toggle ? toggle.attributes["aria-expanded"] : "",
      quietArcs: lists.find((l) => l.className === "arcs arcs--quiet") ? titles(lists.find((l) => l.className === "arcs arcs--quiet")) : [],
      toggle,
    };
  });
  /** Every drawn line in screen order: arc rows and quiet lines. */
  const lines = () => elements.get("groups").children.flatMap((section) =>
    section.children.slice(1).flatMap((n) => (n.tagName === "ol" ? n.children : [n])));
  const selectedLine = () => lines().filter((n) => n.attributes["aria-selected"] === "true");
  /** The reading pane as text: each child's text, sections flattened. */
  const pane = () => elements.get("reading").children.map((n) =>
    n.children.length ? n.children.map((c) => (c.children.length ? c.children.map((x) => x.textContent).join(" ") : c.textContent)).join(" | ") : n.textContent);
  return { api: context.AurelianLibrary, document, elements, messages, style, key, keyIn, type, flush, text, notice, actions, action, openEditor, days, lines, selectedLine, pane };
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
  const { api, elements, text, days } = page();
  api.setIndex(index([arc("a"), arc("b", { modified: "2026-10-30T05:00:00.000Z" })]));
  assert.deepEqual(plain(days().map((d) => d.arcs)), [["The goal of a", "The goal of b"]]);
  assert.equal(text("title"), "All projects");
  assert.equal(text("count"), "2 arcs");
  assert.equal(text("hint"), "", "no folder, nothing to switch");
  assert.equal(elements.get("status").hidden, true);

  api.setIndexState("missing");
  assert.equal(days().length, 0);
  assert.equal(elements.get("status").hidden, false);
  assert.match(text("status"), /twin-sparrow library index/);
  api.setIndexState("unreadable", "it is not UTF-8 text");
  assert.match(text("status"), /it is not UTF-8 text$/);
  api.setIndex("{ torn");
  assert.match(text("status"), /damaged/);
});

const HOME = "/Users/lesz";
const HERE = "/Users/lesz/Developer/Twin-Sparrow";
const projects = () => index([
  arc("here", { cwd: HERE }),
  arc("below", { cwd: `${HERE}/packages/tui`, modified: "2026-10-30T05:00:00.000Z" }),
  arc("moved", { cwd: "/Users/lesz/Documents/Twin-Sparrow", modified: "2026-10-30T04:00:00.000Z" }),
  arc("other", { cwd: "/Users/lesz/Developer/rhine-waves", modified: "2026-10-30T03:00:00.000Z" }),
]);

test("it opens where you are; Tab shows every project, and each open starts here again", () => {
  const { api, key, text, days, elements } = page();
  api.setScope(HERE, HOME);
  api.setIndex(projects());
  assert.equal(text("title"), "Twin-Sparrow");
  assert.equal(text("path"), "~/Developer/Twin-Sparrow");
  assert.equal(text("count"), "2 arcs");
  assert.equal(text("hint"), "Tab · all projects");
  assert.deepEqual(plain(days().flatMap((d) => d.arcs)), ["The goal of here", "The goal of below"]);
  assert.equal(elements.get("elsewhere").children[0].textContent, "1 more in ~/Documents/Twin-Sparrow");

  assert.equal(key({ key: "Tab" }), true);
  assert.equal(text("title"), "All projects");
  assert.equal(text("path"), "");
  assert.equal(text("count"), "4 arcs");
  assert.equal(text("hint"), "Tab · this folder");
  assert.equal(elements.get("elsewhere").children.length, 0);
  assert.equal(key({ key: "Tab", metaKey: true }), false, "⌘Tab is the system's");

  api.setScope(HERE, HOME);
  assert.equal(text("title"), "Twin-Sparrow", "a new open starts from the folder");
});

test("the same-name line moves the scope to that folder", () => {
  const { api, text, elements } = page();
  api.setScope(HERE, HOME);
  api.setIndex(projects());
  elements.get("elsewhere").children[0].click();
  assert.equal(text("title"), "Twin-Sparrow");
  assert.equal(text("path"), "~/Documents/Twin-Sparrow");
  assert.equal(text("count"), "1 arc");
  assert.equal(elements.get("elsewhere").children[0].textContent, "2 more in ~/Developer/Twin-Sparrow");
});

test("a day's quiet arcs fold to a count and open on click", () => {
  const { api, days } = page();
  api.setScope(HERE, HOME);
  api.setIndex(index([
    arc("work", { cwd: HERE }),
    arc("hey", { cwd: HERE, kind: "greeting", recall: { goal: "Hey, Chief", files: [] } }),
    arc("wake", { cwd: HERE, kind: "command-only", prompts: 0, recall: { goal: "/wake-up", files: [] } }),
  ]));
  let [day] = days();
  assert.deepEqual(plain(day.arcs), ["The goal of work"]);
  assert.equal(day.quiet, "2 quiet");
  assert.equal(day.expanded, "false");
  assert.deepEqual(plain(day.quietArcs), []);
  day.toggle.click();
  [day] = days();
  assert.equal(day.expanded, "true");
  assert.deepEqual(plain(day.quietArcs), ["Hey, Chief", "/wake-up"]);
});

test("a folder with no arcs opens on every project, and says so", () => {
  const { api, text } = page();
  api.setScope("/tmp/new-project", HOME);
  api.setIndex(projects());
  assert.equal(text("title"), "All projects");
  assert.equal(text("count"), "4 arcs");
  assert.equal(text("status"), "No arcs in /tmp/new-project yet; showing all projects.");
});

test("the keys walk the screen: each day's arcs, its quiet line, then its quiet arcs when open", () => {
  const { navItems, moveIndex, pickSelection, dayGroups } = model();
  const now = new Date(2026, 9, 30, 12);
  const at = (id, d, kind = "arc") => arc(id, { path: `/s/${id}.jsonl`, kind, modified: new Date(2026, 9, d, 9).toISOString() });
  const groups = dayGroups([at("a", 30), at("hey", 30, "greeting"), at("b", 29)], now);
  const keys = (open) => plain(navItems(groups, new Set(open)).map((item) => item.key));
  assert.deepEqual(keys([]), ["arc:/s/a.jsonl", "quiet:today", "arc:/s/b.jsonl"]);
  assert.deepEqual(keys(["today"]), ["arc:/s/a.jsonl", "quiet:today", "arc:/s/hey.jsonl", "arc:/s/b.jsonl"]);
  assert.equal(moveIndex(3, 0, -1), 0);
  assert.equal(moveIndex(3, 2, 10), 2);
  assert.equal(moveIndex(3, -1, 1), 0);
  assert.equal(moveIndex(3, -1, -1), 2);
  assert.equal(moveIndex(0, -1, 1), -1);
  const items = navItems(groups, new Set());
  assert.equal(pickSelection(items, [null, "arc:/s/b.jsonl"]), "arc:/s/b.jsonl");
  assert.equal(pickSelection(items, ["arc:/gone.jsonl"]), "arc:/s/a.jsonl", "a vanished arc falls back to the first");
  assert.equal(pickSelection(navItems(dayGroups([at("hey", 30, "greeting")], now), new Set()), []), "quiet:today");
  assert.equal(pickSelection([], ["arc:/s/a.jsonl"]), null);
});

test("the reading pane says only what the index holds", () => {
  const { arcDetails, isLibraryArc } = model();
  const now = new Date(2026, 9, 30, 15);
  const local = (d, h, m) => new Date(2026, 9, d, h, m).toISOString();
  const details = plain(arcDetails(arc("a", {
    cwd: "/Users/lesz/Developer/Twin-Sparrow",
    created: local(30, 13, 48), modified: local(30, 14, 12), prompts: 9, sizeBytes: 1.2 * 1024 * 1024,
    recall: { goal: "Plan the Library", goalSource: "first-prompt", lastAsk: "Proceed", lastReply: "Done: slice 1.", files: ["a.ts", "b.ts", "c.ts"] },
    note: "Ship slice 2 next",
    name: "Library plan",
  }), now, "/Users/lesz"));
  assert.deepEqual(details, {
    folder: "~/Developer/Twin-Sparrow",
    title: "Library plan",
    facts: "Today 13:48 → 14:12 · 9 prompts · 1.2 MB",
    goal: "Plan the Library",
    goalSource: "first prompt",
    leftOff: [{ who: "You", text: "Proceed" }, { who: "Twin", text: "Done: slice 1." }],
    files: ["a.ts", "b.ts", "c.ts"],
    note: "Ship slice 2 next",
  });
  const across = plain(arcDetails(arc("b", { created: local(28, 9, 5), modified: local(29, 23, 40), prompts: 1, sizeBytes: 900, recall: { files: [] } }), now, "/Users/lesz"));
  assert.equal(across.facts, "Oct 28 09:05 → Yesterday 23:40 · 1 prompt · 900 B");
  assert.equal(across.goal, undefined);
  assert.deepEqual(across.leftOff, []);
  assert.equal(plain(arcDetails(arc("c", { name: "Named", sizeBytes: 340 * 1024, recall: { goal: "Hey", goalSource: "compaction", files: [] } }), now, "")).goalSource, "compaction");
  // Unnamed, the title is the goal: no section repeats it.
  const unnamed = plain(arcDetails(arc("e", { recall: { goal: "Plan the Library", goalSource: "first-prompt", files: [] } }), now, ""));
  assert.equal(unnamed.title, "Plan the Library");
  assert.equal(unnamed.goal, undefined);
  assert.equal(unnamed.goalSource, undefined);
  // Shapes the pane reads are checked at the boundary.
  assert.equal(isLibraryArc(arc("d", { sizeBytes: "big" })), false);
  assert.equal(isLibraryArc(arc("d", { recall: { goalSource: 7, files: [] } })), false);
});

const ARCS = () => index([
  arc("one", { path: "/s/one.jsonl", cwd: HERE, modified: "2026-10-30T09:00:00.000Z", recall: { goal: "First", files: [] } }),
  arc("two", { path: "/s/two.jsonl", cwd: HERE, modified: "2026-10-30T08:00:00.000Z", recall: { goal: "Second", lastAsk: "Where were we?", files: ["x.ts"] } }),
  arc("hey", { path: "/s/hey.jsonl", cwd: HERE, modified: "2026-10-30T07:00:00.000Z", kind: "greeting", recall: { goal: "Hey", files: [] } }),
  arc("far", { path: "/s/far.jsonl", cwd: "/Users/lesz/Developer/rhine-waves", modified: "2026-10-30T06:00:00.000Z", recall: { goal: "Elsewhere", files: [] } }),
]);

test("the arrow keys move the selection and the reading pane follows it", () => {
  const { api, key, selectedLine, pane, lines } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  assert.deepEqual(plain(selectedLine().map((n) => n.children[0].textContent)), ["First"]);
  assert.equal(pane()[1], "First");
  assert.equal(key({ key: "ArrowDown" }), true);
  assert.deepEqual(plain(selectedLine().map((n) => n.children[0].textContent)), ["Second"]);
  assert.match(pane().join(" | "), /Left off \| You Where were we\?/);
  assert.match(pane().join(" | "), /Files \| x\.ts/);
  key({ key: "ArrowDown" });
  assert.equal(selectedLine()[0].textContent, "1 quiet", "the quiet line is a stop of its own");
  assert.match(pane()[0], /^1 quiet: greetings and commands/);
  key({ key: "Enter" });
  assert.equal(selectedLine()[0].textContent, "1 quiet", "opening it keeps the selection on it");
  key({ key: "ArrowDown" });
  assert.equal(selectedLine()[0].children[0].textContent, "Hey");
  key({ key: "Home" });
  assert.equal(selectedLine()[0].children[0].textContent, "First");
  key({ key: "End" });
  assert.equal(selectedLine().length, 0, "the last stop is the Tidy line, below the groups");
  assert.match(pane()[0], /^Tidy shows what to remove/);
  key({ key: "ArrowUp" });
  assert.equal(selectedLine()[0].children[0].textContent, "Hey");
  assert.equal(selectedLine()[0].revealed, "nearest");
  lines()[0].click();
  assert.equal(selectedLine()[0].children[0].textContent, "First", "a click selects too");
  assert.equal(selectedLine().length, 1, "one selection at a time");
  assert.equal(lines().filter((n) => n.classList.contains("is-selected")).length, 1, "and one band on screen");
});

test("it opens on the tab's own arc, and the selection outlives refreshes and Tab", () => {
  const { api, key, selectedLine, pane, lines } = page();
  api.setScope(HERE, HOME, "/s/two.jsonl");
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "you are here");
  assert.equal(selectedLine()[0].revealed, "center");
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "a refresh keeps it");
  key({ key: "ArrowUp" });
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "First", "a refresh keeps the line you moved to, not the tab's arc");
  key({ key: "ArrowDown" });
  key({ key: "Tab" });
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "still listed under every project");
  lines().find((n) => n.children[0]?.textContent === "Elsewhere").click();
  key({ key: "Tab" });
  assert.equal(selectedLine()[0].children[0].textContent, "First", "an arc from another project is off the list: the first arc");
  api.setScope(HERE, HOME, "/not/listed.jsonl");
  assert.equal(selectedLine()[0].children[0].textContent, "First", "an arc the index lacks is ignored");
  assert.equal(pane()[0], "~/Developer/Twin-Sparrow");
});

test("a search is words or quoted phrases, and an arc must mention every one", () => {
  const m = model();
  assert.deepEqual(plain(m.queryTerms('Fix  "plan card" TUI ""')), ["fix", "plan card", "tui"]);
  assert.deepEqual(plain(m.queryTerms("   ")), []);
  const a = arc("a", { name: "Plan Card", note: "the wet ink", project: "twin", searchText: "scroll wheel", recall: { goal: "g", lastAsk: "ask", lastReply: "reply", files: ["src/tui.ts"] } });
  for (const word of ["plan card", "wet ink", "twin", "wheel", "ask", "reply", "tui.ts"]) {
    assert.equal(m.matchesTerms(a, [word]), true, word);
  }
  assert.equal(m.matchesTerms(a, ["plan", "ink"]), true, "every term, in any field");
  assert.equal(m.matchesTerms(a, ["plan", "nowhere"]), false);
  assert.equal(m.matchesTerms(a, ["card the"]), false, "a phrase never spans two fields");
  assert.equal(m.matchesTerms(a, []), true);
  assert.equal(m.noMatchText(" zzz ", true), "No arc mentions “zzz”; Tab searches every project.");
  assert.equal(m.noMatchText("zzz", false), "No arc mentions “zzz”.");
});

test("typing searches the scope; Esc clears the search, then closes", () => {
  const { api, key, type, text, lines, selectedLine, messages, elements, document } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  assert.equal(key({ key: "w" }), false, "a printable key is typed, not swallowed");
  assert.equal(document.activeElement, elements.get("query"), "and lands in the search box");
  type("where");
  assert.deepEqual(plain(lines().map((n) => n.children[0].textContent)), ["Second"]);
  assert.equal(text("count"), "1 arc");
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "the first match is selected");
  type("elsewhere");
  assert.equal(lines().length, 0);
  assert.equal(text("status"), "No arc mentions “elsewhere”; Tab searches every project.");
  key({ key: "Tab" });
  assert.deepEqual(plain(lines().map((n) => n.children[0].textContent)), ["Elsewhere"], "Tab keeps the search");
  assert.equal(key({ key: "Escape" }), true);
  assert.equal(elements.get("query").value, "");
  assert.equal(lines().length > 1, true, "the list is back");
  assert.deepEqual(plain(messages), [{ action: "ready" }], "the first Esc only clears");
  key({ key: "Escape" });
  assert.deepEqual(plain(messages.at(-1)), { action: "close" });
  api.setScope(HERE, HOME, "");
  type("first");
  api.setScope(HERE, HOME, "");
  assert.equal(elements.get("query").value, "", "each open starts without a search");
});

test("Enter or a double click resumes the selected arc; on a quiet line Enter opens it", () => {
  const { api, key, lines, messages } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  key({ key: "Enter" });
  assert.deepEqual(plain(messages.at(-1)), { action: "resume", path: "/s/one.jsonl" });
  lines()[1].dispatch("dblclick", {});
  assert.deepEqual(plain(messages.at(-1)), { action: "resume", path: "/s/two.jsonl" });
  key({ key: "ArrowDown" });
  key({ key: "ArrowDown" });
  const before = messages.length;
  key({ key: "Enter" });
  assert.equal(messages.length, before, "the quiet line opens; nothing is resumed");
});

test("Remove goes to native once, and Undo (its button or ⌘Z) restores it to the same line", () => {
  const { api, key, type, notice, messages, selectedLine, flush } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  key({ key: "ArrowDown" });
  type("s");
  assert.equal(key({ key: "Backspace", metaKey: true }), false, "⌘⌫ edits a search, never removes");
  type("");
  assert.equal(key({ key: "Backspace", metaKey: true }), true);
  assert.deepEqual(plain(messages.at(-1)), { action: "remove", paths: ["/s/two.jsonl"], request: 1 });
  assert.equal(notice().text, "Removing “Second”…");
  key({ key: "Backspace", metaKey: true });
  assert.equal(messages.filter((m) => m.action === "remove").length, 1, "once is enough");
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "a refresh before it is done keeps the line");
  api.actionResult(1, true, "", ["/h/two.jsonl"]);
  assert.equal(notice().text, "Removed “Second”");
  assert.equal(notice().undo.textContent, "Undo");
  // The index catches up without it; the selection lands next door.
  api.setIndex(index(JSON.parse(ARCS()).entries.filter((e) => e.id !== "two")));
  assert.equal(selectedLine()[0].children[0].textContent, "First");
  assert.equal(key({ key: "z", metaKey: true }), true);
  assert.deepEqual(plain(messages.at(-1)), { action: "restore", paths: ["/h/two.jsonl"], request: 2 });
  assert.equal(notice().text, "Restoring “Second”…");
  api.actionResult(2, true, "");
  assert.equal(notice().text, "Restored “Second”.");
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "Second", "back on the line it left");
  assert.equal(key({ key: "z", metaKey: true }), false, "one undo per removal");
  // The button undoes too, and an undo expires with its notice.
  key({ key: "Backspace", metaKey: true });
  api.actionResult(3, true, "", ["/h/two.jsonl"]);
  notice().undo.click();
  assert.deepEqual(plain(messages.at(-1)), { action: "restore", paths: ["/h/two.jsonl"], request: 4 });
  api.actionResult(4, true, "");
  key({ key: "Backspace", metaKey: true });
  api.actionResult(5, true, "", ["/h/two.jsonl"]);
  flush();
  assert.equal(notice().hidden, true);
  assert.equal(key({ key: "z", metaKey: true }), false, "too late to undo");
  // A removal without a held path cannot be undone, and says nothing it cannot do.
  api.setIndex(ARCS());
  key({ key: "Backspace", metaKey: true });
  api.actionResult(6, true, "", []);
  assert.equal(notice().undo, undefined);
});

test("native's failure is said plainly and stays; an answer to nothing is ignored", () => {
  const { api, key, notice, flush, selectedLine } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  key({ key: "Backspace", metaKey: true });
  api.actionResult(1, false, "Could not remove it: open in a running TUI (pid 42).");
  assert.deepEqual(plain(notice()), { hidden: false, text: "Could not remove it: open in a running TUI (pid 42).", error: true });
  flush();
  assert.equal(notice().hidden, false, "an error waits to be read");
  // A failed restore does not pull the selection back later.
  key({ key: "ArrowDown" });
  key({ key: "Backspace", metaKey: true });
  api.actionResult(2, true, "", ["/h/two.jsonl"]);
  key({ key: "ArrowUp" });
  key({ key: "z", metaKey: true });
  api.actionResult(3, false, "Could not restore it: a file is already there.");
  api.setIndex(ARCS());
  assert.equal(selectedLine()[0].children[0].textContent, "First");
  api.actionResult(99, true, "");
  api.actionResult(1, true, "");
  api.actionResult(3, true, "");
  assert.equal(notice().text, "Could not restore it: a file is already there.", "unknown and repeated answers change nothing");
});

test("an arc open in a tab is marked, Resume goes to its tab, and Remove waits for it", () => {
  const { api, key, lines, action, notice, messages, pane } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  api.setLive(["/s/two.jsonl", 7, "relative.jsonl"]);
  const two = lines()[1];
  assert.equal(two.classList.contains("arc--live"), true);
  assert.equal(lines()[0].classList.contains("arc--live"), false);
  assert.match(two.children[2].textContent, /^Open in a tab · /);
  key({ key: "ArrowDown" });
  assert.equal(action("Go to its tab").textContent, "Go to its tab ↵");
  assert.equal(action("Remove").disabled, true);
  assert.match(pane().at(-1), /Go to its tab ↵/);
  const before = messages.length;
  key({ key: "Backspace", metaKey: true });
  assert.equal(messages.length, before, "nothing is sent");
  assert.equal(notice().error, true);
  assert.match(notice().text, /open in a tab/);
  api.setLive([]);
  assert.equal(lines()[1].classList.contains("arc--live"), false);
  assert.equal(action("Remove").disabled, false);
});

test("Rename and Note edit in place: Enter saves, Esc cancels, an unchanged one sends nothing", () => {
  const { api, key, keyIn, action, openEditor, messages, notice, selectedLine, document, elements } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  api.focus();
  action("Rename").click();
  let input = openEditor();
  assert.equal(input.className, "reading-title-edit");
  assert.equal(input.maxLength, 200);
  assert.equal(input.placeholder, "First", "an unnamed arc shows its goal as the hint");
  assert.equal(document.activeElement, input);
  assert.equal(key({ key: "ArrowDown" }), false, "the list's keys wait while you type");
  assert.equal(selectedLine()[0].children[0].textContent, "First");
  input.value = "Better name";
  assert.equal(keyIn(input, "Enter").stopped, true, "the editor keeps its keys");
  assert.deepEqual(plain(messages.at(-1)), { action: "rename", path: "/s/one.jsonl", request: 1, name: "Better name" });
  assert.equal(openEditor(), undefined);
  assert.equal(document.activeElement, elements.get("query"));
  assert.equal(notice().text, "Saving…");
  api.actionResult(1, true, "");
  assert.equal(notice().text, "Renamed.");

  action("Add a note").click();
  input = openEditor();
  assert.equal(input.className, "reading-note-edit");
  assert.equal(input.maxLength, 2000);
  input.value = "Remember the wet ink";
  keyIn(input, "Escape");
  assert.equal(openEditor(), undefined, "Esc cancels");
  assert.equal(messages.filter((m) => m.action === "note").length, 0);

  // A refresh while typing keeps the editor and what is in it.
  action("Add a note").click();
  openEditor().value = "half a thought";
  api.setIndex(ARCS());
  assert.equal(openEditor()?.className, "reading-note-edit");
  keyIn(openEditor(), "Enter");
  assert.deepEqual(plain(messages.at(-1)), { action: "note", path: "/s/one.jsonl", request: 2, text: "half a thought" });

  // The same name again, or only spaces more, is not a change.
  const named = JSON.parse(ARCS());
  named.entries[0].name = "Kept";
  api.setIndex(JSON.stringify(named));
  action("Rename").click();
  openEditor().value = " Kept ";
  const before = messages.length;
  keyIn(openEditor(), "Enter");
  assert.equal(messages.length, before);
  // Clearing a name is a change: native clears it.
  action("Rename").click();
  openEditor().value = "";
  keyIn(openEditor(), "Enter");
  assert.deepEqual(plain(messages.at(-1)), { action: "rename", path: "/s/one.jsonl", request: 3, name: "" });
});

test("⌘R renames, and is always taken: in the menu it resets the terminal behind", () => {
  const { api, key, keyIn, openEditor, messages, action } = page();
  assert.equal(key({ key: "r", metaKey: true }), true, "taken with nothing to rename");
  assert.equal(openEditor(), undefined);
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  assert.equal(action("Rename").textContent, "Rename ⌘R");
  assert.equal(key({ key: "r", metaKey: true }), true);
  assert.equal(openEditor().className, "reading-title-edit");
  assert.deepEqual(plain(keyIn(openEditor(), "r", { metaKey: true })), { stopped: true, prevented: true }, "and taken inside the editor");
  assert.equal(key({ key: "R", metaKey: true, shiftKey: true }), false, "⌘⇧R is not ⌘R");
  assert.equal(messages.filter((m) => m.action === "rename").length, 0);
});

test("leaving an editor saves it; the window losing focus does not", () => {
  const { api, action, openEditor, messages, document } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  action("Add a note").click();
  openEditor().value = "Saved by leaving";
  document.windowFocused = false;
  openEditor().dispatch("blur", {});
  assert.equal(openEditor()?.className, "reading-note-edit", "switching apps keeps the editor open");
  assert.equal(messages.filter((m) => m.action === "note").length, 0);
  document.windowFocused = true;
  openEditor().dispatch("blur", {});
  assert.deepEqual(plain(messages.at(-1)), { action: "note", path: "/s/one.jsonl", request: 1, text: "Saved by leaving" });
  assert.equal(openEditor(), undefined);
  // Esc, then the blur its closing may bring, sends nothing more.
  action("Rename").click();
  const input = openEditor();
  input.value = "Not this";
  input.dispatch("keydown", { key: "Escape", isComposing: false, preventDefault() {}, stopPropagation() {} });
  input.dispatch("blur", {});
  assert.equal(messages.filter((m) => m.action === "rename").length, 0);
});

test("Reveal asks native to show the session file", () => {
  const { api, action, messages } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  action("Reveal").click();
  assert.deepEqual(plain(messages.at(-1)), { action: "reveal", path: "/s/one.jsonl" });
});

const daysAgo = (n) => new Date(Date.now() - n * 86_400_000).toISOString();
const MB = 1024 * 1024;
const TIDY = () => index([
  arc("one", { path: "/s/one.jsonl", cwd: HERE, modified: daysAgo(0), sizeBytes: 2 * MB, recall: { goal: "Real work", files: [] } }),
  arc("hey", { path: "/s/hey.jsonl", cwd: HERE, modified: daysAgo(1), kind: "greeting", sizeBytes: 1000, recall: { goal: "Hey", files: [] } }),
  arc("cmd", { path: "/s/cmd.jsonl", cwd: HERE, modified: daysAgo(2), kind: "command-only", sizeBytes: 2000, recall: { goal: "/model", files: [] } }),
  arc("void", { path: "/s/void.jsonl", cwd: HERE, modified: daysAgo(3), kind: "empty", prompts: 0, sizeBytes: 500, recall: { files: [] } }),
  arc("big", { path: "/s/big.jsonl", cwd: HERE, modified: daysAgo(40), sizeBytes: 30 * MB, recall: { goal: "Big and old", files: [] } }),
  arc("bigger", { path: "/s/bigger.jsonl", cwd: HERE, modified: daysAgo(90), sizeBytes: 45 * MB, recall: { goal: "Bigger and older", files: [] } }),
  arc("busy", { path: "/s/busy.jsonl", cwd: HERE, modified: daysAgo(2), sizeBytes: 30 * MB, recall: { goal: "Big but recent", files: [] } }),
  arc("small", { path: "/s/small.jsonl", cwd: HERE, modified: daysAgo(60), sizeBytes: 1 * MB, recall: { goal: "Old but small", files: [] } }),
  arc("open", { path: "/s/open.jsonl", cwd: HERE, modified: daysAgo(50), kind: "greeting", sizeBytes: 100, recall: { goal: "Open greeting", files: [] } }),
  arc("far", { path: "/s/far.jsonl", cwd: "/Users/lesz/Developer/rhine-waves", modified: daysAgo(5), kind: "greeting", sizeBytes: 300, recall: { goal: "Far greeting", files: [] } }),
]);

test("Tidy offers what holds nothing and what is heavy and idle, never an open arc", () => {
  const m = model();
  const parsed = m.parseLibraryIndex(TIDY());
  const groups = m.tidyGroups(parsed.arcs, new Date(), new Set(["/s/open.jsonl"]));
  assert.deepEqual(plain(groups.nothing.map((a) => a.id)), ["hey", "cmd", "void", "far"], "every quiet kind, newest first; the open one is left out");
  assert.deepEqual(plain(groups.heavy.map((a) => a.id)), ["bigger", "big"], "over 20 MB and idle 30 days, largest first");
  assert.equal(m.tidyLineText(groups), "4 arcs hold nothing · Tidy");
  assert.equal(m.tidyLineText({ nothing: [groups.nothing[0]], heavy: [] }), "1 arc holds nothing · Tidy");
  assert.equal(m.tidyLineText({ nothing: [], heavy: groups.heavy }), "2 heavy, idle arcs · Tidy");
  assert.equal(m.tidyLineText({ nothing: [], heavy: [] }), "");
  assert.equal(m.removeText(groups.nothing), "Remove 4 arcs · 4 KB");
  assert.equal(m.removeText(groups.heavy), "Remove 2 arcs · 75.0 MB");
  assert.equal(m.removeText([]), "Nothing chosen");
  // Exactly at the thresholds: 20 MB is not heavy; 30 days idle is idle.
  const edge = m.parseLibraryIndex(index([
    arc("at20", { path: "/s/at20.jsonl", modified: daysAgo(31), sizeBytes: 20 * MB }),
    arc("at30", { path: "/s/at30.jsonl", modified: new Date(Date.now() - 30 * 86_400_000 - 1000).toISOString(), sizeBytes: 21 * MB }),
  ])).arcs;
  assert.deepEqual(plain(m.tidyGroups(edge, new Date(), new Set()).heavy.map((a) => a.id)), ["at30"]);
});

test("the list ends with the Tidy line, a stop of its own; Tidy opens with what holds nothing chosen", () => {
  const { api, key, type, elements, text, days, document, pane } = page();
  api.setScope(HERE, HOME, "");
  api.setLive(["/s/open.jsonl"]);
  api.setIndex(TIDY());
  const tidyLink = () => elements.get("elsewhere").children.find((n) => n.className.includes("tidy-link"));
  assert.equal(tidyLink().textContent, "3 arcs hold nothing · Tidy", "this folder's, without the open one");
  type("real");
  assert.equal(tidyLink(), undefined, "not while searching");
  type("");
  tidyLink().click();
  assert.equal(elements.get("query").hidden, true, "the search gives way to the action");
  assert.equal(elements.get("tidyAction").hidden, false);
  assert.equal(elements.get("tidyAction").textContent, "Remove 3 arcs · 3 KB ⌘⌫", "1,000 + 2,000 + 500 bytes");
  assert.equal(text("status"), "Kept 30 days, then moved to the Trash.");
  assert.equal(text("count"), "Esc · back");
  assert.equal(document.activeElement, elements.get("groups"));
  assert.equal(elements.get("groups").attributes["aria-multiselectable"], "true");
  const shown = days();
  assert.deepEqual(plain(shown.map((d) => d.label)), ["Nothing to come back to · 3", "Heavy and idle · 2"]);
  assert.deepEqual(plain(shown[0].arcs), ["Hey", "/model", "No prompt"]);
  assert.deepEqual(plain(shown[1].arcs), ["Bigger and older", "Big and old"]);
  const rows = elements.get("groups").children.flatMap((s) => s.children[1].children);
  assert.deepEqual(plain(rows.map((r) => r.classList.contains("is-chosen"))), [true, true, true, false, false], "nothing chosen of the heavy ones");
  assert.deepEqual(plain(rows.map((r) => r.attributes["aria-selected"])), ["true", "true", "true", "false", "false"]);
  assert.equal(rows[3].children[1].textContent, "45.0 MB", "the heavy group shows size where age was");
  assert.equal(rows.filter((r) => r.classList.contains("is-selected")).length, 0, "the band means chosen, not the cursor");
  assert.equal(rows[0].classList.contains("is-cursor"), true);
  assert.match(pane().at(-1), /^In the removal\. Space leaves it out\./);
  // Enter by keyboard too: from the list, End reaches the line.
  key({ key: "Escape" });
  assert.equal(elements.get("query").hidden, false, "Esc steps back to the list");
  key({ key: "End" });
  key({ key: "Enter" });
  assert.equal(elements.get("tidyAction").hidden, false);
});

test("in Tidy, Space chooses, ⌘⌫ removes the choice in one request, and one Undo restores it all", () => {
  const { api, key, elements, messages, notice, flush } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(TIDY());
  elements.get("elsewhere").children.find((n) => n.className.includes("tidy-link")).click();
  assert.equal(elements.get("tidyAction").textContent, "Remove 4 arcs · 4 KB ⌘⌫");
  key({ key: " " });
  assert.equal(elements.get("tidyAction").textContent, "Remove 3 arcs · 3 KB ⌘⌫", "Space leaves the first one out");
  key({ key: "End" });
  key({ key: " " });
  assert.equal(elements.get("tidyAction").textContent, "Remove 4 arcs · 30.0 MB ⌘⌫", "and adds a heavy one");
  const before = messages.length;
  assert.equal(key({ key: "Enter" }), true);
  assert.equal(key({ key: "x" }), false);
  assert.equal(key({ key: "r", metaKey: true }), true, "⌘R is still taken");
  assert.equal(messages.length, before, "Enter, typing and ⌘R do nothing in Tidy");
  key({ key: "Backspace", metaKey: true });
  assert.deepEqual(plain(messages.at(-1)), { action: "remove", paths: ["/s/cmd.jsonl", "/s/void.jsonl", "/s/open.jsonl", "/s/big.jsonl"], request: 1 });
  assert.equal(elements.get("query").hidden, false, "back in the list while it runs");
  assert.equal(notice().text, "Removing 4 arcs…");
  api.actionResult(1, true, "", ["/h/cmd.jsonl", "/h/void.jsonl", "/h/open.jsonl", "/h/big.jsonl"]);
  assert.equal(notice().text, "Removed 4 arcs");
  key({ key: "z", metaKey: true });
  assert.deepEqual(plain(messages.at(-1)), { action: "restore", paths: ["/h/cmd.jsonl", "/h/void.jsonl", "/h/open.jsonl", "/h/big.jsonl"], request: 2 });
  api.actionResult(2, true, "");
  assert.equal(notice().text, "Restored 4 arcs.");
  // Part of a batch can fail: what moved can still come back, until the undo expires.
  elements.get("elsewhere").children.find((n) => n.className.includes("tidy-link")).click();
  key({ key: "Backspace", metaKey: true });
  api.actionResult(3, false, "Removed 3; 1 could not be: open in a running TUI (pid 7).", ["/h/hey.jsonl", "/h/cmd.jsonl", "/h/void.jsonl"]);
  assert.deepEqual(plain({ text: notice().text, error: notice().error, undo: notice().undo?.textContent }),
    { text: "Removed 3; 1 could not be: open in a running TUI (pid 7).", error: true, undo: "Undo" });
  flush();
  assert.equal(notice().undo, undefined, "the error stays; its Undo goes with the undo");
  assert.equal(notice().error, true);
  assert.equal(key({ key: "z", metaKey: true }), false);
});

test("Tidy's Esc sends nothing, Tab starts the choice afresh, and with nothing chosen nothing moves", () => {
  const { api, key, elements, messages, days } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(TIDY());
  key({ key: "ArrowDown" });
  const was = messages.length;
  elements.get("elsewhere").children.find((n) => n.className.includes("tidy-link")).click();
  key({ key: " " });
  key({ key: "Tab" });
  assert.deepEqual(plain(days()[0].arcs), ["Hey", "/model", "No prompt", "Far greeting", "Open greeting"], "every project's");
  assert.equal(elements.get("tidyAction").textContent, "Remove 5 arcs · 4 KB ⌘⌫", "chosen afresh for the new scope");
  for (let i = 0; i < 5; i++) {
    key({ key: " " });
    key({ key: "ArrowDown" });
  }
  assert.equal(elements.get("tidyAction").textContent, "Nothing chosen");
  assert.equal(elements.get("tidyAction").disabled, true);
  key({ key: "Backspace", metaKey: true });
  elements.get("tidyAction").click();
  key({ key: "Escape" });
  assert.equal(messages.length, was, "nothing was sent");
  assert.equal(elements.get("query").hidden, false);
});

test("N edits the note from the list; in the search box N is a letter", () => {
  const { api, key, keyIn, openEditor, document, elements } = page();
  api.setScope(HERE, HOME, "");
  api.setIndex(ARCS());
  api.focus();
  assert.equal(key({ key: "n" }), false, "in the search box, typed");
  assert.equal(openEditor(), undefined);
  key({ key: "ArrowDown" });
  assert.equal(document.activeElement, elements.get("groups"), "the arrow keys take you into the list");
  assert.equal(key({ key: "n" }), true);
  assert.equal(openEditor().className, "reading-note-edit");
  keyIn(openEditor(), "Escape");
  assert.equal(document.activeElement, elements.get("groups"), "and closing the editor returns there");
  key({ key: "ArrowUp" });
  key({ key: "ArrowUp" });
  assert.equal(document.activeElement, elements.get("query"), "up from the first line is the search box");
  key({ key: "ArrowDown" });
  key({ key: "Backspace" });
  assert.equal(document.activeElement, elements.get("query"), "Backspace in the list edits the search");
  key({ key: "ArrowDown" });
  key({ key: "x" });
  assert.equal(document.activeElement, elements.get("query"), "any other letter searches");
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

const SHOW = "- (void)showWorkspaceLibraryInDirectory:(NSString *)directory\n                              activeArc:(NSString *)activeArc\n                               liveArcs:(NSArray<NSString *> *)liveArcs {";

test("the history icon opens the Library on the active tab's folder; Open Quickly keeps ⌘⇧O", () => {
  const terminal = read("sources/TerminalView/PseudoTerminal.m");
  const search = method(terminal, "- (void)workspaceRailViewDidRequestSearch:(iTermWorkspaceRailView *)railView {");
  assert.match(search, /\[_contentView toggleWorkspaceLibraryInDirectory:self\.currentSession\.currentLocalWorkingDirectory\s+activeArc:\[PseudoTerminal workspaceLibraryArcOfSession:self\.currentSession\]\s+liveArcs:\[self workspaceLibraryLiveArcs\]\];/);
  // A tab's arc is what its TUI announces, and only an absolute path.
  const arcOf = method(terminal, "+ (NSString *)workspaceLibraryArcOfSession:(PTYSession *)session {");
  assert.match(arcOf, /valueForVariableName:@"user\.twinSparrowSession"/);
  assert.match(arcOf, /\[announced isKindOfClass:NSString\.class\] && \[announced hasPrefix:@"\/"\]/);
  // The live arcs are every window's, detached tabs included (allSessions).
  assert.match(method(terminal, "- (NSArray<NSString *> *)workspaceLibraryLiveArcs {"), /for \(PseudoTerminal \*term in \[\[iTermController sharedInstance\] terminals\]\) \{\n\s*for \(PTYSession \*session in term\.allSessions\)/);
  // Each open tells the page where it is and what is open, before the index arrives.
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const show = method(root, SHOW);
  assert.ok(show.indexOf("setScopeDirectory:directory home:NSHomeDirectory() activeArc:activeArc") > 0);
  assert.ok(show.indexOf("setLiveArcs:liveArcs ?: @[]") > show.indexOf("setScopeDirectory:"));
  assert.ok(show.indexOf("setLiveArcs:liveArcs ?: @[]") < show.indexOf("startObservingIndex"));
  // The sidebar draws a clock turning back, not a magnifier, and calls it the Library.
  const sidebar = read("sources/Browser/Sidebar/sidebar.ts");
  assert.match(sidebar, /searchTrigger\.innerHTML = GLYPHS\.history;/);
  assert.doesNotMatch(sidebar, /\bsearch: `<svg/);
  assert.match(read("sources/Browser/Sidebar/sidebar.js"), /history: `<svg \$\{MARK\}><path d="M2\.35 4\.35 A4\.1 4\.1/);
  assert.match(read("sources/Browser/Sidebar/sidebar.html"), /<div id="searchTrigger" class="iconbtn" title="Library"><\/div>/);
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
  for (const signature of [SHOW, "- (void)hideWorkspaceLibrary {"]) {
    assert.doesNotMatch(method(root, signature), /workspaceSidecarExpanded|selectedModeIndex|workspaceSidecarPreferredWidth/);
  }
  // Closing returns keyboard focus to what had it.
  assert.match(method(root, "- (void)hideWorkspaceLibrary {"), /makeFirstResponder:previous/);
  // The index is read only while the Library shows, and a closed window lets go.
  assert.match(method(root, SHOW), /startObservingIndex/);
  assert.match(method(root, "- (void)hideWorkspaceLibrary {"), /stopObservingIndex/);
  assert.match(method(root, "- (void)shutdown {"), /stopObservingIndex\];\n\s*\[self detachWorkspaceLibraryWindow\];/);
  // Theme and Transparency follow the sidebar's.
  assert.match(method(root, "- (void)workspaceMainViewThemeDidChange:(NSNotification *)notification {"), /updateWorkspaceLibraryAppearance/);
  assert.match(method(root, "- (void)workspaceTransparencyDidChange:(NSNotification *)notification {"), /updateWorkspaceLibraryAppearance/);
  // Opaque exactly as the sidecar's panel is: unless Transparency is on.
  assert.match(method(root, "- (void)updateWorkspaceLibraryAppearance {"), /opaque = \(iTermWorkspaceTransparencyPercentForWindow\(self\.window\) <= 0\.0\)/);
});

test("native reads the index off the main thread and checks everything the page sends", () => {
  const source = read("sources/Browser/Library/iTermSessionLibraryIndexSource.swift");
  assert.match(source, /private func readNow\(\) \{\n\s*dispatchPrecondition\(condition: \.onQueue\(queue\)\)/);
  assert.match(source, /qos: \.utility/);
  // The folder is watched, since the file is replaced, never edited.
  assert.match(source, /open\(folder, O_EVTONLY\)/);
  assert.match(source, /maximumBytes = 64 \* 1024 \* 1024/);
  const view = read("sources/Browser/Library/iTermSessionLibraryView.swift");
  // These messages and no others; each path is checked before anything acts on it.
  const receive = view.slice(view.indexOf("fileprivate func receive"), view.indexOf("private func perform"));
  assert.deepEqual([...receive.matchAll(/case "([a-z]+)"/g)].map((m) => m[1]), ["ready", "close", "resume", "reveal", "rename"]);
  assert.match(receive, /case "reveal":\n\s*guard let path = iTermSessionLibraryActions\.validatedArcPath\(body\["path"\], held: false\) else \{[\s\S]*?activateFileViewerSelecting\(\[URL\(fileURLWithPath: path\)\]\)/);
  assert.match(receive, /case "rename", "note", "remove", "restore":\n\s*perform\(action, body\)/);
  assert.match(receive, /message\.frameInfo\.isMainFrame/);
  // Resume takes only a live session file; restore only a held one.
  assert.match(receive, /case "resume":\n\s*guard let path = iTermSessionLibraryActions\.validatedArcPath\(body\["path"\], held: false\) else \{/);
  const perform = view.slice(view.indexOf("private func perform"), view.indexOf("private func answer"));
  // Remove and restore take one arc or Tidy's batch: every path checked (held ones for a restore), one bad one refuses it all.
  assert.match(perform, /guard let raw = body\["paths"\] as\? \[Any\], \(1\.\.\.iTermSessionLibraryActions\.batchLimit\)\.contains\(raw\.count\) else \{/);
  assert.match(perform, /raw\.compactMap \{ iTermSessionLibraryActions\.validatedArcPath\(\$0, held: verb == "restore"\) \}\n\s*guard checked\.count == raw\.count else \{/);
  // Rename and note take one live arc.
  assert.match(perform, /case "rename", "note":\n\s*guard let path = iTermSessionLibraryActions\.validatedArcPath\(body\["path"\], held: false\) else \{/);
  // The holding folder's purge rides on opening the Library, at most daily.
  assert.match(view, /@objc func startObservingIndex\(\) \{\n\s*guard observation == nil else \{ return \}\n\s*actions\.purgeIfDue\(\)/);
  assert.match(perform, /guard let request = body\["request"\] as\? Int, request > 0 else/);
  assert.match(perform, /limit: isName \? iTermSessionLibraryActions\.nameLimit : iTermSessionLibraryActions\.noteLimit/);
  // Answers are arguments too.
  assert.match(view, /actionResult\(request, ok, message, held\)",\n\s*arguments: \["request": request, "ok": ok, "message": message, "held": held\]/);
  // The page never navigates the panel anywhere else.
  assert.match(view, /decisionHandler\(isPage \? \.allow : \.cancel\)/);
  // The index text is an argument, never spliced into script source.
  assert.match(view, /setIndex\(text\)", arguments: \["text": text\]/);
  // The view is not its own message handler, so a closed window frees it.
  assert.match(view, /weak var view: iTermSessionLibraryView\?/);
});

test("Resume goes to the arc's open tab in any window, else resumes it in its own folder", () => {
  const terminal = read("sources/TerminalView/PseudoTerminal.m");
  const resume = method(terminal, "- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestResumeArcAtPath:(NSString *)path {");
  // An open tab first, matched by the path its TUI announces, through that window's own projection.
  assert.ok(resume.indexOf("[term workspaceLibraryRevealSession:session];\n                return;") > 0);
  assert.ok(resume.indexOf("workspaceLibraryRevealSession") < resume.indexOf("readFolderOfSessionAtPath"));
  assert.match(method(terminal, "- (void)workspaceLibraryRevealSession:(PTYSession *)session {"),
    /makeKeyAndOrderFront:nil\];\n\s*\[self workspaceRailView:_contentView\.workspaceRailView didClickSidebarRowInSection:@"node" identifier:session\.guid\];/);
  // Else the agent command with the session file, quoted for the shell, in the header's folder or home.
  assert.match(resume, /\[NSString stringWithFormat:@"%@ --session %@", agent, \[strongSelf workspaceRailShellQuoted:path\]\]/);
  assert.match(resume, /workspaceRailCommandForAgentIdentifier:@"tws"\] \?: @"tws"/);
  assert.match(resume, /workspaceRailLaunchInDirectory:folder \?: NSHomeDirectory\(\) command:command\]/);
  // The Library steps aside first, and only the root view's delegate is asked.
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(method(root, "- (void)sessionLibraryView:(iTermSessionLibraryView *)view didRequestResumeOfArcAtPath:(NSString *)path {"),
    /\[self hideWorkspaceLibrary\];\n\s*\[self\.delegate rootTerminalView:self didRequestResumeArcAtPath:path\];/);
});

test("actions run Twin-Sparrow's CLI by argv, off the main thread, and never through a shell", () => {
  const actions = read("sources/Browser/Library/iTermSessionLibraryActions.swift");
  assert.match(actions, /\["library", verb, "--json", "--"\] \+ arguments/);
  assert.match(actions, /private func run\(verb: String, arguments: \[String\]\) -> Outcome \{\n\s*dispatchPrecondition\(condition: \.onQueue\(queue\)\)/);
  // The purge is Twin-Sparrow's own (to the Trash, never unlinked), once a day, and only a purge that ran is recorded.
  const purge = actions.slice(actions.indexOf("@objc func purgeIfDue()"), actions.indexOf("/// The working folder recorded"));
  assert.match(purge, /self\.run\(verb: "purge", arguments: \[\]\)/);
  assert.match(purge, /if outcome\.ran \{\n\s*defaults\.set\(Date\(\), forKey: Self\.lastPurgeDefaultsKey\)/);
  assert.match(actions, /purgeInterval: TimeInterval = 24 \* 60 \* 60/);
  // Only the one-time PATH probe uses a shell, and it is handed no page data.
  assert.equal(actions.split('URL(fileURLWithPath: "/bin/zsh")').length - 1, 1);
  assert.match(actions, /\["-i", "-l", "-c", "print -r -- \\"aurelian-cli=\$\(whence -p twin-sparrow\)\\"; print -r -- \\"aurelian-path=\$PATH\\""\]/);
  // Bounded: a stuck CLI is stopped, then killed.
  assert.match(actions, /actionTimeout: TimeInterval = 30/);
  assert.match(actions, /process\.terminate\(\)[\s\S]*kill\(process\.processIdentifier, SIGKILL\)/);
  // The native harness (tests/aurelian_library_actions_native.swift) covers the behaviour; it must keep covering it.
  const harness = read("tests/aurelian_library_actions_native.swift");
  for (const check of ["a session file comes back exactly as sent", "a folder linked outside is refused", "a name is an argument, never shell text", "output that is not a report is not a success", "part of a batch: what moved can come back", "a purge with nothing to move succeeds", "not again within the day"]) {
    assert.ok(harness.includes(check), check);
  }
});

test("2041's sidebar and Library scrollbars are micro: 3px, and nothing that overrides them", () => {
  const sidebar = read("sources/Browser/Sidebar/sidebar.css");
  assert.doesNotMatch(sidebar, /^\s*scrollbar-(width|color)\s*:/m, "the sidebar declares neither");
  assert.match(sidebar, /\.scroll::-webkit-scrollbar \{\n\s*width: 3px;/);
  const css = read("sources/Browser/Library/library.css");
  // Measured in WebKit with "Show scroll bars: Always": 17px plain, 13px with
  // scrollbar-width: thin, 3px with ::-webkit-scrollbar alone, 13px with both.
  assert.doesNotMatch(css, /^\s*scrollbar-(width|color)\s*:/m, "no declaration of either");
  assert.match(css, /\.library-list::-webkit-scrollbar,\n\.reading::-webkit-scrollbar \{\n\s*width: 3px;/);
  assert.match(css, /\.reading::-webkit-scrollbar-thumb \{\n\s*background: var\(--sb-scrollbar\);\n\s*border-radius: 2px;/);
  // Tidy's chosen rows that touch read as one band.
  assert.match(css, /\.arc\.is-chosen \+ \.arc\.is-chosen \{\n\s*border-top-left-radius: 0;/);
  assert.match(css, /\.arc\.is-chosen:has\(\+ \.arc\.is-chosen\) \{\n\s*border-bottom-left-radius: 0;/);
});

test("the Library speaks the sidebar's type grammar, role for role", () => {
  const css = read("sources/Browser/Library/library.css");
  const sidebar = read("sources/Browser/Sidebar/sidebar.css");
  const rule = (source, selector) => {
    const start = source.indexOf(`${selector} {`);
    assert.notEqual(start, -1, `missing ${selector}`);
    return source.slice(start, source.indexOf("}", start));
  };
  // Every size is a sidebar token, but for the one role the sidebar has none
  // for: the title of the arc being read (and its editor).
  const literal = [...css.matchAll(/font-size:\s*([^;]+);/g)].map((m) => m[1]).filter((v) => !/^var\(--sb-(size|size-sm|size-xs|eyebrow-size)\)$|^inherit$/.test(v));
  assert.deepEqual(literal, ["calc(17px * var(--sb-zoom))", "calc(17px * var(--sb-zoom))"]);
  // Section labels are the sidebar's eyebrow, declaration for declaration.
  const eyebrow = rule(sidebar, ".eyebrow");
  const labels = rule(css, ".day-label,\n.reading-label");
  for (const declaration of ["font-family: var(--sb-mono);", "font-size: var(--sb-eyebrow-size);", "font-weight: 500;", "letter-spacing: 0.16em;", "text-transform: uppercase;", "color: var(--sb-ink-muted);"]) {
    assert.ok(eyebrow.includes(declaration), `sidebar eyebrow: ${declaration}`);
    assert.ok(labels.includes(declaration), `Library labels: ${declaration}`);
  }
  // Counts: the arc count, ages and Tab's hint, as the sidebar's project counts.
  for (const selector of [".library-count", ".arc-age", ".library-hint"]) {
    assert.match(rule(css, selector), /font-size: var\(--sb-size-xs\);\n\s*font-weight: 500;/, selector);
  }
  assert.match(rule(sidebar, ".project-header .count"), /font-size: var\(--sb-size-xs\);[\s\S]*font-weight: 500;/);
  // Paths: mono at the sidebar's path size.
  for (const selector of [".library-path", ".reading-folder", ".reading-file"]) {
    assert.match(rule(css, selector), /font-family: var\(--sb-mono\);\n\s*font-size: var\(--sb-size-xs\);/, selector);
  }
  // Line one is the sidebar's search field; row titles are its row titles.
  assert.match(rule(css, ".library-head"), /height: calc\(34px \* var\(--sb-zoom\)\);[\s\S]*padding: 0 10px;\n\s*border-radius: 8px;\n\s*background: var\(--sb-field-bg\);/);
  assert.match(rule(css, ".library-glyph"), /width: var\(--sb-mark\);\n\s*height: var\(--sb-mark\);/);
  assert.match(rule(css, ".library-query"), /font-size: var\(--sb-size-sm\);/);
  assert.match(rule(css, ".arc-title"), /font-size: var\(--sb-size\);\n\s*line-height: 1\.3;\n\s*font-weight: var\(--sb-row-weight\);/);
  // Kept apart on purpose: the recall line is prose, so not mono.
  assert.doesNotMatch(rule(css, ".arc-recall"), /--sb-mono/);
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
  for (const name of ["iTermSessionLibraryView.swift", "iTermSessionLibraryIndexSource.swift", "iTermSessionLibraryActions.swift"]) {
    assert.match(project, new RegExp(`iTermSidecarBrowserAdapter\\.swift in Sources \\*/,\\n(?:\\t+\\w+ /\\* \\w+\\.swift in Sources \\*/,\\n)*\\t+\\w+ /\\* ${name.replace(".", "\\.")} in Sources \\*/,`), name);
  }
});
