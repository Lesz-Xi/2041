// Who needs you: the sidebar's attention marks (waiting, working, done,
// failed) and the native wiring that feeds them from each session's reported
// tab status. The model's transitions are covered by
// ModernTests/iTermWorkspaceAttentionTests.m.
// Run: node --test tests/aurelian_attention_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");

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
    this.style = { values: new Map(), setProperty(name, value) { this.values.set(name, value); } };
    this.classList = new FakeClassList();
    this.children = [];
    this.attributes = new Map();
    this.textContent = "";
    this.innerHTML = "";
    this.title = "";
    this.clientWidth = 0;
  }
  addEventListener() {}
  appendChild(child) { this.children.push(child); return child; }
  replaceChildren() { this.children = []; }
  querySelectorAll() { return []; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  getBoundingClientRect() { return { left: 0, top: 0, width: 200, height: 10, bottom: 10 }; }
  closest() { return null; }
  focus() {}
  select() {}
}

function loadSidebar() {
  const clock = { now: 1_000_000 };
  const scroll = new FakeElement("div");
  const document = {
    activeElement: null,
    documentElement: new FakeElement("html"),
    addEventListener() {},
    createElement: (tagName) => new FakeElement(tagName),
    getElementById: (id) => (id === "scroll" ? scroll : null),
    querySelectorAll: () => [],
  };
  const window = { webkit: { messageHandlers: { sidebar: { postMessage() {} } } } };
  const context = vm.createContext({
    console,
    document,
    window,
    Date: { now: () => clock.now },
    requestAnimationFrame: (callback) => callback(),
    ResizeObserver: class { observe() {} unobserve() {} disconnect() {} },
    setTimeout: () => 0,
    clearTimeout: () => {},
  });
  vm.runInContext(read("../sources/Browser/Sidebar/sidebar.js"), context, { filename: "sidebar.js" });
  return { setState: (state) => window.AurelianSidebar.setState(state), scroll, clock };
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

const marks = (root) => find(root, (node) => node.className.startsWith("attention-mark"));
const rowOf = (root, id) => find(root, (node) => node.className.startsWith("row recent") &&
  find(node, (child) => child.className === "rtitle" && child.textContent === id).length)[0];
const markIn = (node) => marks(node)[0];

function node(id, extra = {}) {
  return { id, title: id, subtitle: `~/Developer/${id}`, kind: "agent", live: true, ...extra };
}

// Since Phase 5b a session's row lives in its project (Recents went), so the
// loose rows these tests draw sit in one open project.
function state(unfiled, projects = []) {
  const loose = unfiled.length ? [{ id: "loose", title: "Loose", collapsed: false, kind: "local", items: unfiled }] : [];
  return { theme: "light", primaryActions: [], projects: [...loose, ...projects], unfiled: [], nodesFilter: "all" };
}

const rows = (overrides = {}) => [
  node("xi", { attentionState: "waiting", attentionReason: "approve: push PR #14", ...overrides.xi }),
  node("header", { attentionState: "done", attentionReason: "4 files changed", ...overrides.header }),
  node("ci", { attentionState: "failed", attentionReason: "npm test, 3 failing", ...overrides.ci }),
  node("build", { attentionState: "working", ...overrides.build }),
  node("quiet", { ...overrides.quiet }),
];

test("each reported state shows its mark; the reason replaces the path while it needs you", () => {
  const { setState, scroll } = loadSidebar();
  setState(state(rows()));

  const xi = rowOf(scroll, "xi");
  assert.equal(markIn(xi).className, "attention-mark waiting");
  assert.equal(markIn(xi).getAttribute("aria-label"), "Waiting for you: approve: push PR #14");
  const xiSub = find(xi, (child) => child.className.startsWith("rsub"))[0];
  assert.equal(xiSub.className, "rsub reason");
  assert.equal(xiSub.textContent, "approve: push PR #14");

  assert.equal(markIn(rowOf(scroll, "header")).className, "attention-mark done");
  assert.equal(markIn(rowOf(scroll, "ci")).className, "attention-mark failed");

  // Working carries no reason: the row keeps its path.
  const build = rowOf(scroll, "build");
  assert.equal(markIn(build).className, "attention-mark working");
  assert.equal(find(build, (child) => child.className === "rsub").length, 1);

  // No report, no mark; an unknown state is ignored rather than guessed.
  assert.equal(marks(rowOf(scroll, "quiet")).length, 0);
  setState(state([node("odd", { attentionState: "panicking", attentionReason: "?" })]));
  assert.equal(marks(rowOf(scroll, "odd")).length, 0);
});

test("a mark only plays its arrival when its state changes", () => {
  const { setState, scroll, clock } = loadSidebar();
  setState(state(rows()));
  // The first rows shown are the status quo, not news.
  assert.ok(marks(scroll).every((mark) => !mark.classList.contains("arrive")));

  // The agent finishes: only that row's mark arrives.
  const done = rows({ xi: { attentionState: "done", attentionReason: "PR #14 opened" } });
  setState(state(done));
  assert.ok(markIn(rowOf(scroll, "xi")).classList.contains("arrive"));
  assert.equal(markIn(rowOf(scroll, "xi")).style.values.get("--arrive-shift"), "0ms");
  for (const id of ["header", "ci", "build"]) {
    assert.ok(!markIn(rowOf(scroll, id)).classList.contains("arrive"), `${id} did not change`);
  }

  // A re-render moments later resumes the arrival instead of cutting it short.
  clock.now += 150;
  setState(state(done));
  assert.ok(markIn(rowOf(scroll, "xi")).classList.contains("arrive"));
  assert.equal(markIn(rowOf(scroll, "xi")).style.values.get("--arrive-shift"), "-150ms");

  // Once it has played, the same state is not news.
  clock.now += 2_000;
  setState(state(done));
  assert.ok(!markIn(rowOf(scroll, "xi")).classList.contains("arrive"));

  // Cleared, then back: it arrives again.
  setState(state(rows({ xi: { attentionState: undefined } })));
  assert.equal(marks(rowOf(scroll, "xi")).length, 0);
  setState(state(rows()));
  assert.ok(markIn(rowOf(scroll, "xi")).classList.contains("arrive"));
});

test("sessions that are gone drop out of the bookkeeping", () => {
  const { setState, scroll, clock } = loadSidebar();
  setState(state(rows()));
  clock.now += 2_000;
  // xi closes; when a session with that id appears again it is news.
  setState(state(rows().filter((row) => row.id !== "xi")));
  setState(state(rows()));
  assert.ok(markIn(rowOf(scroll, "xi")).classList.contains("arrive"));
  // Rows that stayed did not replay.
  assert.ok(!markIn(rowOf(scroll, "header")).classList.contains("arrive"));
});

test("looping marks share one clock; one-shot marks do not need it", () => {
  const { setState, scroll } = loadSidebar();
  setState(state(rows()));
  assert.ok(markIn(rowOf(scroll, "xi")).style.values.has("--phase"));
  assert.ok(markIn(rowOf(scroll, "build")).style.values.has("--phase"));
  assert.ok(!markIn(rowOf(scroll, "header")).style.values.has("--phase"));
});

test("a collapsed project shows its most urgent session; an open one leaves it to the rows", () => {
  const { setState, scroll } = loadSidebar();
  const items = [node("a", { attentionState: "done" }), node("b", { attentionState: "waiting" }), node("c")];
  const project = (collapsed) => ({ id: "p", title: "Twin-Sparrow", collapsed, kind: "local", items });

  setState(state([], [project(true)]));
  const header = find(scroll, (n) => n.className === "project-header")[0];
  assert.equal(markIn(header).className, "attention-mark waiting");

  setState(state([], [project(false)]));
  const openHeader = find(scroll, (n) => n.className === "project-header")[0];
  assert.equal(marks(openHeader).length, 0);
  assert.equal(markIn(rowOf(scroll, "b")).className, "attention-mark waiting");
});

test("the marks are Phosphor Light, and reduced motion stills every one", () => {
  const ts = read("../sources/Browser/Sidebar/sidebar.ts");
  const css = read("../sources/Browser/Shared/tokens.css") + read("../sources/Browser/Sidebar/sidebar.css");
  for (const part of ['class="mark"', 'class="check"', 'class="steam"']) {
    assert.ok(ts.includes(part), `icon part ${part}`);
  }
  assert.match(ts, /Phosphor Light \(MIT/);
  const reduced = css.slice(css.lastIndexOf("@media (prefers-reduced-motion: reduce)"));
  // Every arrival resumes from --arrive-shift after a re-render.
  for (const rule of [".attention-mark.waiting.arrive {", ".attention-mark.done.arrive {", ".attention-mark.done.arrive .check {", ".attention-mark.failed.arrive {", ".attention-mark.resting.arrive {"]) {
    const body = css.slice(css.indexOf(rule), css.indexOf("}", css.indexOf(rule)));
    assert.match(body, /var\(--arrive-shift, 0ms\)/, rule);
  }
  assert.match(reduced, /\.attention-mark \*[\s\S]*animation: none !important/);
  // Waiting, done and failed have a colour in the light and the dark themes;
  // Sumi gives waiting its one orange, and keeps done's and failed's.
  for (const [token, count] of [["--sb-waiting", 3], ["--sb-done", 2], ["--sb-failed", 2]]) {
    assert.equal(css.split(`${token}:`).length - 1, count, token);
  }
});

// The Design Lab's Tell (xi-demos-core-signals.js), thinking: dot k of 12 at
// k·30°; its pose at time t, and each frame it moves 14% of the way there.
function tellPose(k, t) {
  const ph = (t * 1.1 - k / 12) % 1;
  const w = Math.exp(-Math.pow(((ph + 1) % 1) * 6, 2) * 0.35);
  return { b: 0.25 + 0.75 * w, s: 0.8 + 0.5 * w, lean: 0.12 * w };
}

// Dot 0's eased pose through one turn, once it has settled: the 14% a frame
// at 60 fps as a continuous rate, sampled at `stops` even points.
function tellEasedTurn(stops) {
  const turn = 1 / 1.1, steps = 24000;
  const keep = Math.exp(Math.log(1 - 0.14) * 60 * turn / steps);
  let p = tellPose(0, 0);
  const samples = [];
  for (let lap = 0; lap < 12; lap++) {
    for (let i = 0; i < steps; i++) {
      const q = tellPose(0, (i / steps) * turn);
      p = { b: q.b + (p.b - q.b) * keep, s: q.s + (p.s - q.s) * keep, lean: q.lean + (p.lean - q.lean) * keep };
      if (lap === 11 && (i * stops) % steps === 0) samples.push(p);
    }
  }
  return samples;
}

test("working is the Lab's Tell, thinking: twelve dots and a monochrome brightness wave", () => {
  const { setState, scroll } = loadSidebar();
  setState(state(rows()));
  const markup = markIn(rowOf(scroll, "build")).innerHTML;
  const dots = [...markup.matchAll(/<g transform="rotate\((\d+) 128 128\)"><circle class="tell-dot" cx="128" cy="40" r="16" style="--k: (\d+); --b: ([\d.]+); --s: ([\d.]+); --lean: ([\d.]+)deg"\/><\/g>/g)];
  // Twelve dots, dot k at k·30° from twelve o'clock.
  assert.deepEqual(dots.map((m) => [Number(m[1]), Number(m[2])]), Array.from({ length: 12 }, (_, k) => [k * 30, k]));
  // A row hides any ".dot" (a legacy alias), so the dots must not use that name.
  assert.doesNotMatch(markup, /class="dot"/);
  // Each dot carries the Lab's still pose (its wave at t = 0.8 s): what reduced motion shows.
  for (const [, , k, b, s, lean] of dots) {
    const pose = tellPose(Number(k), 0.8);
    assert.ok(Math.abs(Number(b) - pose.b) < 0.001 && Math.abs(Number(s) - pose.s) < 0.001, `dot ${k}`);
    assert.ok(Math.abs(Number(lean) - pose.lean * 180 / Math.PI) < 0.01, `dot ${k} lean`);
  }

  const css = read("../sources/Browser/Shared/tokens.css") + read("../sources/Browser/Sidebar/sidebar.css");
  const ts = read("../sources/Browser/Sidebar/sidebar.ts");
  // The wave is the Lab's eased pose, one stop a dot, its brightness stretched
  // so the brightest dot is the full ink and the floor stays the Lab's
  // quarter; a turn is 909 ms (1.1 a second), on the shared clock, and dot k
  // runs k twelfths behind dot 0.
  const keyframes = css.slice(css.indexOf("@keyframes attention-think {"), css.indexOf("\n}\n", css.indexOf("@keyframes attention-think {")));
  const stops = [...keyframes.matchAll(/ ([\d.]+)%(?:, 100%)? \{ opacity: ([\d.]+); transform: rotate\(([\d.]+)deg\) translateY\(-88px\) scale\(([\d.]+)\) translateY\(88px\); \}/g)]
    .map((m) => ({ at: Number(m[1]), b: Number(m[2]), lean: Number(m[3]), s: Number(m[4]) }));
  const eased = tellEasedTurn(12);
  const dim = Math.min(...eased.map((p) => p.b)), bright = Math.max(...eased.map((p) => p.b));
  assert.equal(stops.length, 12);
  assert.equal(Math.max(...stops.map((stop) => stop.b)), 1);
  stops.forEach((stop, i) => {
    const b = 0.25 + 0.75 * (eased[i].b - dim) / (bright - dim);
    assert.ok(Math.abs(stop.at - (i / 12) * 100) < 0.01, `stop ${i}`);
    assert.ok(Math.abs(stop.b - b) < 0.002 && Math.abs(stop.s - eased[i].s) < 0.002, `stop ${i} pose`);
    assert.ok(Math.abs(stop.lean - eased[i].lean * 180 / Math.PI) < 0.02, `stop ${i} lean`);
  });
  assert.match(css, /\.attention-mark\.working \.tell-dot \{[^}]*animation: attention-think 909ms linear infinite;\s*animation-delay: calc\(var\(--phase, 0ms\) - 909ms \* \(12 - var\(--k\)\) \/ 12\);/);
  assert.match(ts, /  working: 909,/);

  // Monochrome, never a needs-you colour: at its brightest the Lab's day ink
  // on light, Sumi's black, and snow white on the shared dark, Graphite and Carbon.
  assert.match(css, /\.attention-mark\.working \{ color: var\(--sb-working\); \}/);
  assert.deepEqual([...css.matchAll(/--sb-working: (#[0-9A-Fa-f]{6});/g)].map((m) => m[1].toUpperCase()),
    ["#111111", "#000000", "#FFFFFF", "#FFFFFF", "#FFFFFF"]);
});

test("native: reported status feeds the marks, looking clears them, closing forgets", () => {
  const source = read("../sources/TerminalView/PseudoTerminal.m");
  const method = (signature) => {
    const start = source.indexOf(signature);
    assert.ok(start >= 0, signature);
    return source.slice(start, source.indexOf("\n}\n", start));
  };

  // A tab status change updates the model and rebuilds the rail only on change.
  const tabStatus = method("- (void)tabDidChangeTabStatus:(PTYTab *)tab {");
  assert.match(tabStatus, /if \(\[self workspaceAttentionAbsorbStatusOfTab:tab\]\) \{\s*\[self updateWorkspaceSidebarLists\];/);

  const absorb = method("- (BOOL)workspaceAttentionAbsorbStatusOfTab:(PTYTab *)tab {");
  assert.match(absorb, /statusText:status\.statusText/);
  assert.match(absorb, /detail:status\.detailText/);
  assert.match(absorb, /focused:looking && session == self\.currentSession/);

  // Looking at the current session clears done or failed, and the header
  // count is refreshed, before rows are built (and even without a rail).
  const lists = method("- (void)updateWorkspaceSidebarLists {");
  const refresh = lists.indexOf("[self workspaceAttentionRefreshHeader];");
  assert.ok(refresh > 0 && refresh < lists.indexOf("if (!rail)"));
  assert.match(method("- (void)workspaceAttentionRefreshHeader {"), /noteSessionSeen:self\.currentSession\.guid/);
  assert.match(lists, /\[self workspaceSidebarAddAttentionToRow:row guid:guid live:live\];/);

  // Only a live session carries a mark.
  const addToRow = method("- (void)workspaceSidebarAddAttentionToRow:(NSMutableDictionary *)row");
  assert.match(addToRow, /if \(!live\) \{\s*return;/);

  // Coming back to the window, or focusing another split pane, is looking too.
  const noteSeen = method("- (void)workspaceAttentionNoteCurrentSessionSeen {");
  assert.match(noteSeen, /noteSessionSeen:self\.currentSession\.guid/);
  assert.match(noteSeen, /\[self updateWorkspaceSidebarLists\];/);
  assert.match(method("- (void)windowDidBecomeKey:(NSNotification *)aNotification {"), /\[self workspaceAttentionNoteCurrentSessionSeen\];/);
  assert.match(method("- (void)tabActiveSessionDidChange {"), /\[self workspaceAttentionNoteCurrentSessionSeen\];/);
  assert.match(method("- (void)sessionDidTerminate:(PTYSession *)session {"), /forgetSessionID:session\.guid/);
});

test("phase 3: the header counts who needs you, and the jump key visits them", () => {
  const header = read("../sources/TerminalView/iTermWorkspaceMainHeaderView.m");
  const headerAPI = read("../sources/TerminalView/iTermWorkspaceMainHeaderView.h");
  const root = read("../sources/TerminalView/iTermRootTerminalView.m");
  const pt = read("../sources/TerminalView/PseudoTerminal.m");
  const xib = read("../sources/MainMenu/MainMenu.xib");
  const mangler = read("../sources/MainMenu/MainMenuMangler.swift");
  const slice = (source, signature) => {
    const start = source.indexOf(signature);
    assert.ok(start >= 0, signature);
    return source.slice(start, source.indexOf("\n}\n", start));
  };

  // The count: hidden at zero, before the split button, the repo line yields.
  assert.match(headerAPI, /@property\(nonatomic\) NSUInteger needsYouCount;/);
  const layout = slice(header, "- (void)layoutContents {");
  assert.match(layout, /_needsYou\.hidden = \(_needsYouCount == 0\);/);
  assert.match(layout, /NSMinX\(split\) - kNeedsYouSpacing - pillWidth/);
  assert.match(layout, /trailingEdge - 12 - x/);
  // It reads "1 to check" / "2 to check" in ink (one form for any count; true
  // of waiting, failed and done alike), with a hairline frame and the key in a
  // key cap. VoiceOver hears "1 session to check" / "2 sessions to check".
  const countText = slice(header, "- (NSString *)countText {");
  assert.match(countText, /@"%lu to check", \(unsigned long\)self\.count\]/);
  assert.doesNotMatch(countText, /need/);
  const spoken = slice(header, "- (NSString *)accessibilityLabel {\n    return [NSString stringWithFormat:@\"%lu %@ to check\"");
  assert.match(spoken, /self\.count == 1 \? @"session" : @"sessions"/);
  const draw = slice(header, "- (void)drawRect:(NSRect)dirtyRect {\n    const CGFloat pixel = 1.0 / MAX(1, self.window.backingScaleFactor);\n    NSColor *ink = [self ink];");
  assert.match(draw, /xRadius:4\s*yRadius:4\]/);
  assert.match(draw, /\[\[ink colorWithAlphaComponent:0\.18\] setStroke\];/);
  assert.match(draw, /if \(!_markHidden\) \{/);
  assert.match(header, /static const CGFloat kNeedsYouMarkSize = 4;/);
  // The mark is the sidebar's needs-you orange, both themes read from tokens.css
  // (its dark value covers Graphite and Carbon too).
  const tokens = read("../sources/Browser/Shared/tokens.css");
  const waiting = [...tokens.matchAll(/--sb-waiting: #([0-9A-Fa-f]{6});/g)].map((m) => m[1].toUpperCase());
  assert.deepEqual(waiting, ["C2570C", "E0762D", "E0823A"], "light, Sumi, dark");
  const srgb = (hex) => new RegExp(`colorWithSRGBRed:0x${hex.slice(0, 2)} / 255\\.0 green:0x${hex.slice(2, 4)} / 255\\.0 blue:0x${hex.slice(4, 6)} / 255\\.0 alpha:1\\]`);
  const mark = slice(header, "- (NSColor *)markColor {");
  // Sumi's one orange on its pale ground; the dark and light themes keep theirs.
  assert.match(mark, new RegExp(`if \\(!self\\.dark && iTermWorkspaceThemeIsSumi\\(iTermWorkspaceSettingsAppearanceTheme\\(\\)\\)\\) \\{\\s*return \\[NSColor ${srgb(waiting[1]).source};`));
  assert.match(mark, new RegExp(`self\\.dark \\? \\[NSColor ${srgb(waiting[2]).source}\\s*: \\[NSColor ${srgb(waiting[0]).source};`));
  // The mark blinks like a cursor when the count rises: 530 ms halves, ending
  // on, steady under reduced motion, on a timer that runs during drags too.
  assert.match(header, /kNeedsYouBlinkHalfPeriod = 0\.53;/);
  assert.match(header, /kNeedsYouBlinkToggles = 16;/);
  const blink = slice(header, "- (void)blink {");
  assert.match(blink, /accessibilityDisplayShouldReduceMotion\) \{\n {8}return;/);
  assert.match(blink, /forMode:NSRunLoopCommonModes/);
  assert.match(slice(header, "- (void)stopBlinking {"), /_markHidden = NO;/);
  assert.match(slice(header, "- (void)setNeedsYouCount:(NSUInteger)needsYouCount {"), /if \(needsYouCount > before\) \{\n {8}\[_needsYou blink\];/);
  // Going from none to some is announced, once, by the key window.
  const setCount = slice(header, "- (void)setNeedsYouCount:(NSUInteger)needsYouCount {");
  assert.match(setCount, /before == 0 && needsYouCount > 0 && self\.window\.isKeyWindow/);
  assert.match(setCount, /NSAccessibilityAnnouncementRequestedNotification/);
  // Pressing it jumps. Its key hint comes from the window, which reads it
  // from the menu; the header itself never touches menus.
  assert.match(header, /sendAction:NSSelectorFromString\(@"jumpToSessionNeedingYou:"\) to:nil from:weakSelf/);
  assert.match(headerAPI, /@property\(nonatomic, copy\) NSString \*needsYouKeyHint;/);
  assert.match(slice(pt, "static NSString *iTermWorkspaceAttentionJumpKeyHint(void) {"), /iTermWorkspaceMenuItemWithAction\(NSApp\.mainMenu, NSSelectorFromString\(@"jumpToSessionNeedingYou:"\)\)/);

  // The root view keeps the count until the header exists.
  assert.match(slice(root, "- (void)setWorkspaceNeedsYouCount:(NSUInteger)count keyHint:(NSString *)keyHint {"), /_workspaceNeedsYouCount = count;/);
  assert.match(root, /_workspaceMainHeaderView\.needsYouCount = _workspaceNeedsYouCount;/);

  // The window counts its own live sessions that need you: exactly what the
  // jump visits (waiting, failed, done), never only the waiting ones.
  const refreshHeader = slice(pt, "- (void)workspaceAttentionRefreshHeader {");
  assert.match(refreshHeader, /needsYouCountForSessionIDs:\[self workspaceAttentionLiveSessionIDs\]/);
  const model = read("../sources/TerminalView/iTermWorkspaceAttention.m");
  assert.match(slice(model, "- (NSUInteger)needsYouCountForSessionIDs:"), /iTermWorkspaceAttentionJumpRank\(\[self stateForSessionID:sessionID\]\) != NSNotFound/);
  assert.match(refreshHeader, /keyHint:count \? iTermWorkspaceAttentionJumpKeyHint\(\) : @""/);
  // The jump never stays put, goes through the sidebar's own row path, and
  // the menu item is off when nothing needs you.
  assert.match(slice(pt, "- (NSString *)workspaceAttentionJumpTarget {"), /!\[sessionID isEqualToString:current\]/);
  const jump = slice(pt, "- (IBAction)jumpToSessionNeedingYou:(id)sender {");
  assert.match(jump, /NSBeep\(\);/);
  assert.match(jump, /didClickSidebarRowInSection:@"node" identifier:target/);
  assert.match(slice(pt, "- (BOOL)validateMenuItem:(NSMenuItem *)item {"), /@selector\(jumpToSessionNeedingYou:\)\) \{\s*return \[self workspaceAttentionJumpTarget\] != nil;/);

  // View > Jump to Session That Needs You is ⌃⌘J, the only ⌃⌘J; ⇧⌘J stays Jump to Mark.
  const item = xib.slice(xib.indexOf('identifier="Jump to Session That Needs You"') - 80, xib.indexOf('id="aur-attention-jump-action"'));
  assert.match(item, /keyEquivalent="j"/);
  assert.match(item, /<modifierMask key="keyEquivalentModifierMask" control="YES" command="YES"\/>/);
  assert.match(item, /selector="jumpToSessionNeedingYou:"/);
  const ctrlCmdJ = [...xib.matchAll(/keyEquivalent="j"[^>]*>\s*<modifierMask key="keyEquivalentModifierMask" control="YES" command="YES"\/>/g)];
  assert.equal(ctrlCmdJ.length, 1);
  assert.match(xib, /<menuItem title="Jump to Mark" keyEquivalent="J"/);
  assert.match(mangler, /"Jump to Session That Needs You": "seal",/);
});
