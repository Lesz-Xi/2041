// The agent host (plan 2026-12-15-chat-mode, Phase 2): recorded agent turns
// replay to the same events, the event model holds its shape, the host routes
// commands, and the Twin-Sparrow gate asks before commands and file changes.
// Imports the host's TypeScript directly (Node strips the types), so nothing
// needs installing; it never starts an agent.
// Run: node --test tests/aurelian_agent_host_test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const here = (path) => new URL(`../agent-host/${path}`, import.meta.url);
const read = (path) => readFileSync(here(path), "utf8");
const lines = (path) =>
  readFileSync(here(path), "utf8")
    .split("\n")
    .filter((l) => l.trim())
    .map((l) => JSON.parse(l));

const { ClaudeNormalizer } = await import(here("src/normalize/claude.ts"));
const { TwinSparrowNormalizer, isUnanswerableDialog, PERMISSION_TITLE } = await import(here("src/normalize/twin-sparrow.ts"));
const { CodexNormalizer, codexDecision, innerCommand, commandOf, isUnanswerableRequest } = await import(here("src/normalize/codex.ts"));
const { parseCommand, previewOutput, firstLine } = await import(here("src/events.ts"));
const { describeTool } = await import(here("src/tools.ts"));
const { Host } = await import(here("src/host.ts"));
const { agentEnvironment, isSessionMarker } = await import(here("src/sessions/environment.ts"));
const { JsonLineReader } = await import(here("src/jsonl.ts"));

function replay(normalizer, entries) {
  return entries.flatMap((entry) => normalizer.accept(entry));
}

const types = (events) => events.map((e) => e.type);
const only = (events, type) => events.filter((e) => e.type === type);

// ── Recorded turns replay exactly ─────────────────────────────────────────

for (const [name, make] of [
  ["claude", () => new ClaudeNormalizer("s1")],
  ["twin-sparrow-usage-limit", () => new TwinSparrowNormalizer("s1", "/tmp/sumi-scratch")],
  ["twin-sparrow-prompt-refused", () => new TwinSparrowNormalizer("s1", "/tmp/sumi-scratch")],
  ["codex", () => new CodexNormalizer("s1", "/tmp/sumi-scratch")],
]) {
  test(`the recorded ${name} turn replays to the events it gave live`, () => {
    assert.deepEqual(replay(make(), lines(`fixtures/${name}.jsonl`)), lines(`fixtures/${name}.events.jsonl`));
  });
}

test("Claude, live: text, thinking, a shell step and a permission, in one turn", () => {
  const events = lines("fixtures/claude.events.jsonl");
  assert.equal(events[0].type, "turn.started");
  const [started] = only(events, "session.started");
  assert.equal(started.agent, "claude");
  assert.equal(started.model, "claude-opus-5-5");
  assert.ok(only(events, "text.delta").map((e) => e.text).join("").includes("plan.md"));
  assert.ok(only(events, "thinking.delta").length > 0);
  assert.equal(only(events, "thinking.done").length, 1);
  const shell = only(events, "tool.started").filter((e) => e.kind === "shell");
  assert.deepEqual(shell.map((e) => e.target)[0], "ls");
  const [permission] = only(events, "permission.requested");
  assert.equal(permission.tool, "Write");
  assert.equal(permission.kind, "edit");
  assert.equal(permission.path, "/tmp/sumi-scratch/notes.txt");
  assert.equal(permission.canRemember, true, "Claude can remember a rule");
  const [finished] = only(events, "turn.finished");
  assert.equal(finished.ok, true);
  assert.deepEqual(finished.changed, ["/tmp/sumi-scratch/notes.txt"]);
  assert.equal(finished.ran[0], "ls");
  assert.ok(finished.usage.outputTokens > 0);
  assert.equal(types(events).at(-1), "session.ended");
});

test("Twin-Sparrow, live: the gate asks, the step runs, and a failed turn says why", () => {
  const events = lines("fixtures/twin-sparrow-usage-limit.events.jsonl");
  assert.deepEqual(types(events), [
    "session.started",
    "turn.started",
    "tool.started",
    "permission.requested",
    "tool.updated",
    "tool.finished",
    "turn.finished",
    "session.ended",
  ]);
  const [permission] = only(events, "permission.requested");
  assert.equal(permission.command, "ls");
  assert.equal(permission.canRemember, false, "Twin-Sparrow keeps no allow-list");
  const [finished] = only(events, "turn.finished");
  assert.equal(finished.ok, false);
  assert.match(finished.error, /usage limit/);
  assert.deepEqual(finished.ran, ["ls"], "the receipt still says what ran");
  const [error] = only(lines("fixtures/twin-sparrow-prompt-refused.events.jsonl"), "error");
  assert.match(error.message, /^prompt: No API key found/);
});

test("Twin-Sparrow text and thinking (constructed from its documented stream events)", () => {
  // Built from packages/ai/src/types.ts AssistantMessageEvent, not recorded:
  // the recording's model reached its usage limit before answering.
  const n = new TwinSparrowNormalizer("s1", "/w");
  const at = (t, line) => ({ kind: "rpc", at: t, line });
  const events = replay(n, [
    at(0, { type: "agent_start" }),
    at(10, { type: "message_update", assistantMessageEvent: { type: "thinking_start", contentIndex: 0 } }),
    at(20, { type: "message_update", assistantMessageEvent: { type: "thinking_delta", contentIndex: 0, delta: "Look first." } }),
    at(910, { type: "message_update", assistantMessageEvent: { type: "thinking_end", contentIndex: 0, content: "Look first." } }),
    at(920, { type: "message_update", assistantMessageEvent: { type: "text_delta", contentIndex: 1, delta: "plan.md is " } }),
    at(930, { type: "message_update", assistantMessageEvent: { type: "text_delta", contentIndex: 1, delta: "the list." } }),
    at(940, { type: "message_end", message: { role: "assistant", stopReason: "stop", usage: { input: 5, output: 7, cacheRead: 1, cacheWrite: 0, cost: { total: 0.01 } } } }),
    at(950, { type: "agent_end" }),
  ]);
  assert.deepEqual(types(events), ["turn.started", "thinking.delta", "thinking.done", "text.delta", "text.delta", "turn.finished"]);
  assert.equal(only(events, "thinking.done")[0].ms, 900);
  const [finished] = only(events, "turn.finished");
  assert.equal(finished.ok, true);
  assert.deepEqual(finished.usage, { inputTokens: 5, outputTokens: 7, cacheReadTokens: 1, cacheWriteTokens: 0, costUsd: 0.01 });
});

test("a Twin-Sparrow that exits mid-turn ends the turn, then the session", () => {
  const n = new TwinSparrowNormalizer("s1", "/w");
  const events = replay(n, [
    { kind: "rpc", at: 0, line: { type: "agent_start" } },
    { kind: "exit", at: 5, reason: "exit 1" },
  ]);
  assert.deepEqual(types(events), ["turn.started", "turn.finished", "session.ended"]);
  assert.equal(events[1].ok, false);
  assert.match(events[1].error, /exit 1/);
});

test("only another extension's dialog is answered as cancelled", () => {
  assert.equal(isUnanswerableDialog({ type: "extension_ui_request", id: "a", method: "select", title: "Pick", options: [] }), "a");
  assert.equal(isUnanswerableDialog({ type: "extension_ui_request", id: "b", method: "confirm", title: "Other", message: "?" }), "b");
  assert.equal(isUnanswerableDialog({ type: "extension_ui_request", id: "c", method: "confirm", title: PERMISSION_TITLE, message: "{}" }), null);
  assert.equal(isUnanswerableDialog({ type: "extension_ui_request", id: "d", method: "notify", message: "hi" }), null);
  assert.equal(isUnanswerableDialog({ type: "agent_start" }), null);
});

test("a second Claude prompt during a turn starts its own turn after the first", () => {
  const n = new ClaudeNormalizer("s1");
  const events = replay(n, [
    { kind: "prompt", text: "one", at: 0 },
    { kind: "prompt", text: "two", at: 1 },
    { kind: "sdk", at: 2, message: { type: "result", subtype: "success", is_error: false, stop_reason: "end_turn" } },
    { kind: "sdk", at: 3, message: { type: "result", subtype: "error_max_turns", is_error: true } },
  ]);
  assert.deepEqual(types(events), ["turn.started", "turn.finished", "turn.started", "turn.finished"]);
  assert.equal(events[3].ok, false);
  assert.match(events[3].error, /error_max_turns/);
});

// ── The event model ───────────────────────────────────────────────────────

test("commands from the app are held to their shape", () => {
  assert.deepEqual(parseCommand({ type: "session.start", session: "a", agent: "claude", cwd: "/w" }), {
    type: "session.start",
    session: "a",
    agent: "claude",
    cwd: "/w",
  });
  assert.equal(parseCommand({ type: "session.start", session: "a", agent: "claude", cwd: "relative" }), null);
  assert.equal(parseCommand({ type: "session.start", session: "a", agent: "gemini", cwd: "/w" }), null, "an agent Sumi doesn't drive");
  assert.equal(parseCommand({ type: "permission.answer", session: "a", id: "p", decision: "always" }), null);
  assert.deepEqual(parseCommand({ type: "permission.answer", session: "a", id: "p", decision: "deny", note: "not that" }), {
    type: "permission.answer",
    session: "a",
    id: "p",
    decision: "deny",
    note: "not that",
  });
  assert.equal(parseCommand({ type: "prompt", session: "a", text: "" }), null);
  assert.equal(parseCommand({ type: "prompt", text: "hi" }), null, "every command names its conversation");
  assert.equal(parseCommand("prompt"), null);
});

test("a tool's preview is 12 lines or 2,000 characters; its summary one line", () => {
  const long = Array.from({ length: 30 }, (_, i) => `line ${i}`).join("\n");
  const preview = previewOutput(long);
  assert.equal(preview.text.split("\n").length, 12);
  assert.equal(preview.truncated, true);
  assert.equal(preview.length, long.length);
  assert.equal(previewOutput("x".repeat(5000)).text.length, 2000);
  assert.equal(firstLine("\n\n  first  \nsecond"), "first");
});

test("tool calls read as plain lines, from either agent", () => {
  const cases = [
    ["bash", { command: "ls -la" }, "shell", "Ran", "ls -la"],
    ["Bash", { command: "make", description: "Build" }, "shell", "Ran", "make"],
    ["read", { path: "a.md" }, "read", "Read", "a.md"],
    ["Read", { file_path: "/w/a.md" }, "read", "Read", "/w/a.md"],
    ["Grep", { pattern: "TODO", path: "src" }, "search", "Searched for", "TODO in src"],
    ["write", { path: "n.txt", content: "secret" }, "edit", "Wrote", "n.txt"],
    ["Edit", { file_path: "/w/a.ts" }, "edit", "Edited", "/w/a.ts"],
    ["WebFetch", { url: "https://example.com/a?b" }, "web", "Fetched", "example.com"],
    ["WebSearch", { query: "sumi ink" }, "web", "Searched the web for", "sumi ink"],
    ["Task", { description: "check the licence" }, "agent", "Asked an agent to", "check the licence"],
    ["mcp__exa__web_search_exa", { query: "x" }, "mcp", "Used", "exa · web_search_exa"],
    ["TodoWrite", { todos: [] }, "other", "TodoWrite", null],
  ];
  for (const [name, input, kind, title, target] of cases) {
    const line = describeTool(name, input);
    assert.deepEqual([line.kind, line.title, line.target], [kind, title, target], name);
  }
  assert.equal(describeTool("write", { path: "n.txt" }).changes, "n.txt");
  assert.equal(describeTool("bash", { command: "ls" }).runs, "ls");
});

test("JSON lines arrive whole, however they are chunked; a bad line is set aside", () => {
  const values = [];
  const bad = [];
  const reader = new JsonLineReader((v) => values.push(v), (l) => bad.push(l));
  reader.push('{"a":1}\n{"b"');
  reader.push(':2}\nnot json\n\n{"c":3}');
  reader.end();
  assert.deepEqual(values, [{ a: 1 }, { b: 2 }, { c: 3 }]);
  assert.deepEqual(bad, ["not json"]);
});

// ── The host ──────────────────────────────────────────────────────────────

function fakeHost() {
  const events = [];
  const calls = [];
  const contexts = new Map();
  const host = new Host(
    (command, context) => {
      contexts.set(command.session, context);
      calls.push(["start", command.session, command.agent]);
      return {
        prompt: (text) => calls.push(["prompt", command.session, text]),
        abort: () => calls.push(["abort", command.session]),
        answer: (id, decision, note) => calls.push(["answer", command.session, id, decision, note]),
        output: (id) => (id === "t1" ? "full output" : null),
        history: () => calls.push(["history", command.session]),
        stop: () => calls.push(["stop", command.session]),
      };
    },
    (event) => events.push(event),
    () => {},
  );
  return { host, events, calls, contexts };
}

test("the host routes each command to its conversation", () => {
  const { host, events, calls } = fakeHost();
  host.handleLine(JSON.stringify({ type: "session.start", session: "a", agent: "twin-sparrow", cwd: "/w" }));
  host.handleLine(JSON.stringify({ type: "prompt", session: "a", text: "hello" }));
  host.handleLine(JSON.stringify({ type: "permission.answer", session: "a", id: "p1", decision: "once" }));
  host.handleLine(JSON.stringify({ type: "abort", session: "a" }));
  host.handleLine(JSON.stringify({ type: "tool.output", session: "a", id: "t1" }));
  host.handleLine(JSON.stringify({ type: "history", session: "a" }));
  host.handleLine(JSON.stringify({ type: "session.stop", session: "a" }));
  assert.deepEqual(calls, [
    ["start", "a", "twin-sparrow"],
    ["prompt", "a", "hello"],
    ["answer", "a", "p1", "once", undefined],
    ["abort", "a"],
    ["history", "a"],
    ["stop", "a"],
  ]);
  assert.deepEqual(events, [{ type: "tool.output", session: "a", id: "t1", text: "full output" }]);
});

test("the host says what went wrong, and never throws", () => {
  const { host, events } = fakeHost();
  host.handleLine("not json");
  host.handleLine(JSON.stringify({ type: "prompt", session: "nobody", text: "hi" }));
  host.handleLine(JSON.stringify({ type: "launch", session: "a" }));
  host.handleLine(JSON.stringify({ type: "session.start", session: "a", agent: "claude", cwd: "/w" }));
  host.handleLine(JSON.stringify({ type: "session.start", session: "a", agent: "claude", cwd: "/w" }));
  assert.deepEqual(
    events.map((e) => [e.type, e.session]),
    [
      ["error", null],
      ["error", "nobody"],
      ["error", null],
      ["error", "a"],
    ],
  );
  assert.match(events[3].message, /already running/);
});

test("an ended conversation is forgotten, so its id can start again", () => {
  const { host, events, calls, contexts } = fakeHost();
  host.handle({ type: "session.start", session: "a", agent: "claude", cwd: "/w" });
  contexts.get("a").emit({ type: "session.ended", session: "a", reason: "exit 0" });
  host.handle({ type: "prompt", session: "a", text: "still there?" });
  host.handle({ type: "session.start", session: "a", agent: "claude", cwd: "/w" });
  assert.equal(events[0].type, "session.ended");
  assert.equal(events[1].type, "error");
  assert.deepEqual(calls.filter((c) => c[0] === "start").length, 2);
});

// ── What the agents are given ─────────────────────────────────────────────

test("agents don't inherit the markers of the session that started the host", () => {
  const env = agentEnvironment({
    PATH: "/bin",
    HOME: "/Users/me",
    CLAUDECODE: "1",
    CLAUDE_CODE_SESSION_ID: "x",
    CLAUDE_CODE_MESSAGING_SOCKET: "/tmp/s",
    CLAUDE_CODE_MESSAGING_TOKEN: "t",
    CLAUDE_CODE_CHILD_SESSION: "1",
    CLAUDE_CODE_ENTRYPOINT: "sdk-ts",
    ANTHROPIC_MODEL: "claude-opus-5-5",
    AWS_REGION: "us-east-1",
  });
  assert.deepEqual(Object.keys(env).sort(), ["ANTHROPIC_MODEL", "AWS_REGION", "HOME", "PATH"]);
  assert.equal(isSessionMarker("CLAUDE_CODE_ENABLE_TASKS"), false, "settings stay");
});

test("the gate asks before commands and file changes, shows no contents, and fails closed", async () => {
  const { default: gate } = await import(here("twin-sparrow/sumi-permissions.ts"));
  const make = () => {
    const handlers = [];
    gate({ on: (event, handler) => handlers.push([event, handler]) });
    return handlers;
  };
  const handlers = make();
  assert.equal(handlers.length, 1);
  assert.equal(handlers[0][0], "tool_call");
  const handler = handlers[0][1];
  const asked = [];
  const ctx = (answer) => ({ ui: { confirm: async (title, message) => (asked.push([title, JSON.parse(message)]), answer) } });

  assert.equal(await handler({ toolName: "read", toolCallId: "r", input: { path: "a" } }, ctx(false)), undefined, "reading never asks");
  assert.equal(asked.length, 0);
  assert.equal(await handler({ toolName: "bash", toolCallId: "b", input: { command: "rm -rf x" } }, ctx(true)), undefined);
  assert.deepEqual(asked.at(-1), ["sumi.permission", { tool: "bash", toolCallId: "b", input: { command: "rm -rf x" } }]);
  const blocked = await handler({ toolName: "write", toolCallId: "w", input: { path: "n.txt", content: "SECRET" } }, ctx(false));
  assert.equal(blocked.block, true);
  assert.deepEqual(asked.at(-1)[1].input, { path: "n.txt" }, "the question carries the path, not the file");

  process.env.SUMI_PERMISSIONS = "auto";
  try {
    assert.equal(make().length, 0, "auto mode asks nothing");
  } finally {
    delete process.env.SUMI_PERMISSIONS;
  }
});

test("fixtures hold nothing private about the Mac they were recorded on", () => {
  const files = ["claude", "twin-sparrow-usage-limit", "twin-sparrow-prompt-refused", "codex"].flatMap((name) => [`${name}.jsonl`, `${name}.events.jsonl`]);
  for (const file of [...files, "twin-sparrow-history.json", "claude-history.json"]) {
    const text = readFileSync(here(`fixtures/${file}`), "utf8");
    assert.doesNotMatch(text, /\/Users\/(?!me\b)|\/private\/|\/var\/folders|sk-ant|Bearer |AWS_/, file);
  }
});

// ── History: a reopened chat draws what came before ───────────────────────

const historyFixture = JSON.parse(readFileSync(here("fixtures/twin-sparrow-history.json"), "utf8"));
const historyOf = (normalizer, response = historyFixture.response) =>
  normalizer.accept({ kind: "rpc", line: response, at: 0 });

test("Twin-Sparrow's messages become the turns that drew them", () => {
  const normalizer = new TwinSparrowNormalizer("s1", "/work/project");
  const [history, ...rest] = historyOf(normalizer);
  assert.equal(rest.length, 0, "one history event");
  assert.equal(history.type, "history");
  const events = history.entries.map((entry) => entry.event);
  assert.deepEqual(types(events), [
    // A successful turn: a thought, a read, its result, a redacted thought (not shown), the answer.
    "turn.started", "thinking.delta", "thinking.done", "tool.started", "tool.finished", "text.delta", "turn.finished",
    // A prompt the provider refused.
    "turn.started", "turn.finished",
    // A !command run in the TUI: a turn of its own, one step.
    "turn.started", "tool.started", "tool.finished", "turn.finished",
  ]);
  const [first, second, third] = only(events, "turn.started");
  assert.equal(first.request, "What does plan.md say?");
  assert.equal(second.request, "Which file in this folder is the to-do list? Then write notes.txt with what it says.");
  assert.equal(third.request, '!printf "one\\ntwo\\n"');
  assert.equal(only(events, "thinking.done")[0].ms, null, "history doesn't keep how long a thought took");
  const [read] = only(events, "tool.started");
  assert.deepEqual([read.kind, read.title, read.target], ["read", "Read", "/work/project/plan.md"]);
  const finished = only(events, "turn.finished");
  assert.deepEqual(finished.map((f) => f.ok), [true, false, true]);
  assert.match(finished[1].error, /usage limit/);
  assert.deepEqual(finished[2].ran, ['printf "one\\ntwo\\n"'], "the receipt says what ran");
  // Each event keeps when it happened, so a restored receipt says how long.
  const times = history.entries.map((entry) => entry.at);
  assert.ok(times.every((t, i) => i === 0 || t >= times[i - 1]), "in order");
  assert.equal(history.entries[0].at, historyFixture.response.data.messages[0].timestamp);
  // A turn closes at its own last message, not at the next turn's first.
  const closes = history.entries.filter((entry) => entry.event.type === "turn.finished").map((entry) => entry.at);
  const stamps = historyFixture.response.data.messages.map((m) => m.timestamp);
  assert.deepEqual(closes, [stamps[3], stamps[5], stamps[6]]);
  // A restored step can still be expanded: its full output is in the ledger.
  assert.equal(normalizer.output("call_read_1"), "- [ ] try the chat\n- [x] ship the mark\n");
});

test("a run still going stays open in history, for its live events", () => {
  const normalizer = new TwinSparrowNormalizer("s1", "/w");
  normalizer.accept({ kind: "rpc", line: { type: "agent_start" }, at: 1 });
  const messages = historyFixture.response.data.messages.slice(0, 3);
  const [history] = historyOf(normalizer, { ...historyFixture.response, data: { messages } });
  const events = history.entries.map((entry) => entry.event);
  assert.equal(types(events).at(-1), "tool.finished", "no turn.finished: the run hasn't ended");
  assert.equal(normalizer.turnInProgress, true);
});

test("history that can't be read says so; an empty one is empty", () => {
  const empty = historyOf(new TwinSparrowNormalizer("s1", "/w"), { ...historyFixture.response, data: { messages: [] } });
  assert.deepEqual(empty, [{ type: "history", session: "s1", entries: [] }]);
  const odd = historyOf(new TwinSparrowNormalizer("s1", "/w"), { ...historyFixture.response, data: { messages: [null, 7, { role: "custom" }] } });
  assert.deepEqual(odd[0].entries, []);
  const failed = historyOf(new TwinSparrowNormalizer("s1", "/w"), { type: "response", command: "get_messages", success: false, error: "no session" });
  assert.deepEqual(failed, [{ type: "error", session: "s1", message: "get_messages: no session" }]);
  assert.deepEqual(parseCommand({ type: "history", session: "a" }), { type: "history", session: "a" });
});

// Claude's history, as the SDK's getSessionMessages gives it: its own API
// messages, no times. Constructed to the SDK's SessionMessage type.
const claudeSession = [
  { type: "user", uuid: "u1", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "user", content: "List the files, then write notes.txt." } },
  {
    type: "assistant", uuid: "a1", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null,
    message: { role: "assistant", content: [
      { type: "thinking", thinking: "Look first." },
      { type: "tool_use", id: "toolu_1", name: "Bash", input: { command: "ls" } },
    ] },
  },
  { type: "user", uuid: "u2", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "user", content: [{ type: "tool_result", tool_use_id: "toolu_1", content: "plan.md\nREADME.md" }] } },
  { type: "assistant", uuid: "a2", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "assistant", content: [{ type: "tool_use", id: "toolu_2", name: "Write", input: { file_path: "/w/notes.txt", content: "hi" } }] } },
  // A sub-agent's message: not drawn, as live.
  { type: "assistant", uuid: "s1", session_id: "c1", parent_tool_use_id: "toolu_9", parent_agent_id: null, message: { role: "assistant", content: [{ type: "text", text: "sub-agent" }] } },
  { type: "user", uuid: "u3", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "user", content: [{ type: "tool_result", tool_use_id: "toolu_2", content: [{ type: "text", text: "File created" }], is_error: false }] } },
  { type: "assistant", uuid: "a3", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "assistant", content: [{ type: "text", text: "Done: notes.txt says hi." }] } },
  { type: "user", uuid: "u4", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "user", content: [{ type: "text", text: "Thanks" }] } },
  { type: "assistant", uuid: "a4", session_id: "c1", parent_tool_use_id: null, parent_agent_id: null, message: { role: "assistant", content: [{ type: "text", text: "You're welcome." }] } },
];

test("Claude's session becomes the turns that drew it, with no times", () => {
  const normalizer = new ClaudeNormalizer("s1");
  const entries = normalizer.replay(claudeSession);
  assert.ok(entries.every((entry) => entry.at === 0), "the SDK keeps no times");
  const events = entries.map((entry) => entry.event);
  assert.deepEqual(types(events), [
    "turn.started", "thinking.delta", "thinking.done", "tool.started", "tool.finished", "tool.started", "tool.finished", "text.delta", "turn.finished",
    "turn.started", "text.delta", "turn.finished",
  ]);
  assert.deepEqual(only(events, "turn.started").map((e) => e.request), ["List the files, then write notes.txt.", "Thanks"]);
  assert.ok(!events.some((e) => e.type === "text.delta" && e.text === "sub-agent"), "a sub-agent's words stay out");
  const [first] = only(events, "turn.finished");
  assert.deepEqual([first.changed, first.ran], [["/w/notes.txt"], ["ls"]], "the receipt");
  assert.equal(normalizer.output("toolu_1"), "plan.md\nREADME.md", "a restored step still expands");
  assert.deepEqual(new ClaudeNormalizer("s1").replay([]), []);
  assert.deepEqual(new ClaudeNormalizer("s1").replay([null, 3, { type: "system" }]), []);
});

test("a recorded Claude chat comes back as it happened", () => {
  // getSessionMessages for a live Sumi chat: the Phase 2 prompt, answered once.
  const recorded = JSON.parse(read("fixtures/claude-history.json")).messages;
  const normalizer = new ClaudeNormalizer("s1");
  const events = normalizer.replay(recorded).map((entry) => entry.event);
  assert.equal(only(events, "turn.started").length, 1, "one turn: tool results don't start turns");
  assert.equal(only(events, "turn.started")[0].request, "Which file is the to-do list? Then write notes.txt with what it says.");
  const steps = only(events, "tool.started").map((e) => [e.kind, e.title]);
  assert.deepEqual(steps, [["shell", "Ran"], ["read", "Read"], ["read", "Read"], ["edit", "Wrote"]]);
  assert.equal(only(events, "tool.finished").length, 4, "every step has its result");
  const [finished] = only(events, "turn.finished");
  assert.deepEqual(finished.changed, ["/tmp/sumi-scratch/notes.txt"]);
  assert.deepEqual(finished.ran, ["ls -la"]);
  assert.match(only(events, "text.delta").at(-1).text, /plan\.md/);
  assert.equal(only(events, "thinking.done")[0].ms, null);
});

test("Claude's history comes from its own code: Sumi never opens ~/.claude", () => {
  const session = read("src/sessions/claude.ts");
  assert.match(session, /getSessionMessages\(resume, \{ dir: this\.options\.cwd \}\)/);
  // Code, not comments: the comments say what is never read.
  const code = (text) => text.replace(/\/\*[^]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
  for (const file of ["src/sessions/claude.ts", "src/sessions/twin-sparrow.ts", "src/sessions/codex.ts", "src/main.ts", "src/host.ts"]) {
    assert.doesNotMatch(code(read(file)), /\.claude\/|auth\.json|credentials|readFile|node:fs/, `${file} reads no agent's files`);
  }
});

// ── Codex (Phase 4b): its app-server, as Sumi's events ────────────────────

test("Codex, live on gpt-6.1-terra: a listed folder, a refused command, and its history", () => {
  const events = lines("fixtures/codex.events.jsonl");
  const [started] = only(events, "session.started");
  assert.equal(started.agent, "codex");
  assert.equal(started.model, "gpt-6.1-terra", "recorded on an inexpensive model");
  assert.equal(started.resume, started.agentSession, "the thread id continues it");
  const asks = only(events, "permission.requested");
  assert.deepEqual(asks.map((a) => a.command), ["ls", "printf hello > notes.txt"], "the command as Codex parsed it, not its shell wrapper");
  assert.ok(asks.every((a) => a.canRemember === false), "Codex offered no 'for this session' here");
  const [listed] = only(events, "tool.started");
  assert.deepEqual([listed.kind, listed.title, listed.target], ["read", "Listed", "."]);
  const [finished] = only(events, "turn.finished");
  assert.equal(finished.ok, false, "refusing a command cancels Codex's turn");
  assert.deepEqual(finished.ran, [], "a refused command never ran");
  const [history] = only(events, "history");
  const restored = history.entries.map((entry) => entry.event);
  assert.equal(types(restored)[0], "turn.started");
  assert.match(restored[0].request, /run `ls` in this folder/);
  assert.ok(history.entries.every((entry) => entry.at > 1e12), "Codex keeps real times, in milliseconds");
});

test("a Codex approval is answered with a decision Codex offered", () => {
  const offered = ["accept", { acceptWithExecpolicyAmendment: { execpolicy_amendment: ["pwd"] } }, "cancel"];
  assert.equal(codexDecision(offered, "once"), "accept");
  assert.equal(codexDecision(offered, "project"), "accept", "no 'for this session': once, never Codex's global rules");
  assert.equal(codexDecision(offered, "deny"), "cancel", "no 'decline' offered: cancel");
  const full = ["accept", "acceptForSession", "decline", "cancel"];
  assert.equal(codexDecision(full, "project"), "acceptForSession");
  assert.equal(codexDecision(full, "deny"), "decline");
  assert.equal(codexDecision(null, "project"), "acceptForSession", "a file change takes the usual set");
  const normalizer = new CodexNormalizer("s1", "/w");
  normalizer.accept({ kind: "rpc", at: 1, line: { method: "turn/started", params: { turn: { id: "t1" } } } });
  const [ask] = normalizer.accept({ kind: "rpc", at: 2, line: { id: 7, method: "item/commandExecution/requestApproval", params: { itemId: "c1", command: "/bin/zsh -lc ls", availableDecisions: full } } });
  assert.equal(ask.id, "7");
  assert.equal(ask.canRemember, true);
  assert.deepEqual(normalizer.answer("7", "project"), { id: 7, result: { decision: "acceptForSession" } }, "the answer goes back with Codex's own id");
  assert.equal(normalizer.answer("7", "once"), null, "answered once");
});

test("a Codex file change asks about its files, and counts them only once made", () => {
  const normalizer = new CodexNormalizer("s1", "/w");
  const rpc = (line, at = 1) => normalizer.accept({ kind: "rpc", at, line });
  rpc({ method: "turn/started", params: { turn: { id: "t1" } } });
  const change = { type: "fileChange", id: "f1", status: "inProgress", changes: [{ path: "/w/a.md", kind: { type: "add" }, diff: "+hi" }, { path: "/w/b.md", kind: { type: "update", move_path: null }, diff: "-a\n+b" }] };
  const [step] = rpc({ method: "item/started", params: { item: change } });
  assert.deepEqual([step.kind, step.title, step.target], ["edit", "Wrote", "/w/a.md and 1 more"]);
  const [ask] = rpc({ id: 3, method: "item/fileChange/requestApproval", params: { itemId: "f1", reason: "notes" } });
  assert.deepEqual([ask.kind, ask.path, ask.reason, ask.canRemember], ["edit", "/w/a.md and 1 more", "notes", true]);
  rpc({ method: "item/completed", params: { item: { ...change, status: "completed" } } });
  rpc({ method: "item/agentMessage/delta", params: { itemId: "m1", delta: "Done." } });
  rpc({ method: "item/completed", params: { item: { type: "agentMessage", id: "m1", text: "Done." } } });
  rpc({ method: "item/started", params: { item: { type: "reasoning", id: "r1" } } });
  rpc({ method: "item/completed", params: { item: { type: "reasoning", id: "r1", summary: [], startedAtMs: 5, completedAtMs: 9 } } });
  const [finished] = rpc({ method: "turn/completed", params: { turn: { id: "t1", status: "completed", error: null } } });
  assert.deepEqual(finished.changed, ["/w/a.md", "/w/b.md"]);
  assert.equal(finished.ok, true);
});

test("words, thoughts and errors from Codex become the chat's", () => {
  const normalizer = new CodexNormalizer("s1", "/w");
  const rpc = (line, at = 1) => normalizer.accept({ kind: "rpc", at, line });
  assert.deepEqual(rpc({ method: "error", params: { error: { message: "Signed out." }, willRetry: false } }), [{ type: "error", session: "s1", message: "Signed out." }]);
  assert.deepEqual(rpc({ method: "error", params: { error: { message: "Busy" }, willRetry: true } }), [], "a retry isn't a failure yet");
  rpc({ method: "turn/started", params: { turn: { id: "t1" } } });
  assert.deepEqual(rpc({ method: "error", params: { error: { message: "x" }, willRetry: false } }), [], "in a turn, turn/completed says why");
  assert.deepEqual(types(rpc({ method: "item/reasoning/summaryTextDelta", params: { itemId: "r1", delta: "Look first." } }, 10)), ["thinking.delta"]);
  const [done] = rpc({ method: "item/completed", params: { item: { type: "reasoning", id: "r1", summary: ["Look first."], startedAtMs: 10, completedAtMs: 1210 } } });
  assert.deepEqual([done.type, done.ms], ["thinking.done", 1200]);
  // A message Codex never streamed comes whole.
  assert.deepEqual(rpc({ method: "item/completed", params: { item: { type: "agentMessage", id: "m9", text: "All at once." } } }).map((e) => e.text), ["All at once."]);
  const [failed] = rpc({ method: "turn/completed", params: { turn: { id: "t1", status: "failed", error: { message: "Rate limited." } } } });
  assert.deepEqual([failed.ok, failed.error], [false, "Rate limited."]);
});

test("Codex's shell wrapper comes off; requests Sumi can't answer are refused", () => {
  assert.equal(innerCommand("/bin/zsh -lc ls"), "ls");
  assert.equal(innerCommand('/bin/zsh -lc "ls -la"'), "ls -la");
  assert.equal(innerCommand("/bin/bash -lc 'cat a b'"), "cat a b");
  assert.equal(innerCommand("git status"), "git status");
  assert.equal(commandOf({ command: "/bin/zsh -lc x", commandActions: [{ type: "unknown", command: "a" }, { type: "unknown", command: "b" }] }), "a && b");
  assert.equal(isUnanswerableRequest({ id: 4, method: "item/tool/requestUserInput", params: {} }), 4);
  assert.equal(isUnanswerableRequest({ id: 5, method: "item/commandExecution/requestApproval", params: {} }), null);
  assert.equal(isUnanswerableRequest({ method: "turn/started", params: {} }), null, "a notification isn't a request");
  assert.deepEqual(parseCommand({ type: "session.start", session: "a", agent: "codex", cwd: "/w" }), { type: "session.start", session: "a", agent: "codex", cwd: "/w" });
  const session = read("src/sessions/codex.ts");
  assert.match(session, /approvalPolicy: "untrusted",\s+sandbox: "workspace-write"/, "asks before commands; writes only in the chat's folder");
  assert.match(session, /this\.early\.push\(text\)/, "a prompt written before Codex has its thread waits for it");
});

// ── The host process, end to end, with a stand-in Twin-Sparrow ────────────

test("the host process runs a turn: start, ask, answer, finish, stop", { timeout: 30_000 }, async () => {
  const { spawn } = await import("node:child_process");
  const { tmpdir } = await import("node:os");
  const fake = new URL("../agent-host/test-support/fake-twin-sparrow.mjs", import.meta.url).pathname;
  const host = spawn(process.execPath, [new URL("../agent-host/src/main.ts", import.meta.url).pathname], {
    env: { ...process.env, SUMI_TWIN_SPARROW: fake, CLAUDECODE: "1", CLAUDE_CODE_MESSAGING_TOKEN: "parent-token" },
    stdio: ["pipe", "pipe", "pipe"],
  });
  const events = [];
  let stderr = "";
  host.stdin.on("error", () => {}); // A host that already exited mustn't take the test with it.
  host.stderr.setEncoding("utf8");
  host.stderr.on("data", (chunk) => (stderr += chunk));
  const waiters = [];
  let buffer = "";
  host.stdout.setEncoding("utf8");
  host.stdout.on("data", (chunk) => {
    buffer += chunk;
    let newline;
    while ((newline = buffer.indexOf("\n")) !== -1) {
      const event = JSON.parse(buffer.slice(0, newline));
      buffer = buffer.slice(newline + 1);
      events.push(event);
      for (const waiter of [...waiters]) {
        if (waiter.type === event.type) {
          waiters.splice(waiters.indexOf(waiter), 1);
          waiter.resolve(event);
        }
      }
    }
  });
  const next = (type) =>
    new Promise((resolve, reject) => {
      const seen = events.find((e) => e.type === type && !e.taken);
      if (seen) {
        seen.taken = true;
        resolve(seen);
        return;
      }
      const timer = setTimeout(() => reject(new Error(`no ${type} within 10 s; got ${events.map((e) => e.type)}; ${stderr}`)), 10_000);
      waiters.push({ type, resolve: (e) => (clearTimeout(timer), (e.taken = true), resolve(e)) });
    });
  const send = (command) => host.stdin.write(`${JSON.stringify(command)}\n`);
  try {
    send({ type: "session.start", session: "c1", agent: "twin-sparrow", cwd: tmpdir() });
    const started = await next("session.started");
    assert.equal(started.model, "fake/model-1");
    send({ type: "prompt", session: "c1", text: "say hi" });
    const permission = await next("permission.requested");
    assert.equal(permission.command, "echo hi");
    send({ type: "permission.answer", session: "c1", id: permission.id, decision: "once" });
    const finished = await next("turn.finished");
    assert.equal(finished.ok, true);
    assert.deepEqual(finished.ran, ["echo hi"]);
    assert.equal(events.filter((e) => e.type === "text.delta").map((e) => e.text).join(""), "It said hi.");
    send({ type: "tool.output", session: "c1", id: "t1" });
    assert.equal((await next("tool.output")).text, "hi\n");
    send({ type: "session.stop", session: "c1" });
    await next("session.ended");
  } finally {
    // Close stdin and wait for the host, but never for ever: it may have
    // exited already, or be stuck.
    if (host.exitCode === null && host.signalCode === null) {
      const exited = new Promise((resolve) => host.once("exit", resolve));
      host.stdin.end();
      await Promise.race([exited, new Promise((resolve) => setTimeout(resolve, 5000))]);
      if (host.exitCode === null && host.signalCode === null) {
        host.kill("SIGKILL");
      }
    }
  }
  assert.match(stderr, /"argv":\["--mode","rpc","-e","[^"]*twin-sparrow\/sumi-permissions\.ts"\]/, "the gate is loaded");
  assert.match(stderr, /"CLAUDECODE":null,"token":null,"host":"1"/, "no parent-session markers reach the agent");
  assert.match(stderr, /"type":"extension_ui_response","id":"d2","cancelled":true/, "another extension's dialog is cancelled");
  assert.match(stderr, /"type":"extension_ui_response","id":"d1","confirmed":true/, "the answer reaches the gate");
});

// ── Threads started outside Sumi (Phase 5c) ──────────────────────────────

const { threadTitle, claudeThreadEntries, codexThreadEntries, twinSparrowThreadEntry, listTwinSparrowThreads } =
  await import(here("src/threads.ts"));

test("threads.list is a command: an agent, and how many", () => {
  assert.deepEqual(parseCommand({ type: "threads.list", session: "sumi.threads", agent: "codex", limit: 30 }),
    { type: "threads.list", session: "sumi.threads", agent: "codex", limit: 30 });
  assert.equal(parseCommand({ type: "threads.list", session: "sumi.threads", agent: "claude" }).limit, 50, "50 unless asked");
  for (const bad of [{ agent: "gemini" }, { agent: "codex", limit: 0 }, { agent: "codex", limit: 500 }, { agent: "codex", limit: 2.5 }, { agent: "codex", limit: "9" }]) {
    assert.equal(parseCommand({ type: "threads.list", session: "s", ...bad }), null, JSON.stringify(bad));
  }
});

test("the host answers threads.list on the asker's channel, and a failure says why", async () => {
  const events = [];
  const entries = [{ resume: "r", title: "t", cwd: "/p", updated: 1 }];
  const lister = async (agent, limit) => {
    if (agent === "codex") throw new Error("Codex isn't installed");
    return entries.slice(0, limit);
  };
  const host = new Host(() => { throw new Error("no sessions here"); }, (e) => events.push(e), () => {}, lister);
  host.handle({ type: "threads.list", session: "sumi.threads", agent: "claude", limit: 5 });
  host.handle({ type: "threads.list", session: "sumi.threads", agent: "codex", limit: 5 });
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual(events, [
    { type: "threads", session: "sumi.threads", agent: "claude", entries, error: null },
    { type: "threads", session: "sumi.threads", agent: "codex", entries: [], error: "Codex isn't installed" },
  ]);
  const bare = [];
  new Host(() => null, (e) => bare.push(e), () => {}).handle({ type: "threads.list", session: "s", agent: "claude" });
  assert.equal(bare[0].error, "This host lists no threads.");
});

test("a thread's title: its first line with words, on one line, kept short", () => {
  assert.equal(threadTitle("\n  Fix   the\tbuild \nand more"), "Fix the build");
  assert.equal(threadTitle("   "), "");
  assert.equal(threadTitle(7), "");
  assert.equal(threadTitle("x".repeat(300)).length, 200);
});

test("Claude's sessions, from its SDK's listSessions: its title, else its summary, newest first, each once", () => {
  const entries = claudeThreadEntries([
    { sessionId: "a", summary: "Summary A", firstPrompt: "prompt A", cwd: "/p/a", lastModified: 100 },
    { sessionId: "b", customTitle: "Named B", summary: "Summary B", cwd: "/p/b", lastModified: 300 },
    { sessionId: "c", firstPrompt: "Only a prompt", cwd: "/p/c", lastModified: 200 },
    { sessionId: "b", customTitle: "Named B", cwd: "/p/b", lastModified: 300 },
    { sessionId: "d", summary: "No folder", lastModified: 400 },
    { sessionId: "e", summary: "Relative", cwd: "p/e", lastModified: 500 },
    { sessionId: "f", summary: "Untimed", cwd: "/p/f" },
  ]);
  assert.deepEqual(entries.map((e) => [e.resume, e.title, e.cwd, e.updated]), [
    ["b", "Named B", "/p/b", 300],
    ["c", "Only a prompt", "/p/c", 200],
    ["a", "Summary A", "/p/a", 100],
  ]);
  assert.equal(claudeThreadEntries("not a list").length, 0);
  assert.equal(claudeThreadEntries([{ sessionId: "a", cwd: "/p", lastModified: 1 }])[0].title, "Untitled");
});

test("Codex's threads, from thread/list: its name, else its first message; no sub-agents; seconds become ms", () => {
  const entries = codexThreadEntries({ data: [
    { id: "t1", name: null, preview: "Which file is the plan?", cwd: "/p", updatedAt: 1_800_000_000, parentThreadId: null, ephemeral: false },
    { id: "t2", name: "Named", preview: "x", cwd: "/q", updatedAt: 1_800_000_100, parentThreadId: null, ephemeral: false },
    { id: "t3", preview: "a helper", cwd: "/p", updatedAt: 1_800_000_200, parentThreadId: "t1" },
    { id: "t4", preview: "fleeting", cwd: "/p", updatedAt: 1_800_000_300, ephemeral: true },
  ], nextCursor: null });
  assert.deepEqual(entries.map((e) => [e.resume, e.title, e.updated]), [
    ["t2", "Named", 1_800_000_100_000],
    ["t1", "Which file is the plan?", 1_800_000_000_000],
  ]);
  assert.deepEqual(codexThreadEntries({ error: "no" }), []);
});

test("Twin-Sparrow's sessions: read only as far as their opening lines, newest written first, its name over its first request", async () => {
  const { mkdtempSync, mkdirSync, writeFileSync, utimesSync, rmSync } = await import("node:fs");
  const { tmpdir } = await import("node:os");
  const root = mkdtempSync(`${tmpdir()}/sumi-tws-sessions-`);
  try {
    const line = (value) => `${JSON.stringify(value)}\n`;
    const header = (cwd) => line({ type: "session", version: 3, id: "h", timestamp: "2026-12-15T10:00:00.000Z", cwd });
    const user = (content) => line({ type: "message", id: "m", message: { role: "user", content } });
    mkdirSync(`${root}/--p-one--`);
    mkdirSync(`${root}/--p-two--`);
    const one = `${root}/--p-one--/2026-12-15T10-00-00-000Z_a.jsonl`;
    const two = `${root}/--p-two--/2026-12-15T11-00-00-000Z_b.jsonl`;
    const named = `${root}/--p-two--/2026-12-15T12-00-00-000Z_c.jsonl`;
    writeFileSync(one, header("/p/one") + line({ type: "model_change", id: "x" }) + user("Markdown in the main view\nmore"));
    writeFileSync(two, header("/p/two") + user([{ type: "text", text: "Sign in to" }, { type: "image", data: "…" }, { type: "text", text: "MCP servers" }]));
    writeFileSync(named, header("/p/two") + user("first words") + line({ type: "session_info", id: "i", name: "Rooms under their project" }));
    writeFileSync(`${root}/--p-two--/notes.txt`, "not a session");
    writeFileSync(`${root}/--p-two--/empty.jsonl`, "");
    writeFileSync(`${root}/--p-two--/stray.jsonl`, line({ type: "message", id: "m" }));
    utimesSync(one, 1000, 1000);
    utimesSync(two, 3000, 3000);
    utimesSync(named, 2000, 2000);
    const entries = await listTwinSparrowThreads(50, root);
    assert.deepEqual(entries.map((e) => [e.resume, e.title, e.cwd, e.updated]), [
      [two, "Sign in to MCP servers", "/p/two", 3_000_000],
      [named, "Rooms under their project", "/p/two", 2_000_000],
      [one, "Markdown in the main view", "/p/one", 1_000_000],
    ]);
    assert.deepEqual((await listTwinSparrowThreads(1, root)).map((e) => e.resume), [two], "the newest, up to the limit");
    assert.deepEqual(await listTwinSparrowThreads(5, `${root}/missing`), [], "no folder, no threads");
    // A head cut mid-line: the whole lines before the cut still count.
    const cut = header("/p/x") + user("kept") + '{"type":"message","message":{"role":"user","content":"lo';
    assert.equal(twinSparrowThreadEntry("/s.jsonl", cut, 5).title, "kept");
    assert.equal(twinSparrowThreadEntry("/s.jsonl", line({ type: "message" }), 5), null, "a file that isn't a session");
    assert.equal(twinSparrowThreadEntry("/s.jsonl", header("/p/x") + line({ type: "model_change", id: "x" }), 5), null,
      "an empty session (no name, no request) isn't a thread");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("threads come from each agent's own code, except Twin-Sparrow's opening lines; no sign-in is read", () => {
  const threads = read("src/threads.ts");
  const code = threads.replace(/\/\*[^]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
  assert.match(code, /sdk\.listSessions\(\{ limit \}\)/);
  assert.match(code, /method: "thread\/list", params: \{ limit, sortKey: "updated_at", sortDirection: "desc" \}/);
  assert.match(code, /join\(homedir\(\), "\.twin-sparrow", "agent", "sessions"\)/);
  assert.match(code, /const HEAD_BYTES = 64 \* 1024;/, "only the opening lines");
  assert.doesNotMatch(code, /\.claude|\.codex|auth\.json|credentials|readFile\(/, "never Claude's or Codex's store, nor a sign-in, nor a whole file");
});

// ── The model card (Chief, 2026-12-16) ───────────────────────────────────

const { claudeModelChoices, codexModelChoices, twinSparrowModelChoices, isModelId, EFFORTS, modelVersion } = await import(here("src/models.ts"));

test("a model's version, for Twin-Sparrow's newest-first order", () => {
  assert.deepEqual(["anthropic/claude-opus-5-5", "openai-codex/gpt-6.3-astra", "anthropic/claude-3-haiku-20240307", "anthropic/claude-3-5-sonnet-20241022",
    "openai-codex/gpt-5.1-codex-max", "anthropic/claude-fable-5", "x/no-version"].map(modelVersion), [5.05, 6.03, 3, 3.05, 5.01, 5, 0]);
});

test("models.list and model.set are commands; a model is an id and an effort a known one", () => {
  assert.deepEqual(parseCommand({ type: "models.list", session: "c" }), { type: "models.list", session: "c" });
  assert.deepEqual(parseCommand({ type: "model.set", session: "c", model: "gpt-6.1-terra", effort: "low" }),
    { type: "model.set", session: "c", model: "gpt-6.1-terra", effort: "low" });
  assert.equal(parseCommand({ type: "model.set", session: "c", model: "openai-codex/gpt-6.3-astra" }).effort, null);
  for (const bad of [{ model: "--yolo" }, { model: "a b" }, { model: "" }, { model: "x", effort: "extreme" }, { model: "x", effort: 3 }]) {
    assert.equal(parseCommand({ type: "model.set", session: "c", ...bad }), null, JSON.stringify(bad));
  }
  assert.equal(parseCommand({ type: "session.start", session: "c", agent: "codex", cwd: "/p", effort: "xhigh" }).effort, "xhigh");
  assert.equal(parseCommand({ type: "session.start", session: "c", agent: "codex", cwd: "/p", effort: "ludicrous" }), null);
  assert.deepEqual(EFFORTS, ["off", "minimal", "low", "medium", "high", "xhigh", "max"]);
  assert.ok(isModelId("claude-code/claude-opus-5-5") && isModelId("anthropic.claude-opus-4-7@v1:0") && !isModelId("-x"));
});

test("Claude's models, from its own supportedModels(): name, the efforts it takes, lowest first", () => {
  const choices = claudeModelChoices([
    { value: "claude-opus-5-5", displayName: "Opus 5.5", description: "Most capable", supportedEffortLevels: ["max", "low", "high", "medium", "xhigh"] },
    { value: "claude-haiku-5-5", displayName: "Haiku 5.5", description: "Fast" },
    { value: "--bad", displayName: "Bad" },
  ]);
  assert.deepEqual(choices.map((c) => [c.id, c.name, c.provider, c.efforts.join(",")]), [
    ["claude-opus-5-5", "Opus 5.5", "Claude", "low,medium,high,xhigh,max"],
    ["claude-haiku-5-5", "Haiku 5.5", "Claude", ""],
  ]);
});

test("Codex's models, from model/list: ChatGPT's, not the hidden ones, with their efforts and default", () => {
  const choices = codexModelChoices({ data: [
    { id: "a", model: "gpt-6.3-astra", displayName: "GPT-6.3 Astra", description: "Most capable", hidden: false,
      supportedReasoningEfforts: [{ reasoningEffort: "low" }, { reasoningEffort: "medium" }, { reasoningEffort: "high" }, { reasoningEffort: "xhigh" }],
      defaultReasoningEffort: "medium" },
    { id: "t", model: "gpt-6.1-terra", displayName: "GPT-6.1 Terra", hidden: false, supportedReasoningEfforts: [], defaultReasoningEffort: "none" },
    { id: "h", model: "gpt-internal", displayName: "Hidden", hidden: true },
  ] });
  assert.deepEqual(choices.map((c) => [c.id, c.provider, c.efforts.join(","), c.defaultEffort]), [
    ["gpt-6.3-astra", "ChatGPT", "low,medium,high,xhigh", "medium"],
    ["gpt-6.1-terra", "ChatGPT", "", null],
  ]);
  assert.deepEqual(codexModelChoices({ error: "x" }), []);
});

test("Twin-Sparrow's models, kept to Chief's subscriptions: Claude (anthropic, claude-code) and ChatGPT (openai-codex)", () => {
  const choices = twinSparrowModelChoices([
    { provider: "openai-codex", id: "gpt-6.3-astra", name: "GPT-6.3 Astra", reasoning: true },
    { provider: "anthropic", id: "claude-opus-5-5", name: "Claude Opus 5.5", reasoning: true },
    { provider: "claude-code", id: "claude-opus-5-5", name: "Opus 5.5 (Claude Code)", reasoning: true },
    { provider: "anthropic", id: "claude-3-haiku-20240307", name: "Claude Haiku 3", reasoning: false },
    { provider: "openrouter", id: "anthropic/claude-opus-4.5", name: "via OpenRouter", reasoning: true },
    { provider: "google", id: "gemini-3.1-pro", reasoning: true },
  ]);
  assert.deepEqual(choices.map((c) => [c.id, c.provider, c.efforts.length]), [
    ["openai-codex/gpt-6.3-astra", "ChatGPT", 6],
    ["anthropic/claude-opus-5-5", "Claude", 6],
    ["claude-code/claude-opus-5-5", "Claude", 6],
    ["anthropic/claude-3-haiku-20240307", "Claude", 0],
  ], "newest version first (Twin-Sparrow lists them by id, oldest first)");
  assert.deepEqual(choices[0].efforts, ["off", "minimal", "low", "medium", "high", "xhigh"]);
});

test("each agent changes model the way it can: Claude live, Codex on its next turn, Twin-Sparrow by RPC", () => {
  const claude = read("src/sessions/claude.ts");
  assert.match(claude, /this\.conversation\.supportedModels\(\)\.then\(/);
  assert.match(claude, /await this\.conversation\.setModel\(model\);\s+if \(isClaudeEffort\(effort\)\) \{\s+await this\.conversation\.applyFlagSettings\(\{ effortLevel: effort \}\);/);
  assert.match(claude, /\.\.\.\(isClaudeEffort\(options\.effort\) \? \{ effort: options\.effort \} : \{\}\)/, "an effort Claude doesn't take isn't passed");
  const codex = read("src/sessions/codex.ts");
  assert.match(codex, /this\.call\("model\/list", \{\}\);/);
  assert.match(codex, /\.\.\.\(this\.model \? \{ model: this\.model \} : \{\}\),\s+\.\.\.\(this\.effort \? \{ effort: this\.effort \} : \{\}\),/, "turn/start carries them");
  assert.match(codex, /if \(answers === "model\/list"\) \{/);
  const tws = read("src/sessions/twin-sparrow.ts");
  assert.match(tws, /this\.send\(\{ type: "set_model", provider: model\.slice\(0, slash\), modelId: model\.slice\(slash \+ 1\) \}\);/);
  assert.match(tws, /this\.send\(\{ type: "set_thinking_level", level: effort \}\);/);
  assert.match(tws, /args\.push\("--thinking", options\.effort\);/, "a reopened chat keeps its effort");
  assert.match(read("src/normalize/twin-sparrow.ts"), /if \(line\.command === "get_available_models"\) \{\s+return \[\{ type: "models", session: this\.session, models: twinSparrowModelChoices\(obj\(line\.data\)\?\.models\), error: null \}\];/);
});

test("the host passes models.list and model.set to the conversation", () => {
  const calls = [];
  const fake = { prompt() {}, abort() {}, answer() {}, output() { return null; }, history() {}, stop() {},
    models() { calls.push(["models"]); }, setModel(model, effort) { calls.push(["setModel", model, effort]); } };
  const host = new Host(() => fake, () => {}, () => {});
  host.handle({ type: "session.start", session: "c", agent: "codex", cwd: "/p" });
  host.handle({ type: "models.list", session: "c" });
  host.handle({ type: "model.set", session: "c", model: "gpt-6.1-terra", effort: "high" });
  assert.deepEqual(calls, [["models"], ["setModel", "gpt-6.1-terra", "high"]]);
});

// ── The in-use guard: a session in use elsewhere continues as a copy ──────

test("session.start forks only a session it resumes, and never Twin-Sparrow's", () => {
  assert.deepEqual(parseCommand({ type: "session.start", session: "c", agent: "claude", cwd: "/p", resume: "abc", fork: true }),
    { type: "session.start", session: "c", agent: "claude", cwd: "/p", resume: "abc", fork: true });
  assert.equal(parseCommand({ type: "session.start", session: "c", agent: "codex", cwd: "/p", resume: "t1", fork: false }).fork, undefined);
  for (const bad of [
    { agent: "claude", fork: true },
    { agent: "codex", resume: "t1", fork: "yes" },
    { agent: "twin-sparrow", resume: "/s/a.jsonl", fork: true },
  ]) {
    assert.equal(parseCommand({ type: "session.start", session: "c", cwd: "/p", ...bad }), null, JSON.stringify(bad));
  }
  const claude = read("src/sessions/claude.ts");
  assert.match(claude, /\.\.\.\(options\.resume && options\.fork \? \{ forkSession: true \} : \{\}\)/, "Claude forks with its SDK's forkSession");
  assert.match(read("src/main.ts"), /return new TwinSparrowSession\(options, context\);/, "Twin-Sparrow is never given fork");
});

test("a forked Codex thread: read from the original, forked at the first prompt, continued in the fork", { timeout: 20_000 }, async () => {
  const { tmpdir } = await import("node:os");
  const { CodexSession } = await import(here("src/sessions/codex.ts"));
  const events = [];
  let log = "";
  const waiting = [];
  const context = {
    emit(event) {
      events.push(event);
      for (const waiter of waiting.splice(0)) waiter();
    },
    log(message) {
      log += `${message}\n`;
      for (const waiter of waiting.splice(0)) waiter();
    },
  };
  const until = async (ready, what) => {
    const deadline = Date.now() + 8000;
    while (!ready()) {
      if (Date.now() > deadline) throw new Error(`no ${what}; got ${types(events)}; ${log}`);
      await new Promise((resolve) => {
        waiting.push(resolve);
        setTimeout(resolve, 100);
      });
    }
  };
  const requests = () => [...log.matchAll(/fake (\{.*\})/g)].map((match) => JSON.parse(match[1]));
  const session = new CodexSession(
    { session: "c", cwd: tmpdir(), resume: "thread-original", fork: true, command: here("test-support/fake-codex.mjs").pathname },
    context,
  );
  try {
    session.history();
    // The stand-in logs on stderr and answers on stdout, which aren't ordered:
    // wait for both, or the answer can come before the log says it was asked.
    await until(() => events.some((e) => e.type === "history") && requests().some((r) => r.method === "thread/read"), "history");
    assert.deepEqual(requests().map((r) => r.method), ["initialize", "thread/read"], "opened only to read: no resume, no fork");
    assert.equal(requests()[1].params.threadId, "thread-original");
    session.prompt("go on");
    await until(() => requests().some((r) => r.method === "turn/start"), "turn/start");
    const fork = requests().find((r) => r.method === "thread/fork");
    assert.equal(fork.params.threadId, "thread-original");
    assert.equal(fork.params.approvalPolicy, "untrusted");
    assert.equal(fork.params.sandbox, "workspace-write");
    assert.equal(requests().find((r) => r.method === "turn/start").params.threadId, "thread-fork", "the prompt goes to the copy");
    assert.ok(!requests().some((r) => r.method === "thread/resume"), "the original is never resumed");
    const started = events.find((e) => e.type === "session.started");
    assert.equal(started.resume, "thread-fork", "the chat continues the copy from now on");
  } finally {
    session.stop();
  }
});
