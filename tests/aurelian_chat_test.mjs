// A Chat tab (plan 2026-12-15-chat-mode, Phase 3): the page's model replayed
// against the agent host's recorded fixtures, the mark at its two sizes, and
// the bounds the page and its handler keep. The address and the typed command
// are checked natively: tests/aurelian_chat_native.swift.
// Run: node --test tests/aurelian_chat_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

/** chat.js without a page: only the model runs (the view needs #sumi-chat). */
function model() {
  const context = vm.createContext({});
  vm.runInContext(`${read("sources/Browser/Chat/chat.js")}\nthis.SumiChatModel = SumiChatModel;`, context, {
    filename: "chat.js",
  });
  return context.SumiChatModel;
}

function bloom() {
  const context = vm.createContext({});
  vm.runInContext(`${read("sources/Browser/Shared/bloom.js")}\nthis.SumiBloom = SumiBloom;`, context, { filename: "bloom.js" });
  return context.SumiBloom;
}

const fixture = (name) =>
  read(`agent-host/fixtures/${name}.events.jsonl`)
    .split("\n")
    .filter((line) => line.trim())
    .map((line) => JSON.parse(line));

/** Feeds events one second apart, calling `at` before each one by its type. */
function replay(M, state, events, at = {}) {
  let now = 1_000_000;
  for (const event of events) {
    at[event.type]?.(event, state);
    M.apply(state, event, now);
    now += 1000;
  }
  return now;
}

// The vm's objects come from another realm; compare them as plain JSON.
const plain = (value) => JSON.parse(JSON.stringify(value));

// ── The model, against the recordings ─────────────────────────────────────

test("a Claude turn: the trail, the question, the answer and the receipt", () => {
  const M = model();
  // The user answers the card the moment it appears.
  const state = M.create();
  M.request(state, "Which file is the to-do list? Then write notes.txt.");
  let now = 1_000_000;
  for (const event of fixture("claude")) {
    M.apply(state, event, now);
    now += 1000;
    if (event.type === "permission.requested") {
      const turn = state.turns[0];
      assert.equal(turn.permission.toolKind, "edit");
      assert.equal(turn.permission.path, "/tmp/sumi-scratch/notes.txt");
      assert.equal(turn.permission.canRemember, true, "Claude can remember a choice for the project");
      assert.equal(M.answer(state, "project"), event.id, "the answer names the question it answers");
      assert.equal(turn.permission, null);
    }
  }
  const turn = state.turns[0];
  assert.equal(state.turns.length, 1, "the agent's turn is the user's request, not a second turn");
  assert.equal(turn.finished.ok, true);
  const parts = M.groups(turn);
  assert.equal(parts.length, 2, "one trail, then the answer");
  assert.equal(parts[1].kind, "prose");
  assert.match(parts[1].text, /^`plan\.md` looks like the to-do list/);
  const kinds = parts[0].items.map((item) => (item.kind === "step" ? item.toolKind : item.kind));
  assert.deepEqual(plain(kinds), ["shell", "edit", "note", "thinking", "shell"]);
  assert.equal(parts[0].items[2].text, "Always allowed in this project", "the answer stays in the trail");
  assert.equal(M.summarize(parts[0].items), "Ran 2 commands and changed 1 file · thought for 1 s");
  const receipt = M.receipt(turn);
  assert.deepEqual(plain(receipt.changed), ["/tmp/sumi-scratch/notes.txt"]);
  assert.equal(receipt.ran, 2);
  assert.equal(state.status, "stopped", "the recording ends by stopping the agent");
  assert.equal(state.stoppedReason, "The agent stopped.", "an agent stopped on request says so plainly");
  assert.equal(M.isWorking(state), false);
});

test("a Twin-Sparrow turn that fails: no receipt, the reason said, no remembering", () => {
  const M = model();
  const state = M.create();
  M.request(state, "List the files.");
  let card = null;
  replay(M, state, fixture("twin-sparrow-usage-limit"), {
    "tool.updated": (_, s) => {
      card = s.turns[0].permission;
    },
  });
  assert.equal(card.toolKind, "shell");
  assert.equal(card.command, "ls");
  assert.equal(card.canRemember, false, "Twin-Sparrow's gate offers no 'always'");
  const turn = state.turns[0];
  assert.equal(turn.finished.ok, false);
  assert.match(turn.finished.error, /usage limit/);
  assert.equal(M.receipt(turn), null, "a receipt only after success, even though a command ran");
  assert.equal(turn.permission, null, "a finished turn asks nothing");
  assert.equal(state.stoppedReason, "The agent stopped.", "SIGTERM is how it was asked to stop");
});

test("a request the agent refuses fails its own turn", () => {
  const M = model();
  const state = M.create();
  M.request(state, "Hello");
  replay(M, state, fixture("twin-sparrow-prompt-refused"));
  const turn = state.turns[0];
  assert.equal(turn.finished.ok, false);
  assert.match(turn.finished.error, /No API key found for github-copilot/);
  assert.equal(state.notice, null, "said on the turn, not as a loose notice");
});

test("messages written during a turn wait, then go as their own turns", () => {
  const M = model();
  const state = M.create();
  const s = "s1";
  M.request(state, "first");
  M.apply(state, { type: "turn.started", session: s }, 1);
  M.request(state, "second");
  state.queued.push("second");
  assert.equal(M.live(state).request, "first");
  assert.equal(state.turns[1].startedAt, 0, "the second waits");
  assert.equal(M.isWorking(state), true);
  M.apply(state, { type: "text.delta", session: s, text: "One." }, 2);
  M.apply(state, { type: "turn.finished", session: s, ok: true, changed: [], ran: [] }, 3);
  assert.equal(M.receipt(state.turns[0]), null, "nothing changed or ran: no receipt");
  assert.equal(M.live(state), null);
  M.apply(state, { type: "turn.started", session: s }, 4);
  assert.equal(M.live(state).request, "second", "the agent's next turn is the waiting one");
  assert.equal(state.turns.length, 2);
});

test("Escape takes waiting messages back; a stopped agent drops them", () => {
  const M = model();
  const state = M.create();
  M.request(state, "first");
  M.apply(state, { type: "turn.started" }, 1);
  for (const text of ["second", "third"]) {
    M.request(state, text);
    state.queued.push(text);
  }
  assert.deepEqual(plain(M.unqueue(state)), ["second", "third"]);
  assert.deepEqual(plain(state.turns.map((t) => t.request)), ["first"]);
  assert.deepEqual(plain(state.queued), []);

  M.request(state, "fourth");
  state.queued.push("fourth");
  M.apply(state, { type: "host.stopped", reason: "exit 1" }, 2);
  assert.equal(state.status, "stopped");
  assert.equal(state.stoppedReason, "The agent host stopped.");
  assert.deepEqual(plain(state.queued), [], "nothing is sent into a stopped agent");
  for (const turn of state.turns) {
    assert.equal(turn.finished.ok, false);
    assert.equal(turn.finished.error, "The agent host stopped.");
  }
  M.apply(state, { type: "session.ended", reason: "exit 1" }, 3);
  assert.equal(state.stoppedReason, "The agent stopped (exit 1).", "an unexpected end is said");
});

test("a step's full output can arrive after its turn finished", () => {
  const M = model();
  const state = M.create();
  M.request(state, "go");
  M.apply(state, { type: "turn.started" }, 1);
  M.apply(state, { type: "tool.started", id: "t1", kind: "shell", name: "bash", title: "Ran", target: "yes | head" }, 2);
  M.apply(
    state,
    { type: "tool.finished", id: "t1", ok: true, summary: "y", output: { text: "y\n", length: 40000, truncated: true } },
    3,
  );
  M.apply(state, { type: "turn.finished", ok: true, changed: [], ran: ["yes | head"] }, 4);
  M.apply(state, { type: "tool.output", id: "t1", text: "y\n".repeat(20000) }, 5);
  const step = state.turns[0].items[0];
  assert.equal(step.full.length, 40000);
  assert.equal(step.open, true, "asking for it opens it");
});

test("unknown and malformed events change nothing", () => {
  const M = model();
  const state = M.create();
  const before = JSON.stringify(state);
  for (const event of [
    { type: "nope" },
    { type: "text.delta", text: "no turn" },
    { type: "tool.started" },
    { type: "tool.finished", id: 7 },
    { type: "permission.requested", id: "p" },
    { type: "turn.finished" },
  ]) {
    assert.equal(M.apply(state, event, 1), false, event.type);
  }
  assert.equal(JSON.stringify(state), before);
});

test("folded summaries read as a sentence", () => {
  const M = model();
  const step = (toolKind) => ({ kind: "step", toolKind });
  assert.equal(M.summarize([step("read")]), "Read 1 file");
  assert.equal(M.summarize([step("search"), step("search"), step("read")]), "Searched 2 times and read 1 file");
  assert.equal(
    M.summarize([step("read"), step("edit"), step("shell"), { kind: "thinking", ms: 61_000 }]),
    "Read 1 file, changed 1 file and ran 1 command · thought for 1 min 1 s",
  );
  assert.equal(M.summarize([{ kind: "thinking", ms: 400 }]), "Thought for 1 s");
  assert.equal(M.summarize([{ kind: "note", text: "x" }]), "Worked");
});

// ── The mark ──────────────────────────────────────────────────────────────

test("the bloom keeps two rings when small and four when large", () => {
  const B = bloom();
  const rings = (svg) => (svg.match(/class="bloom-ring bloom-ring-\d"/g) ?? []).length;
  const small = B.svg(12);
  const large = B.svg(88, "Sumi");
  assert.equal(rings(small), 2);
  assert.equal(rings(large), 4);
  assert.match(small, /aria-hidden="true"/, "a working bloom is decoration");
  assert.match(large, /role="img" aria-label="Sumi"/, "the mark has a name");
  assert.match(large, /width="88" height="88"/);
  assert.match(large, /class="bloom-core" cx="50" cy="50" r="15.5"/);
  // Dots on a 7-unit pitch: 18, 24, 30 and 35 around the four rings.
  const dots = (svg, i) => (svg.split(`bloom-ring-${i}"`)[1].split("</g>")[0].match(/<circle/g) ?? []).length;
  assert.deepEqual([0, 1, 2, 3].map((i) => dots(large, i)), [18, 24, 30, 35]);
  assert.doesNotMatch(B.svg(20, 'a"b'), /aria-label="a"b"/, "a label can't break out of its attribute");
});

// ── The page's bounds ─────────────────────────────────────────────────────

test("the page fetches nothing and runs only its own scripts", () => {
  const html = read("sources/Browser/Chat/chat.html");
  const csp = html.match(/http-equiv="Content-Security-Policy"\s+content="([^"]+)"/)[1];
  assert.match(csp, /default-src 'none'/);
  assert.match(csp, /script-src 'nonce-\{\{NONCE\}\}';/);
  assert.match(csp, /font-src data:;/);
  assert.match(csp, /img-src data:;/);
  assert.doesNotMatch(csp, /unsafe-eval|connect-src|frame-src|https?:/);
  const scripts = html.match(/<script\b[^>]*>/g);
  assert.equal(scripts.length, 5);
  for (const tag of scripts) {
    assert.equal(tag, '<script nonce="{{NONCE}}">', "every script carries the nonce, none has a src");
  }
  for (const include of ["tokens.css", "sumi-prose.css", "chat.css", "markdown-it.min.js", "sumi-markdown.js", "bloom.js", "chat.js"]) {
    assert.ok(html.includes(`{{INCLUDE:${include}}}`), include);
  }
  assert.ok(html.indexOf("sumi-prose.css") < html.indexOf("chat.css"), "the chat's rules come after the shared prose");
});

test("every request from the page is checked against its secret first", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  const body = handler.slice(handler.indexOf("func handleMessage("));
  const guard = body.indexOf("sessionSecret == secret");
  assert.ok(guard > 0 && guard < body.indexOf("switch action"), "the secret is checked before any action");
  assert.match(handler, /maximumPromptCharacters = 200_000/);
  assert.match(handler, /Self\.decisions\.contains\(decision\)/, "only known answers reach the agent");
  assert.doesNotMatch(handler, /writeTask\(|\\n"\)|\+ "\\r"/, "a command is typed, never run, here");
});

test("the agent's markdown is drawn by the shared renderer and styles", () => {
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /el\("div", "prose sumi-prose"\)/);
  assert.match(ts, /SumiMarkdown\.render\(part\.text\)\.html/);
  const doc = read("sources/Browser/Document/document.html");
  assert.match(doc, /\{\{INCLUDE:sumi-prose\.css\}\}[^]*\{\{INCLUDE:document\.css\}\}/);
  assert.match(doc, /<article class="doc sumi-prose" id="sumi-doc">/);
  assert.doesNotMatch(read("sources/Browser/Document/document.css"), /\.doc (h1|h2|table|blockquote|code)\b/, "moved, not copied");
});

test("square edges, one colour, and stillness under reduced motion", () => {
  const css = read("sources/Browser/Chat/chat.css");
  for (const radius of css.match(/border-radius:[^;]+;/g) ?? []) {
    assert.equal(radius, "border-radius: 0;");
  }
  assert.equal((css.match(/var\(--sb-waiting\)/g) ?? []).length, 1, "the ember is the only colour, used once");
  const reduced = css.slice(css.indexOf("@media (prefers-reduced-motion: reduce)"));
  assert.match(reduced, /\.bloom \*[^{]*\{[^}]*animation: none !important;/);
  assert.match(css, /\.bloom\.heard \.bloom-core \{ animation: sumi-bloom-core 480ms/);
  assert.match(css, /sumi-bloom-cycle 2\.4s/);
  assert.match(css, /animation-delay: var\(--sumi-phase, 0ms\)/, "a redrawn bloom keeps its phase");
});

test("the app ships the chat page, its font and the agent host", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["chat.html", "chat.css", "chat.js", "bloom.js", "sumi-prose.css", "Newsreader.ttf", "Newsreader-OFL.txt"]) {
    const ref = project.match(new RegExp(`(\\w{24}) /\\* ${name.replace(".", "\\.")} in Resources \\*/ = \\{`));
    assert.ok(ref, `${name} is a resource`);
    assert.equal(project.split(`${ref[1]} /* ${name} in Resources */,`).length - 1, 3, `${name} in all three apps`);
  }
  for (const name of ["iTermAgentHost.swift", "iTermChatStore.swift", "iTermBrowserChatPageHandler.swift"]) {
    assert.match(project, new RegExp(`\\w{24} /\\* ${name.replace(".", "\\.")} in Sources \\*/,`), name);
  }
  assert.match(project, /dstPath = "agent-host";\n\t\t\tdstSubfolderSpec = 7;/, "the host goes in Resources/agent-host");
  assert.match(project, /lastKnownFileType = folder; name = src; path = "agent-host\/src";/);
  assert.match(project, /lastKnownFileType = folder; name = twin-sparrow; path = "agent-host\/twin-sparrow";/);
  // Without its own package.json, Node walks up from the bundle to whatever
  // package.json it finds (one in the user's home did) to learn the module type.
  assert.match(project, /\w{24} \/\* package\.json in Copy agent host \*\/,/);
  assert.equal(JSON.parse(read("agent-host/package.json")).type, "module");
  assert.match(read("sources/Browser/Shared/fonts/Newsreader-OFL.txt"), /SIL Open Font License, Version 1\.1/);
  const host = read("sources/Browser/Chat/iTermAgentHost.swift");
  assert.match(host, /agent-host\/src\/main\.ts/);
});

test("found in WebKit: a hidden banner stays hidden; the agent is named; a question stops the bloom", () => {
  const css = read("sources/Browser/Chat/chat.css");
  // .stopped sets display: flex, which beat the hidden attribute: the banner showed on every new chat.
  assert.match(css, /\[hidden\] \{\n  display: none !important;\n\}/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /state\.agent = i\.agent === "claude" \? "Claude" : "Twin-Sparrow";/, "the record's agent, not a constant");
  assert.match(ts, /`\$\{state\.agent\} · \$\{state\.model\.split\("\/"\)\.pop\(\)\}`/);
  assert.match(ts, /const live = !turn\.finished && turn\.startedAt > 0 && !turn\.permission;/, "waiting on the user isn't working");
  assert.match(ts, /item\.toolKind !== "edit"/, "a finished edit shows its file, not the tool's raw result");
});

test("found live: a page that opens on a running chat hears who it is talking to", () => {
  // The agent says session.started once; a reopened tab or a reload missed it
  // and showed the agent with no model.
  const host = read("sources/Browser/Chat/iTermAgentHost.swift");
  assert.match(host, /case "session\.started":\n\s+started\[session\] = event/);
  assert.match(host, /case "session\.ended":\n\s+running\.remove\(session\)\n\s+started\.removeValue\(forKey: session\)/);
  assert.match(host, /running\.removeAll\(\)\n\s+started\.removeAll\(\)/, "a host that exits forgets them all");
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  const ready = handler.slice(handler.indexOf("private func ready()"), handler.indexOf("private func startIfNeeded()"));
  assert.match(ready, /if let started = iTermAgentHost\.shared\.startedEvent\(chatID\) \{\n\s+[^\n]*\n\s+receive\(started\)/);
  assert.ok(ready.indexOf('call("boot"') < ready.indexOf("startedEvent"), "after boot, so the page is ready for it");
});

test("found live: a Chat tab reads as a chat in its folder in the sidebar", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(
    pseudo,
    /if \(chatID\) \{\s+NSString \*chatFolder = \[iTermChatStore directoryForChatID:chatID\];\s+rowTitle = tab\.titleOverride\.length \? tab\.titleOverride : @"Chat";\s+subtitle = [^;]*stringByAbbreviatingWithTildeInPath\][^;]*;\s+rowKind = @"chat";/,
  );
  assert.match(read("sources/Browser/Chat/iTermChatStore.swift"), /@objc\(directoryForChatID:\)/);
  // The sidebar draws a new tab before its page loads; a ready page redraws it.
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  const ready = handler.slice(handler.indexOf("private func ready()"), handler.indexOf("private func startIfNeeded()"));
  assert.match(ready, /terminal\?\.updateWorkspaceSidebarLists\(\)/);
});

test("found live: closing a Sumi page lets go of its agent and its watcher", () => {
  // -[PTYSession terminate] tore a browser down only when -isBrowserSession,
  // which 2041 retired (always NO): a closed chat kept its agent running and
  // a closed document kept watching its file, until the app quit.
  const session = read("sources/PTYSession/PTYSession.m");
  const terminate = session.slice(session.indexOf("- (void)terminate {"), session.indexOf("if ([[self textview] isFindingCursor])"));
  assert.match(terminate, /\[self terminateBrowser\];/);
  assert.doesNotMatch(terminate, /if \(self\.isBrowserSession\)/);
  const vc = read("sources/Browser/Core/iTermBrowserViewController.swift");
  assert.match(vc, /func terminate\(\) \{[^}]*browserManager\.pageWillClose\(\)/);
  const manager = read("sources/Browser/Core/iTermBrowserManager.swift");
  assert.match(
    manager,
    /func pageWillClose\(\) \{\s+localPageManager\.resetAllHandlerState\(\)\s+localPageManager\.unregisterAllMessageHandlers\(webView: webView, except: nil\)/,
  );
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /func resetState\(\) \{\s+guard attached else \{\s+return\s+\}\s+attached = false\s+iTermAgentHost\.shared\.detach\(chatID\)/);
  assert.match(read("sources/Browser/Document/iTermBrowserDocumentPageHandler.swift"), /func resetState\(\) \{\s+watcher = nil/);
});
