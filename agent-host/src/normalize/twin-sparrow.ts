/**
 * Twin-Sparrow's RPC stream (`--mode rpc`, packages/coding-agent/src/modes/
 * rpc/rpc-types.ts) as Sumi's events. Pure: entries in, events out, so a
 * recorded transcript replays exactly (tests/aurelian_agent_host_test.mjs).
 *
 * A Sumi turn is one Twin-Sparrow agent run (agent_start … agent_end): its
 * own turn_start/turn_end mark each model response inside that run. A
 * permission is a confirm dialog from the host's gate extension
 * (twin-sparrow/sumi-permissions.ts), titled PERMISSION_TITLE.
 */

import { twinSparrowModelChoices } from "../models.ts";
import { firstLine, previewOutput, type HistoryEntry, type HostEvent, type TurnUsage } from "../events.ts";
import { describeTool } from "../tools.ts";
import { resultText, TurnLedger } from "./ledger.ts";

/** The dialog title the gate extension uses; its message is JSON. */
export const PERMISSION_TITLE = "sumi.permission";

export type TwinSparrowEntry =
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

const DIALOGS = new Set(["select", "confirm", "input", "editor"]);

/**
 * A dialog the host can't show (another extension's question). The session
 * answers it as cancelled, so the agent doesn't wait for ever.
 */
export function isUnanswerableDialog(line: unknown): string | null {
  const l = obj(line);
  if (!l || l.type !== "extension_ui_request" || !DIALOGS.has(String(l.method))) {
    return null;
  }
  if (l.method === "confirm" && l.title === PERMISSION_TITLE) {
    return null;
  }
  return str(l.id);
}

export class TwinSparrowNormalizer {
  private readonly session: string;
  private readonly cwd: string | null;
  private readonly ledger = new TurnLedger();
  private started = false;
  private inTurn = false;
  private thinkingSince: number | null = null;
  private stopReason: string | null = null;
  private error: string | null = null;
  private usage: TurnUsage | null = null;

  constructor(session: string, cwd: string | null) {
    this.session = session;
    this.cwd = cwd;
  }

  get turnInProgress(): boolean {
    return this.inTurn;
  }

  output(id: string): string | null {
    return this.ledger.output(id);
  }

  accept(entry: TwinSparrowEntry): HostEvent[] {
    switch (entry.kind) {
      case "prompt":
        // The turn starts when Twin-Sparrow says so (agent_start).
        return [];
      case "exit": {
        const events: HostEvent[] = [];
        if (this.inTurn) {
          this.error = this.error ?? `Twin-Sparrow stopped (${entry.reason}).`;
          events.push(this.finishTurn("exit"));
        }
        events.push({ type: "session.ended", session: this.session, reason: entry.reason });
        return events;
      }
      case "rpc":
        return this.acceptLine(entry.line, entry.at);
    }
  }

  private acceptLine(value: unknown, at: number): HostEvent[] {
    const line = obj(value);
    if (!line) {
      return [];
    }
    const session = this.session;
    switch (line.type) {
      case "response":
        return this.acceptResponse(line);
      case "agent_start":
        this.inTurn = true;
        this.stopReason = null;
        this.error = null;
        this.usage = null;
        this.thinkingSince = null;
        this.ledger.startTurn();
        return [{ type: "turn.started", session }];
      case "agent_end":
        return this.inTurn ? [this.finishTurn(str(line.stopReason))] : [];
      case "message_update":
        return this.acceptStream(obj(line.assistantMessageEvent), at);
      case "message_end":
        this.acceptMessageEnd(obj(line.message));
        return [];
      case "tool_execution_start": {
        const id = str(line.toolCallId);
        const name = str(line.toolName);
        if (!id || !name) {
          return [];
        }
        const described = describeTool(name, line.args);
        this.ledger.recordCall(described);
        return [
          {
            type: "tool.started",
            session,
            id,
            kind: described.kind,
            name,
            title: described.title,
            target: described.target,
            parent: null,
          },
        ];
      }
      case "tool_execution_update": {
        const id = str(line.toolCallId);
        const text = resultText(line.partialResult);
        return id && text ? [{ type: "tool.updated", session, id, output: previewOutput(text) }] : [];
      }
      case "tool_execution_end": {
        const id = str(line.toolCallId);
        if (!id) {
          return [];
        }
        const text = resultText(line.result);
        const ok = line.isError !== true;
        this.ledger.keepOutput(id, text);
        return [
          {
            type: "tool.finished",
            session,
            id,
            ok,
            summary: firstLine(text) || (ok ? "Done" : "Failed"),
            output: previewOutput(text),
          },
        ];
      }
      case "extension_ui_request":
        return this.acceptDialog(line);
      default:
        return [];
    }
  }

  private acceptResponse(line: Obj): HostEvent[] {
    if (line.success === false) {
      return [{ type: "error", session: this.session, message: `${str(line.command) ?? "command"}: ${str(line.error) ?? "failed"}` }];
    }
    if (line.command === "get_available_models") {
      return [{ type: "models", session: this.session, models: twinSparrowModelChoices(obj(line.data)?.models), error: null }];
    }
    if (line.command === "get_messages") {
      const messages = obj(line.data)?.messages;
      return [{ type: "history", session: this.session, entries: this.replay(Array.isArray(messages) ? messages : []) }];
    }
    if (line.command !== "get_state" || this.started) {
      return [];
    }
    const data = obj(line.data);
    const model = obj(data?.model);
    this.started = true;
    const provider = str(model?.provider);
    const id = str(model?.id);
    return [
      {
        type: "session.started",
        session: this.session,
        agent: "twin-sparrow",
        agentSession: str(data?.sessionId),
        resume: str(data?.sessionFile),
        model: id ? (provider ? `${provider}/${id}` : id) : null,
        cwd: this.cwd,
      },
    ];
  }

  private acceptStream(event: Obj | null, at: number): HostEvent[] {
    if (!event || !this.inTurn) {
      return [];
    }
    const session = this.session;
    switch (event.type) {
      case "text_delta": {
        const text = str(event.delta);
        return text ? [{ type: "text.delta", session, text }] : [];
      }
      case "thinking_start":
        this.thinkingSince = at;
        return [];
      case "thinking_delta": {
        const text = str(event.delta);
        return text ? [{ type: "thinking.delta", session, text }] : [];
      }
      case "thinking_end": {
        const since = this.thinkingSince ?? at;
        this.thinkingSince = null;
        return [{ type: "thinking.done", session, ms: Math.max(0, at - since) }];
      }
      default:
        return [];
    }
  }

  private acceptMessageEnd(message: Obj | null): void {
    if (!message || message.role !== "assistant") {
      return;
    }
    const usage = obj(message.usage);
    if (usage) {
      const cost = obj(usage.cost);
      const before = this.usage ?? { inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0, costUsd: 0 };
      this.usage = {
        inputTokens: before.inputTokens + num(usage.input),
        outputTokens: before.outputTokens + num(usage.output),
        cacheReadTokens: before.cacheReadTokens + num(usage.cacheRead),
        cacheWriteTokens: before.cacheWriteTokens + num(usage.cacheWrite),
        costUsd: (before.costUsd ?? 0) + num(cost?.total),
      };
    }
    this.stopReason = str(message.stopReason) ?? this.stopReason;
    if (message.stopReason === "error") {
      this.error = str(message.errorMessage) ?? "The model returned an error.";
    }
  }

  private acceptDialog(line: Obj): HostEvent[] {
    if (line.method !== "confirm" || line.title !== PERMISSION_TITLE) {
      return [];
    }
    const id = str(line.id);
    let request: Obj | null = null;
    try {
      request = obj(JSON.parse(str(line.message) ?? ""));
    } catch {
      request = null;
    }
    const tool = str(request?.tool);
    if (!id || !tool) {
      return [];
    }
    const described = describeTool(tool, request?.input);
    return [
      {
        type: "permission.requested",
        session: this.session,
        id,
        tool,
        kind: described.kind,
        command: described.kind === "shell" ? described.target : null,
        path: described.kind === "edit" ? described.target : null,
        reason: str(request?.reason),
        canRemember: false,
      },
    ];
  }

  /**
   * Twin-Sparrow's messages (get_messages) as the events that would have
   * drawn them. A turn is a user message and everything after it until the
   * next. A run still going stays open, so its live events carry on into it.
   * Full tool outputs go to the ledger, so a restored step can be expanded.
   */
  private replay(messages: unknown[]): HistoryEntry[] {
    const session = this.session;
    const out: HistoryEntry[] = [];
    const turn = new TurnLedger();
    let open = false;
    let last = 0;
    let stopReason: string | null = null;
    let error: string | null = null;
    const finish = (): void => {
      if (!open) {
        return;
      }
      open = false;
      const ok = !error && stopReason !== "error" && stopReason !== "aborted";
      out.push({
        at: last,
        event: {
          type: "turn.finished",
          session,
          ok,
          stopReason,
          error: ok ? null : (error ?? (stopReason === "aborted" ? "Stopped." : "The turn didn't finish.")),
          usage: null,
          changed: [...turn.changed],
          ran: [...turn.ran],
        },
      });
    };
    const begin = (request: string, at: number): void => {
      finish();
      open = true;
      stopReason = null;
      error = null;
      turn.startTurn();
      out.push({ at, event: { type: "turn.started", session, request } });
    };
    const step = (id: string, name: string, input: unknown, at: number): void => {
      const described = describeTool(name, input);
      turn.recordCall(described);
      out.push({
        at,
        event: { type: "tool.started", session, id, kind: described.kind, name, title: described.title, target: described.target, parent: null },
      });
    };
    const result = (id: string, text: string, ok: boolean, at: number): void => {
      this.ledger.keepOutput(id, text);
      out.push({
        at,
        event: { type: "tool.finished", session, id, ok, summary: firstLine(text) || (ok ? "Done" : "Failed"), output: previewOutput(text) },
      });
    };
    for (const value of messages) {
      const message = obj(value);
      if (!message) {
        continue;
      }
      // A new turn closes the last one at its own last message, so `last`
      // moves on only once this message is placed.
      const at = num(message.timestamp) || last;
      switch (message.role) {
        case "user":
          begin(resultText(message.content), at);
          break;
        case "assistant": {
          if (!open) {
            begin("", at);
          }
          for (const value of Array.isArray(message.content) ? message.content : []) {
            const block = obj(value);
            if (block?.type === "text") {
              const text = str(block.text);
              if (text) {
                out.push({ at, event: { type: "text.delta", session, text } });
              }
            } else if (block?.type === "thinking") {
              const text = str(block.thinking);
              if (text && block.redacted !== true) {
                out.push({ at, event: { type: "thinking.delta", session, text } });
                out.push({ at, event: { type: "thinking.done", session, ms: null } });
              }
            } else if (block?.type === "toolCall") {
              const id = str(block.id);
              const name = str(block.name);
              if (id && name) {
                step(id, name, block.arguments, at);
              }
            }
          }
          stopReason = str(message.stopReason) ?? stopReason;
          if (message.stopReason === "error") {
            error = str(message.errorMessage) ?? "The model returned an error.";
          }
          break;
        }
        case "toolResult": {
          const id = str(message.toolCallId);
          if (id) {
            result(id, resultText(message.content), message.isError !== true, at);
          }
          break;
        }
        case "bashExecution": {
          // A command the user ran in the TUI with !: a turn of its own.
          const command = str(message.command);
          if (!command) {
            break;
          }
          begin(`!${command}`, at);
          const id = `bash-${at}-${out.length}`;
          step(id, "bash", { command }, at);
          const exit = message.exitCode;
          result(id, str(message.output) ?? "", message.cancelled !== true && (exit === undefined || exit === null || exit === 0), at);
          stopReason = "stop";
          break;
        }
        default:
          // Extension messages and compaction or branch summaries aren't drawn yet.
          break;
      }
      last = Math.max(last, at);
    }
    if (!this.inTurn) {
      finish();
    }
    return out;
  }

  private finishTurn(endReason: string | null): HostEvent {
    this.inTurn = false;
    const stopReason = this.stopReason ?? endReason;
    const ok = !this.error && stopReason !== "error" && stopReason !== "aborted";
    return {
      type: "turn.finished",
      session: this.session,
      ok,
      stopReason,
      error: ok ? null : (this.error ?? (stopReason === "aborted" ? "Stopped." : "The turn didn't finish.")),
      usage: this.usage,
      changed: [...this.ledger.changed],
      ran: [...this.ledger.ran],
    };
  }
}
