// The Sumi × Factory sidebar (plan 2026-12-15-chat-mode, Phase 5b; canvas
// n1250f7): Search or jump to, New chat, Rooms, then Projects (+), each
// holding its chats and terminals, and Today, the day's chats with the one
// waiting on you first. A thread is one of Sumi's chats.
// Run: node --test tests/aurelian_sumi_sidebar_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

class FakeElement {
  constructor(tagName, id = "") {
    this.tagName = tagName.toUpperCase();
    this.id = id;
    this.className = "";
    this.dataset = {};
    this.style = { transform: "", setProperty: (name, value) => { this.style[name] = value; } };
    const names = new Set();
    this.classList = { add: (n) => names.add(n), remove: (n) => names.delete(n), contains: (n) => names.has(n), toggle() {} };
    this.listeners = new Map();
    this.children = [];
    this.attributes = new Map();
    this.textContent = "";
    this.innerHTML = "";
    this.title = "";
    this.hidden = false;
    this.value = "";
    this.clientWidth = 0;
    this.rect = { left: 0, top: 0, width: 200, height: 10, bottom: 10 };
    this.glyph = null;
  }
  addEventListener(type, listener) {
    this.listeners.set(type, [...(this.listeners.get(type) ?? []), listener]);
  }
  dispatch(type, event = {}) {
    const full = { stopPropagation() {}, preventDefault() { this.defaultPrevented = true; }, ...event };
    for (const listener of this.listeners.get(type) ?? []) listener(full);
    return full;
  }
  click() { this.dispatch("click"); }
  append(...nodes) { this.children.push(...nodes); }
  appendChild(child) { this.children.push(child); return child; }
  replaceChildren() { this.children = []; }
  querySelector(selector) {
    if (selector === "[data-glyph]") return (this.glyph ??= new FakeElement("span"));
    return null;
  }
  querySelectorAll() { return []; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  getBoundingClientRect() { return this.rect; }
  setPointerCapture() {}
  closest() { return null; }
  focus() {}
  blur() {}
  select() {}
}

function walk(node, visit) {
  visit(node);
  for (const child of node.children ?? []) walk(child, visit);
}

function find(root, predicate) {
  const found = [];
  walk(root, (node) => { if (predicate(node)) found.push(node); });
  return found;
}

function loadSidebar() {
  const messages = [];
  const ids = ["scroll", "newChatAction", "newChatShortcut", "roomsToggle", "newRoom", "roomsCount", "roomsEmber", "jump", "jumpInput"];
  const nodes = Object.fromEntries(ids.map((id) => [id, new FakeElement(id === "jumpInput" ? "input" : "div", id)]));
  const document = {
    activeElement: null,
    documentElement: new FakeElement("html"),
    addEventListener() {},
    createElement: (tagName) => new FakeElement(tagName),
    createTextNode: (text) => ({ nodeType: 3, textContent: text }),
    getElementById: (id) => nodes[id] ?? null,
    querySelector: (selector) =>
      selector === "#scroll .row" ? find(nodes.scroll, (n) => String(n.className).startsWith("row"))[0] ?? null : null,
    querySelectorAll: () => [],
  };
  const window = { webkit: { messageHandlers: { sidebar: { postMessage: (m) => messages.push(JSON.parse(JSON.stringify(m))) } } } };
  const context = vm.createContext({
    console,
    document,
    window,
    Date: FixedDate,
    performance: { now: () => 0 },
    requestAnimationFrame: (callback) => callback(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} },
    setTimeout: () => 0,
    clearTimeout: () => {},
  });
  // As sidebar.html loads them: the mark first, for the working thread's row.
  vm.runInContext(`${read("sources/Browser/Shared/mark.js")}\nthis.SumiMark = SumiMark;`, context, { filename: "mark.js" });
  vm.runInContext(read("sources/Browser/Sidebar/sidebar.js"), context, { filename: "sidebar.js" });
  messages.length = 0;
  return { setState: (s) => window.AurelianSidebar.setState(s), nodes, scroll: nodes.scroll, messages };
}

// The page's clock stands at noon today, so "today" can't flip mid-test.
const NOW = new Date().setHours(12, 0, 0, 0);
const MINUTE = 60_000;
class FixedDate extends Date {
  constructor(...args) { super(...(args.length ? args : [NOW])); }
  static now() { return NOW; }
}

function thread(id, extra = {}) {
  return { id, title: id, subtitle: `~/Developer/${id}`, updated: NOW - 2 * MINUTE, open: false, active: false, ...extra };
}

function state(extra = {}) {
  return { theme: "light", primaryActions: [], projects: [], unfiled: [], nodesFilter: "all", ...extra };
}

function labels(scroll) {
  return scroll.children.map((section) => {
    const eyebrow = section.children.find((c) => c.className === "eyebrow");
    return eyebrow?.children.find((c) => c.className === "title")?.textContent ?? null;
  }).filter(Boolean);
}

const sectionOf = (scroll, label) => scroll.children[scroll.children.map((s) => {
  const eyebrow = s.children.find((c) => c.className === "eyebrow");
  return eyebrow?.children.find((c) => c.className === "title")?.textContent ?? null;
}).indexOf(label)];
const threadRowsIn = (node) => find(node, (n) => String(n.className).startsWith("row thread"));
const titleOf = (row) => find(row, (n) => n.className === "rtitle")[0]?.textContent;

// ── The top rail ─────────────────────────────────────────────────────────

test("the top rail: New chat says ⌘T while ⌘T opens chats, and asks native for a chat", () => {
  const { setState, nodes, messages } = loadSidebar();
  setState(state({ newChatShortcut: "⌘T" }));
  assert.equal(nodes.newChatShortcut.textContent, "⌘T");
  setState(state({ revision: 2, newChatShortcut: "" }));
  assert.equal(nodes.newChatShortcut.textContent, "", "set to Terminal, ⌘T isn't New chat's");
  nodes.newChatAction.dispatch("click");
  assert.deepEqual(messages, [{ action: "newChat" }]);
});

test("Rooms' row: how many, the ember while one waits; it opens the list, which needs no heading of its own", () => {
  const { setState, nodes, scroll, messages } = loadSidebar();
  const rooms = [{ id: "r1", title: "fix", state: "waiting", reason: "Approve?" }, { id: "r2", title: "tidy", state: "idle" }];
  setState(state({ rooms }));
  assert.equal(nodes.roomsCount.textContent, "2");
  assert.equal(nodes.roomsEmber.hidden, false);
  const list = () => scroll.children.find((s) => s.className === "section rooms-list");
  assert.equal(list(), undefined, "folded at first, as the design draws it");
  nodes.roomsToggle.dispatch("click");
  assert.equal(nodes.roomsToggle.getAttribute("aria-expanded"), "true");
  assert.equal(scroll.children[0], list());
  assert.equal(find(list(), (n) => String(n.className).startsWith("row room")).length, 2);
  assert.deepEqual(labels(scroll), ["Projects", "Today"], "the row is its heading: Rooms isn't said twice");
  nodes.roomsToggle.dispatch("click");
  assert.equal(list(), undefined);
  nodes.newRoom.dispatch("click");
  assert.deepEqual(messages, [{ action: "newRoom" }]);
  setState(state({ revision: 2, rooms: [{ id: "r2", title: "tidy", state: "idle" }] }));
  assert.equal(nodes.roomsEmber.hidden, true, "the ember is for waiting only");
});

// ── Today ───────────────────────────────────────────────────────────────

test("Today: the day's chats, the ones waiting on you first with the ember, each with its time", () => {
  const { setState, scroll, messages } = loadSidebar();
  const yesterday = NOW - 30 * 60 * MINUTE;
  const earlierToday = NOW - 60 * MINUTE;
  setState(state({ threads: [
    thread("Markdown in the main view", { updated: NOW - 2 * MINUTE }),
    thread("Sign in to MCP servers", { updated: earlierToday, attentionState: "waiting", attentionReason: "Run this command?" }),
    thread("Rooms under their project", { updated: yesterday }),
    thread("Waiting since yesterday", { updated: yesterday, attentionState: "waiting" }),
  ] }));
  const rows = threadRowsIn(sectionOf(scroll, "Today"));
  assert.deepEqual(rows.map(titleOf), ["Sign in to MCP servers", "Waiting since yesterday", "Markdown in the main view"]);
  assert.deepEqual(rows.map((r) => r.children[0].className), ["thread-mark waiting", "thread-mark waiting", "thread-mark"]);
  assert.equal(find(rows[0], (n) => n.className === "rsub reason")[0]?.textContent, "Run this command?");
  assert.equal(find(rows[2], (n) => n.className === "thread-time")[0].textContent, "2m");
  rows[2].dispatch("click");
  assert.deepEqual(messages, [{ action: "openThread", id: "Markdown in the main view" }]);
});

test("a working chat's row turns the mark, and reduced motion stills it", () => {
  const { setState, scroll } = loadSidebar();
  setState(state({ threads: [thread("busy", { attentionState: "working", open: true })] }));
  const lead = threadRowsIn(sectionOf(scroll, "Today"))[0].children[0];
  assert.equal(lead.className, "thread-mark");
  assert.match(lead.innerHTML, /^<svg class="mark" viewBox="11 11 78 78" width="10" height="10"/);
  assert.doesNotMatch(lead.innerHTML, /<circle cx="33\.42"/, "at 10 px, no dots");
  const css = read("sources/Browser/Sidebar/sidebar.css");
  assert.match(css, /\.thread-mark\.working \.mark \{[^}]*animation: sumi-mark-turn 2\.4s linear infinite;/);
  assert.match(css, /@media \(prefers-reduced-motion: reduce\) \{\s+\.attention-mark,\s+\.attention-mark \*,\s+\.thread-mark \.mark \{\s+animation: none !important;/);
  assert.match(read("sources/Browser/Sidebar/sidebar.html"), /<script src="mark\.js"><\/script>\s+<script src="sidebar\.js"><\/script>/);
});

test("today is empty until a chat: it says how to start one", () => {
  const { setState, scroll } = loadSidebar();
  setState(state({ threads: [thread("old", { updated: NOW - 3 * 24 * 60 * MINUTE })] }));
  const today = sectionOf(scroll, "Today");
  assert.equal(threadRowsIn(today).length, 0);
  assert.equal(today.children.find((c) => c.className === "empty-hint").textContent, "No chats yet today. ⌘T starts one.");
});

// ── Projects ────────────────────────────────────────────────────────────

test("a project counts its chats and holds them before its terminals; collapsed, a waiting chat's ember is its own", () => {
  const { setState, scroll } = loadSidebar();
  const terminal = { id: "s1", title: "zsh", subtitle: "~/p", kind: "shell", live: true };
  const project = (collapsed) => ({ id: "p", title: "Aurelian_v2", collapsed, kind: "local", items: [terminal] });
  const threads = [thread("a", { projectId: "p", attentionState: "waiting" }), thread("b", { projectId: "p" }), thread("c")];
  setState(state({ projects: [project(false)], threads }));
  const header = find(scroll, (n) => n.className === "project-header")[0];
  assert.equal(header.children.find((c) => c.className === "count").textContent, "2", "its chats, not its tabs");
  const section = header && scroll.children.find((s) => s.children[0] === header);
  const rows = section.children.filter((c) => String(c.className).startsWith("row"));
  assert.deepEqual(rows.map((r) => r.className), ["row thread nested", "row thread nested", "row recent nested"]);
  setState(state({ revision: 2, projects: [project(true)], threads }));
  const collapsed = find(scroll, (n) => n.className === "project-header")[0];
  assert.equal(find(collapsed, (n) => String(n.className).startsWith("attention-mark"))[0]?.className, "attention-mark waiting");
});

test("Projects' + adds a project; Recents and the facets are gone", () => {
  const { setState, scroll, messages } = loadSidebar();
  setState(state({ unfiled: [{ id: "loose", title: "loose", kind: "shell", live: true }] }));
  const eyebrow = sectionOf(scroll, "Projects").children.find((c) => c.className === "eyebrow");
  const add = eyebrow.children.find((c) => c.className === "filter");
  assert.equal(add.getAttribute("aria-label"), "Add a project");
  add.dispatch("click");
  assert.equal(messages[0].action, "addProject");
  assert.ok(!labels(scroll).includes("Recents"));
  assert.equal(find(scroll, (n) => titleOf(n) === "loose" && String(n.className).startsWith("row")).length, 0,
    "a terminal outside every project is in the tab strip only (Chief, 2026-12-16)");
  const html = read("sources/Browser/Sidebar/sidebar.html");
  assert.doesNotMatch(html, /class="facets"|id="createAction"/);
});

// ── Search or jump to ───────────────────────────────────────────────────

test("Search or jump to finds chats, terminals and rooms by every word; ⏎ opens the first; ⎋ clears", () => {
  const { setState, nodes, scroll, messages } = loadSidebar();
  setState(state({
    projects: [{ id: "p", title: "p", collapsed: false, kind: "local", items: [{ id: "s1", title: "main build", subtitle: "~/p", kind: "shell", live: true }] }],
    threads: [thread("Markdown in the main view"), thread("Sign in")],
    rooms: [{ id: "r1", title: "main docs", state: "idle" }],
  }));
  nodes.jumpInput.value = "  main ";
  nodes.jumpInput.dispatch("input");
  assert.deepEqual(labels(scroll), ["Results"]);
  const rows = find(scroll, (n) => String(n.className).startsWith("row"));
  assert.deepEqual(rows.map((r) => r.className.split(" ").slice(0, 2).join(" ")), ["row thread", "row recent", "row room"]);
  nodes.jumpInput.value = "markdown view";
  nodes.jumpInput.dispatch("input");
  assert.deepEqual(find(scroll, (n) => String(n.className).startsWith("row")).map(titleOf), ["Markdown in the main view"]);
  nodes.jumpInput.dispatch("keydown", { key: "Enter" });
  assert.deepEqual(messages, [{ action: "openThread", id: "Markdown in the main view" }]);
  nodes.jumpInput.dispatch("keydown", { key: "Escape" });
  assert.equal(nodes.jumpInput.value, "");
  assert.deepEqual(labels(scroll), ["Projects", "Today"]);
  nodes.jumpInput.value = "nothing like it";
  nodes.jumpInput.dispatch("input");
  assert.equal(find(scroll, (n) => n.className === "empty-hint")[0].textContent, "Nothing here has that name.");
});

test("native's threads are held to their shape", () => {
  const { setState, scroll } = loadSidebar();
  setState(state({ threads: [
    { id: "", title: "no id" },
    { id: "x", title: "y".repeat(200), updated: "soon", projectId: 7 },
    "not a thread",
  ] }));
  const rows = threadRowsIn(scroll);
  assert.equal(rows.length, 0, "an untimed thread isn't today's");
  setState(state({ revision: 2, threads: [{ id: "x", title: "y".repeat(200), updated: NOW, attentionState: "waiting" }] }));
  const title = titleOf(threadRowsIn(sectionOf(scroll, "Today"))[0]);
  assert.equal(title.length, 80);
  assert.ok(title.endsWith("…"));
});

// ── Native ──────────────────────────────────────────────────────────────

test("native: threads are the chat records, with their project, their tab and its state", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const rows = pseudo.slice(pseudo.indexOf("- (NSArray<NSDictionary *> *)workspaceSidebarThreadRowsWithProjects:"), pseudo.indexOf("// Brings the tab showing"));
  assert.match(rows, /NSArray<NSDictionary \*> \*chats = \[iTermChatStore recentThreads\];/);
  assert.match(rows, /for \(NSDictionary \*thread in threads\)/);
  assert.match(rows, /\[folder isEqualToString:path\] \|\| \[folder hasPrefix:\[path stringByAppendingString:@"\/"\]\]/, "a project holds what is inside its folder");
  assert.match(rows, /NSString \*folder = cwd\.stringByStandardizingPath;/, "both sides standardized (found live: /private/tmp)");
  assert.match(rows, /path\.length > deepest/, "the deepest project wins");
  assert.match(rows, /for \(PseudoTerminal \*term in \[\[iTermController sharedInstance\] terminals\]\)/, "a chat open in any window is open");
  assert.match(rows, /workspaceSidebarAddAttentionToRow:row guid:session\.guid live:!session\.exited/);
  const open = pseudo.slice(pseudo.indexOf("- (void)workspaceOpenThread:(NSString *)threadID {"), pseudo.indexOf("- (void)workspaceSidebarAddAttentionToRow"));
  assert.match(open, /if \(!chatID\.length \|\| !\[iTermChatStore directoryForChatID:chatID\]\) \{\s+return;/, "only a chat that exists");
  assert.match(open, /\[term workspaceLibraryRevealSession:session\]/, "its tab comes forward, in its window");
  assert.match(open, /\[self openSumiPageTabWithURLString:urlString\]/, "else it reopens here");
  assert.match(pseudo, /rail\.sidebarThreadItems = \[self workspaceSidebarThreadRowsWithProjects:registeredProjects currentGUID:currentGUID\];/);
  assert.match(pseudo, /name:iTermChatStore\.didChangeNotification/);
  assert.match(pseudo, /name:iTermNewTabKind\.didChangeNotification/);
  assert.match(pseudo, /NSString \*filter = @"all";/, "a stored filter no longer hides rows: its button went");
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /@"threads": self\.sidebarThreadItems \?: @\[\],/);
  assert.match(rail, /@"newChatShortcut": \[iTermNewTabKind opensChats\] \? @"⌘T" : @"",/);
  assert.match(rail, /\[action isEqualToString:@"openThread"\][\s\S]{0,300}didRequestOpenThread:chatID\]/);
});

test("native: a chat's first request is its title, and each request and turn its time", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /iTermAgentHost\.shared\.send\(\["type": "prompt", "session": chatID, "text": text\]\)\s+iTermChatStore\.noteRequest\(chatID, text: text\)/);
  assert.match(handler, /if event\["type"\] as\? String == "turn\.finished" \{\s+iTermChatStore\.noteActivity\(chatID\)/);
  const store = read("sources/Browser/Chat/iTermChatStore.swift");
  assert.match(store, /if record\.title == nil \{\s+record\.title = title\(from: text\)/, "the first request only");
});

// ── Phase 5c: threads started outside Sumi ──────────────────────────────

test("an agent's own session is listed where you keep its folder as a project, and says whose it is", () => {
  const { setState, scroll, messages } = loadSidebar();
  const project = { id: "p", title: "Aurelian_v2", collapsed: false, kind: "local", items: [] };
  setState(state({ projects: [project], threads: [
    thread("Sumi's own", { projectId: "p", updated: NOW - 5 * MINUTE }),
    thread("From the TUI", { projectId: "p", outside: true, agent: "twin-sparrow", updated: NOW - MINUTE }),
  ] }));
  const section = scroll.children.find((s) => s.children[0]?.className === "project-header");
  const rows = threadRowsIn(section);
  assert.deepEqual(rows.map(titleOf), ["From the TUI", "Sumi's own"]);
  assert.equal(rows[0].className, "row thread nested outside");
  assert.match(find(rows[0], (n) => n.className === "rtitle")[0].title, /Twin-Sparrow session · opens as a chat$/);
  rows[0].dispatch("click");
  assert.deepEqual(messages, [{ action: "openThread", id: "From the TUI" }]);
});

test("an agent's session in use elsewhere says so: Claude's and Codex's open as a copy, Twin-Sparrow's not yet", () => {
  const { setState, scroll, messages } = loadSidebar();
  const project = { id: "p", title: "Aurelian_v2", collapsed: false, kind: "local", items: [] };
  setState(state({ projects: [project], threads: [
    thread("Claude, busy", { projectId: "p", outside: true, agent: "claude", inUse: true, canOpen: true, updated: NOW - MINUTE }),
    // As a boxed BOOL can arrive from native: 1 and 0 (found live).
    thread("Twin-Sparrow, busy", { projectId: "p", outside: true, agent: "twin-sparrow", inUse: 1, canOpen: 0, updated: NOW - 2 * MINUTE }),
    thread("Codex, quiet", { projectId: "p", outside: true, agent: "codex", inUse: false, canOpen: true, updated: NOW - 9 * MINUTE }),
  ] }));
  const section = scroll.children.find((s) => s.children[0]?.className === "project-header");
  const rows = threadRowsIn(section);
  const time = (row) => find(row, (n) => n.className?.startsWith("thread-time"))[0];
  const tip = (row) => find(row, (n) => n.className === "rtitle")[0].title;
  assert.deepEqual(rows.map((row) => time(row).textContent), ["in use", "in use", "9m"]);
  assert.equal(time(rows[0]).className, "thread-time in-use");
  assert.match(tip(rows[0]), /Claude session · in use elsewhere · opens as a copy$/);
  assert.match(tip(rows[1]), /Twin-Sparrow session · in use elsewhere · opens once it isn't$/);
  assert.match(tip(rows[2]), /Codex session · opens as a chat$/);
  assert.equal(rows[1].className, "row thread nested outside unavailable", "grey: not now");
  assert.equal(rows[1].getAttribute("aria-disabled"), "true");
  rows[1].dispatch("click");
  assert.deepEqual(messages, [], "a session that can't be copied doesn't open while in use");
  rows[0].dispatch("click");
  assert.deepEqual(messages, [{ action: "openThread", id: "Claude, busy" }]);
});

test("native: outside threads merge with Sumi's chats, newest first, only in projects; opening one continues it in a chat", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const rows = pseudo.slice(pseudo.indexOf("- (NSArray<NSDictionary *> *)workspaceSidebarThreadRowsWithProjects:"), pseudo.indexOf("// Brings the tab showing"));
  assert.match(rows, /if \(projects\.count\) \{\s+\[\[iTermOutsideThreads shared\] refreshIfStale\];/, "asked for only once there is a project");
  assert.match(rows, /\[threads addObjectsFromArray:\[\[iTermOutsideThreads shared\] threadRowsExcludingChats:chats\]\];/);
  assert.match(rows, /return \[b\[@"updated"\] compare:a\[@"updated"\]\];/, "newest first");
  assert.match(rows, /if \(outside && !projectID\.length\) \{\s+continue;/, "only where you keep the folder");
  assert.match(rows, /\[\[@\{[^]*?\} mutableCopy\] autorelease\];/, "this file is MRC");
  const open = pseudo.slice(pseudo.indexOf("- (void)workspaceOpenThread:(NSString *)threadID {"), pseudo.indexOf("- (void)workspaceSidebarAddAttentionToRow"));
  assert.match(open, /NSUUID \*uuid = \[\[\[NSUUID alloc\] initWithUUIDString:threadID\] autorelease\];\s+NSString \*chatID = uuid \? threadID : \[\[iTermOutsideThreads shared\] chatIDForThreadID:threadID\];/);
  assert.match(pseudo, /name:iTermOutsideThreads\.didChangeNotification/);
  const outside = read("sources/Browser/Chat/iTermOutsideThreads.swift");
  assert.match(outside, /\["type": "threads\.list", "session": Self\.channel, "agent": agent, "limit": Self\.limit\]/);
  assert.match(outside, /static let maximumAge: TimeInterval = 60/, "at most once a minute");
  assert.match(outside, /iTermChatStore\.createChat\(inDirectory: entry\.cwd, agent: entry\.agent, resume: entry\.resume, title: entry\.title,/);
  assert.match(read("iTerm2.xcodeproj/project.pbxproj"), /iTermOutsideThreads\.swift in Sources/);
  // The in-use guard, natively: the rows carry it, and a chat made as a copy forks until it has its own session.
  assert.match(rows, /const BOOL canOpen = thread\[@"canOpen"\] \? \[thread\[@"canOpen"\] boolValue\] : YES;\s+row\[@"inUse"\] = @\(inUse\);\s+row\[@"canOpen"\] = @\(canOpen\);/, "boxed as BOOLs: true and false, not 1 and 0");
  assert.match(outside, /guard entry\.canOpen\(at: now\) else \{\s+return nil\s+\}/, "re-checked when it is opened");
  assert.match(outside, /fork: entry\.isInUse\(at: now\)\)/);
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /if record\.fork == true && record\.agent != "twin-sparrow" \{\s+command\["fork"\] = true/);
  assert.match(handler, /record\.resume = resume\s+\/\/ [^\n]*\n\s+record\.fork = nil\s+iTermChatStore\.save\(record\)/, "the copy, once made, is the chat's own");
});

// ── ⇧⌘O: Search or jump to (Chief, 2026-12-16) ───────────────────────────

test("⇧⌘O puts the cursor in Search or jump to; ⎋ clears it and goes back to the tab", () => {
  const xib = read("sources/MainMenu/MainMenu.xib");
  assert.match(xib, /<menuItem title="Search or Jump To" keyEquivalent="O" identifier="Open Quickly" id="Knm-gZ-dFc">\s+<connections>\s+<action selector="openQuickly:"/,
    "Open Quickly's key and item, renamed for what it does");
  const delegate = read("sources/AppKit/iTermApplicationDelegate.m");
  assert.match(delegate, /- \(IBAction\)openQuickly:\(id\)sender \{\s+PseudoTerminal \*term = [^;]+;\s+if \(\[term focusWorkspaceJump\]\) \{\s+return;\s+\}\s+\[\[iTermOpenQuicklyWindowController sharedInstance\] presentWindow\];/,
    "with no window, iTerm2's Open Quickly still answers");
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const focus = pseudo.slice(pseudo.indexOf("- (BOOL)focusWorkspaceJump {"), pseudo.indexOf("// ⎋ in Search or jump to"));
  assert.match(focus, /if \(!_contentView\.shouldShowWorkspaceRail\) \{\s+\[self toggleWorkspaceRailVisibility:nil\];/, "a hidden sidebar shows");
  assert.match(focus, /if \(_contentView\.workspaceSettingsVisible\) \{\s+\[_contentView hideWorkspaceSettings\];/, "Settings gives way");
  assert.match(focus, /\[rail focusSidebarJump\];/);
  assert.match(read("sources/TerminalView/iTermWorkspaceRailView.m"), /window\.AurelianSidebar\.focusJump\(\)/);
  assert.match(read("sources/Browser/Sidebar/sidebar.html"), /<span class="settings-search-key" aria-hidden="true">⇧⌘O<\/span>/);

  const { setState, nodes, messages, scroll } = loadSidebar();
  setState(state({ threads: [thread("Markdown in the main view")] }));
  nodes.jumpInput.value = "markdown";
  nodes.jumpInput.dispatch("input");
  nodes.jumpInput.dispatch("keydown", { key: "Escape" });
  assert.deepEqual(messages, [{ action: "jumpDone" }]);
  assert.equal(nodes.jumpInput.value, "");
  assert.ok(!find(scroll, (n) => n.className === "eyebrow").some((e) => e.children[0]?.textContent === "Results"));
});
