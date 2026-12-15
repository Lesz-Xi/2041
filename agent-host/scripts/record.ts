/**
 * Records one live turn per agent as a test fixture
 * (docs/plans/2026-12-15-chat-mode.md, Phases 2 and 4b):
 * SUMI_LIVE=1 node scripts/record.ts [twin-sparrow] [claude] [codex]
 *
 * Codex's recording also asks for the thread's history after the turn, so
 * one fixture covers a live turn and a reopened chat.
 *
 * SUMI_RECORD_MODEL picks a model (Twin-Sparrow's "provider/id" or Claude's
 * alias), and SUMI_RECORD_NAME the fixture's name (default: the agent's).
 *
 * Runs in a fresh scratch folder, isolated from Chief's setup: Twin-Sparrow
 * with no extensions but the gate and no saved session, Claude with no
 * settings, hooks or saved session. The only permissions it grants are `ls`
 * or `pwd`, and writing inside the scratch folder; anything else is refused. It uses each agent's default model, so it
 * spends a turn of Chief's usage: it never runs in CI.
 *
 * A fixture keeps only the fields the normalizers read, with the scratch
 * folder and home folder replaced, so nothing else about this Mac is written.
 */

import { mkdtempSync, writeFileSync, realpathSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import type { HostEvent } from "../src/events.ts";
import { ClaudeNormalizer, type ClaudeEntry } from "../src/normalize/claude.ts";
import { TwinSparrowNormalizer, type TwinSparrowEntry } from "../src/normalize/twin-sparrow.ts";
import { ClaudeSession } from "../src/sessions/claude.ts";
import { CodexNormalizer, type CodexEntry } from "../src/normalize/codex.ts";
import { CodexSession } from "../src/sessions/codex.ts";
import { TwinSparrowSession } from "../src/sessions/twin-sparrow.ts";
import type { AgentSession } from "../src/sessions/types.ts";

const PROMPT =
  "Use the shell to run `ls` in this folder. Then create a file named notes.txt containing the single word hello. " +
  "Finally, tell me in one short sentence which file looks like a to-do list, and why.";
const ALLOWED = /^\s*(ls|pwd)(\s+-[A-Za-z]+)*\s*$/;

/** A path this recording may write: inside the scratch folder, nowhere else. */
function insideScratch(path: string | null, scratch: string): boolean {
  if (!path || path.split("/").includes("..")) {
    return false;
  }
  return !path.startsWith("/") || path.startsWith(`${scratch}/`);
}
const TIMEOUT_MS = 240_000;
const SCRATCH = "/tmp/sumi-scratch";
const HOME = "/Users/me";
const FIXTURES = fileURLToPath(new URL("../fixtures/", import.meta.url));

type Obj = { [key: string]: unknown };

function obj(value: unknown): Obj | null {
  return value && typeof value === "object" && !Array.isArray(value) ? (value as Obj) : null;
}

function clip(value: unknown, max = 4000): unknown {
  if (typeof value === "string") {
    return value.length > max ? `${value.slice(0, max)}…` : value;
  }
  if (Array.isArray(value)) {
    return value.map((v) => clip(v, max));
  }
  const o = obj(value);
  if (!o) {
    return value;
  }
  return Object.fromEntries(Object.entries(o).filter(([k]) => k !== "data" || o.type !== "image").map(([k, v]) => [k, clip(v, max)]));
}

function pick(o: Obj | null, keys: string[]): Obj {
  const out: Obj = {};
  for (const key of keys) {
    if (o && o[key] !== undefined) {
      out[key] = o[key];
    }
  }
  return out;
}

/** Twin-Sparrow lines, cut to what the normalizer reads; null drops the line. */
function trimTwinSparrow(line: unknown): unknown {
  const l = obj(line);
  if (!l) {
    return null;
  }
  switch (l.type) {
    case "response": {
      const base = pick(l, ["type", "command", "success", "error"]);
      if (l.command === "get_state" && l.success) {
        const data = obj(l.data);
        base.data = { sessionId: data?.sessionId, sessionFile: data?.sessionFile, model: pick(obj(data?.model), ["provider", "id"]) };
      }
      return base;
    }
    case "agent_start":
    case "turn_start":
      return { type: l.type };
    case "agent_end":
      return pick(l, ["type", "stopReason"]);
    case "message_update": {
      const event = obj(l.assistantMessageEvent);
      return { type: l.type, assistantMessageEvent: pick(event, ["type", "contentIndex", "delta"]) };
    }
    case "message_end": {
      const message = obj(l.message);
      return message?.role === "assistant"
        ? { type: l.type, message: pick(message, ["role", "usage", "stopReason", "errorMessage"]) }
        : { type: l.type, message: { role: message?.role } };
    }
    case "tool_execution_start":
      return pick(l, ["type", "toolCallId", "toolName", "args"]);
    case "tool_execution_update":
      return { ...pick(l, ["type", "toolCallId", "toolName"]), partialResult: clip(l.partialResult) };
    case "tool_execution_end":
      return { ...pick(l, ["type", "toolCallId", "toolName", "isError"]), result: clip(pick(obj(l.result), ["content"])) };
    case "extension_ui_request":
      return l.title === "sumi.permission" ? pick(l, ["type", "id", "method", "title", "message"]) : null;
    default:
      return null;
  }
}

/** Claude SDK messages, cut to what the normalizer reads; null drops the message. */
function trimClaude(message: Obj): Obj | null {
  switch (message.type) {
    case "system":
      if (message.subtype === "init") {
        return pick(message, ["type", "subtype", "session_id", "model", "cwd", "permissionMode"]);
      }
      if (message.subtype === "task_started") {
        return pick(message, ["type", "subtype", "task_id", "tool_use_id", "description"]);
      }
      return null;
    case "stream_event": {
      const event = obj(message.event);
      const delta = obj(event?.delta);
      if (event?.type === "content_block_delta" && delta?.type !== "text_delta" && delta?.type !== "thinking_delta") {
        return null;
      }
      return {
        type: message.type,
        parent_tool_use_id: message.parent_tool_use_id ?? null,
        event: {
          ...pick(event, ["type", "index"]),
          ...(event?.content_block ? { content_block: pick(obj(event.content_block), ["type"]) } : {}),
          ...(delta ? { delta: pick(delta, ["type", "text", "thinking"]) } : {}),
        },
      };
    }
    case "assistant": {
      const content = (obj(message.message)?.content as unknown[] | undefined) ?? [];
      const kept = content.map(obj).filter((b) => b?.type === "tool_use").map((b) => pick(b, ["type", "id", "name", "input"]));
      return kept.length ? { type: message.type, parent_tool_use_id: message.parent_tool_use_id ?? null, message: { content: kept } } : null;
    }
    case "user": {
      const content = obj(message.message)?.content;
      if (!Array.isArray(content)) {
        return null;
      }
      const kept = content.map(obj).filter((b) => b?.type === "tool_result").map((b) => clip(pick(b, ["type", "tool_use_id", "content", "is_error"])));
      return kept.length ? { type: message.type, parent_tool_use_id: message.parent_tool_use_id ?? null, message: { content: kept } } : null;
    }
    case "result":
      return {
        ...pick(message, ["type", "subtype", "is_error", "stop_reason", "total_cost_usd", "duration_ms"]),
        result: clip(message.result, 500),
        usage: pick(obj(message.usage), ["input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]),
      };
    default:
      return null;
  }
}

/** Codex items, cut to what the normalizer reads. */
function trimCodexItem(item: Obj | null): Obj | null {
  if (!item) {
    return null;
  }
  const kept = pick(item, ["type", "id", "status", "command", "commandActions", "exitCode", "text", "summary", "startedAtMs", "completedAtMs", "server", "tool", "arguments", "error", "query", "content"]);
  if (item.aggregatedOutput !== undefined) {
    kept.aggregatedOutput = clip(item.aggregatedOutput);
  }
  if (Array.isArray(item.changes)) {
    kept.changes = item.changes.map((c) => clip(pick(obj(c), ["path", "kind", "diff"])));
  }
  if (item.result !== undefined) {
    kept.result = clip(item.result);
  }
  return kept;
}

/** Codex lines, cut to what the normalizer reads; null drops the line. */
function trimCodex(line: unknown): unknown {
  const l = obj(line);
  if (!l) {
    return null;
  }
  const params = obj(l.params);
  if (l.method === undefined) {
    if (l.error) {
      return pick(l, ["id", "answers", "error"]);
    }
    const result = obj(l.result);
    if (l.answers === "thread/start" || l.answers === "thread/resume") {
      return { ...pick(l, ["id", "answers"]), result: { model: result?.model, thread: pick(obj(result?.thread), ["id"]) } };
    }
    if (l.answers === "thread/read") {
      const turns = Array.isArray(obj(result?.thread)?.turns) ? (obj(result?.thread)?.turns as unknown[]) : [];
      const kept = turns.map((t) => {
        const turn = obj(t);
        return { ...pick(turn, ["id", "status", "error", "startedAt", "completedAt", "durationMs"]), items: ((turn?.items as unknown[]) ?? []).map((i) => trimCodexItem(obj(i))) };
      });
      return { ...pick(l, ["id", "answers"]), result: { thread: { turns: kept } } };
    }
    return null;
  }
  switch (l.method) {
    case "turn/started":
      return { method: l.method, params: { turn: pick(obj(params?.turn), ["id"]) } };
    case "turn/completed":
      return { method: l.method, params: { turn: pick(obj(params?.turn), ["id", "status", "error", "startedAt", "completedAt", "durationMs"]) } };
    case "item/started":
    case "item/completed":
      return { method: l.method, params: { item: trimCodexItem(obj(params?.item)) } };
    case "item/agentMessage/delta":
    case "item/reasoning/summaryTextDelta":
    case "item/reasoning/textDelta":
    case "item/commandExecution/outputDelta":
      return { method: l.method, params: clip(pick(params, ["itemId", "delta"])) };
    case "thread/tokenUsage/updated":
      return { method: l.method, params: { tokenUsage: { last: obj(obj(params?.tokenUsage)?.last) } } };
    case "error":
      return { method: l.method, params: { error: pick(obj(params?.error), ["message"]), willRetry: params?.willRetry } };
    case "item/commandExecution/requestApproval":
      return { id: l.id, method: l.method, params: pick(params, ["itemId", "command", "commandActions", "reason", "availableDecisions"]) };
    case "item/fileChange/requestApproval":
      return { id: l.id, method: l.method, params: pick(params, ["itemId", "reason"]) };
    default:
      return null;
  }
}

function scrub(text: string, scratch: string): string {
  return text.split(scratch).join(SCRATCH).split(homedir()).join(HOME);
}

async function record(agent: "twin-sparrow" | "claude" | "codex"): Promise<void> {
  const scratch = realpathSync(mkdtempSync(join(tmpdir(), "sumi-record-")));
  writeFileSync(join(scratch, "README.md"), "# Notes\n\nA scratch folder for Sumi's agent host.\n");
  writeFileSync(join(scratch, "plan.md"), "- [ ] try the host\n");
  const started = Date.now();
  const entries: unknown[] = [];
  const events: HostEvent[] = [];
  // Prompts, permissions, errors and ends are kept whole, with inputs clipped.
  const keep = (entry: { at: number }) => {
    entries.push(clip({ ...entry, at: entry.at - started }));
  };
  let session: AgentSession | null = null;
  const done = new Promise<void>((resolve) => {
    const timer = setTimeout(() => {
      console.error(`${agent}: timed out`);
      resolve();
    }, TIMEOUT_MS);
    const emit = (event: HostEvent) => {
      events.push(event);
      if (event.type === "permission.requested") {
        const allowed =
          (event.kind === "shell" && ALLOWED.test(event.command ?? "")) ||
          (event.kind === "edit" && insideScratch(event.path, scratch));
        console.error(`${agent}: ${allowed ? "allowing" : "refusing"} ${event.tool} ${event.command ?? event.path ?? ""}`);
        setTimeout(() => session?.answer(event.id, allowed ? "once" : "deny"), 50);
      }
      if (agent === "codex" && event.type === "turn.finished") {
        // Then the reopened chat: the thread's history, as Codex keeps it.
        setTimeout(() => session?.history(), 300);
        return;
      }
      if (event.type === "turn.finished" || event.type === "history" || event.type === "session.ended" || event.type === "error") {
        clearTimeout(timer);
        resolve();
      }
    };
    const context = { emit, log: (message: string) => console.error(message.slice(0, 300)) };
    if (agent === "twin-sparrow") {
      session = new TwinSparrowSession(
        {
          session: "s1",
          cwd: scratch,
          extensions: "none",
          persist: false,
          ...(process.env.SUMI_RECORD_MODEL ? { model: process.env.SUMI_RECORD_MODEL } : {}),
          onEntry: (entry: TwinSparrowEntry) => {
            if (entry.kind === "rpc") {
              const trimmed = trimTwinSparrow(entry.line);
              if (trimmed !== null) {
                entries.push({ kind: "rpc", at: entry.at - started, line: trimmed });
              }
            } else {
              keep(entry);
            }
          },
        },
        context,
      );
    } else if (agent === "codex") {
      session = new CodexSession(
        {
          session: "s1",
          cwd: scratch,
          ...(process.env.SUMI_RECORD_MODEL ? { model: process.env.SUMI_RECORD_MODEL } : {}),
          onEntry: (entry: CodexEntry) => {
            if (entry.kind === "rpc") {
              const trimmed = trimCodex(entry.line);
              if (trimmed !== null) {
                entries.push({ kind: "rpc", at: entry.at - started, line: trimmed });
              }
            } else {
              keep(entry);
            }
          },
        },
        context,
      );
    } else {
      session = new ClaudeSession(
        {
          session: "s1",
          cwd: scratch,
          isolated: true,
          effort: "high",
          ...(process.env.SUMI_RECORD_MODEL ? { model: process.env.SUMI_RECORD_MODEL } : {}),
          onEntry: (entry: ClaudeEntry) => {
            if (entry.kind === "sdk") {
              const trimmed = trimClaude(entry.message);
              if (trimmed !== null) {
                entries.push({ kind: "sdk", at: entry.at - started, message: trimmed });
              }
            } else {
              keep(entry);
            }
          },
        },
        context,
      );
    }
    setTimeout(() => session?.prompt(PROMPT), 300);
  });
  await done;
  (session as AgentSession | null)?.stop();
  await new Promise((resolve) => setTimeout(resolve, 1500));
  const raw = scrub(entries.map((e) => JSON.stringify(e)).join("\n"), scratch);
  // The expected events are the scrubbed transcript replayed, so the fixture
  // agrees with itself; the live run must have given the same sequence.
  const normalizer =
    agent === "claude" ? new ClaudeNormalizer("s1") : agent === "codex" ? new CodexNormalizer("s1", SCRATCH) : new TwinSparrowNormalizer("s1", SCRATCH);
  const replayed = raw.split("\n").filter(Boolean).flatMap((line) => normalizer.accept(JSON.parse(line)));
  const sequence = (list: HostEvent[]) => list.map((e) => e.type).join(",");
  if (sequence(replayed) !== sequence(events)) {
    console.error(`${agent}: the replay differs from the live run:\n  live   ${sequence(events)}\n  replay ${sequence(replayed)}`);
  }
  const normalized = replayed.map((e) => JSON.stringify(e)).join("\n");
  const name = process.env.SUMI_RECORD_NAME || agent;
  writeFileSync(join(FIXTURES, `${name}.jsonl`), `${raw}\n`);
  writeFileSync(join(FIXTURES, `${name}.events.jsonl`), `${normalized}\n`);
  const kinds = new Set(events.map((e) => e.type));
  console.error(`${agent}: ${entries.length} entries, ${events.length} events: ${[...kinds].join(", ")}`);
}

if (process.env.SUMI_LIVE !== "1") {
  console.error("Records a live turn per agent, using each agent's default model. Run with SUMI_LIVE=1.");
  process.exit(2);
}
const which = process.argv.slice(2).filter((a): a is "twin-sparrow" | "claude" | "codex" => a === "twin-sparrow" || a === "claude" || a === "codex");
for (const agent of which.length ? which : (["twin-sparrow", "claude"] as const)) {
  await record(agent);
}
process.exit(0);
