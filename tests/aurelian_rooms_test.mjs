// Rooms (plan 2026-12-15, Phase 2): the sidebar's Rooms section, and how a
// room's row, menu, order and tabs are wired natively.
// Run: node --test tests/aurelian_rooms_test.mjs
// The rooms' own logic (worktree or copy, archive, store) is tested natively:
// tests/aurelian_rooms_native.swift.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

/** The body of one Objective-C method, from its signature to the next method. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const pattern = /\n[-+] \(/g;
  pattern.lastIndex = start + signature.length;
  const next = pattern.exec(source);
  return source.slice(start, next ? next.index : undefined);
}

// ── The sidebar page, booted in a small DOM ───────────────────────────────

class FakeElement {
  constructor(tagName) {
    this.tagName = tagName.toUpperCase();
    this.className = "";
    this.dataset = {};
    this.style = { transform: "", setProperty() {} };
    const names = new Set();
    this.classList = { add: (n) => names.add(n), remove: (n) => names.delete(n), contains: (n) => names.has(n) };
    this.listeners = new Map();
    this.children = [];
    this.attributes = new Map();
    this.textContent = "";
    this.innerHTML = "";
    this.title = "";
    this.clientWidth = 0; // no layout here: subtitles are not truncated
    this.rect = { left: 0, top: 0, width: 200, height: 10, bottom: 10 };
  }
  addEventListener(type, listener) {
    this.listeners.set(type, [...(this.listeners.get(type) ?? []), listener]);
  }
  dispatch(type, event = {}) {
    const full = { stopPropagation() {}, preventDefault() { this.defaultPrevented = true; }, ...event };
    for (const listener of this.listeners.get(type) ?? []) listener(full);
    return full;
  }
  appendChild(child) { this.children.push(child); return child; }
  replaceChildren() { this.children = []; }
  querySelector() { return null; }
  querySelectorAll() { return []; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  getBoundingClientRect() { return this.rect; }
  setPointerCapture() {}
  closest() { return null; }
  focus() {}
  select() {}
}

// Rooms is a row of the top rail (Phase 5b): its list opens under it, and its
// + asks for a new room. The page opens it here, as a click on the row would.
function loadSidebar({ open = true } = {}) {
  const messages = [];
  const documentListeners = new Map();
  const scroll = new FakeElement("div");
  const rail = Object.fromEntries(["roomsToggle", "newRoom", "roomsCount", "roomsEmber"].map((id) => [id, new FakeElement("div")]));
  scroll.scrollTop = 0;
  scroll.rect = { left: 0, top: 0, width: 240, height: 800, bottom: 800 };
  const document = {
    activeElement: null,
    documentElement: new FakeElement("html"),
    addEventListener(type, listener) {
      documentListeners.set(type, [...(documentListeners.get(type) ?? []), listener]);
    },
    createElement: (tagName) => new FakeElement(tagName),
    createTextNode: (text) => ({ nodeType: 3, textContent: text }),
    getElementById: (id) => (id === "scroll" ? scroll : rail[id] ?? null),
    querySelectorAll: () => [],
  };
  const window = { webkit: { messageHandlers: { sidebar: { postMessage: (m) => messages.push(JSON.parse(JSON.stringify(m))) } } } };
  const context = vm.createContext({
    console,
    document,
    window,
    requestAnimationFrame: (callback) => callback(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} },
    setTimeout: () => 0,
    clearTimeout: () => {},
  });
  vm.runInContext(read("sources/Browser/Sidebar/sidebar.js"), context, { filename: "sidebar.js" });
  if (open) rail.roomsToggle.dispatch("click");
  messages.length = 0;
  const fire = (type, event) => {
    for (const listener of documentListeners.get(type) ?? []) listener(event);
  };
  return { context, scroll, messages, fire, rail };
}

function state(overrides = {}) {
  return {
    theme: "dark",
    primaryActions: [],
    projects: [{ id: "alpha", title: "alpha", collapsed: true, pinned: false, kind: "local", items: [] }],
    unfiled: [{ id: "s1", title: "s1", subtitle: "~/s1", kind: "shell", live: true }],
    nodesFilter: "all",
    ...overrides,
  };
}

const room = (id, extra = {}) => ({ id, title: `Review ${id}`, subtitle: "Aurelian_v2 · room/review", state: "idle", ...extra });

/** Each top-level section's label, in order. */
function sectionLabels(scroll) {
  return scroll.children.map((section) => {
    const eyebrow = section.children.find((c) => c.className === "eyebrow");
    return eyebrow?.children.find((c) => c.className === "title")?.textContent ?? null;
  });
}

function roomsSection(scroll) {
  return scroll.children.find((section) => section.className === "section rooms-list");
}

const roomRowsOf = (scroll) => roomsSection(scroll).children.filter((c) => String(c.className).startsWith("row room"));
const textOf = (node) => [node.textContent, ...(node.children ?? []).map(textOf)].join("");

test("Rooms opens under its row, above Projects and Today, and says so when it is empty", () => {
  // Phase 5b (canvas n1250f7): Rooms is a row of the top rail, its list folded
  // until that row opens it; the row is its heading. Recents went with the facets.
  const closed = loadSidebar({ open: false });
  closed.context.window.AurelianSidebar.setState(state());
  assert.equal(roomsSection(closed.scroll), undefined, "folded at first");
  const { context, scroll } = loadSidebar();
  context.window.AurelianSidebar.setState(state());
  assert.equal(scroll.children[0], roomsSection(scroll), "first, under the top rail");
  assert.deepEqual(sectionLabels(scroll).filter(Boolean), ["Projects", "Today"]);
  const section = roomsSection(scroll);
  assert.equal(section.children.find((c) => c.className === "empty-hint")?.textContent, "No rooms yet.");
});

test("the Rooms row's + asks for a new room, and only that", () => {
  const { context, messages, rail } = loadSidebar();
  context.window.AurelianSidebar.setState(state());
  assert.match(read("sources/Browser/Sidebar/sidebar.html"), /id="newRoom" title="New room" aria-label="New room"/);
  rail.newRoom.dispatch("click");
  assert.deepEqual(messages, [{ action: "newRoom" }]);
});

test("a room's row: its state's mark, and a waiting room's line in place of its subtitle", () => {
  const { context, scroll } = loadSidebar();
  context.window.AurelianSidebar.setState(state({ rooms: [
    room("w", { state: "waiting", reason: "Approve the push?" }),
    room("k", { state: "working" }),
    room("f", { state: "finished", finding: true }),
    room("i"),
  ] }));
  const rows = roomRowsOf(scroll);
  assert.deepEqual(rows.map((r) => r.className), ["row room room-waiting", "row room room-working", "row room room-finished", "row room room-idle"]);
  assert.deepEqual(rows.map((r) => r.children[0].className), ["room-mark waiting", "room-mark working", "room-mark finished", "room-mark idle"]);
  const waiting = rows[0];
  assert.match(textOf(waiting), /Approve the push\?/);
  assert.doesNotMatch(textOf(waiting), /room\/review/, "the line replaces the subtitle while it waits");
  assert.match(textOf(waiting), /needs you/);
  assert.match(textOf(rows[2]), /finding/);
  assert.doesNotMatch(textOf(rows[3]), /finding|needs you/);
  assert.match(textOf(rows[3]), /Aurelian_v2 · room\/review/);
});

test("a room's row opens on click; its menu opens from the kebab or a right click", () => {
  const { context, scroll, messages } = loadSidebar();
  context.window.AurelianSidebar.setState(state({ rooms: [room("r1")] }));
  const row = roomRowsOf(scroll)[0];
  row.dispatch("click");
  assert.deepEqual(messages.at(-1), { action: "rowClick", section: "room", id: "r1" });
  const kebab = row.children.find((c) => c.className === "kebab");
  kebab.dispatch("click");
  assert.equal(messages.at(-1).action, "rowMenu");
  assert.equal(messages.at(-1).section, "room");
  assert.equal(messages.at(-1).id, "r1");
  const right = row.dispatch("contextmenu");
  assert.equal(right.defaultPrevented, true);
  assert.equal(messages.at(-1).action, "rowMenu");
});

test("native's rooms are held to their shape", () => {
  const { context, scroll } = loadSidebar();
  context.window.AurelianSidebar.setState(state({ rooms: [
    null, "r", { title: "no id" }, { id: "" },
    { id: "odd", title: 7, subtitle: {}, state: "exploding", finding: "yes", reason: 3 },
  ] }));
  const rows = roomRowsOf(scroll);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].className, "row room room-idle", "an unknown state is idle");
  assert.match(textOf(rows[0]), /Room/, "a missing title shows as Room");
  assert.doesNotMatch(textOf(rows[0]), /finding/, "only true is a finding");
  context.window.AurelianSidebar.setState(state({ rooms: "not a list" }));
  assert.equal(roomRowsOf(scroll).length, 0);
});

test("dragging a room reports the rooms' new order", () => {
  const { context, scroll, messages, fire } = loadSidebar();
  context.window.AurelianSidebar.setState(state({ rooms: [room("a"), room("b"), room("c")] }));
  const rows = roomRowsOf(scroll);
  assert.deepEqual(rows.map((r) => r.getAttribute("data-reorder")), ["rooms", "rooms", "rooms"]);
  rows.forEach((node, i) => { node.rect = { left: 0, top: 300 + i * 40, width: 200, height: 36, bottom: 336 + i * 40 }; });
  const pointer = (clientY, extra = {}) => ({ button: 0, pointerId: 3, clientY, target: null, preventDefault() {}, ...extra });
  rows[0].dispatch("pointerdown", pointer(318, { target: rows[0] }));
  fire("pointermove", pointer(408)); // centre 318+90 passes c's midpoint (398)
  fire("pointerup", pointer(408));
  assert.deepEqual(messages.map((m) => [m.action, m.section, m.ids]), [["reorderSidebar", "rooms", ["b", "c", "a"]]]);
});

test("a single room is not draggable", () => {
  const { context, scroll } = loadSidebar();
  context.window.AurelianSidebar.setState(state({ rooms: [room("only")] }));
  assert.equal(roomRowsOf(scroll)[0].getAttribute("data-reorder"), null);
});

test("sidebar.js is rebuilt from sidebar.ts", () => {
  const js = read("sources/Browser/Sidebar/sidebar.js");
  assert.match(js, /function sanitizeRoom\(raw\)/);
  assert.match(js, /post\(\{ action: "newRoom" \}\)/);
});

// ── Native wiring ─────────────────────────────────────────────────────────

test("the rail sends rooms to the page and takes back only known requests", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /@"rooms": self\.sidebarRoomItems \?: @\[\]/);
  assert.match(rail, /!\[section isEqualToString:@"projects"\] &&\s*!\[section isEqualToString:@"recents"\] &&\s*!\[section isEqualToString:@"rooms"\]/);
  assert.match(rail, /\[action isEqualToString:@"newRoom"\]\) \{\s*if \(\[self\.delegate respondsToSelector:@selector\(workspaceRailViewDidRequestNewRoom:\)\]\)/);
  assert.match(read("sources/TerminalView/iTermWorkspaceRailView.h"), /- \(void\)workspaceRailViewDidRequestNewRoom:\(iTermWorkspaceRailView \*\)railView;/);
});

test("a room's tabs are the room's: kept out of projects and Recents, and read in every window", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  const lists = method(pt, "- (void)updateWorkspaceSidebarLists {");
  assert.match(lists, /if \(\[rooms roomIdentifierContainingPath:cwd\]\) \{\s*continue;\s*\}/);
  assert.ok(lists.indexOf("roomIdentifierContainingPath:cwd") < lists.indexOf("BOOL live = !session.exited;"),
    "filed before the row is built");
  assert.match(lists, /rail\.sidebarRoomItems = \[rooms sidebarRowsWithSessionStates:\[PseudoTerminal workspaceRoomSessionStates\]\];\s*rail\.sidebarThreadItems = [^;]*;\s*\[rail setSidebarProjectItems:/);
  const states = method(pt, "+ (NSDictionary<NSString *, NSDictionary *> *)workspaceRoomSessionStates {");
  assert.match(states, /\[\[iTermController sharedInstance\] terminals\]/, "every window, not this one");
  assert.match(states, /workspaceSidebarAddAttentionToRow:attention guid:session\.guid live:live/);
  assert.match(states, /isEqual:@"waiting"/);
});

test("a room's row goes to its tab, else opens one in it", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pt, /if \(\[section isEqualToString:@"room"\]\) \{\s*\[self workspaceRoomOpen:identifier\];\s*return;\s*\}/);
  const open = method(pt, "- (void)workspaceRoomOpen:(NSString *)roomID {");
  assert.match(open, /workspaceLibraryRevealSession:session/);
  assert.match(open, /workspaceRailLaunchInDirectory:workPath command:nil/);
  const find = method(pt, "- (PTYSession *)workspaceRoomSession:(NSString *)roomID owner:");
  assert.match(find, /\[terms removeObject:self\];\s*\[terms insertObject:self atIndex:0\];/, "this window first");
});

test("a room's menu: open, finding, reveal, copy path, finished, archive", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pt, /\} else if \(\[section isEqualToString:@"room"\]\) \{\s*menu = \[self workspaceSidebarRoomMenuForIdentifier:identifier\];/);
  const menu = method(pt, "- (NSMenu *)workspaceSidebarRoomMenuForIdentifier:(NSString *)roomID {");
  const titles = [...menu.matchAll(/workspaceRoomMenuItem:(?:@"([^"]+)"|\[details\[@"finished"\] boolValue\] \? @"([^"]+)" : @"([^"]+)")/g)]
    .map((m) => m[1] ?? `${m[2]} | ${m[3]}`);
  assert.deepEqual(titles, ["Open Terminal Here", "Open Finding", "Reveal in Finder", "Copy Path", "Mark as Not Finished | Mark Finished", "Archive…"]);
  assert.match(menu, /if \(\[details\[@"hasFinding"\] boolValue\]\) \{\s*\[menu addItem:\[self workspaceRoomMenuItem:@"Open Finding"/, "only once it is there");
  const archive = method(pt, "- (void)workspaceRoomArchive:(NSMenuItem *)sender {");
  assert.match(archive, /\[iTermRoomActions archiveRoom:roomID window:self\.window liveTabs:live completion:/);
  assert.match(archive, /liveOnly:YES/);
  assert.match(pt, /\} else if \(\[section isEqualToString:@"rooms"\]\) \{\s*\[\[iTermRoomsStore shared\] reorderRoomsWithIdentifiers:identifiers\];/);
});

test("the Rooms +, and the brief opened for a room", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(method(pt, "- (void)workspaceRailViewDidRequestNewRoom:(iTermWorkspaceRailView *)railView {"),
    /showWorkspaceCreateForRoomWithProjects:\[self workspaceCreateProjectChoices\]/);
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const show = method(root, "- (void)showWorkspaceCreateForRoomWithProjects:");
  assert.match(show, /presetRoom\]/);
  assert.match(show, /focusPage\]/);
  const view = read("sources/Browser/Create/iTermCreateBriefView.swift");
  assert.match(view, /@objc func presetRoom\(\)/);
});

test("a room's brief is written into the room, never into argv", () => {
  const view = read("sources/Browser/Create/iTermCreateBriefView.swift");
  const start = view.indexOf("private func submitRoom(");
  const body = view.slice(start, view.indexOf("\n    private func ", start + 1));
  assert.match(body, /room\.contextPath/);
  assert.match(body, /iTermCreateBriefStore\.promptFileName/);
  assert.match(body, /archive\([^)]*force: true\)/, "a room that failed to start is taken back");
  assert.match(body, /iTermRoomsStore\.shared\.add\(room\)/);
});

test("the Rooms code is compiled once, in a Rooms group", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["iTermRoomTemplates.swift", "iTermRoomsStore.swift", "iTermRoomFactory.swift", "iTermRoomActions.swift"]) {
    assert.equal(project.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled once`);
    assert.match(project, new RegExp(`path = "sources/Aurelian/Rooms/${name.replace(".", "\\.")}"`));
  }
  assert.match(project, /A6F1RMS00000000000000021 \/\* Rooms \*\/ = \{\s*isa = PBXGroup;/);
});

// ── Audit follow-ups (2026-12-15) ─────────────────────────────────────────

test("archiving names what it would lose: uncommitted changes and files git ignores", () => {
  const actions = read("sources/Aurelian/Rooms/iTermRoomActions.swift");
  const factory = read("sources/Aurelian/Rooms/iTermRoomFactory.swift");
  assert.match(factory, /case needsConfirmation\(changed: \[String\], ignored: \[String\]\)/);
  assert.doesNotMatch(factory, /case dirty\b/, "one result for every loss, so forcing past one never hides the other");
  assert.match(factory, /"status", "--porcelain=v1", "-z", "--ignored"\]/);
  assert.match(factory, /archiveRisks\(statusZ: status\.raw, context: context\)/, "the untrimmed output: a first status code can begin with a space");
  assert.match(actions, /case \.success\(\.needsConfirmation\(let changed, let ignored\)\):/);
  assert.match(actions, /has files git ignores\./);
  assert.match(actions, /Archiving deletes them with the worktree: \\\(listed\(ignored\)\)\./);
  assert.match(actions, /has uncommitted changes and files git ignores\./);
  assert.match(actions, /return more > 0 \? "\\\(shown\) and \\\(more\) more" : shown/);
});

test("archiving removes only a folder inside the rooms folder", () => {
  const factory = read("sources/Aurelian/Rooms/iTermRoomFactory.swift");
  const archive = factory.slice(factory.indexOf("func archive(_ room: iTermRoom"), factory.indexOf("static func archiveRisks("));
  const guardAt = archive.indexOf("guard isInsideRoomsRoot(room.path) else {");
  assert.ok(guardAt > 0, "the check is in archive");
  for (const later of ["git([\"-C\", room.path, \"status\"", "moveItem(at: context", "\"worktree\", \"remove\"", "trashItem("]) {
    assert.ok(archive.indexOf(later) > guardAt, `checked before ${later}`);
  }
  assert.match(factory, /resolvingSymlinksInPath\(\)\.path, rootResolved\)/, "a link is followed before it is trusted");
});

test("2041's folders have one owner that is never nil", () => {
  const actions = read("sources/Aurelian/Rooms/iTermRoomActions.swift");
  assert.match(actions, /if let path = FileManager\.default\.applicationSupportDirectory\(\), !path\.isEmpty \{/);
  assert.match(actions, /\.appendingPathComponent\("2041-support", isDirectory: true\)/);
  assert.match(actions, /@objc\(iTermAurelianFolders\)/);
  // The only direct caller in 2041's own code is that owner.
  for (const path of ["sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift",
    "sources/Browser/Create/iTermCreateBriefStore.swift", "sources/Aurelian/Rooms/iTermRoomsStore.swift",
    "sources/Aurelian/Rooms/iTermRoomFactory.swift"]) {
    assert.doesNotMatch(read(path), /applicationSupportDirectory\(\)/, path);
  }
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(root, /NSString \*briefs = \[iTermAurelianFolders briefs\];/);
  assert.doesNotMatch(root, /\[\[NSFileManager defaultManager\] applicationSupportDirectory\] stringByAppendingPathComponent:@"Briefs"\]/);
  assert.match(read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift"), /return iTermRooms\.supportFolder/);
});

test("closing a window takes every panel with it", () => {
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  const start = root.indexOf("- (void)shutdown {");
  const shutdown = root.slice(start, root.indexOf("\n}\n", start));
  // Every panel hosted in a child window of its own is detached here.
  const panels = [...root.matchAll(/^- \(void\)(detachWorkspace\w+Window) \{/gm)].map((m) => m[1]);
  assert.ok(panels.includes("detachWorkspaceSettingsWindow") && panels.length >= 5, panels.join(", "));
  for (const detach of panels) {
    assert.match(shutdown, new RegExp(`\\[self ${detach}\\];`), `shutdown calls ${detach}`);
  }
});
