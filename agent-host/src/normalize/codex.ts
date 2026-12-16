/**
 * Codex's app-server stream (`codex app-server`, JSON-RPC over stdio; the
 * protocol `codex app-server generate-ts` describes) as Sumi's events. Pure:
 * entries in, events out, so a recorded transcript replays exactly
 * (tests/aurelian_agent_host_test.mjs).
 *
 * A Sumi turn is a Codex turn (turn/started … turn/completed). Commands run
 * through a shell wrapper (`/bin/zsh -lc "…"`); the line shows what Codex
 * parsed out of it (commandActions). Approvals are requests from Codex
 * (item/commandExecution/requestApproval, item/fileChange/requestApproval),
 * answered from the decisions each one offers. Responses to the session's
 * own requests carry `answers`, the method they answer, added by the session.
 */

import { firstLine, previewOutput, type HistoryEntry, type HostEvent, type PermissionDecision, type ToolKind, type TurnUsage } from "../events.ts";
import { describeTool, type ToolLine } from "../tools.ts";
import { resultText, TurnLedger } from "./ledger.ts";

export type CodexEntry =
  | { kind: "prompt"; text: string; at: number }
  | { kind: "rpc"; line: unknown; at: number }
  | { kind: "exit"; reason: string; at: number };

type Obj = { [key: string]: unknown };

function obj(value: unknown): Obj | null {
  return value && typeof value === "object" && !Array.isArray(value) ? (value as Obj) : null;
}

function str(value: unknown): string | null {
  return typeof value === "string" ? value : null;
}

function num(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

function list(value: unknown): Obj[] {
  return Array.isArray(value) ? value.map(obj).filter((o): o is Obj => o !== null) : [];
}

/** The command inside Codex's shell wrapper: `/bin/zsh -lc "ls -la"` or `/bin/zsh -lc ls` → the command. */
export function innerCommand(command: string): string {
  const match = /^\/bin\/(?:ba|z)?sh -lc (?:(["'])([\s\S]*)\1|(\S[\s\S]*))$/.exec(command.trim());
  return match ? (match[2] ?? match[3]) : command;
}

/** The command Codex will run, as Codex parsed it, or unwrapped from its shell. */
export function commandOf(item: Obj): string {
  const said = list(item.commandActions)
    .map((a) => str(a.command))
    .filter((c): c is string => !!c);
  return said.length ? said.join(" && ") : innerCommand(str(item.command) ?? "");
}

/** What a command item did, as a trail line, from what Codex parsed out of it. */
export function describeCommand(item: Obj): ToolLine {
  const actions = list(item.commandActions);
  const action = actions.length === 1 ? actions[0] : null;
  switch (action?.type) {
    case "read":
      return describeTool("read", { path: str(action.path) });
    case "listFiles":
      return { ...describeTool("ls", { path: str(action.path) ?? "." }) };
    case "search":
      return describeTool("grep", { pattern: str(action.query) ?? str(action.command), path: str(action.path) });
  }
  return describeTool("bash", { command: commandOf(item) });
}

/** A Codex approval, as Sumi's question, with what Codex will take as answers. */
interface Approval {
  /** The JSON-RPC id Codex asked with: the answer goes back with it. */
  rpcId: string | number;
  /** Decisions Codex offered; null when it offers its usual set. */
  available: unknown[] | null;
}

/** Sumi's answer as one of the decisions Codex offered. */
export function codexDecision(available: unknown[] | null, decision: PermissionDecision): string {
  const offers = (name: string) => available === null || available.includes(name);
  if (decision === "deny") {
    return offers("decline") ? "decline" : "cancel";
  }
  if (decision === "project" && offers("acceptForSession")) {
    return "acceptForSession";
  }
  return "accept";
}

const NO_USAGE: TurnUsage = { inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0, costUsd: null };

export class CodexNormalizer {
  private readonly session: string;
  private readonly cwd: string | null;
  private readonly ledger = new TurnLedger();
  private started = false;
  private inTurn = false;
  private turnId: string | null = null;
  private usage: TurnUsage | null = null;
  private readonly approvals = new Map<string, Approval>();
  private readonly fileChanges = new Map<string, string[]>();
  private readonly outputs = new Map<string, string>();
  private readonly streamed = new Set<string>();
  private readonly thoughts = new Map<string, number>();

  constructor(session: string, cwd: string | null) {
    this.session = session;
    this.cwd = cwd;
  }

  get turnInProgress(): boolean {
    return this.inTurn;
  }

  /** The turn Codex is running, for turn/interrupt. */
  get currentTurn(): string | null {
    return this.inTurn ? this.turnId : null;
  }

  output(id: string): string | null {
    return this.ledger.output(id);
  }

  /** The response to send for a permission the user answered, or null if none is waiting. */
  answer(id: string, decision: PermissionDecision): { id: string | number; result: { decision: string } } | null {
    const approval = this.approvals.get(id);
    if (!approval) {
      return null;
    }
    this.approvals.delete(id);
    return { id: approval.rpcId, result: { decision: codexDecision(approval.available, decision) } };
  }

  accept(entry: CodexEntry): HostEvent[] {
    switch (entry.kind) {
      case "prompt":
        // The turn starts when Codex says so (turn/started).
        return [];
      case "exit": {
        const events: HostEvent[] = [];
        if (this.inTurn) {
          events.push(this.finishTurn(false, "exit", `Codex stopped (${entry.reason}).`));
        }
        events.push({ type: "session.ended", session: this.session, reason: entry.reason });
        return events;
      }
      case "rpc":
        return this.acceptLine(obj(entry.line), entry.at);
    }
  }

  private acceptLine(line: Obj | null, at: number): HostEvent[] {
    if (!line) {
      return [];
    }
    if (line.method === undefined && line.id !== undefined) {
      return this.acceptResponse(line);
    }
    const method = str(line.method);
    const params = obj(line.params) ?? {};
    if (line.id !== undefined && method) {
      return this.acceptRequest(line.id, method, params);
    }
    const session = this.session;
    switch (method) {
      case "turn/started": {
        const turn = obj(params.turn);
        this.inTurn = true;
        this.turnId = str(turn?.id);
        this.usage = null;
        this.ledger.startTurn();
        return [{ type: "turn.started", session }];
      }
      case "turn/completed": {
        if (!this.inTurn) {
          return [];
        }
        const turn = obj(params.turn);
        const status = str(turn?.status);
        const error = str(obj(turn?.error)?.message);
        return [this.finishTurn(status === "completed", status, status === "interrupted" ? "Stopped." : error)];
      }
      case "item/agentMessage/delta": {
        const text = str(params.delta);
        const id = str(params.itemId);
        if (!this.inTurn || !text) {
          return [];
        }
        if (id) {
          this.streamed.add(id);
        }
        return [{ type: "text.delta", session, text }];
      }
      case "item/reasoning/summaryTextDelta":
      case "item/reasoning/textDelta": {
        const text = str(params.delta);
        const id = str(params.itemId);
        if (!this.inTurn || !text || !id) {
          return [];
        }
        if (!this.thoughts.has(id)) {
          this.thoughts.set(id, at);
        }
        return [{ type: "thinking.delta", session, text }];
      }
      case "item/commandExecution/outputDelta": {
        const id = str(params.itemId);
        const text = str(params.delta);
        if (!id || !text) {
          return [];
        }
        const sofar = (this.outputs.get(id) ?? "") + text;
        this.outputs.set(id, sofar);
        return [{ type: "tool.updated", session, id, output: previewOutput(sofar) }];
      }
      case "item/started":
        return this.itemStarted(obj(params.item));
      case "item/completed":
        return this.itemCompleted(obj(params.item), at);
      case "thread/tokenUsage/updated": {
        const last = obj(obj(params.tokenUsage)?.last);
        if (last) {
          this.usage = {
            inputTokens: num(last.inputTokens),
            outputTokens: num(last.outputTokens),
            cacheReadTokens: num(last.cachedInputTokens),
            cacheWriteTokens: num(last.cacheWriteInputTokens),
            costUsd: null,
          };
        }
        return [];
      }
      case "error": {
        // In a turn, turn/completed says why; a retry isn't a failure yet.
        if (this.inTurn || params.willRetry === true) {
          return [];
        }
        return [{ type: "error", session, message: str(obj(params.error)?.message) ?? "Codex reported an error." }];
      }
      default:
        return [];
    }
  }

  private acceptResponse(line: Obj): HostEvent[] {
    const answers = str(line.answers);
    const error = obj(line.error);
    if (error) {
      return [{ type: "error", session: this.session, message: `${answers ?? "Codex"}: ${str(error.message) ?? "failed"}` }];
    }
    const result = obj(line.result);
    if ((answers === "thread/start" || answers === "thread/resume" || answers === "thread/fork") && !this.started) {
      const thread = obj(result?.thread);
      this.started = true;
      return [
        {
          type: "session.started",
          session: this.session,
          agent: "codex",
          agentSession: str(thread?.id),
          resume: str(thread?.id),
          model: str(result?.model),
          cwd: this.cwd,
        },
      ];
    }
    if (answers === "thread/read") {
      return [{ type: "history", session: this.session, entries: this.replay(list(obj(result?.thread)?.turns)) }];
    }
    return [];
  }

  private acceptRequest(rpcId: unknown, method: string, params: Obj): HostEvent[] {
    if (typeof rpcId !== "string" && typeof rpcId !== "number") {
      return [];
    }
    const id = String(rpcId);
    const session = this.session;
    if (method === "item/commandExecution/requestApproval") {
      const available = Array.isArray(params.availableDecisions) ? params.availableDecisions : null;
      this.approvals.set(id, { rpcId, available });
      return [
        {
          type: "permission.requested",
          session,
          id,
          tool: "shell",
          kind: "shell",
          command: commandOf(params),
          path: null,
          reason: str(params.reason),
          canRemember: available === null || available.includes("acceptForSession"),
        },
      ];
    }
    if (method === "item/fileChange/requestApproval") {
      this.approvals.set(id, { rpcId, available: null });
      const paths = this.fileChanges.get(str(params.itemId) ?? "") ?? [];
      return [
        {
          type: "permission.requested",
          session,
          id,
          tool: "apply_patch",
          kind: "edit",
          command: null,
          path: paths.length > 1 ? `${paths[0]} and ${paths.length - 1} more` : (paths[0] ?? null),
          reason: str(params.reason),
          canRemember: true,
        },
      ];
    }
    return [];
  }

  private itemStarted(item: Obj | null): HostEvent[] {
    const id = str(item?.id);
    if (!item || !id || !this.inTurn) {
      return [];
    }
    const line = this.describeItem(item);
    if (!line) {
      return [];
    }
    // Counted for the receipt when it finishes: a declined step never ran.
    return [{ type: "tool.started", session: this.session, id, kind: line.tool.kind, name: line.name, title: line.tool.title, target: line.tool.target, parent: null }];
  }

  private itemCompleted(item: Obj | null, at: number): HostEvent[] {
    const id = str(item?.id);
    if (!item || !id || !this.inTurn) {
      return [];
    }
    const session = this.session;
    switch (item.type) {
      case "agentMessage": {
        // Text arrives as deltas; a message that never streamed comes whole.
        const text = str(item.text);
        return !this.streamed.has(id) && text ? [{ type: "text.delta", session, text }] : [];
      }
      case "reasoning": {
        const since = this.thoughts.get(id);
        if (since === undefined) {
          const text = [...(Array.isArray(item.summary) ? item.summary : [])].filter((s): s is string => typeof s === "string").join("\n");
          return text ? [{ type: "thinking.delta", session, text }, { type: "thinking.done", session, ms: this.itemMs(item) }] : [];
        }
        this.thoughts.delete(id);
        return [{ type: "thinking.done", session, ms: this.itemMs(item) ?? Math.max(0, at - since) }];
      }
      default:
        return this.itemFinished(item, id);
    }
  }

  /** How long an item took, when Codex kept both times. */
  private itemMs(item: Obj): number | null {
    const from = num(item.startedAtMs);
    const to = num(item.completedAtMs);
    return from && to ? Math.max(0, to - from) : null;
  }

  private itemFinished(item: Obj, id: string, ledger: TurnLedger = this.ledger): HostEvent[] {
    const line = this.describeItem(item);
    if (!line) {
      return [];
    }
    if (item.status !== "declined") {
      for (const changed of line.changes) {
        ledger.recordCall({ ...line.tool, changes: changed });
      }
      if (!line.changes.length) {
        ledger.recordCall(line.tool);
      }
    }
    let text = "";
    let ok = true;
    switch (item.type) {
      case "commandExecution": {
        text = str(item.aggregatedOutput) ?? this.outputs.get(id) ?? "";
        const exit = item.exitCode;
        ok = item.status === "completed" && (exit === null || exit === undefined || exit === 0);
        if (item.status === "declined") {
          text = text || "Not allowed";
        }
        break;
      }
      case "fileChange":
        ok = item.status === "completed";
        text = list(item.changes).map((c) => str(c.diff) ?? "").join("\n");
        break;
      case "mcpToolCall":
        ok = !item.error && item.status !== "failed";
        text = resultText(obj(item.result)?.content ?? str(obj(item.error)?.message) ?? "");
        break;
      default:
        text = "";
        ok = item.status !== "failed";
    }
    this.outputs.delete(id);
    this.ledger.keepOutput(id, text);
    return [
      {
        type: "tool.finished",
        session: this.session,
        id,
        ok,
        summary: item.status === "declined" ? "Not allowed" : firstLine(text) || (ok ? "Done" : "Failed"),
        output: previewOutput(text),
      },
    ];
  }

  /** A trail line for an item that does something, or null for words. */
  private describeItem(item: Obj): { tool: ToolLine; name: string; changes: string[] } | null {
    switch (item.type) {
      case "commandExecution":
        return { tool: describeCommand(item), name: "shell", changes: [] };
      case "fileChange": {
        const paths = list(item.changes).map((c) => str(c.path)).filter((p): p is string => !!p);
        const id = str(item.id);
        if (id) {
          this.fileChanges.set(id, paths);
        }
        const tool = describeTool(list(item.changes)[0] && obj(list(item.changes)[0].kind)?.type === "add" ? "write" : "edit", { path: paths[0] ?? null });
        const target = paths.length > 1 ? `${paths[0]} and ${paths.length - 1} more` : tool.target;
        return { tool: { ...tool, target }, name: "apply_patch", changes: paths };
      }
      case "mcpToolCall": {
        const name = `mcp__${str(item.server) ?? "server"}__${str(item.tool) ?? "tool"}`;
        return { tool: describeTool(name, item.arguments), name, changes: [] };
      }
      case "webSearch":
        return { tool: describeTool("websearch", { query: str(item.query) }), name: "web_search", changes: [] };
      default:
        return null;
    }
  }

  private finishTurn(ok: boolean, stopReason: string | null, error: string | null): HostEvent {
    this.inTurn = false;
    this.turnId = null;
    return {
      type: "turn.finished",
      session: this.session,
      ok,
      stopReason,
      error: ok ? null : (error ?? "The turn didn't finish."),
      usage: this.usage ?? NO_USAGE,
      changed: [...this.ledger.changed],
      ran: [...this.ledger.ran],
    };
  }

  /**
   * A Codex thread's turns (thread/read with turns) as the events that would
   * have drawn them. Codex keeps each turn's times in seconds and each item's
   * in milliseconds, so restored receipts keep how long a turn took. A turn
   * still running stays open, for its live events.
   */
  private replay(turns: Obj[]): HistoryEntry[] {
    const session = this.session;
    const out: HistoryEntry[] = [];
    for (const turn of turns) {
      const startAt = num(turn.startedAt) * 1000;
      const items = list(turn.items);
      const user = items.find((item) => item.type === "userMessage");
      const request = list(user?.content)
        .map((input) => (input.type === "text" ? (str(input.text) ?? "") : ""))
        .filter(Boolean)
        .join("\n");
      const ledger = new TurnLedger();
      out.push({ at: startAt, event: { type: "turn.started", session, request } });
      for (const item of items) {
        const at = num(item.startedAtMs) || startAt;
        const id = str(item.id);
        if (item.type === "agentMessage") {
          const text = str(item.text);
          if (text) {
            out.push({ at, event: { type: "text.delta", session, text } });
          }
          continue;
        }
        if (item.type === "reasoning") {
          const text = [...(Array.isArray(item.summary) ? item.summary : [])].filter((s): s is string => typeof s === "string").join("\n");
          if (text) {
            out.push({ at, event: { type: "thinking.delta", session, text } });
            out.push({ at, event: { type: "thinking.done", session, ms: this.itemMs(item) } });
          }
          continue;
        }
        const line = id ? this.describeItem(item) : null;
        if (!line || !id) {
          continue;
        }
        out.push({ at, event: { type: "tool.started", session, id, kind: line.tool.kind as ToolKind, name: line.name, title: line.tool.title, target: line.tool.target, parent: null } });
        for (const event of this.itemFinished(item, id, ledger)) {
          out.push({ at: num(item.completedAtMs) || at, event });
        }
      }
      const status = str(turn.status);
      if (status === "inProgress") {
        continue;
      }
      const ok = status === "completed";
      out.push({
        at: num(turn.completedAt) * 1000 || startAt,
        event: {
          type: "turn.finished",
          session,
          ok,
          stopReason: status,
          error: ok ? null : status === "interrupted" ? "Stopped." : (str(obj(turn.error)?.message) ?? "The turn didn't finish."),
          usage: null,
          changed: [...ledger.changed],
          ran: [...ledger.ran],
        },
      });
    }
    return out;
  }
}

/**
 * A request from Codex the host can't show (a question for the user, an MCP
 * elicitation, a token refresh): answered as an error, so Codex doesn't wait.
 */
export function isUnanswerableRequest(line: unknown): string | number | null {
  const l = obj(line);
  if (!l || typeof l.method !== "string" || (typeof l.id !== "string" && typeof l.id !== "number")) {
    return null;
  }
  if (l.method === "item/commandExecution/requestApproval" || l.method === "item/fileChange/requestApproval") {
    return null;
  }
  return l.id;
}
