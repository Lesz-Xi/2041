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
  const element = (tag) => {
    const node = {
      tagName: tag, id: "", textContent: "", hidden: false, className: "", type: "", dateTime: "", scrollTop: 0, tabIndex: 0,
      children: [], attributes: {}, handlers: {}, dataset: {}, revealed: null,
      append(...nodes) { this.children.push(...nodes); },
      replaceChildren(...nodes) { this.children = nodes.flatMap((n) => (n.tagName === "fragment" ? n.children : [n])); },
      setAttribute(name, value) { this.attributes[name] = String(value); },
      addEventListener(type, handler) { (this.handlers[type] ??= []).push(handler); },
      click() { for (const handler of this.handlers.click ?? []) handler({}); },
      focus() { this.focused = true; },
      scrollIntoView(options) { this.revealed = options.block; },
    };
    node.classList = {
      add: (c) => { if (!node.className.split(" ").includes(c)) node.className = `${node.className} ${c}`.trim(); },
      remove: (c) => { node.className = node.className.split(" ").filter((x) => x !== c).join(" "); },
      contains: (c) => node.className.split(" ").includes(c),
    };
    return node;
  };
  const ids = ["library", "list", "title", "path", "count", "hint", "status", "groups", "elsewhere", "reading"];
  const elements = new Map(ids.map((id) => [id, element("div")]));
  const style = new Map();
  const document = {
    documentElement: { dataset: {}, style: { setProperty: (key, value) => style.set(key, value) } },
    getElementById: (id) => elements.get(id) ?? null,
    createDocumentFragment: () => element("fragment"),
    createElement: (tag) => element(tag),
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
      listener({ isComposing: false, metaKey: false, ctrlKey: false, altKey: false, preventDefault: () => { prevented = true; }, ...event });
    }
    return prevented;
  };
  const text = (id) => elements.get(id).textContent;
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
  return { api: context.AurelianLibrary, document, elements, messages, style, key, text, days, lines, selectedLine, pane };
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

test("the history icon opens the Library on the active tab's folder; Open Quickly keeps ⌘⇧O", () => {
  const terminal = read("sources/TerminalView/PseudoTerminal.m");
  const search = method(terminal, "- (void)workspaceRailViewDidRequestSearch:(iTermWorkspaceRailView *)railView {");
  assert.match(search, /\[_contentView toggleWorkspaceLibraryInDirectory:self\.currentSession\.currentLocalWorkingDirectory\s+activeArc:\[announced isKindOfClass:NSString\.class\] \? announced : nil\];/);
  assert.match(search, /valueForVariableName:@"user\.twinSparrowSession"/);
  // Each open tells the page where it is, before the index arrives.
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const show = method(root, "- (void)showWorkspaceLibraryInDirectory:(NSString *)directory activeArc:(NSString *)activeArc {");
  assert.ok(show.indexOf("setScopeDirectory:directory home:NSHomeDirectory() activeArc:activeArc") > 0);
  assert.ok(show.indexOf("setScopeDirectory:directory home:NSHomeDirectory() activeArc:activeArc") < show.indexOf("startObservingIndex"));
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
  for (const signature of ["- (void)showWorkspaceLibraryInDirectory:(NSString *)directory activeArc:(NSString *)activeArc {", "- (void)hideWorkspaceLibrary {"]) {
    assert.doesNotMatch(method(root, signature), /workspaceSidecarExpanded|selectedModeIndex|workspaceSidecarPreferredWidth/);
  }
  // Closing returns keyboard focus to what had it.
  assert.match(method(root, "- (void)hideWorkspaceLibrary {"), /makeFirstResponder:previous/);
  // The index is read only while the Library shows, and a closed window lets go.
  assert.match(method(root, "- (void)showWorkspaceLibraryInDirectory:(NSString *)directory activeArc:(NSString *)activeArc {"), /startObservingIndex/);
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
