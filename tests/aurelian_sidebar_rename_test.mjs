import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

class FakeResizeObserver {
  observe() {}
  unobserve() {}
  disconnect() {}
}

class FakeElement {
  constructor(tagName) {
    this.tagName = tagName.toUpperCase();
    this.className = "";
    this.value = "";
    this.spellcheck = false;
    this.dataset = {};
    this.style = {
      values: new Map(),
      setProperty(name, value) { this.values.set(name, value); },
    };
    this.listeners = new Map();
    this.children = [];
    this.clientWidth = 0;
    this.attributes = new Map();
  }

  addEventListener(type, listener) {
    const listeners = this.listeners.get(type) ?? [];
    listeners.push(listener);
    this.listeners.set(type, listeners);
  }

  appendChild(child) {
    this.children.push(child);
    return child;
  }

  dispatch(type, event = {}) {
    for (const listener of this.listeners.get(type) ?? []) {
      listener(event);
    }
  }

  focus() {}
  select() {}
  setAttribute(name, value) { this.attributes.set(name, value); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  getBoundingClientRect() {
    return { left: 0, top: 0, width: 10, height: 10 };
  }
}

function keyEvent(key, overrides = {}) {
  return {
    key,
    metaKey: false,
    altKey: false,
    ctrlKey: false,
    shiftKey: false,
    defaultPrevented: false,
    propagationStopped: false,
    preventDefault() {
      this.defaultPrevented = true;
    },
    stopPropagation() {
      this.propagationStopped = true;
    },
    ...overrides,
  };
}

function objectiveCMethodSource(source, signature, nextMarker) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `missing method signature: ${signature}`);
  const end = source.indexOf(nextMarker, start + signature.length);
  assert.notEqual(end, -1, `missing method boundary: ${nextMarker}`);
  return source.slice(start, end);
}

function loadSidebar() {
  const messages = [];
  const document = {
    activeElement: null,
    addEventListener() {},
    createElement: (tagName) => new FakeElement(tagName),
    documentElement: new FakeElement("html"),
    getElementById: () => null,
    querySelectorAll: () => [],
  };
  const window = {
    webkit: {
      messageHandlers: {
        sidebar: {
          postMessage: (message) => messages.push(message),
        },
      },
    },
  };
  const context = vm.createContext({
    console,
    document,
    requestAnimationFrame: (callback) => callback(),
    ResizeObserver: FakeResizeObserver,
    window,
  });
  const source = readFileSync(
    new URL("../sources/Browser/Sidebar/sidebar.js", import.meta.url),
    "utf8"
  );
  vm.runInContext(source, context, { filename: "sidebar.js" });
  messages.length = 0; // discard the initial ready handshake
  return { context, messages };
}

function colorContrast(a, b) {
  const luminance = (hex) => {
    const channels = [1, 3, 5].map((start) => parseInt(hex.slice(start, start + 2), 16) / 255);
    const linear = channels.map((value) => value <= 0.04045
      ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4);
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
  };
  const [bright, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (bright + 0.05) / (dark + 0.05);
}

const colorSwatches = ["#fb6b62", "#f6ac47", "#f0dc4f", "#b5d749", "#5fa3f8", "#c18ed9", "#787878", "#000000", "#ffffff"];

test("Tab Color drives the nine-dot marker with readable contrast in both appearances", () => {
  const { context } = loadSidebar();
  for (const [theme, surface] of [["dark", "#424242"], ["light", "#cfcfcf"]]) {
    vm.runInContext(`current.theme = ${JSON.stringify(theme)}`, context);
    for (const swatch of colorSwatches) {
      context.swatch = swatch;
      const row = vm.runInContext('makeTerminalNodeRow({ id: "one", title: "Session", color: swatch, active: true })', context);
      const marker = row.children[0];
      const rendered = marker.style.values.get("--marker-color");
      assert.equal(marker.getAttribute("data-color"), swatch);
      assert.equal(marker.title, `Tab color ${swatch}`);
      assert.ok(/^#[0-9a-fA-F]{6}$/.test(rendered), `${theme} ${swatch}: ${rendered}`);
      assert.ok(colorContrast(rendered, surface) >= 3.19, `${theme} ${swatch} rendered ${rendered}`);
      assert.match(marker.className, /custom/);
    }
  }
  const neutral = vm.runInContext('makeTerminalNodeRow({ id: "two", title: "Session", active: true })', context);
  assert.equal(neutral.children[0].style.values.has("--marker-color"), false);
});

test("Project Color independently tints the >_ tile across dark and light", () => {
  const { context } = loadSidebar();
  for (const [theme, surface] of [["dark", "#424242"], ["light", "#cfcfcf"]]) {
    vm.runInContext(`current.theme = ${JSON.stringify(theme)}`, context);
    for (const swatch of colorSwatches) {
      context.swatch = swatch;
      const section = vm.runInContext('makeProjectSection({ id: "project", title: "Twin-Sparrow", items: [], color: swatch })', context);
      const tile = section.children[0].children[0];
      const rendered = tile.style.values.get("--project-color");
      assert.match(tile.className, /custom/);
      assert.ok(colorContrast(rendered, surface) >= 3.19, `${theme} ${swatch} rendered ${rendered}`);
    }
  }
  const neutral = vm.runInContext('makeProjectSection({ id: "project", title: "Twin-Sparrow", items: [] })', context);
  assert.equal(neutral.children[0].children[0].style.values.has("--project-color"), false);
});

test("Project Color is persisted separately from session Tab Color", () => {
  const model = readFileSync(new URL("../sources/Aurelian/iTermAurelianProjectsModel.m", import.meta.url), "utf8");
  assert.match(model, /project\.colorHex = iTermAurelianValidColorHex\(colorHex\)/);
  assert.match(model, /dict\[@"colorHex"\] = self\.colorHex/);
  assert.match(model, /- \(void\)setColorHex:[\s\S]*?project\.colorHex = normalized;\s*\[self save\]/);
  const native = readFileSync(new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url), "utf8");
  const projection = objectiveCMethodSource(native, "- (void)updateWorkspaceSidebarLists {", "// Attention = live session");
  assert.match(projection, /row\[@"color"\] = project\.colorHex/);
  const menu = objectiveCMethodSource(native, "- (NSMenu *)workspaceSidebarProjectMenuForIdentifier:", "- (NSMenu *)workspaceSidebarNodeMenuForIdentifier:");
  assert.match(menu, /colorView\.labelTitle = @"Project Color:"/);
  assert.match(menu, /initWithTitle:@"Project Color"[\s\S]*?workspaceSidebarChangeProjectColor:/);
  const swatchView = readFileSync(new URL("../sources/Infrastructure/Views/ColorsMenuItemView.m", import.meta.url), "utf8");
  assert.match(swatchView, /self\.labelTitle \?: @"Tab Color:"/);
  const action = objectiveCMethodSource(native, "- (void)workspaceSidebarChangeProjectColor:(NSMenuItem *)sender {", "- (void)workspaceSidebarTogglePinNode:");
  assert.match(action, /setColorHex:hex forIdentifier:identifier/);
  assert.doesNotMatch(action, /setTabColor:/);
  const picker = readFileSync(new URL("../sources/TerminalView/PseudoTerminal.swift", import.meta.url), "utf8");
  assert.match(picker, /payload\["project"\][\s\S]*?showProjectColorPicker/);
  assert.match(picker, /showSystemProjectColorPicker/);
  assert.match(picker, /applyProjectColor\(panel\.color, identifier: identifier\)/);
});

test("native Tab Color stays the single source for the sidebar mark", () => {
  const source = readFileSync(
    new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url),
    "utf8"
  );
  const projection = objectiveCMethodSource(
    source,
    "- (void)updateWorkspaceSidebarLists {",
    "// Attention = live session"
  );
  assert.match(projection, /session\.tabColor \?: tab\.activeSession\.tabColor/);
  assert.match(projection, /\[sessionTabColor srgbHexString\]/);
  assert.match(projection, /row\[@"color"\] = hex/);
  const action = objectiveCMethodSource(
    source,
    "- (void)workspaceSidebarChangeTerminalNodeColor:(NSMenuItem *)sender {",
    "- (void)workspaceSidebarMakeNodeAProject:"
  );
  assert.match(action, /for \(PTYSession \*aSession in targets\) \{\s*\[aSession setTabColor:color\]/);
  assert.match(action, /\[owner updateTabColors\]/);
  assert.match(action, /\[terminal updateWorkspaceSidebarLists\]/);
});

test("rename draft survives native rerenders and Command-T commits once before New Tab", () => {
  const { context, messages } = loadSidebar();
  const firstInput = vm.runInContext(
    'makeRenameInput("node", "session-1", "pi")',
    context
  );
  firstInput.value = "xi";
  firstInput.dispatch("input");

  vm.runInContext("renderGeneration += 1", context);
  const replacementInput = vm.runInContext(
    'makeRenameInput("node", "session-1", "pi")',
    context
  );
  assert.equal(replacementInput.value, "xi");

  // WebKit may deliver blur after render() has finished. The old generation
  // must still be recognized as a programmatic replacement, not a commit.
  firstInput.dispatch("blur");
  assert.deepEqual(messages, []);

  const commandT = keyEvent("t", { metaKey: true });
  replacementInput.dispatch("keydown", commandT);
  replacementInput.dispatch("blur");

  assert.equal(commandT.defaultPrevented, true);
  assert.equal(commandT.propagationStopped, true);
  assert.deepEqual(JSON.parse(JSON.stringify(messages)), [
    {
      action: "renameCommitAndNewSession",
      section: "node",
      id: "session-1",
      title: "xi",
    },
  ]);
});

test("rename input cannot clobber the lexical element factory", () => {
  const { context } = loadSidebar();
  context.renameInput = vm.runInContext(
    'makeRenameInput("node", "session-1", "pi")',
    context
  );

  // Classic-script function declarations are writable global properties.
  // Reproduce the live WebKit corruption without depending on a browser:
  // window/globalThis.el becomes the current rename input.
  vm.runInContext("globalThis.el = renameInput", context);

  assert.equal(vm.runInContext("typeof el", context), "function");
  const row = vm.runInContext(
    'makeTerminalNodeRow({ id: "session-2", title: "still renders" })',
    context
  );
  assert.equal(row.tagName, "DIV");
});

test("native Command-T entry commits the current WebKit draft before New Tab", () => {
  const { context, messages } = loadSidebar();
  const input = vm.runInContext(
    'makeRenameInput("node", "session-1", "pi")',
    context
  );
  input.value = "xi";
  input.dispatch("input");

  const deferred = vm.runInContext(
    "window.AurelianSidebar.commitActiveRenameAndNewSession()",
    context
  );

  assert.equal(deferred, true);
  assert.deepEqual(JSON.parse(JSON.stringify(messages)), [
    {
      action: "renameCommitAndNewSession",
      section: "node",
      id: "session-1",
      title: "xi",
    },
  ]);
  assert.equal(vm.runInContext("activeRename", context), null);
  assert.equal(vm.runInContext("activeRenameFinisher", context), null);
});

test("native rename completion clears the transaction for a later rename", () => {
  const { context, messages } = loadSidebar();
  const firstInput = vm.runInContext(
    'makeRenameInput("project", "project-1", "Before")',
    context
  );
  firstInput.value = "After";
  firstInput.dispatch("keydown", keyEvent("Enter"));
  assert.equal(messages.length, 1);

  context.nextState = {
    theme: "dark",
    primaryActions: [],
    projects: [],
    unfiled: [],
    nodesFilter: "all",
  };
  vm.runInContext("setState(nextState)", context);

  const laterInput = vm.runInContext(
    'makeRenameInput("project", "project-1", "Later")',
    context
  );
  laterInput.dispatch("keydown", keyEvent("Enter"));
  assert.equal(messages.length, 2);
  assert.equal(messages[1].title, "Later");
});

test("committing a rename immediately removes the local editing projection", () => {
  const { context, messages } = loadSidebar();
  context.renameState = {
    revision: 1,
    theme: "dark",
    primaryActions: [],
    projects: [],
    unfiled: [{ id: "session-1", title: "pi", editing: true }],
    nodesFilter: "all",
  };
  vm.runInContext("setState(renameState)", context);

  const input = vm.runInContext(
    'makeRenameInput("node", "session-1", "pi")',
    context
  );
  input.value = "xi";
  input.dispatch("keydown", keyEvent("Enter"));

  assert.deepEqual(JSON.parse(JSON.stringify(messages)), [
    {
      action: "renameCommit",
      section: "node",
      id: "session-1",
      title: "xi",
    },
  ]);
  assert.equal(vm.runInContext("activeRename", context), null);
  assert.equal(vm.runInContext("current.unfiled[0].title", context), "xi");
  assert.equal(vm.runInContext("current.unfiled[0].editing", context), false);
});

test("an older native revision cannot restore a stale rename card", () => {
  const { context } = loadSidebar();
  context.newerState = {
    revision: 8,
    theme: "dark",
    primaryActions: [],
    projects: [],
    unfiled: [{ id: "session-1", title: "xi", editing: false }],
    nodesFilter: "all",
  };
  context.staleState = {
    ...context.newerState,
    revision: 7,
    unfiled: [{ id: "session-1", title: "pi", editing: true }],
  };

  vm.runInContext("setState(newerState); setState(staleState)", context);

  assert.equal(vm.runInContext("lastAppliedStateRevision", context), 8);
  assert.equal(vm.runInContext("current.unfiled[0].title", context), "xi");
  assert.equal(vm.runInContext("current.unfiled[0].editing", context), false);
});

test("AppKit New Tab defers to an active native sidebar rename", () => {
  const appDelegate = readFileSync(
    new URL("../sources/AppKit/iTermApplicationDelegate.m", import.meta.url),
    "utf8"
  );
  const newSession = objectiveCMethodSource(
    appDelegate,
    "- (IBAction)newSession:(id)sender {",
    "- (BOOL)alternateNewSessionShouldOpenAtEnd"
  );
  assert.match(
    newSession,
    /commitActiveSidebarRenameAndRequestNewSessionIfNeeded/
  );
  assert.match(newSession, /return;/);
  assert.match(newSession, /\[self newTabAtIndex:nil\]/);

  const rail = readFileSync(
    new URL("../sources/TerminalView/iTermWorkspaceRailView.m", import.meta.url),
    "utf8"
  );
  const handoff = objectiveCMethodSource(
    rail,
    "- (BOOL)commitActiveSidebarRenameAndRequestNewSession {",
    "- (NSDictionary *)sectionHeaderItemWithTitle:"
  );
  assert.match(handoff, /sidebarRenameShortcutPending/);
  assert.match(handoff, /commitActiveRenameAndNewSession/);
  assert.match(handoff, /workspaceRailViewDidRequestNewSessionShortcut/);
});

test("Command-T and alternate New Tab resolve selected window context before default launch", () => {
  const delegate = readFileSync(
    new URL("../sources/AppKit/iTermApplicationDelegate.m", import.meta.url),
    "utf8"
  );
  const newTab = objectiveCMethodSource(
    delegate,
    "- (void)newTabAtIndex:(NSNumber *)index {",
    "- (IBAction)arrangeHorizontally:"
  );
  assert.match(newTab, /possiblyTmuxValueForWindow:NO cancel:&cancel/);
  assert.match(newTab, /if \(cancel\) \{[\s\S]*?return;/);
  assert.match(newTab, /if \(!tmux && \[term newShellTabInCurrentContextAtIndex:index\]\) \{\s*return;\s*\}/);
  assert.match(newTab, /newSession:nil possiblyTmux:tmux index:index/);

  const source = readFileSync(
    new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url),
    "utf8"
  );
  const contextual = objectiveCMethodSource(
    source,
    "- (BOOL)newShellTabInCurrentContextAtIndex:(NSNumber *)index {",
    "- (void)workspaceRailViewDidRequestNewSessionShortcut:"
  );
  assert.match(contextual, /PTYTab \*sourceTab = self\.currentTab/);
  assert.match(contextual, /PTYSession \*sourceSession = self\.currentSession/);
  assert.match(contextual, /sourceSession\.isTmuxClient \|\| sourceSession\.isBrowserSession/);
  assert.match(contextual, /projectForIdentifier:projectID/);
  assert.match(contextual, /if \(projectID\.length && !project\) \{\s*return NO;/);
  assert.match(contextual, /project \? project\.path : sourceSession\.currentLocalWorkingDirectory/);
  assert.match(contextual, /directory\.isAbsolutePath/);
  assert.match(contextual, /fileExistsAtPath:directory isDirectory:&isDirectory/);
  assert.match(contextual, /withCommand:command[\s\S]*?tabIndex:index[\s\S]*?parent:sourceSession/);
  assert.match(contextual, /if \(!ok \|\| !strongSelf \|\| !newSession\)/);
  assert.match(contextual, /newTab\.projectIdentifier = projectID\.length &&[\s\S]*?projectForIdentifier:projectID[\s\S]*?\? projectID : nil/);
  assert.match(contextual, /\[strongSelf updateWorkspaceFilesRailIfNeeded\]/);
  assert.match(contextual, /\[self updateWorkspaceRail\]/);
  assert.doesNotMatch(contextual, /pendingNewTabProjectIdentifier/);
});

test("native sidebar exposes only sessions owned by its window", () => {
  const source = readFileSync(
    new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url),
    "utf8"
  );
  const projection = objectiveCMethodSource(
    source,
    "- (void)updateWorkspaceSidebarLists {",
    "// Attention = live session"
  );
  assert.match(projection, /for \(PTYTab \*tab in \[self workspaceAllTabs\]\)/);
  assert.doesNotMatch(
    projection,
    /for \(PseudoTerminal \*terminal in \[\[iTermController sharedInstance\] terminals\]\)/
  );
  assert.doesNotMatch(projection, /\[terminal workspaceAllTabs\]/);

  const rowClick = objectiveCMethodSource(
    source,
    "didClickSidebarRowInSection:(NSString *)section",
    "#pragma mark Sidebar context menus"
  );
  assert.doesNotMatch(rowClick, /revealSessionWithGUID/);
  assert.match(rowClick, /PTYTab \*tab = session \? \[self tabForSession:session\] : nil/);
});

test("Project agent exit retains the native terminal and projects stopped state", () => {
  const source = readFileSync(
    new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url),
    "utf8"
  );
  const profileOverlay = objectiveCMethodSource(
    source,
    "- (Profile *)workspaceRailAgentProfileByEnablingMouseReporting:(Profile *)profile {",
    "- (void)workspaceRailLaunchInDirectory:"
  );
  assert.match(
    profileOverlay,
    /overlaid\[KEY_SESSION_END_ACTION\] = @\(iTermSessionEndActionDefault\)/
  );

  const launch = objectiveCMethodSource(
    source,
    "- (void)workspaceRailLaunchInDirectory:(NSString *)directory command:(NSString *)command {",
    "- (void)workspaceRailNewShell {"
  );
  // The agent runs, then the fallback login shell, inside the one -c script;
  // the command line is a constant and the values travel in the environment
  // (audit 2026-12-15: iTerm2's own command-line parsing broke nested quoting).
  assert.match(launch, /iTermWorkspaceLaunchCommandLine\(dir, command, &launchEnvironment\)/);
  assert.match(launch, /environment:launchEnvironment/);
  const builder = source.slice(source.indexOf("static NSString *iTermWorkspaceLaunchCommandLine("),
                               source.indexOf("@implementation PseudoTerminal {"));
  assert.match(builder, /eval \\"\$AURELIAN_LAUNCH_COMMAND\\"; "\s*@"exec env -u AURELIAN_LAUNCH_DIRECTORY -u AURELIAN_LAUNCH_COMMAND -u AURELIAN_LAUNCH_SHELL "\s*@"\\"\$AURELIAN_LAUNCH_SHELL\\" -l -i"/);
  assert.match(builder, /return \[NSString stringWithFormat:@"%@ -l -i -c '%@'", shell, script\];/);
  assert.doesNotMatch(launch, /workspaceRailShellQuoted:inner/);

  const projection = objectiveCMethodSource(
    source,
    "- (void)updateWorkspaceSidebarLists {",
    "// Attention = live session"
  );
  assert.match(
    projection,
    /candidateSession\.aurelianAgentSession[\s\S]*tab\.aurelianLaunchKind = @"agent"/
  );
  assert.match(
    projection,
    /\[kind isEqualToString:@"agent"\][\s\S]*session\.endAction = iTermSessionEndActionDefault/
  );
  assert.match(projection, /BOOL live = !session\.exited/);
  assert.match(projection, /@"live": @\(live\)/);
  assert.match(projection, /workspaceSidebarSessionHasAttention:guid live:live/);
  assert.match(projection, /@"Stopped · %@"/);
});

test("Twin's dedicated OSC 22 request selects XMR in Aurelian's native TUI view", () => {
  const sessionSource = readFileSync(
    new URL("../sources/PTYSession/PTYSession.m", import.meta.url),
    "utf8"
  );
  const pointerShape = objectiveCMethodSource(
    sessionSource,
    "- (void)screenSetPointerShape:(NSString *)pointerShape {",
    "- (void)screenFoldRange:"
  );
  assert.match(
    pointerShape,
    /@"aurelian-xmr": \^\{ return \[iTermMouseCursor mouseCursorOfType:iTermMouseCursorTypeIBeamWithCircle\]; \}/
  );
  assert.match(pointerShape, /self\.defaultPointer = f\(\)/);
  assert.match(
    pointerShape,
    /\[_view\.scrollview setDocumentCursor:self\.defaultPointer\]/
  );
  assert.match(pointerShape, /\[_textview updateCursor:\[NSApp currentEvent\]\]/);

  const textViewSource = readFileSync(
    new URL("../sources/TerminalView/PTYTextView+ARC.m", import.meta.url),
    "utf8"
  );
  const updateCursor = objectiveCMethodSource(
    textViewSource,
    "- (BOOL)updateCursor:(NSEvent *)event action:(URLAction *)action {",
    "- (BOOL)setCursor:"
  );
  assert.match(
    updateCursor,
    /terminalWantsMouseReports[\s\S]*NSCursor \*appPointer = self\.delegate\.textViewDefaultPointer[\s\S]*\[self setCursor:appPointer\]/
  );

  const cursorSource = readFileSync(
    new URL("../sources/MousePointer/iTermMouseCursor.m", import.meta.url),
    "utf8"
  );
  assert.match(
    cursorSource,
    /case iTermMouseCursorTypeIBeamWithCircle:[\s\S]*ibeamWithCircleImage/
  );
  assert.match(cursorSource, /it_imageNamed:@"IBarCursorXMR"/);

  const settingsSource = readFileSync(
    new URL("../sources/Settings/iTermAdvancedSettingsModel.m", import.meta.url),
    "utf8"
  );
  const cursorDefault = objectiveCMethodSource(
    settingsSource,
    "BOOL UseSystemCursorWhenPossibleDefault(void) {",
    "#pragma mark - iTermAdvancedSettingsModel"
  );
  assert.match(cursorDefault, /return NO/);
});

test("Project launch identity round-trips through native tab restoration", () => {
  const source = readFileSync(
    new URL("../sources/TerminalView/PTYTab.m", import.meta.url),
    "utf8"
  );
  assert.match(
    source,
    /TAB_ARRANGEMENT_AURELIAN_LAUNCH_KIND = @"Aurelian Launch Kind"/
  );
  assert.match(
    source,
    /TAB_ARRANGEMENT_AURELIAN_AGENT_ID = @"Aurelian Agent ID"/
  );
  assert.match(
    source,
    /theTab->_projectIdentifier = \[\[arrangement\[TAB_ARRANGEMENT_PROJECT_IDENTIFIER\] nilIfNull\] copy\]/
  );
  assert.match(
    source,
    /theTab->_aurelianLaunchKind = \[\[arrangement\[TAB_ARRANGEMENT_AURELIAN_LAUNCH_KIND\] nilIfNull\] copy\]/
  );
  assert.match(
    source,
    /theTab->_aurelianAgentID = \[\[arrangement\[TAB_ARRANGEMENT_AURELIAN_AGENT_ID\] nilIfNull\] copy\]/
  );
  assert.match(
    source,
    /encoder\[TAB_ARRANGEMENT_AURELIAN_LAUNCH_KIND\] = self\.aurelianLaunchKind/
  );
  assert.match(
    source,
    /encoder\[TAB_ARRANGEMENT_AURELIAN_AGENT_ID\] = self\.aurelianAgentID/
  );

  for (const setter of [
    "setProjectIdentifier:",
    "setAurelianLaunchKind:",
    "setAurelianAgentID:",
  ]) {
    const start = source.indexOf(`- (void)${setter}`);
    assert.notEqual(start, -1, `missing restorable-state setter: ${setter}`);
    const body = source.slice(start, source.indexOf("\n}\n", start) + 3);
    assert.match(body, /invalidateRestorableState/);
  }
});

test("MCP inventory shows scope and disabled overrides without implying live connectivity", () => {
  const { context, messages } = loadSidebar();
  const scroll = new FakeElement("div");
  context.testScroll = scroll;
  vm.runInContext(`current.mcpDirectoryAvailable = true; current.mcpConnections = [
    { id: "exa", title: "exa", scope: "user", state: "listed" },
    { id: "paper", title: "paper", scope: "directory", state: "disabled" },
    { id: "firecrawl", title: "firecrawl", scope: "user", state: "listed", credential: "saved" }
  ]; current.plugins = []; renderPluginsIndex(testScroll)`, context);
  const section = scroll.children[0];
  const [heading, note, exa, paper, firecrawl] = section.children;
  assert.match(note.textContent, /current directory configuration.*\/mcp status/);
  assert.equal(exa.tagName, "DIV");
  assert.equal(exa.children[1].children[0].textContent, "exa");
  assert.equal(exa.children[1].children[1].textContent, "User-wide");
  assert.equal(exa.children[2].textContent, "listed");
  exa.dispatch("click");
  assert.equal(messages.length, 0);
  assert.equal(paper.children[1].children[1].textContent, "This directory");
  assert.equal(paper.children[2].textContent, "disabled");
  assert.equal(firecrawl.tagName, "BUTTON");
  assert.equal(firecrawl.children[2].textContent, "key saved");
  assert.equal(firecrawl.getAttribute("aria-label"), "Manage Firecrawl credential");
  firecrawl.dispatch("click");
  assert.equal(messages.at(-1).action, "mcpConnectionClick");
  assert.equal(messages.at(-1).id, "firecrawl");
  heading.children[1].dispatch("click");
  assert.equal(messages.at(-1).action, "refreshMcpConnections");
  assert.equal(JSON.stringify(messages).includes("API key"), false);

  const native = readFileSync(
    new URL("../sources/TerminalView/iTermWorkspaceRailView.m", import.meta.url),
    "utf8"
  );
  // The state builder; -pushSidebarState only schedules it.
  const state = objectiveCMethodSource(native, "- (void)pushSidebarStateNow {", "- (void)" );
  assert.match(state, /@"mcpConnections": mcpConnections/);
  assert.doesNotMatch(state, /kSecValueData|FIRECRAWL_AUTHORIZATION/);
  const inventory = objectiveCMethodSource(native, "- (NSArray<NSDictionary *> *)sidebarMcpConnections {", "- (void)showFirecrawlConnectionError:");
  assert.doesNotMatch(inventory, /@"headers"|@"url"|kSecValueData/);
  assert.match(native, /if \(\[action isEqualToString:@"mcpConnectionClick"\]\)/);
  assert.match(native, /NSSecureTextField/);
  assert.match(inventory, /iTermMcpMergeConfigAtPath\([\s\S]*@"user"[\s\S]*iTermMcpMergeConfigAtPath\([\s\S]*@"directory"/);
  const terminal = readFileSync(
    new URL("../sources/TerminalView/PseudoTerminal.m", import.meta.url), "utf8"
  );
  assert.match(terminal, /rail\.sidebarMcpDirectory = self\.currentSession\.currentLocalWorkingDirectory/);
});

test("Pinterest is a separate TUI integration, not an MCP or a connection claim", () => {
  const { context, messages } = loadSidebar();
  const scroll = new FakeElement("div");
  context.testScroll = scroll;
  vm.runInContext(`current.mcpConnections = [{ id: "exa", title: "exa", scope: "user", state: "listed" }];
    current.plugins = []; renderPluginsIndex(testScroll)`, context);
  assert.equal(scroll.children.length, 3);
  const [mcp, integrations, scripts] = scroll.children;
  assert.equal(mcp.children.some((child) => child.children?.[1]?.children?.[0]?.textContent === "Pinterest"), false);
  assert.equal(integrations.children[0].children[0].textContent, "TUI integrations");
  const row = integrations.children[1];
  assert.equal(row.tagName, "DIV");
  assert.equal(row.children[1].children[0].textContent, "Pinterest");
  assert.equal(row.children[1].children[1].textContent, "Read-only boards + Pins");
  assert.equal(row.children[2].textContent, "TUI");
  assert.match(integrations.children[2].textContent, /\/pinterest status/);
  assert.doesNotMatch(JSON.stringify(integrations), /connected|authorized|enabled|APP_SECRET|access_token/);
  row.dispatch("click");
  assert.equal(messages.length, 0);
  assert.equal(scripts.children[0].children[0].textContent, "Script plugins");
});

test("MCP setup and config errors are explicit, not a false connected status", () => {
  const { context, messages } = loadSidebar();
  const scroll = new FakeElement("div");
  context.testScroll = scroll;
  vm.runInContext(`current.mcpDirectoryAvailable = false;
    current.mcpInventoryIssue = "User MCP configuration is unreadable or invalid.";
    current.mcpConnections = [{ id: "firecrawl", title: "firecrawl", scope: "setup", state: "setup", credential: "missing" }];
    current.plugins = []; renderPluginsIndex(testScroll)`, context);
  const [heading, note, issue, row] = scroll.children[0].children;
  assert.match(note.textContent, /^User configuration/);
  assert.match(issue.textContent, /unreadable or invalid/);
  assert.equal(issue.getAttribute("role"), "status");
  assert.equal(row.children[1].children[1].textContent, "Not in MCP config · Search + Scrape");
  assert.equal(row.children[2].textContent, "not listed");
  row.dispatch("click");
  assert.equal(messages.at(-1).action, "mcpConnectionClick");
  heading.children[1].dispatch("click");
  assert.equal(messages.at(-1).action, "refreshMcpConnections");
});
