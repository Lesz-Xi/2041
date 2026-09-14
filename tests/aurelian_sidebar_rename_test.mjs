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
    this.style = { setProperty() {} };
    this.listeners = new Map();
    this.children = [];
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
  setAttribute() {}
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
  assert.match(
    launch,
    /@"cd %@ && %@; exec %@ -l -i"[\s\S]*workspaceRailShellQuoted:shell/
  );
  assert.match(
    launch,
    /wrapped = \[NSString stringWithFormat:@"%@ -l -i -c %@"[\s\S]*workspaceRailShellQuoted:inner/
  );
  assert.doesNotMatch(launch, /-c %@; exec/);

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
