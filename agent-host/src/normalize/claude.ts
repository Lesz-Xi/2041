/**
 * Claude Agent SDK messages (`query()` with includePartialMessages) as Sumi's
 * events. Pure, and read structurally rather than through the SDK's types, so
 * a recorded transcript replays without the SDK installed.
 *
 * A Sumi turn is one prompt up to its `result` message. Streamed text and
 * thinking come from `stream_event`s of the main agent; tool calls from the
 * complete `assistant` message (whole inputs); tool results from `user`
 * messages. Permissions come from the session's canUseTool, recorded as
 * entries of their own.
 */

import { firstLine, previewOutput, type HostEvent } from "../events.ts";
import { describeTool } from "../tools.ts";
import { resultText, TurnLedger } from "./ledger.ts";

export interface ClaudePermissionEntry {
  kind: "permission";
  id: string;
  toolName: string;
  input: { [key: string]: unknown };
  reason: string | null;
  blockedPath: string | null;
  canRemember: boolean;
  at: number;
}

export type ClaudeEntry =
  | { kind: "prompt"; text: string; at: number }
  | { kind: "sdk"; message: { type: string; [key: string]: unknown }; at: number }
  | ClaudePermissionEntry
  | { kind: "error"; message: string; at: number }
  | { kind: "end"; reason: string; at: number };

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

function blocks(value: unknown): Obj[] {
  return Array.isArray(value) ? value.map(obj).filter((b): b is Obj => b !== null) : [];
}

export class ClaudeNormalizer {
  private readonly session: string;
  private readonly ledger = new TurnLedger();
  private started = false;
  private inTurn = false;
  private queued = 0;
  private blockTypes = new Map<number, string>();
  private thinkingSince: number | null = null;

  constructor(session: string) {
    this.session = session;
  }

  output(id: string): string | null {
    return this.ledger.output(id);
  }

  accept(entry: ClaudeEntry): HostEvent[] {
    const session = this.session;
    switch (entry.kind) {
      case "prompt":
        if (this.inTurn) {
          this.queued += 1;
          return [];
        }
        return this.startTurn();
      case "sdk":
        return this.acceptMessage(entry.message, entry.at);
      case "permission": {
        const described = describeTool(entry.toolName, entry.input);
        return [
          {
            type: "permission.requested",
            session,
            id: entry.id,
            tool: entry.toolName,
            kind: described.kind,
            command: described.kind === "shell" ? described.target : null,
            path: described.kind === "edit" ? described.target : entry.blockedPath,
            reason: entry.reason,
            canRemember: entry.canRemember,
          },
        ];
      }
      case "error":
        return [{ type: "error", session, message: entry.message }];
      case "end": {
        const events: HostEvent[] = [];
        if (this.inTurn) {
          this.inTurn = false;
          events.push({
            type: "turn.finished",
            session,
            ok: false,
            stopReason: "exit",
            error: `Claude stopped (${entry.reason}).`,
            usage: null,
            changed: [...this.ledger.changed],
            ran: [...this.ledger.ran],
          });
        }
        events.push({ type: "session.ended", session, reason: entry.reason });
        return events;
      }
    }
  }

  private startTurn(): HostEvent[] {
    this.inTurn = true;
    this.blockTypes = new Map();
    this.thinkingSince = null;
    this.ledger.startTurn();
    return [{ type: "turn.started", session: this.session }];
  }

  private acceptMessage(message: Obj, at: number): HostEvent[] {
    switch (message.type) {
      case "system":
        return this.acceptSystem(message);
      case "stream_event":
        return message.parent_tool_use_id ? [] : this.acceptStream(obj(message.event), at);
      case "assistant":
        return this.acceptAssistant(message);
      case "user":
        return this.acceptToolResults(message);
      case "result":
        return this.acceptResult(message);
      default:
        return [];
    }
  }

  private acceptSystem(message: Obj): HostEvent[] {
    const session = this.session;
    if (message.subtype === "init" && !this.started) {
      this.started = true;
      return [
        {
          type: "session.started",
          session,
          agent: "claude",
          agentSession: str(message.session_id),
          resume: str(message.session_id),
          model: str(message.model),
          cwd: str(message.cwd),
        },
      ];
    }
    if (message.subtype === "task_started") {
      const id = str(message.task_id);
      return id
        ? [{ type: "agent.spawned", session, id, parent: str(message.tool_use_id), title: str(message.description) ?? "An agent" }]
        : [];
    }
    return [];
  }

  private acceptStream(event: Obj | null, at: number): HostEvent[] {
    if (!event || !this.inTurn) {
      return [];
    }
    const session = this.session;
    const index = num(event.index);
    switch (event.type) {
      case "message_start":
        this.blockTypes = new Map();
        return [];
      case "content_block_start": {
        const type = str(obj(event.content_block)?.type) ?? "";
        this.blockTypes.set(index, type);
        if (type === "thinking") {
          this.thinkingSince = at;
        }
        return [];
      }
      case "content_block_delta": {
        const delta = obj(event.delta);
        if (delta?.type === "text_delta") {
          const text = str(delta.text);
          return text ? [{ type: "text.delta", session, text }] : [];
        }
        if (delta?.type === "thinking_delta") {
          const text = str(delta.thinking);
          return text ? [{ type: "thinking.delta", session, text }] : [];
        }
        return [];
      }
      case "content_block_stop":
        if (this.blockTypes.get(index) === "thinking") {
          const since = this.thinkingSince ?? at;
          this.thinkingSince = null;
          return [{ type: "thinking.done", session, ms: Math.max(0, at - since) }];
        }
        return [];
      default:
        return [];
    }
  }

  private acceptAssistant(message: Obj): HostEvent[] {
    const parent = str(message.parent_tool_use_id);
    const events: HostEvent[] = [];
    for (const block of blocks(obj(message.message)?.content)) {
      if (block.type !== "tool_use") {
        continue;
      }
      const id = str(block.id);
      const name = str(block.name);
      if (!id || !name) {
        continue;
      }
      const described = describeTool(name, block.input);
      this.ledger.recordCall(described);
      events.push({
        type: "tool.started",
        session: this.session,
        id,
        kind: described.kind,
        name,
        title: described.title,
        target: described.target,
        parent,
      });
    }
    return events;
  }

  private acceptToolResults(message: Obj): HostEvent[] {
    const events: HostEvent[] = [];
    for (const block of blocks(obj(message.message)?.content)) {
      if (block.type !== "tool_result") {
        continue;
      }
      const id = str(block.tool_use_id);
      if (!id) {
        continue;
      }
      const text = resultText(block.content);
      const ok = block.is_error !== true;
      this.ledger.keepOutput(id, text);
      events.push({
        type: "tool.finished",
        session: this.session,
        id,
        ok,
        summary: firstLine(text) || (ok ? "Done" : "Failed"),
        output: previewOutput(text),
      });
    }
    return events;
  }

  private acceptResult(message: Obj): HostEvent[] {
    if (!this.inTurn) {
      return [];
    }
    this.inTurn = false;
    const usage = obj(message.usage);
    const success = message.subtype === "success" && message.is_error !== true;
    const events: HostEvent[] = [
      {
        type: "turn.finished",
        session: this.session,
        ok: success,
        stopReason: str(message.stop_reason) ?? str(message.subtype),
        error: success
          ? null
          : message.subtype === "success"
            ? (firstLine(str(message.result) ?? "") || "The turn ended with an error.")
            : `The turn ended early (${str(message.subtype) ?? "error"}).`,
        usage: usage
          ? {
              inputTokens: num(usage.input_tokens),
              outputTokens: num(usage.output_tokens),
              cacheReadTokens: num(usage.cache_read_input_tokens),
              cacheWriteTokens: num(usage.cache_creation_input_tokens),
              costUsd: typeof message.total_cost_usd === "number" ? message.total_cost_usd : null,
            }
          : null,
        changed: [...this.ledger.changed],
        ran: [...this.ledger.ran],
      },
    ];
    if (this.queued > 0) {
      this.queued -= 1;
      events.push(...this.startTurn());
    }
    return events;
  }
}
