// Create (plan 2026-12-15, Phase 1): the brief, its page, and how it is wired
// into the rail, the icon strip, the menu and the project.
// Run: node --test tests/aurelian_create_test.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const exists = (path) => existsSync(new URL(`../${path}`, import.meta.url));
const plain = (value) => JSON.parse(JSON.stringify(value));
const createJs = read("sources/Browser/Create/create.js");

/** The body of one Objective-C method, from its signature to the next method. */
function method(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing: ${signature}`);
  const next = source.indexOf("\n- (", start + signature.length);
  return source.slice(start, next === -1 ? undefined : next);
}

function model() {
  const context = vm.createContext({});
  vm.runInContext(createJs, context, { filename: "create.js" });
  return context.AurelianCreateModel;
}

// ── The page's model ──────────────────────────────────────────────────────

test("native's state is held to its shape", () => {
  const m = model();
  const state = plain(m.sanitizeState({
    project: { title: "Aurelian_v2", path: "~/Developer/Aurelian_v2" },
    agent: { id: "tws", title: "Twin-Sparrow" },
    attachments: [
      { id: "a", name: "shot.png", kind: "image", detail: "436 KB", thumb: "data:image/png;base64,AAAA" },
      { id: "b", name: "notes.pdf", kind: "file", detail: "14 KB", thumb: "file:///etc/passwd" },
      { id: "c", name: "docs", kind: "folder", detail: "folder, by path" },
      { id: "", name: "no id", kind: "file" },
      { id: "d", name: "bad kind", kind: "script" },
      "not an object",
    ],
    busy: 2.7,
    notice: "x",
    maxText: 32000,
  }));
  assert.deepEqual(state.attachments.map((a) => a.id), ["a", "b", "c"]);
  assert.equal(state.attachments[0].thumb, "data:image/png;base64,AAAA");
  assert.equal(state.attachments[1].thumb, undefined, "only image data URLs are shown");
  assert.equal(state.busy, 2);
  assert.equal(state.project.title, "Aurelian_v2");
});

test("a malformed state falls back rather than breaking the page", () => {
  const state = plain(model().sanitizeState(null));
  assert.deepEqual(state.attachments, []);
  assert.equal(state.project.title, "Home");
  assert.equal(state.agent.title, "Agent");
  assert.equal(state.maxText, 32000);
  assert.equal(plain(model().sanitizeState({ thumb: 1, busy: -3, maxText: 0 })).busy, 0);
});

test("Create waits for text, for copies, and for a start already under way", () => {
  const m = model();
  const ready = m.sanitizeState({ maxText: 10 });
  assert.equal(m.submitBlockedReason("   \n", ready, false), "", "blank: disabled, nothing said");
  assert.equal(m.submitBlockedReason("do it", ready, false), null);
  assert.equal(m.submitBlockedReason("x".repeat(11), ready, false), "A brief is 10 characters at most.");
  assert.equal(m.submitBlockedReason("do it", m.sanitizeState({ busy: 1 }), false), "Copying an attachment…");
  assert.equal(m.submitBlockedReason("do it", m.sanitizeState({ busy: 3 }), false), "Copying 3 attachments…");
  assert.equal(m.submitBlockedReason("do it", ready, true), "Starting…");
});

test("the consequence is said before Create is pressed", () => {
  const m = model();
  const base = { project: { title: "Aurelian_v2" }, agent: { title: "Codex" } };
  assert.equal(m.consequenceText(m.sanitizeState(base)), "Codex starts in Aurelian_v2, in a new tab.");
  assert.match(m.consequenceText(m.sanitizeState({ ...base, attachments: [{ id: "a", name: "n", kind: "file" }] })),
    /copies kept by 2041; folders are read in place\.$/);
});

test("keys: ⌘↵ creates, Esc closes, nothing else is taken", () => {
  const m = model();
  const key = (key, mods = {}) => m.keyIntent({ key, metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, ...mods });
  assert.equal(key("Enter", { metaKey: true }), "submit");
  assert.equal(key("Enter"), null, "Return is a new line");
  assert.equal(key("Enter", { metaKey: true, ctrlKey: true }), null);
  assert.equal(key("Escape"), "close");
  assert.equal(key("Escape", { shiftKey: true }), null);
  assert.equal(key("Enter", { metaKey: true, isComposing: true }), null, "an input method's Return is its own");
});

test("a paste carrying files goes to native; text stays in the page", () => {
  const m = model();
  assert.equal(m.pasteGoesToNative(["Files"]), true);
  assert.equal(m.pasteGoesToNative(["text/plain", "Files"]), true);
  assert.equal(m.pasteGoesToNative(["text/plain", "text/html"]), false);
  assert.equal(m.createThemeToken("graphite"), "graphite");
  assert.equal(m.createThemeToken("neon"), "dark");
});

// ── Room mode (plan Phase 2) ──────────────────────────────────────────────

test("room state is held to its shape; anything else is Here", () => {
  const m = model();
  const here = plain(m.sanitizeState({ where: "elsewhere", room: { kind: "bunker" }, template: { name: 7 } }));
  assert.equal(here.where, "here");
  assert.equal(here.room.kind, "checking", "an unknown kind waits for native's answer");
  assert.equal(here.template.name, "Cold review");
  const room = plain(m.sanitizeState({ where: "room", template: { name: "Audit", result: "audit.md" },
    room: { kind: "worktree", base: "main", reason: 3 } }));
  assert.deepEqual([room.where, room.template.name, room.template.result, room.room.kind, room.room.base, room.room.reason],
    ["room", "Audit", "audit.md", "worktree", "main", ""]);
});

test("a room waits for the folder to be checked, and refuses a folder that cannot be one", () => {
  const m = model();
  const state = (kind) => m.sanitizeState({ where: "room", room: { kind, reason: "“x” is not on your home volume." } });
  assert.equal(m.submitBlockedReason("go", state("checking"), false), "Checking the folder…");
  assert.equal(m.submitBlockedReason("go", state("unavailable"), false), "", "the consequence line says why");
  assert.equal(m.submitBlockedReason("go", state("worktree"), false), null);
  assert.equal(m.submitBlockedReason("go", state("clone"), false), null);
  assert.equal(m.submitBlockedReason("go", state("checking"), true), "Starting…");
});

test("a room's consequence says what is copied and what is left alone", () => {
  const m = model();
  const base = { where: "room", project: { title: "Aurelian_v2" }, agent: { title: "Claude Code" } };
  const said = (room, extra = {}) => m.consequenceText(m.sanitizeState({ ...base, room, ...extra }));
  assert.equal(said({ kind: "checking" }), "Checking Aurelian_v2…");
  assert.equal(said({ kind: "unavailable", reason: "Too many files to copy." }), "Too many files to copy.");
  assert.equal(said({ kind: "unavailable" }), "Aurelian_v2 cannot be a room.");
  assert.match(said({ kind: "worktree", base: "main" }), /a worktree of Aurelian_v2 on its own branch, from main’s last commit\. Uncommitted changes stay out; your checkout is not touched\.$/);
  assert.match(said({ kind: "worktree" }), /from the last commit\./);
  assert.match(said({ kind: "clone" }), /an instant copy of Aurelian_v2\. The folder itself is not touched\.$/);
  assert.match(said({ kind: "clone" }, { attachments: [{ id: "a", name: "s.png", kind: "image" }] }),
    / Attachments are copied into the room\.$/);
  assert.doesNotMatch(said({ kind: "clone" }, { attachments: [{ id: "a", name: "docs", kind: "folder" }] }),
    /copied into the room/, "a folder is read in place");
});

// ── The page, booted in a small DOM ───────────────────────────────────────

class FakeElement {
  constructor(tag, id = "") {
    this.tagName = tag.toUpperCase();
    this.id = id;
    this.children = [];
    this.listeners = {};
    this.attributes = {};
    this.dataset = {};
    this.style = { setProperty: (k, v) => { this.style[k] = v; } };
    this.textContent = "";
    this.innerHTML = "";
    this.hidden = false;
    this.disabled = false;
    this.value = "";
    this.selectionStart = 0;
    this.selectionEnd = 0;
    this.scrollHeight = 120;
    const classes = new Set();
    this.classList = {
      toggle: (name, on) => (on ? classes.add(name) : classes.delete(name)),
      contains: (name) => classes.has(name),
    };
  }
  addEventListener(type, fn) { (this.listeners[type] ??= []).push(fn); }
  dispatch(type, event = {}) {
    const full = { preventDefault() { this.defaultPrevented = true; }, defaultPrevented: false, ...event };
    for (const fn of this.listeners[type] ?? []) fn(full);
    return full;
  }
  setAttribute(k, v) { this.attributes[k] = String(v); }
  getAttribute(k) { return this.attributes[k] ?? null; }
  append(...nodes) { this.children.push(...nodes); }
  appendChild(node) { this.children.push(node); return node; }
  replaceChildren(...nodes) { this.children = nodes; }
  getBoundingClientRect() { return { left: 10, top: 20, width: 30, height: 40 }; }
  focus() { this.focused = true; }
  setSelectionRange(a, b) { this.selectionStart = a; this.selectionEnd = b; }
  setRangeText(text, start, end) {
    this.value = this.value.slice(0, start) + text + this.value.slice(end);
    this.selectionStart = this.selectionEnd = start + text.length;
  }
}

function bootPage() {
  const ids = ["project", "projectTitle", "projectPath", "composer", "text", "attachments", "agent", "agentTitle",
    "attach", "status", "submit", "whereHere", "whereRoom", "whereRoomLabel", "consequence", "notice"];
  const elements = Object.fromEntries(ids.map((id) => [id, new FakeElement(id === "text" ? "textarea" : "div", id)]));
  const glyphHosts = [new FakeElement("span")];
  glyphHosts[0].attributes["data-glyph"] = "chevron";
  const documentElement = new FakeElement("html");
  const doc = new FakeElement("document");
  Object.assign(doc, {
    documentElement,
    getElementById: (id) => elements[id] ?? null,
    querySelectorAll: (sel) => (sel === "[data-glyph]" ? glyphHosts : []),
    createElement: (tag) => new FakeElement(tag),
  });
  const posted = [];
  const window = { webkit: { messageHandlers: { create: { postMessage: (m) => posted.push(plain(m)) } } } };
  const context = vm.createContext({ document: doc, window });
  vm.runInContext(createJs, context, { filename: "create.js" });
  return { api: window.AurelianCreate, elements, doc, posted, documentElement, glyphHosts };
}

test("the page says it is ready, then shows native's state", () => {
  const page = bootPage();
  assert.deepEqual(page.posted, [{ action: "ready" }]);
  assert.match(page.glyphHosts[0].innerHTML, /^<svg/);
  page.api.setState({ project: { title: "Aurelian_v2", path: "~/A" }, agent: { title: "Codex" },
    attachments: [{ id: "a", name: "s.png", kind: "image", detail: "1 KB" }, { id: "b", name: "docs", kind: "folder", detail: "folder, by path" }] });
  assert.equal(page.elements.projectTitle.textContent, "Aurelian_v2");
  assert.equal(page.elements.agentTitle.textContent, "Codex");
  assert.equal(page.elements.attachments.children.length, 2);
  assert.equal(page.elements.submit.disabled, true, "no text yet");
});

test("Create sends the text once, with a request number, and clears on success", () => {
  const page = bootPage();
  page.api.setState({});
  page.elements.text.value = "Cold review the plan.";
  page.elements.text.dispatch("input");
  assert.equal(page.elements.submit.disabled, false);
  page.doc.dispatch("keydown", { key: "Enter", metaKey: true, ctrlKey: false, altKey: false, shiftKey: false });
  page.elements.submit.dispatch("click");
  const submits = page.posted.filter((m) => m.action === "submit");
  assert.equal(submits.length, 1, "a second press while starting sends nothing");
  assert.deepEqual(submits[0], { action: "submit", request: 1, text: "Cold review the plan." });
  assert.equal(page.elements.status.textContent, "Starting…");
  page.api.submitResult(99, true, "");
  assert.equal(page.elements.text.value, "Cold review the plan.", "another request's answer is ignored");
  page.api.submitResult(1, true, "");
  assert.equal(page.elements.text.value, "");
});

test("a refused Create keeps the brief and says why", () => {
  const page = bootPage();
  page.api.setState({});
  page.elements.text.value = "Do it.";
  page.elements.submit.dispatch("click");
  page.api.submitResult(1, false, "“A” is no longer there. Choose where the brief runs.");
  assert.equal(page.elements.text.value, "Do it.");
  assert.equal(page.elements.notice.hidden, false);
  assert.match(page.elements.notice.textContent, /no longer there/);
});

test("Esc closes; a paste with files goes to native; native text comes back in place", () => {
  const page = bootPage();
  page.doc.dispatch("keydown", { key: "Escape", metaKey: false, ctrlKey: false, altKey: false, shiftKey: false });
  assert.equal(page.posted.at(-1).action, "close");
  const withFiles = page.elements.text.dispatch("paste", { clipboardData: { types: ["Files", "text/plain"] } });
  assert.equal(withFiles.defaultPrevented, true);
  assert.equal(page.posted.at(-1).action, "paste");
  const textOnly = page.elements.text.dispatch("paste", { clipboardData: { types: ["text/plain"] } });
  assert.equal(textOnly.defaultPrevented, false, "text pastes as text");
  page.elements.text.value = "ab";
  page.elements.text.selectionStart = page.elements.text.selectionEnd = 1;
  page.api.insertText("XY");
  assert.equal(page.elements.text.value, "aXYb");
});

test("menus open where their controls are; removal names only an id", () => {
  const page = bootPage();
  page.elements.project.dispatch("click");
  assert.deepEqual(page.posted.at(-1), { action: "pickProject", rect: { x: 10, y: 20, width: 30, height: 40 } });
  page.elements.agent.dispatch("click");
  assert.equal(page.posted.at(-1).action, "pickAgent");
  page.elements.attach.dispatch("click");
  assert.deepEqual(page.posted.at(-1), { action: "attach" });
  page.api.setState({ attachments: [{ id: "x1", name: "n.md", kind: "file", detail: "1 KB" }] });
  const chip = page.elements.attachments.children[0];
  const remove = chip.children.find((c) => c.className === "attachment-remove");
  remove.dispatch("click");
  assert.deepEqual(page.posted.at(-1), { action: "remove", id: "x1" });
});

test("appearance: theme, zoom, lane and a drop's highlight", () => {
  const page = bootPage();
  page.api.setAppearance({ theme: "carbon", zoom: 1.25, hairlines: true, lane: 46 });
  assert.equal(page.documentElement.dataset.theme, "carbon");
  assert.equal(page.documentElement.dataset.hairlines, "on");
  assert.equal(page.documentElement.style["--sb-zoom"], "1.25");
  assert.equal(page.documentElement.style["--create-lane"], "46px");
  page.api.setDropActive(true);
  assert.equal(page.elements.composer.classList.contains("is-dropping"), true);
});

test("Here and Room: Here asks native to switch; Room opens the template menu where it is", () => {
  const page = bootPage();
  page.api.setState({});
  assert.equal(page.elements.whereHere.getAttribute("aria-pressed"), "true");
  assert.equal(page.elements.whereRoomLabel.textContent, "Room");
  page.elements.whereRoom.dispatch("click");
  assert.deepEqual(page.posted.at(-1), { action: "pickTemplate", rect: { x: 10, y: 20, width: 30, height: 40 } });
  page.api.setState({ where: "room", template: { name: "Audit", result: "audit.md" }, room: { kind: "clone" } });
  assert.equal(page.elements.whereRoom.getAttribute("aria-pressed"), "true");
  assert.equal(page.elements.whereHere.getAttribute("aria-pressed"), "false");
  assert.equal(page.elements.whereRoomLabel.textContent, "Room · Audit");
  page.elements.whereHere.dispatch("click");
  assert.deepEqual(page.posted.at(-1), { action: "setWhere", where: "here" });
});

test("a room still being checked keeps Create off and says so", () => {
  const page = bootPage();
  page.api.setState({ where: "room", room: { kind: "checking" } });
  page.elements.text.value = "Review it.";
  page.elements.text.dispatch("input");
  assert.equal(page.elements.submit.disabled, true);
  assert.equal(page.elements.status.textContent, "Checking the folder…");
  page.api.setState({ where: "room", room: { kind: "worktree", base: "main" } });
  assert.equal(page.elements.submit.disabled, false);
});

test("the Where control is in the page, with Here and Room", () => {
  const html = read("sources/Browser/Create/create.html");
  assert.match(html, /id="whereHere"/);
  assert.match(html, /id="whereRoom"[\s\S]*id="whereRoomLabel"/);
});

// ── The page's files ──────────────────────────────────────────────────────

test("the page is external files only: no inline script or handlers", () => {
  const html = read("sources/Browser/Create/create.html");
  assert.match(html, /<script src="create\.js"><\/script>/);
  assert.equal((html.match(/<script/g) ?? []).length, 1);
  assert.doesNotMatch(html, /\son[a-z]+=/i);
  assert.match(html, /<link rel="stylesheet" href="tokens\.css" \/>\s*<link rel="stylesheet" href="create\.css" \/>/);
});

// ── Geist, sentence case, and the retired Engine facet ────────────────────

test("Geist and Geist Mono ship with their licence and are the sidebar's faces", () => {
  const tokens = read("sources/Browser/Shared/tokens.css");
  for (const file of ["Geist-Variable.ttf", "GeistMono-Variable.ttf"]) {
    assert.ok(exists(`sources/Browser/Shared/fonts/${file}`), file);
    assert.match(tokens, new RegExp(`src: url\\("${file.replace(".", "\\.")}"\\) format\\("truetype"\\)`));
  }
  assert.match(read("sources/Browser/Shared/fonts/Geist-OFL.txt"), /SIL Open Font License, Version 1\.1/);
  assert.match(tokens, /--sb-font: "Geist", -apple-system/);
  assert.match(tokens, /--sb-mono: "Geist Mono", ui-monospace/);
});

test("section labels are sentence case in the UI face", () => {
  const css = read("sources/Browser/Sidebar/sidebar.css");
  const eyebrow = css.slice(css.indexOf(".eyebrow {"), css.indexOf("}", css.indexOf(".eyebrow {")));
  assert.match(eyebrow, /font-family: var\(--sb-font\);/);
  assert.match(eyebrow, /text-transform: none;/);
  assert.match(eyebrow, /letter-spacing: 0;/);
  assert.match(read("sources/Browser/Shared/tokens.css"), /--sb-eyebrow-size: calc\(12px \* var\(--sb-zoom\)\);/);
  // Plugins & MCP moved into Settings (Phase 3); its headings are sentence case there.
  const settings = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");
  for (const label of ["MCP connections", "TUI integrations", "Script plugins"]) assert.ok(settings.includes(`"${label}"`), label);
});

test("Engine is gone; Create's row gave way to New chat, and the brief stays on ⇧⌘N", () => {
  // Phase 5b (plan 2026-12-15-chat-mode, §6): Create folds into New chat, and
  // the Workspace / Operator facets go. The brief is still ⇧⌘N and Rooms' +.
  const html = read("sources/Browser/Sidebar/sidebar.html");
  const ts = read("sources/Browser/Sidebar/sidebar.ts");
  const js = read("sources/Browser/Sidebar/sidebar.js");
  assert.doesNotMatch(html, /data-facet=/);
  assert.doesNotMatch(html, /id="createAction"/);
  assert.ok(html.indexOf('id="jump"') < html.indexOf('id="newChatAction"'), "Search or jump to, then New chat");
  assert.doesNotMatch(ts, /type RailFacet/);
  assert.doesNotMatch(ts, /engine/i);
  assert.match(ts, /post\(\{ action: "newChat" \}\)/);
  assert.match(js, /action: "newChat"/, "sidebar.js is rebuilt from sidebar.ts");
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.doesNotMatch(rail, /isEqualToString:@"create"\]/, "no native create facet");
  assert.match(rail, /\[action isEqualToString:@"openCreate"\][\s\S]{0,200}workspaceRailViewDidRequestCreate:self/, "the brief can still be asked for");
  assert.match(rail, /\[action isEqualToString:@"newChat"\][\s\S]{0,200}workspaceRailViewDidRequestNewChat:self/);
});

// ── Native wiring ─────────────────────────────────────────────────────────

test("⇧⌘N (New Brief) reaches the window's Create action", () => {
  const xib = read("sources/MainMenu/MainMenu.xib");
  assert.match(xib, /<menuItem title="New Brief…" keyEquivalent="N" identifier="New Brief" id="Brf-Nw-Q7a">\s*<connections>\s*<action selector="toggleWorkspaceCreate:" target="-1"/);
  assert.match(xib, /<menuItem title="New Window" alternate="YES" keyEquivalent="n"/, "⌘N stays New Window");
  // The mangler fails hard on an icon for a missing identifier, and logs one with no icon.
  assert.match(read("sources/MainMenu/MainMenuMangler.swift"), /"New Brief": "plus\.square",/);
  assert.match(xib, /identifier="New Brief"/);
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(method(pt, "- (IBAction)toggleWorkspaceCreate:(id)sender {"),
    /toggleWorkspaceCreateWithProjects:\[self workspaceCreateProjectChoices\]/);
});

test("the brief and the Library never show at once, and a chosen tab closes both", () => {
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(method(root, "- (void)showWorkspaceLibraryInDirectory:"), /\[self hideWorkspaceCreate\];/);
  assert.match(method(root, "- (void)showWorkspaceCreateWithProjects:"), /\[self hideWorkspaceLibrary\];/);
  assert.match(root, /const BOOL libraryShowing = \(_workspaceLibraryVisible \|\| _workspaceCreateVisible \|\| _workspaceSettingsVisible\)/);
  assert.match(root, /\[self layoutWorkspaceLibrary\];\n    \[self layoutWorkspaceCreate\];/);
  assert.match(method(root, "- (void)hideWorkspaceCreate {"), /\[self\.workspaceRailView reloadData\];/);
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pt, /\[_contentView hideWorkspaceLibrary\];\n        \[_contentView hideWorkspaceCreate\];/);
});

test("the icon strip's Create opens the brief; Appearance is a palette", () => {
  const root = read("sources/TerminalView/iTermRootTerminalView.m");
  assert.match(method(root, "- (void)create:(id)sender {"), /railIconStripDidRequestCreate:self/);
  assert.match(method(root, "- (void)railIconStripDidRequestCreate:(NSView *)strip {"), /@selector\(toggleWorkspaceCreate:\)/);
  assert.match(root, /railStripSymbolNamed:@"paintpalette" description:@"Appearance"\]\n\s*\?: \[self railStripSymbolNamed:@"circle\.lefthalf\.filled"/);
});

test("a sent brief starts its agent in a new tab, tagged with that agent and its project", () => {
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  const submitted = method(pt, "- (void)rootTerminalView:(iTermRootTerminalView *)sender\n   didSubmitBriefCommand:");
  assert.match(submitted, /projectForPath:directory/);
  assert.match(submitted, /workspaceRailLaunchInDirectory:directory command:command agentIdentifier:agent/);
  const launch = method(pt, "- (void)workspaceRailLaunchInDirectory:(NSString *)directory\n                               command:");
  assert.match(launch, /agentIdentifier\.length \? agentIdentifier/);
});

test("the page may only ask; every message is checked natively", () => {
  const view = read("sources/Browser/Create/iTermCreateBriefView.swift");
  const actions = [...view.matchAll(/case "([a-zA-Z]+)":/g)].map((m) => m[1]);
  assert.deepEqual(actions, ["ready", "close", "pickProject", "pickAgent", "attach", "setWhere", "pickTemplate", "paste", "remove", "submit"]);
  assert.match(view, /case "setWhere":\s*guard let raw = body\["where"\] as\? String, let next = Where\(rawValue: raw\)/,
    "only here or room is accepted");
  assert.match(view, /attachments\.contains\(where: \{ \$0\.id == id \}\)/, "only an id native gave can be removed");
  assert.match(view, /decisionHandler\(isPage \? \.allow : \.cancel\)/, "the panel never navigates");
  assert.match(view, /message\.frameInfo\.isMainFrame/);
});

test("Create's files are in every bundle the Library is in", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["create.html", "create.css", "create.js", "Geist-Variable.ttf", "GeistMono-Variable.ttf", "Geist-OFL.txt"]) {
    assert.equal(project.split(`/* ${name} in Resources */,`).length - 1, 3, `${name} in three resource phases`);
  }
  for (const name of ["iTermCreateBriefView.swift", "iTermCreateBriefStore.swift", "iTermCreateLaunchCommand.swift"]) {
    assert.equal(project.split(`/* ${name} in Sources */,`).length - 1, 1, `${name} compiled once`);
  }
});

test("a tab's command line is a constant; folder and command travel in the environment", () => {
  // Audit 2026-12-15: iTerm2 unescapes a tab's command line as an interpolated
  // string and splits it treating a backslash inside single quotes as an
  // escape, so POSIX quoting nested inside it fell out of step: an attachment
  // named x\'$(cmd)\'.png ran cmd, and an apostrophe broke the launch.
  const pt = read("sources/TerminalView/PseudoTerminal.m");
  const start = pt.indexOf("static NSString *iTermWorkspaceLaunchCommandLine(");
  const builder = pt.slice(start, pt.indexOf("@implementation PseudoTerminal {"));
  const literals = [...builder.matchAll(/@"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1].replace(/\\"/g, '"'));
  const script = literals.filter((l) => l.includes("$AURELIAN_LAUNCH")).join("");
  assert.ok(script.length > 0, "the script is in the builder");
  assert.doesNotMatch(script, /'/, "no quote in the script: it sits inside one pair of single quotes");
  assert.doesNotMatch(script.replace(/\\"/g, ""), /\\/, "no backslash for iTerm2 to unescape");
  assert.match(builder, /variables\[iTermWorkspaceLaunchDirectoryVariable\] = directory/);
  assert.match(builder, /variables\[iTermWorkspaceLaunchCommandVariable\] = command;/);
  assert.match(builder, /return \[NSString stringWithFormat:@"%@ -l -i -c '%@'", shell, script\];/);
  // The shell's path is the one value on the line: plain characters only, else zsh.
  const shell = pt.slice(pt.indexOf("static NSString *iTermWorkspaceLaunchShell(void) {"), start);
  assert.match(shell, /abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789\/\._-\+/);
  assert.match(shell, /return @"\/bin\/zsh";/);
  // Every launch that used to nest quotes goes through it, and so does a
  // chat's Open in terminal (plan 2026-12-15-chat-mode, Phase 3).
  assert.equal(pt.split("iTermWorkspaceLaunchCommandLine(").length - 1, 4, "defined once, used three times");
  assert.match(
    method(pt, "- (void)openTerminalTabInDirectory:(NSString *)directory typing:(NSString *)text {"),
    /iTermWorkspaceLaunchCommandLine\(directory, nil, &launchEnvironment\)/,
    "the chat's terminal runs no command; what it types comes later, unrun",
  );
  assert.doesNotMatch(pt, /workspaceRailShellQuoted:inner\]/);
});
