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
// chat.html as served: its {{INCLUDE:chat-markup.html}} expanded, as the template loader does.
const chatPage = () => ["chat-head.html", "chat-markup.html", "chat-libraries.html"].reduce(
  (page, part) => page.replace(`{{INCLUDE:${part}}}`, read(`sources/Browser/Chat/${part}`)),
  read("sources/Browser/Chat/chat.html"),
);

/** chat.js without a page: only the model runs (the view needs #sumi-chat). */
function model() {
  const context = vm.createContext({});
  vm.runInContext(`${read("sources/Browser/Chat/chat.js")}\nthis.SumiChatModel = SumiChatModel;`, context, {
    filename: "chat.js",
  });
  return context.SumiChatModel;
}

function mark() {
  const context = vm.createContext({});
  vm.runInContext(`${read("sources/Browser/Shared/mark.js")}\nthis.SumiMark = SumiMark;`, context, { filename: "mark.js" });
  return context.SumiMark;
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

test("a Codex turn: a step the card asks about isn't drawn as done", () => {
  // Found live: Codex starts a command, then asks, so the trail said "Ran …"
  // above "Run this command?". Claude did the same with "Wrote …".
  const M = model();
  const state = M.create();
  M.request(state, "Run ls, then write notes.txt.");
  let now = 1_000_000;
  let asked = 0;
  for (const event of fixture("codex")) {
    M.apply(state, event, now);
    now += 1000;
    if (event.type === "permission.requested") {
      asked += 1;
      const turn = state.turns[0];
      const running = turn.items.filter((item) => item.kind === "step" && item.status === "running");
      assert.equal(running.length, 1);
      assert.equal(M.shown(turn, running[0]), false, "while the card asks, the step it asks about isn't drawn");
      assert.equal(M.answer(state, asked === 1 ? "once" : "deny"), event.id);
      assert.equal(M.shown(turn, running[0]), true, "answered, it is");
    }
  }
  const turn = state.turns[0];
  assert.equal(asked, 2);
  const steps = turn.items.filter((item) => item.kind === "step");
  assert.deepEqual(plain(steps.map((s) => [s.title, s.status])), [["Listed", "ok"], ["Ran", "failed"]]);
  assert.equal(turn.finished.ok, false, "declined, the turn stops");
  assert.ok(turn.items.every((item) => M.shown(turn, item)), "nothing is hidden once nothing asks");
});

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
  assert.equal(M.summarize(parts[0].items), "Ran 2 commands and changed notes.txt · thought for 1 s");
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

test("a folded line names a step when it is the only one of its kind (Chief, 2026-12-16)", () => {
  const M = model();
  const step = (toolKind, title, target) => ({ kind: "step", toolKind, title, target });
  // The acceptance run's turn: one command, one write, one read.
  assert.equal(M.summarize([step("shell", "Ran", "ls"), step("edit", "Wrote", "/p/planets.md"), step("read", "Read", "/p/planets.md")]),
    "Ran ls, changed planets.md and read planets.md");
  assert.equal(M.summarize([step("edit", "Edited", "src/a.ts/")]), "Changed a.ts", "a file by its name, not its path");
  // Two of a kind are counted, named or not.
  assert.equal(M.summarize([step("shell", "Ran", "ls"), step("shell", "Ran", "pwd"), step("read", "Read", "/p/a.md")]),
    "Ran 2 commands and read a.md");
  // Counted, not named: a step that isn't plainly a command or a file.
  assert.equal(M.summarize([step("shell", "Read the output of", "bash_1")]), "Ran 1 command");
  assert.equal(M.summarize([step("read", "Listed", ".")]), "Read 1 file");
  assert.equal(M.summarize([step("shell", "Ran", null)]), "Ran 1 command", "nothing to name");
  assert.equal(M.summarize([step("shell", "Ran", "make\ninstall")]), "Ran 1 command", "more than one line");
  assert.equal(M.summarize([step("shell", "Ran", `python3 -c "${"x".repeat(40)}"`)]), "Ran 1 command", "too long for the line");
  assert.equal(M.summarize([step("search", "Searched", "TODO")]), "Searched once", "searches keep their count");
  assert.equal(M.summarize([step("shell", "Ran", "ls"), { kind: "thinking", ms: 2000 }]), "Ran ls · thought for 2 s");
});

// ── The mark ──────────────────────────────────────────────────────────────

test("the mark is One breath in halftone: ink and brush end always, dots only when large", () => {
  const M = mark();
  const large = M.svg(88, { label: "Sumi" });
  const small = M.svg(12);
  // The canvas's own geometry (Sumi, page 2, b4bb140): the brush's end, the
  // outline as clip, the ink, and 87 dots where the brush lifts.
  assert.match(large, /<circle class="mark-cap" cx="36\.29" cy="75\.78" r="8\.8"\/>/);
  assert.match(large, /<clipPath id="(sumi-mark-\d+)-clip"><path d="M32\.16 83\.55L/);
  assert.match(large, /<path class="mark-ink" d="M/);
  const dots = (svg) => (svg.split('class="mark-ink"')[1].match(/<circle /g) ?? []).length;
  assert.equal(dots(large), 87);
  assert.equal(dots(small), 0, "at 12 px the dots would be dust");
  assert.match(small, /class="mark-ink"/, "the ink stays at every size");
  assert.match(large, /viewBox="11 11 78 78" width="88" height="88"/);
  assert.match(large, /role="img" aria-label="Sumi"/, "the mark has a name");
  assert.match(small, /aria-hidden="true"/, "a working mark is decoration");
  assert.doesNotMatch(M.svg(20, { label: 'a"b<c' }), /aria-label="a"b/, "a label can't break out of its attribute");
  // Every mark on a page has its own ids, so one's clip never cuts another.
  const ids = [M.svg(88), M.svg(88), M.svg(12)].map((svg) => svg.match(/id="(sumi-mark-\d+)-clip"/)[1]);
  assert.equal(new Set(ids).size, 3);
  // Only a drawn mark carries the reveal, starting at the brush's end (118°).
  assert.doesNotMatch(large, /mask/);
  const drawn = M.svg(88, { label: "Sumi", draw: true });
  assert.match(drawn, /class="mark draws"/);
  assert.match(drawn, /<circle class="mark-reveal" cx="50" cy="50" r="29\.2" fill="none" stroke="#fff" stroke-width="20" transform="rotate\(118 50 50\)"\/>/);
  assert.match(drawn, /<g mask="url\(#sumi-mark-\d+-reveal\)"><g clip-path=/);
  assert.doesNotMatch(M.svg(12, { draw: true }), /mask/, "a small mark is never drawn");
});

// ── The page's bounds ─────────────────────────────────────────────────────

test("the page fetches nothing and runs only its own scripts", () => {
  const html = chatPage();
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
  for (const include of ["tokens.css", "sumi-prose.css", "chat.css", "markdown-it.min.js", "sumi-markdown.js", "mark.js", "chat.js"]) {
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
  assert.match(reduced, /\.mark,\s+\.mark \*,[^{]*\{[^}]*animation: none !important;/);
  // A fresh page: drawn in one breath; the reveal's ring is 2π × 29.2 round.
  assert.equal(Math.round(2 * Math.PI * 29.2 * 100) / 100, 183.47);
  assert.match(css, /\.mark-reveal \{\s+stroke-dasharray: 183\.47;\s+stroke-dashoffset: 0;/, "whole when it doesn't move");
  assert.match(css, /\.mark\.draws \.mark-reveal \{\s+animation: sumi-mark-draw 780ms/);
  assert.match(css, /from \{ stroke-dashoffset: 183\.47; \}/);
  // Solid ink with the theme's alpha on the whole mark: the brush's end
  // darkened where it overlapped the ink when each shape carried the alpha.
  assert.match(css, /\.mark \{\s+display: block;\s+fill: var\(--mark-ink\);\s+opacity: var\(--mark-alpha\);/);
  for (const theme of ["light", "dark", "graphite", "carbon"]) {
    assert.match(css, new RegExp(`\\[data-theme="${theme}"\\] \\{\\s+--mark-ink: rgb\\(`), theme);
  }
  // Working: it turns, once every 2.4 s, in phase across redraws.
  assert.match(css, /\.line-mark\.is-working \.mark \{[^}]*animation: sumi-mark-turn 2\.4s linear infinite;\s+animation-delay: var\(--sumi-phase, 0ms\);/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /SumiMark\.svg\(88, \{ label: "Sumi", draw: !reducedMotion\.matches \}\)/, "drawn only when motion is welcome");
  assert.doesNotMatch(ts, /setTimeout\(\(\) => \{\s+sendNow/, "a request isn't held back for an animation");
});

test("the app ships the chat page, its font and the agent host", () => {
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  for (const name of ["chat.html", "chat.css", "chat.js", "mark.js", "sumi-prose.css", "Newsreader.ttf", "Newsreader-OFL.txt"]) {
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

test("found in WebKit: a hidden banner stays hidden; the agent is named; a question stops the working mark", () => {
  const css = read("sources/Browser/Chat/chat.css");
  // .stopped sets display: flex, which beat the hidden attribute: the banner showed on every new chat.
  assert.match(css, /\[hidden\] \{\n  display: none !important;\n\}/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /state\.agent = i\.agent === "claude" \? "Claude" : i\.agent === "codex" \? "Codex" : "Twin-Sparrow";/, "the record's agent, not a constant");
  // Since the model card: the model's name (its id's last part until the agent lists it), then the agent.
  assert.match(ts, /agentEl\.append\(name \? `\$\{name\} · \$\{state\.agent\}` : state\.agent\);/);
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

test("found live: a Chat tab reads as its thread in the sidebar", () => {
  // Phase 3a gave a chat tab its own row ("Chat", its folder); since Phase 5b
  // its thread's row stands for it, titled by its first request.
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pseudo, /\/\/ A Chat tab is a thread: its thread's row stands for it \(Phase 5b\)\.\s+if \(\[self workspaceChatIDForSession:session\]\) \{\s+continue;/);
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
  assert.match(handler, /func resetState\(\) \{\s+guard attached else \{\s+return\s+\}\s+attached = false\s+iTermAgentHost\.shared\.detach\(chatID, page: ObjectIdentifier\(self\)\)/);
  assert.match(read("sources/Browser/Document/iTermBrowserDocumentPageHandler.swift"), /func resetState\(\) \{\s+watcher = nil/);
});

// ── Phase 3b: a reopened chat, and what its tab says ───────────────────────

const historyFixture = JSON.parse(read("agent-host/fixtures/twin-sparrow-history.json"));
const { TwinSparrowNormalizer } = await import(new URL("../agent-host/src/normalize/twin-sparrow.ts", import.meta.url));

/** The history event the host sends for the recorded messages. */
function historyEvent() {
  const [event] = new TwinSparrowNormalizer("s1", "/work/project").accept({ kind: "rpc", line: historyFixture.response, at: 0 });
  return JSON.parse(JSON.stringify(event));
}

test("a reopened chat draws its history: requests, trails, answers, receipts", () => {
  const M = model();
  const state = M.create();
  assert.equal(M.apply(state, historyEvent(), 99), true);
  assert.deepEqual(
    plain(state.turns.map((t) => t.request)),
    ["What does plan.md say?", "Which file in this folder is the to-do list? Then write notes.txt with what it says.", '!printf "one\\ntwo\\n"'],
  );
  const [read, refused, bang] = state.turns;
  assert.equal(read.finished.ok, true);
  const parts = M.groups(read);
  assert.equal(M.summarize(parts[0].items), "Read plan.md · thought", "a thought without its time says only that");
  assert.match(parts[1].text, /two items: \*\*try the chat\*\*/);
  assert.equal(read.finished.ms, 5000, "the receipt's time comes from the messages, not from now");
  assert.equal(refused.finished.ok, false);
  assert.match(refused.finished.error, /usage limit/);
  assert.equal(M.receipt(bang).ran, 1);
  assert.equal(M.isWorking(state), false);
});

test("history never replaces a conversation already on the page", () => {
  const M = model();
  const state = M.create();
  M.request(state, "typed before the agent was ready");
  assert.equal(M.apply(state, historyEvent(), 1), false);
  assert.deepEqual(plain(state.turns.map((t) => t.request)), ["typed before the agent was ready"]);
  const fresh = M.create();
  assert.equal(M.apply(fresh, { type: "history", session: "s1", entries: [{ at: 1, event: { type: "history", entries: [] } }, null, 4] }, 1), true);
  assert.equal(fresh.turns.length, 0, "nothing odd inside a history is applied");
});

test("a turn still running when the chat reopens carries on live", () => {
  const M = model();
  const state = M.create();
  const normalizer = new TwinSparrowNormalizer("s1", "/w");
  normalizer.accept({ kind: "rpc", line: { type: "agent_start" }, at: 1 });
  const messages = historyFixture.response.data.messages.slice(0, 3);
  const [history] = normalizer.accept({ kind: "rpc", line: { ...historyFixture.response, data: { messages } }, at: 2 });
  M.apply(state, plain(history), 3);
  assert.equal(M.isWorking(state), true);
  M.apply(state, { type: "text.delta", text: "Still here." }, 4);
  M.apply(state, { type: "turn.finished", ok: true, changed: [], ran: [] }, 5);
  const parts = M.groups(state.turns[0]);
  assert.equal(parts.at(-1).text, "Still here.", "the live answer joins the restored turn");
  assert.equal(state.turns[0].finished.ok, true);
});

test("its tab says waiting, working, idle or failed, as a terminal agent would", () => {
  const M = model();
  const state = M.create();
  assert.equal(M.status(state), null, "nothing has happened: no mark");
  M.request(state, "go");
  assert.deepEqual(plain(M.status(state)), { state: "working", detail: "" });
  M.apply(state, { type: "turn.started" }, 1);
  M.apply(state, { type: "permission.requested", id: "p", tool: "bash", kind: "shell", command: "rm -rf build", canRemember: false }, 2);
  assert.deepEqual(plain(M.status(state)), { state: "waiting", detail: "Run this command? rm -rf build" });
  M.answer(state, "once");
  assert.equal(M.status(state).state, "working");
  M.apply(state, { type: "turn.finished", ok: true, changed: [], ran: [] }, 3);
  assert.deepEqual(plain(M.status(state)), { state: "idle", detail: "" });
  M.request(state, "again");
  M.apply(state, { type: "turn.started" }, 4);
  M.apply(state, { type: "turn.finished", ok: false, error: "Rate limited.", changed: [], ran: [] }, 5);
  assert.deepEqual(plain(M.status(state)), { state: "failed", detail: "Rate limited." });
  // The attention mark reads these words; history is drawn without saying them.
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /if \(\(event as ChatEvent\)\.type === "history"\) \{[^}]*reportStatus\(true\);/);
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /statusWords = \["waiting": "Waiting", "working": "Working", "idle": "Idle", "failed": "Failed"\]/);
  assert.match(handler, /terminal\?\.setSumiPageStatus\(words, detail: detail, forURLString: urlString\)/);
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pseudo, /update\.statusPresence = VT100TabStatusUpdateFieldSet;[^}]*\[session screenSetTabStatus:update\];/);
});

test("a reopened chat asks for its history; a chat whose folder is gone isn't started", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  // Asked for once a conversation is started, or when a page joins one running:
  // Claude says session.started only after the first prompt.
  const start = handler.slice(handler.indexOf("private func startIfNeeded()"), handler.indexOf("private func requestHistory()"));
  assert.match(start, /receive\(\["type": "host\.stopped"[^]*return\n\s+\}\n[^]*requestHistory\(\)/);
  const ready = handler.slice(handler.indexOf("private func ready()"), handler.indexOf("private static func folderExists"));
  assert.match(ready, /if iTermAgentHost\.shared\.isRunning\(chatID\) \{[^}]*requestHistory\(\)\s+\} else \{\s+(\/\/[^\n]*\n\s+)*terminal\?\.clearSumiPageStatus\(forURLString: urlString\)\s+(\/\/[^\n]*\n\s+)*if record\.resume != nil \{\s+startIfNeeded\(\)/);
  const receive = handler.slice(handler.indexOf("private func receive("), handler.indexOf("// MARK: - Files, links and terminals"));
  assert.doesNotMatch(receive, /"history"/, "not on session.started");
  assert.match(handler, /guard Self\.folderExists\(record\.cwd\) else \{[^}]*"no-folder"/);
  assert.match(handler, /guard let record, Self\.folderExists\(record\.cwd\), !iTermAgentHost\.shared\.isRunning\(chatID\)/);
  assert.match(read("sources/Browser/Chat/chat.ts"), /i\.state === "no-folder"/);
});

// ── Phase 4a: Claude in a chat ────────────────────────────────────────────

test("a history without times says what a turn did, not how long it took", () => {
  const M = model();
  const state = M.create();
  const at0 = (event) => ({ at: 0, event });
  M.apply(state, { type: "history", session: "s1", entries: [
    at0({ type: "turn.started", request: "List the files." }),
    at0({ type: "tool.started", id: "t1", kind: "shell", name: "Bash", title: "Ran", target: "ls" }),
    at0({ type: "tool.finished", id: "t1", ok: true, summary: "plan.md", output: { text: "plan.md", length: 7, truncated: false } }),
    at0({ type: "turn.finished", ok: true, changed: [], ran: ["ls"] }),
  ] }, 123);
  assert.equal(state.turns[0].finished.ms, null);
  assert.deepEqual(plain(M.receipt(state.turns[0])), { changed: [], ran: 1, ms: null });
  assert.match(read("sources/Browser/Chat/chat.ts"), /if \(r\.ms !== null\) \{\s+line\.append\(el\("span", "receipt-time"/);
});

test("a new chat asks which agent, of those this build can run", () => {
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /for \(NSString \*agentID in \[iTermChatStore availableAgents\]\)/);
  assert.match(rail, /case iTermWorkspaceNewMenuPanelChatAgent: return @"Chat with";/);
  assert.match(rail, /if \(agents\.count == 1\) \{\s+_pendingChatAgent = /, "one agent: straight to its folder");
  assert.match(rail, /self\.onPickChat\(_pendingChatAgent, path \?: @""\)/);
  assert.match(read("sources/TerminalView/iTermWorkspaceRailView.h"), /didRequestNewChatWithAgent:\(NSString \*\)agent\s+inDirectory:\(NSString \*\)directory;/);
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  assert.match(pseudo, /- \(void\)openChatTabInDirectory:\(NSString \*\)directory agent:\(NSString \*\)agent \{[^}]*createChatInDirectory:dir agent:agent\]/);
  const store = read("sources/Browser/Chat/iTermChatStore.swift");
  assert.match(store, /var agents = \["twin-sparrow"\]/);
  assert.match(store, /agent-host\/node_modules\/@anthropic-ai\/claude-agent-sdk\/sdk\.mjs/, "Claude only when the app carries its SDK");
  assert.match(store, /if iTermChatAgents\.isInstalled\("codex"\) \{\s+agents\.append\("codex"\)/, "Codex only when it's installed");
  assert.match(store, /static let agents: Set<String> = \["twin-sparrow", "claude", "codex"\]/);
  assert.match(rail, /@"codex": @\{ @"id": @"codex", @"label": @"Codex", @"iconResource": @"codex", @"symbol": @"cube" \}/);
});

test("a chat asks for its record's model, or none", () => {
  // Codex's default is its most capable model; a chat can name a cheaper one.
  const store = read("sources/Browser/Chat/iTermChatStore.swift");
  assert.match(store, /var model: String\?/);
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /if let model = record\.model \{\s+command\["model"\] = model\s+\}/);
});

test("the app carries Claude's SDK from the local install, never from git", () => {
  // make stages it (the script phase sandbox can't read the repository); a
  // plain copy phase puts it where Node looks; without it the build goes on.
  const stage = read("tools/stage-agent-sdk");
  assert.match(stage, /cp "\$SDK\/package\.json" "\$SDK\/sdk\.mjs" "\$SDK\/manifest\.json" "\$SDK\/LICENSE\.md" "\$STAGE\/"/);
  assert.match(stage, /STAGE="agent-host\/bundled\/@anthropic-ai\/claude-agent-sdk"/, "a fixed path, never an empty one");
  assert.match(stage, /warning: Claude's Agent SDK isn't installed[^\n]*\n\s+exit 0/, "missing, it warns; the build goes on");
  const make = read("Makefile");
  assert.match(make, /^Development: check-swift-abi build-identity stage-agent-sdk$/m);
  assert.match(make, /^Deployment: check-swift-abi build-identity stage-agent-sdk$/m);
  const project = read("iTerm2.xcodeproj/project.pbxproj");
  assert.match(project, /dstPath = "agent-host\/node_modules";\n\t\t\tdstSubfolderSpec = 7;\n\t\t\tfiles = \(\n\t\t\t\t\w{24} \/\* @anthropic-ai in Copy Claude's Agent SDK \*\/,/);
  assert.match(project, /lastKnownFileType = folder; name = "@anthropic-ai"; path = "agent-host\/bundled\/@anthropic-ai";/);
  assert.match(project, /\w{24} \/\* Copy agent host \*\/,\n\t\t\t\t\w{24} \/\* Copy Claude's Agent SDK \*\/,/);
  assert.doesNotMatch(project, /PBXShellScriptBuildPhase;[^}]*claude-agent-sdk/, "no script phase that the sandbox would stop");
  const ignored = read(".gitignore");
  assert.match(ignored, /^agent-host\/node_modules\/$/m);
  assert.match(ignored, /^agent-host\/bundled\/@anthropic-ai\/claude-agent-sdk\/$/m, "the SDK (all rights reserved) isn't committed");
});

test("Settings says which chat agents are ready, and signs Claude and Codex in by typing, not running", () => {
  const settings = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");
  assert.match(settings, /return chatAgentRows\(\) \+ agentCommandRows\(\) \+ agentRoomsRows\(\)/);
  assert.match(settings, /control: \.action\("Sign In…"\), meta: "Not signed in",\s+perform: \{ typeInNewTerminal\(signIn\) \}/);
  assert.match(settings, /title: "Claude",[^)]*signIn: "claude auth login"\)/);
  assert.match(settings, /title: "Codex",[^)]*signIn: "codex login"\)/);
  assert.match(settings, /terminal\.openTerminalTab\(inDirectory: NSHomeDirectory\(\), typing: command\)/);
  assert.match(settings, /iTermChatAgents\.didChangeNotification/, "a check's answer redraws the page");
  const agents = read("sources/Browser/Chat/iTermChatAgents.swift");
  assert.match(agents, /Self\.run\("claude auth status --json"\)/, "asked of the CLI");
  assert.match(agents, /Self\.run\("codex login status 2>&1"\)/, "Codex answers on stderr");
  assert.doesNotMatch(agents.replace(/\/\/[^\n]*/g, ""), /email|\.claude\/|\.codex\/|auth\.json/, "keeps no email, reads no file");
});

test("every page showing a chat hears it; the conversation stops when none does", () => {
  // Found live: a restored second window on the same chat stayed empty, since
  // the host bridge kept one listener per chat and the last page took it.
  const host = read("sources/Browser/Chat/iTermAgentHost.swift");
  assert.match(host, /private var listeners: \[String: \[ObjectIdentifier: Listener\]\] = \[:\]/);
  assert.match(host, /listeners\[session, default: \[:\]\]\[page\] = listener/);
  assert.match(host, /guard let self, self\.listeners\[session\]\?\.isEmpty \?\? true else/);
  assert.equal((host.match(/for listener in \(listeners\[session\] \?\? \[:\]\)\.values/g) ?? []).length, 2, "events and host.stopped reach every page");
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /attach\(chatID, page: ObjectIdentifier\(self\)\)/);
  assert.match(handler, /detach\(chatID, page: ObjectIdentifier\(self\)\)/);
  assert.match(handler, /let page = ObjectIdentifier\(self\)[^}]*detach\(chatID, page: page\)/);
});

// ── Phase 5a: ⌘T opens a chat ───────────────────────────────────────────────

test("⌘T is New Chat and ⇧⌘T a terminal, unless Settings gives ⌘T back", () => {
  const xib = read("sources/MainMenu/MainMenu.xib");
  assert.match(xib, /<menuItem title="New Chat" identifier="New Chat" id="Cht-Nw-T5a">\s+<connections>\s+<action selector="newChat:" target="201"/);
  assert.match(xib, /identifier="New Chat"[^]*identifier="New Tab" id="867"[^]*identifier="New Tab Next to Current Tab"/, "New Chat first; New Tab keeps its alternate");
  const kind = read("sources/Browser/Chat/iTermNewTabKind.swift");
  assert.match(kind, /iTermUserDefaults\.userDefaults\(\)\.string\(forKey: defaultsKey\) != "terminal"/, "a chat unless set back");
  const delegate = read("sources/AppKit/iTermApplicationDelegate.m");
  assert.match(delegate, /\[iTermNewTabKind applyToMenu:\[NSApp mainMenu\]\];/, "the menu takes the setting's keys at launch");
  assert.match(delegate, /- \(IBAction\)newChat:\(id\)sender \{[^}]*commitActiveSidebarRenameAndRequestNewChatIfNeeded[^]*openChatTabInDirectory:\[term directoryForNewChat\] agent:agent\][^]*openChatInNewWindowInDirectory:NSHomeDirectory\(\) agent:agent\]/);
  assert.match(read("sources/MainMenu/MainMenuMangler.swift"), /"New Chat": "bubble\.left",/);
});

test("a new chat works where you are, and a rename in progress keeps the shortcut it was for", () => {
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const where = pseudo.slice(pseudo.indexOf("- (NSString *)directoryForNewChat {"), pseudo.indexOf("// A shell in `directory` with `text` typed"));
  assert.match(where, /iTermChatStore directoryForChatID:chatID\][^]*projectForIdentifier:projectID\][^]*currentLocalWorkingDirectory[^]*return NSHomeDirectory\(\);/,
    "the chat in front's folder, the project, the session's directory, then home");
  assert.match(pseudo, /- \(BOOL\)commitActiveSidebarRenameAndRequestNewChatIfNeeded \{\s+_sidebarRenameWantsChat = YES;/);
  assert.match(pseudo, /- \(BOOL\)commitActiveSidebarRenameAndRequestNewSessionIfNeeded \{\s+_sidebarRenameWantsChat = NO;/);
  assert.match(pseudo, /if \(_sidebarRenameWantsChat\) \{\s+_sidebarRenameWantsChat = NO;\s+\[applicationDelegate newChat:nil\];\s+\} else \{\s+\[applicationDelegate newSession:nil\];/);
  assert.match(pseudo, /\+ \(void\)openChatInNewWindowInDirectory:[^]*iTermSessionLauncher launchBookmark:profile inTerminal:nil respectTabbingMode:NO completion:nil\]/);
});

test("Settings › General says what ⌘T opens, and the New menu shows it", () => {
  const settings = read("sources/Aurelian/Settings/iTermWorkspaceSettingsController.swift");
  assert.match(settings, /key: "general\.newTabs", page: "general", title: "New tabs open as"/);
  assert.match(settings, /set: \{ value in\s+iTermNewTabKind\.setOpensChats\(\(value as\? String\) != "terminal"\)/);
  assert.match(settings, /"New Chat", "New Tab", "New Brief"/, "Settings › Keyboard lists both");
  const rail = read("sources/TerminalView/iTermWorkspaceRailView.m");
  assert.match(rail, /@"label": @"Chat", @"chat": @YES, @"chevron": @YES, @"shortcut": chats \? @"⌘T" : @""/);
  assert.match(rail, /@"label": @"Terminal", @"kind": @\(iTermWorkspaceBranchKindShell\), @"chevron": @YES,\s+@"shortcut": chats \? @"⇧⌘T" : @"⌘T"/);
});

// ── The model card (Chief, 2026-12-16) ───────────────────────────────────

const MODELS = [
  { id: "anthropic/claude-opus-5-5", name: "Claude Opus 5.5", provider: "Claude", description: "", efforts: ["off", "low", "medium", "high", "xhigh"], defaultEffort: null },
  { id: "openai-codex/gpt-6.3-astra", name: "GPT-6.3 Astra", provider: "ChatGPT", description: "Most capable", efforts: ["low", "medium", "high", "xhigh"], defaultEffort: "medium" },
  { id: "openai-codex/gpt-6.1-terra", name: "GPT-6.1 Terra", provider: "ChatGPT", description: "Efficient", efforts: [], defaultEffort: null },
];

test("the card's model: the agent's models, held to their shape; the model and effort a turn runs on", () => {
  const M = model();
  const state = M.create();
  assert.equal(state.models, null, "not asked yet");
  M.apply(state, { type: "session.started", model: "openai-codex/gpt-6.3-astra" }, 1);
  assert.equal(M.modelName(state), "gpt-6.3-astra", "before the list, its id's last part");
  M.apply(state, { type: "models", models: [...MODELS, { id: "x", provider: "Gemini" }, { provider: "Claude" }, "nope",
    { id: "y", name: "Y", provider: "Claude", efforts: ["ludicrous", "high"], defaultEffort: "ludicrous" }], error: null }, 2);
  assert.deepEqual(plain(state.models.map((m) => m.id)), [...MODELS.map((m) => m.id), "y"], "only Claude's and ChatGPT's, with ids");
  assert.deepEqual(plain(state.models[3].efforts), ["high"]);
  assert.equal(state.models[3].defaultEffort, null);
  assert.equal(M.modelName(state), "GPT-6.3 Astra");
  M.apply(state, { type: "model.changed", model: "anthropic/claude-opus-5-5", effort: "xhigh" }, 3);
  assert.equal(M.modelName(state), "Claude Opus 5.5");
  assert.equal(M.effortName(state.effort), "Extra High");
  M.apply(state, { type: "models", models: [], error: "Twin-Sparrow didn't answer" }, 4);
  assert.equal(state.modelsError, "Twin-Sparrow didn't answer");
});

test("the card's sections: Recent first, then Claude's and ChatGPT's; a search keeps what holds every word", () => {
  const M = model();
  const state = M.create();
  M.apply(state, { type: "models", models: MODELS, error: null }, 1);
  state.recentModels = ["openai-codex/gpt-6.1-terra", "gone/model"];
  assert.deepEqual(plain(M.modelSections(state).map((s) => [s.title, s.models.map((m) => m.name)])), [
    ["Recent", ["GPT-6.1 Terra"]],
    ["Claude", ["Claude Opus 5.5"]],
    ["ChatGPT", ["GPT-6.3 Astra", "GPT-6.1 Terra"]],
  ]);
  assert.deepEqual(plain(M.modelSections(state, "gpt astra").map((s) => [s.title, s.models.map((m) => m.name)])), [
    ["ChatGPT", ["GPT-6.3 Astra"]],
  ], "a search drops Recent and keeps what holds every word");
  assert.deepEqual(plain(M.modelSections(state, "nothing")), []);
});

test("switching model keeps the effort when the new one takes it, else its default", () => {
  const M = model();
  const state = M.create();
  state.effort = "xhigh";
  assert.equal(M.effortFor(state, MODELS[1]), "xhigh");
  state.effort = "off";
  assert.equal(M.effortFor(state, MODELS[1]), "medium", "Astra takes no off: its default");
  assert.equal(M.effortFor(state, MODELS[2]), null, "Terra takes none");
  assert.deepEqual(["off", "minimal", "low", "medium", "high", "xhigh", "max"].map(M.effortName),
    ["Off", "Minimal", "Low", "Medium", "High", "Extra High", "Max"]);
});

test("the composer's label opens the card; the handler asks the agent and keeps what is chosen", () => {
  const html = chatPage();
  assert.match(html, /<button type="button" class="agent" id="sumi-agent" data-part="sumi-agent" aria-haspopup="dialog" aria-expanded="false"/);
  assert.match(html, /<div class="model-card" id="sumi-model-card" data-part="sumi-model-card" role="dialog" aria-label="Choose a model" hidden><\/div>/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /if \(state\.models === null \|\| state\.modelsError\) \{\s+state\.modelsError = null;\s+post\("models"\);/, "asks once, and again after a failure");
  assert.match(ts, /post\("setModel", \{ model: model\.id, effort: chosen \}\);/);
  const css = read("sources/Browser/Chat/chat.css");
  const card = css.slice(css.indexOf("/* The model and effort: a button"), css.indexOf(".model-effort-stop:focus-visible"));
  assert.ok(card.length > 1000);
  assert.doesNotMatch(card, /--sb-waiting|#E0823A/i, "the ember is only for 'needs you'");
  assert.doesNotMatch(card, /border-radius/, "square");
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /case "models":\s+\/\/[^\n]*\n\s+startIfNeeded\(\)\s+iTermAgentHost\.shared\.send\(\["type": "models\.list", "session": chatID\]\)/);
  assert.match(handler, /case "setModel":\s+if let model = message\["model"\] as\? String, iTermChatStore\.isModelName\(model\) \{/);
  assert.match(handler, /guard effort\.map\(iTermChatStore\.efforts\.contains\) \?\? true else \{/);
  assert.match(handler, /record\.model = model\s+record\.effort = effort\s+iTermChatStore\.save\(record\)\s+iTermChatStore\.noteRecentModel\(model, agent: record\.agent\)/);
  assert.match(handler, /if let effort = record\.effort \{\s+command\["effort"\] = effort/, "a reopened chat keeps its effort");
  assert.match(handler, /"recentModels": iTermChatStore\.recentModels\(agent: record\.agent\),/);
});

test("a chat continuing a session in use elsewhere says it is a copy, until the first message", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  // The boot's last entry; Phase 0's timing added a completion after it.
  assert.match(handler, /"fork": record\.fork == true && record\.resume != nil\],\n\s+completion: afterBoot\)/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /if \(i\.fork === true\) \{\s+state\.notice = "This session was in use elsewhere, so the chat continues it as a copy\. The original stays as it is\.";/);
  assert.match(ts, /input\.value = "";\s+resize\(\);\s+state\.notice = null;/, "sending clears it");
});

test("found in the acceptance run: a file named relative to the chat's folder opens, and a restart leaves no stale mark", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /private func openFile\(_ named: String\) \{\s+(\/\/[^\n]*\n\s+)*guard let record, let path = iTermSumiPages\.filePath\(named, inFolder: record\.cwd\),\s+FileManager\.default\.fileExists\(atPath: path\) else \{/,
    "the receipt's planets.md, as Twin-Sparrow named it, resolves against the chat's folder");
  assert.match(handler, /path = path\.removingPercentEncoding \?\? path\s+openFile\(path\)\s+return/, "a link's path goes the same way");
  assert.doesNotMatch(handler, /guard path\.hasPrefix\("\/"\), path\.count <= 4096/, "no longer only absolute paths");
  assert.match(handler, /\} else \{\s+(\/\/[^\n]*\n\s+)+terminal\?\.clearSumiPageStatus\(forURLString: urlString\)\s+(\/\/[^\n]*\n\s+)*if record\.resume != nil \{\s+startIfNeeded\(\)/,
    "a chat whose agent isn't running clears what its tab said before");
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const clear = pseudo.slice(pseudo.indexOf("- (void)clearSumiPageStatusForURLString:"), pseudo.indexOf("- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestOpenDocumentAtPath:"));
  assert.ok(clear.length > 100);
  assert.match(clear, /\[session clearTabStatus\];/, "cleared as a session clears it, the Dock badge included");
  assert.match(read("sources/TerminalView/PseudoTerminal.h"), /- \(void\)clearSumiPageStatusForURLString:\(NSString \*\)urlString NS_SWIFT_NAME\(clearSumiPageStatus\(forURLString:\)\);/);
});

// ── Phase 7: where a new chat runs, Ask about this document, Connect your tools ──

test("7a: before the first message the place row chooses this folder or a new room, made when the message goes", () => {
  const html = chatPage();
  assert.match(html, /<button type="button" class="place" id="sumi-place" data-part="sumi-place" aria-haspopup="menu" aria-expanded="false" disabled><\/button>/);
  assert.match(html, /<div class="place-menu" id="sumi-place-menu" data-part="sumi-place-menu" role="menu" aria-label="Where this chat runs" hidden><\/div>/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /const choosable = placeOpen && state\.turns\.length === 0 && state\.status !== "missing";/, "only before the first message");
  assert.match(ts, /if \(!roomOption\) \{\s+post\("placeOptions"\);/, "what a room would be is asked, not assumed");
  assert.match(ts, /post\("place", \{ place: value \}\);/);
  assert.match(ts, /noticeEl\.textContent = state\.notice \?\? "";\s+drawPlace\(\);/, "every redraw redraws the row");
  assert.match(ts, /roomFailed\(failure: unknown\): void \{[\s\S]*?state\.turns = \[\];[\s\S]*?input\.value = words\.join/, "a room that fails takes back the turn and gives back the words");
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /private var isNew: Bool \{\s+return record\?\.title == nil\s+\}/);
  assert.match(handler, /if let value = message\["place"\] as\? String, value == "folder" \|\| value == "room", isNew, movingToRoom == nil \{/);
  assert.match(handler, /if place == "room", isNew, movingToRoom == nil \{\s+moveToRoom\(thenSend: text\)/);
  assert.match(handler, /let probe = factory\.probe\(folder: folder\)/, "probed off the main thread");
  assert.match(handler, /factory\.makeRoom\(folder: folder, projectTitle: projectTitle, title: title, template: template\)/);
  assert.match(handler, /iTermRoomTemplates\.defaults\.first\(where: \{ \$0\.name == "Blank" \}\)/, "no instruction before the chat's own words");
  assert.match(handler, /iTermRoomsStore\.shared\.add\(room\)\s+if var record \{\s+record\.cwd = room\.workPath\s+record\.resume = nil/);
  assert.match(handler, /iTermAgentHost\.shared\.send\(\["type": "session\.stop", "session": chatID\]\)/, "the agent leaves the old folder");
  assert.match(handler, /if event\["type"\] as\? String == "session\.ended", movingToRoom != nil \{[\s\S]*?sendMovedPrompt\(\)[\s\S]*?return\s+\}/,
    "and starts in the room once it has ended, then the message goes");
  assert.match(handler, /call\("roomFailed", argument: \["message": "The room couldn't be made: \\\(reason\)", "text": text\]\)/);
});

test("7b: Ask about this document puts the document in a chat's box, not sent", () => {
  assert.match(read("sources/Browser/Document/document.html"), /<button class="action" id="sumi-ask" type="button"[^>]*>Ask about this document<\/button>/);
  assert.match(read("sources/Browser/Document/document.ts"), /askButton\.addEventListener\("click", \(\) => post\("ask"\)\);/);
  assert.match(read("sources/Browser/Document/iTermBrowserDocumentPageHandler.swift"),
    /case "ask":[\s\S]{0,160}\(webView\.window\?\.windowController as\? PseudoTerminal\)\?\.askAboutDocument\(atPath: path\)/);
  const pseudo = read("sources/TerminalView/PseudoTerminal.m");
  const ask = pseudo.slice(pseudo.indexOf("- (void)askAboutDocumentAtPath:(NSString *)path {"), pseudo.indexOf("- (void)rootTerminalViewDidRequestToggleWorkspaceSidecar"));
  assert.match(ask, /\[iTermChatStore askAboutDocument:path openChatIDs:open projectPaths:projects\]/);
  assert.match(ask, /\[iTermChatStore createChatInDirectory:ask\[@"folder"\] agent:\[iTermNewTabKind agentForNewChat\]\]/);
  assert.match(ask, /\[iTermChatStore setDraft:ask\[@"draft"\] forChatID:chatID\];\s+\[self workspaceOpenThread:chatID\];/, "put first, then shown");
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /"draft": iTermChatStore\.takeDraft\(forChatID: chatID\) \?\? NSNull\(\),/, "a new chat takes it as it boots");
  assert.match(handler, /forName: iTermChatStore\.draftDidChangeNotification[\s\S]*?note\.userInfo\?\["chat"\] as\? String == self\.chatID/, "an open one as it is put");
  assert.match(read("sources/Browser/Chat/chat.ts"), /input\.value = input\.value\.trim\(\) \? `\$\{input\.value\.replace\(\/\\s\+\$\/, ""\)\} \$\{text\}` : text;/,
    "after what is already there, never over it");
});

test("7c: Connect your tools shows only while no MCP server can be used, and opens Plugins & MCP", () => {
  assert.match(chatPage(), /<button type="button" class="connect" id="sumi-connect" data-part="sumi-connect" hidden>Connect your tools<\/button>/);
  const ts = read("sources/Browser/Chat/chat.ts");
  assert.match(ts, /connectEl\.hidden = !\(connectTools && state\.turns\.length === 0 && state\.status !== "missing"\);/, "an empty chat only");
  assert.match(ts, /connectEl\.addEventListener\("click", \(\) => post\("connectTools"\)\);/);
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  assert.match(handler, /case "connectTools":\s+terminal\?\.showWorkspaceSettings\(atPage: "plugins"\)/);
  assert.match(handler, /"connectTools": iTermMcpSignIn\.shared\.showsConnectYourTools == true,/);
  assert.match(handler, /iTermMcpSignIn\.shared\.refreshIfStale\(directory: record\.cwd\)/, "asked at most once a minute");
  assert.match(handler, /forName: iTermMcpSignIn\.didChangeNotification[\s\S]*?self\?\.call\("connectTools", argument: iTermMcpSignIn\.shared\.showsConnectYourTools == true\)/,
    "it goes when a server is signed in");
  assert.match(read("sources/Aurelian/Settings/iTermMcpSignIn.swift"), /refreshing = false\s+statusKnown = true/);
  assert.match(read("sources/TerminalView/PseudoTerminal.m"), /- \(void\)showWorkspaceSettingsAtPage:\(NSString \*\)page \{\s+\[self workspaceShowRailForSettings\];[\s\S]*?\[_contentView showWorkspaceSettingsAtPage:page\];/);
  assert.match(read("sources/Browser/Chat/chat.css"), /\[data-theme="sumi"\] \.connect::after \{\s+content: " \\2192";\s+color: var\(--sb-signal\);/, "in Sumi, its way on in the one orange");
});

test("an empty chat starts its agent only when it needs one (Phase 0)", () => {
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  const ready = handler.slice(handler.indexOf("private func ready()"), handler.indexOf("private func observeLooks()"));
  assert.ok(ready.length > 0 && ready.length < 6000, "ready() alone");
  // Opening a chat with nothing behind it starts nothing.
  assert.equal((ready.match(/startIfNeeded\(\)/g) ?? []).length, 1);
  assert.match(ready, /if record\.resume != nil \{\s+startIfNeeded\(\)\s+\}/);
  // What needs an agent still starts one: a message, the model card, a restart.
  assert.match(handler, /startIfNeeded\(\)\s+iTermAgentHost\.shared\.send\(\["type": "prompt", "session": chatID, "text": text\]\)/);
  assert.match(handler, /case "models":\s+(\/\/[^\n]*\n\s+)*startIfNeeded\(\)/);
  assert.match(handler, /case "restart":\s+startIfNeeded\(\)/);
});

test("one page plan, stage 1: a chat mounts into a frame and speaks through a bridge", () => {
  const page = read("sources/Browser/Chat/chat.ts");
  const html = chatPage();
  // The view takes nothing from the document itself: the frame gives it.
  const view = page.slice(page.indexOf("function mountChat("), page.indexOf("interface SumiShellAPI"));
  for (const leak of ["document.body", "document.documentElement", "document.getElementById", "document.addEventListener", "window.scrollTo", "window.innerHeight", "messageHandlers", "SUMI_CHAT_BRIDGE"]) {
    assert.ok(!view.includes(leak), `mountChat still uses ${leak}`);
  }
  assert.match(view, /frame\.root\.querySelector\(`\[data-part="\$\{part\}"\]`\)/);
  // Every part it looks for is in the page.
  for (const [, part] of view.matchAll(/byId<\w+>\("([a-z-]+)"\)/g)) {
    assert.ok(html.includes(`data-part="${part}"`), `chat.html lacks ${part}`);
  }
  // Alone in its page, the document is the frame.
  assert.match(page, /chats\[SUMI_CHAT_BRIDGE\.chat\] = mountChat\(documentFrame\(\), webkitBridge\(\)\);/);
  assert.match(page, /function documentFrame\(\): ChatFrame \{\s+return \{\s+root: document\.body,\s+stateEl: document\.body,\s+lookEl: document\.documentElement,\s+events: document,/);
});

test("one page plan, stage 2: every message names its chat, and the host calls a chat by its id", () => {
  const page = read("sources/Browser/Chat/chat.ts");
  const html = chatPage();
  const handler = read("sources/Browser/Chat/iTermBrowserChatPageHandler.swift");
  // Out: the chat's id and secret come after the payload, so no payload can claim another chat.
  assert.match(page, /postMessage\(\{\s+\.\.\.extra,\s+chat: SUMI_CHAT_BRIDGE\.chat,\s+action,\s+sessionSecret: SUMI_CHAT_BRIDGE\.secret,\s+\}\)/);
  assert.match(html, /const SUMI_CHAT_BRIDGE = \{ handler: \{\{HANDLER\}\}, secret: \{\{SECRET\}\}, chat: \{\{CHAT\}\} \};/);
  assert.match(handler, /"CHAT": Self\.scriptLiteral\(chatID\),/);
  // In the host: the id is checked with the secret, before any action.
  const body = handler.slice(handler.indexOf("func handleMessage("));
  const idCheck = body.indexOf('message["chat"] as? String == chatID');
  assert.ok(idCheck > 0 && idCheck < body.indexOf("switch action"), "the chat's id is checked before any action");
  // Back: the host calls this chat, among any others in the page; no one-chat global is left.
  assert.match(handler, /window\.SumiChats\[\\\(Self\.scriptLiteral\(chatID\)\)\]; chat && chat\.\\\(function\)\(\\\(json\)\)/);
  assert.doesNotMatch(handler, /window\.SumiChat\./);
  assert.doesNotMatch(page, /\.SumiChat = /);
});


test("one page plan, stage 3.1: a window's chats page mounts chats and routes each message to its chat", () => {
  const router = read("sources/Browser/Chat/iTermBrowserChatsPageHandler.swift");
  const shellPage = read("sources/Browser/Chat/chats.html");
  const page = read("sources/Browser/Chat/chat.ts");
  // The shell says it is ready with the page's own secret; only then are chats mounted.
  assert.match(router, /if message\["action"\] as\? String == "shell\.ready" \{\s+guard message\["sessionSecret"\] as\? String == secret else \{/);
  // Every other message goes to the chat it names, whose handler checks that chat's id and secret.
  assert.match(router, /guard let chatID = message\["chat"\] as\? String, let handler = chats\[chatID\] else \{[^}]*\}\s+handler\.handleMessage\(message, webView: webView\)/);
  // A chat is mounted with its own secret, which only its bridge holds.
  assert.match(router, /shell\("mount", \[handler\.chatID, urlString, handler\.secret\]\)/);
  assert.match(read("sources/Browser/LocalPages/iTermBrowserLocalPageManager.swift"), /if let chatsHandler = context\.handler as\? iTermBrowserChatsPageHandler/);
  // The window's page shares the chat page's head, markup and scripts, and has its own bridge.
  for (const part of ["chat-head.html", "chat-libraries.html", "chat.js"]) {
    assert.ok(shellPage.includes(`{{INCLUDE:${part}}}`), part);
  }
  assert.match(shellPage, /<template id="sumi-chat-template">\s+\{\{INCLUDE:chat-markup\.html\}\}\s+<\/template>/);
  assert.match(shellPage, /const SUMI_SHELL_BRIDGE = \{ handler: \{\{HANDLER\}\}, secret: \{\{SECRET\}\} \};/);
  // In the page: a copy's ids are dropped, only the chat shown hears keys and clicks.
  const shell = page.slice(page.indexOf("function windowShell("), page.indexOf("const sumiChatTemplate"));
  assert.match(shell, /root\.querySelectorAll\("\[id\]"\)\.forEach\(\(element\) => element\.removeAttribute\("id"\)\)/);
  assert.match(shell, /document\.addEventListener\(type, \(event\) => \{\s+if \(shown === chat\) \{\s+listener\(event\);/);
  assert.match(shell, /handlers\?\.\[handler\]\?\.postMessage\(\{ \.\.\.extra, chat, action, sessionSecret: secret \}\)/);
  // The loader expands an include's includes, a few levels deep.
  assert.match(read("sources/Browser/LocalPages/iTermBrowserTemplateLoader.swift"), /for _ in 0\.\.<4 \{[^]*if matches\.isEmpty \{\s+break/);
});
