/**
 * Sumi's one event model (docs/plans/2026-12-15-chat-mode.md, §3.4): what the
 * agent host says to the app, whichever agent is underneath, and what the app
 * can ask of it. One JSON object per line, in both directions.
 */

import { EFFORTS, isModelId, type ModelChoice } from "./models.ts";
export type { ModelChoice } from "./models.ts";

export type AgentId = "twin-sparrow" | "claude" | "codex";

export type ToolKind = "read" | "search" | "edit" | "shell" | "web" | "mcp" | "agent" | "other";

export interface TurnUsage {
  inputTokens: number;
  outputTokens: number;
  cacheReadTokens: number;
  cacheWriteTokens: number;
  /** In US dollars, when the agent reports a price (Twin-Sparrow's providers, the Claude API). */
  costUsd: number | null;
}

/** A tool's output, as much as a line in the trail needs; the rest stays in the host. */
export interface OutputPreview {
  text: string;
  /** Characters the full output has, so the page can offer "Show all". */
  length: number;
  truncated: boolean;
}

export type HostEvent =
  | {
      type: "session.started";
      session: string;
      agent: AgentId;
      /** The agent's own id for this session (Twin-Sparrow's session id, Claude's session_id, Codex's thread id). */
      agentSession: string | null;
      /** What session.start's `resume` takes to continue this conversation later
       *  (Twin-Sparrow's session file, Claude's session id, Codex's thread id); null when it can't. */
      resume: string | null;
      model: string | null;
      cwd: string | null;
    }
  | {
      type: "turn.started";
      session: string;
      /** The user's words, when the turn comes from history (or began elsewhere). */
      request?: string;
    }
  | { type: "text.delta"; session: string; text: string }
  | { type: "thinking.delta"; session: string; text: string }
  /** `ms` is null when the agent didn't keep how long it thought (history). */
  | { type: "thinking.done"; session: string; ms: number | null }
  | {
      type: "tool.started";
      session: string;
      id: string;
      kind: ToolKind;
      /** The agent's own name for the tool (bash, Read, mcp__exa__search…). */
      name: string;
      /** What it does, in plain words: "Read", "Ran", "Searched the web for". */
      title: string;
      /** What it does it to: a path, a command, a query, a URL. */
      target: string | null;
      /** The sub-agent that ran it, or null for the main agent. */
      parent: string | null;
    }
  | { type: "tool.updated"; session: string; id: string; output: OutputPreview }
  | {
      type: "tool.finished";
      session: string;
      id: string;
      ok: boolean;
      /** One line: the first line of the output, or the error. */
      summary: string;
      output: OutputPreview;
    }
  | {
      type: "permission.requested";
      session: string;
      /** Answer with permission.answer and this id. */
      id: string;
      tool: string;
      kind: ToolKind;
      command: string | null;
      path: string | null;
      /** The agent's reason, when it gives one. */
      reason: string | null;
      /** Whether "Always allow in this project" can be honoured by this agent. */
      canRemember: boolean;
    }
  | { type: "agent.spawned"; session: string; id: string; parent: string | null; title: string }
  | {
      type: "turn.finished";
      session: string;
      ok: boolean;
      /** Why it stopped, in the agent's words (end_turn, aborted, error…). */
      stopReason: string | null;
      /** When it didn't finish, why, in words. */
      error: string | null;
      usage: TurnUsage | null;
      /** Files the turn created or changed, in order, once each. */
      changed: string[];
      /** Commands the turn ran, in order. */
      ran: string[];
    }
  | { type: "tool.output"; session: string; id: string; text: string | null }
  /** The conversation so far, as the events that would have drawn it, each
   *  with when it happened: what a reopened or reloaded chat draws first. */
  | { type: "history"; session: string; entries: HistoryEntry[] }
  | { type: "session.ended"; session: string; reason: string }
  /** The models this conversation's agent can run, for the model card; error says why there are none. */
  | { type: "models"; session: string; models: ModelChoice[]; error: string | null }
  /** The model and effort the next turn runs on. */
  | { type: "model.changed"; session: string; model: string; effort: string | null }
  /** An agent's own recent sessions, newest first (Phase 5c); error says why there are none. */
  | { type: "threads"; session: string; agent: AgentId; entries: ThreadEntry[]; error: string | null }
  | { type: "error"; session: string | null; message: string };

/** A session an agent keeps, as the sidebar lists it. */
export interface ThreadEntry {
  /** What session.start's resume takes to continue it. */
  resume: string;
  title: string;
  /** The folder it works in. */
  cwd: string;
  /** When it was last active, in milliseconds since 1970. */
  updated: number;
}

export interface HistoryEntry {
  /** When it happened, in milliseconds since 1970. */
  at: number;
  event: HostEvent;
}

export type PermissionDecision = "once" | "project" | "deny";

export type HostCommand =
  /**
   * `fork`: continue `resume` as a new session, so the original is never
   * written (the in-use guard: another process may be writing it). Claude
   * and Codex take it; Twin-Sparrow's RPC can't fork, so the app never asks.
   */
  | { type: "session.start"; session: string; agent: AgentId; cwd: string; model?: string; effort?: string; resume?: string; fork?: true }
  | { type: "prompt"; session: string; text: string }
  | { type: "abort"; session: string }
  | { type: "permission.answer"; session: string; id: string; decision: PermissionDecision; note?: string }
  | { type: "tool.output"; session: string; id: string }
  | { type: "history"; session: string }
  | { type: "session.stop"; session: string }
  | { type: "models.list"; session: string }
  | { type: "model.set"; session: string; model: string; effort: string | null }
  /** The agent's own recent sessions, answered on `session` (a channel, not a conversation). */
  | { type: "threads.list"; session: string; agent: AgentId; limit: number };

const AGENTS: readonly AgentId[] = ["twin-sparrow", "claude", "codex"];
const DECISIONS: readonly PermissionDecision[] = ["once", "project", "deny"];
const MAX_TEXT = 1_000_000;

function text(value: unknown, max = 4096): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= max;
}

/**
 * A command from the app, held to its shape; anything else is null. The app is
 * trusted, but a malformed line must fail as one error, not as a crash.
 */
export function parseCommand(value: unknown): HostCommand | null {
  if (!value || typeof value !== "object") {
    return null;
  }
  const v = value as { [key: string]: unknown };
  if (!text(v.session, 200)) {
    return null;
  }
  const session = v.session;
  switch (v.type) {
    case "session.start": {
      const agent = AGENTS.find((a) => a === v.agent);
      if (!agent || !text(v.cwd) || !v.cwd.startsWith("/")) {
        return null;
      }
      if (v.model !== undefined && !text(v.model, 200)) {
        return null;
      }
      if (v.resume !== undefined && !text(v.resume)) {
        return null;
      }
      if (v.effort !== undefined && !(typeof v.effort === "string" && EFFORTS.includes(v.effort))) {
        return null;
      }
      // A fork continues a session: it needs one, and an agent that can fork.
      if (v.fork !== undefined && (typeof v.fork !== "boolean" || (v.fork && (!v.resume || agent === "twin-sparrow")))) {
        return null;
      }
      return {
        type: "session.start",
        session,
        agent,
        cwd: v.cwd,
        ...(v.model ? { model: v.model as string } : {}),
        ...(v.effort ? { effort: v.effort as string } : {}),
        ...(v.resume ? { resume: v.resume as string } : {}),
        ...(v.fork === true ? { fork: true as const } : {}),
      };
    }
    case "prompt":
      return text(v.text, MAX_TEXT) ? { type: "prompt", session, text: v.text } : null;
    case "abort":
      return { type: "abort", session };
    case "permission.answer": {
      const decision = DECISIONS.find((d) => d === v.decision);
      if (!text(v.id, 200) || !decision) {
        return null;
      }
      if (v.note !== undefined && typeof v.note !== "string") {
        return null;
      }
      return {
        type: "permission.answer",
        session,
        id: v.id,
        decision,
        ...(typeof v.note === "string" && v.note ? { note: v.note.slice(0, 4000) } : {}),
      };
    }
    case "tool.output":
      return text(v.id, 200) ? { type: "tool.output", session, id: v.id } : null;
    case "history":
      return { type: "history", session };
    case "session.stop":
      return { type: "session.stop", session };
    case "models.list":
      return { type: "models.list", session };
    case "model.set": {
      if (typeof v.model !== "string" || !isModelId(v.model)) {
        return null;
      }
      const effort = v.effort === undefined || v.effort === null ? null : v.effort;
      if (effort !== null && !(typeof effort === "string" && EFFORTS.includes(effort))) {
        return null;
      }
      return { type: "model.set", session, model: v.model, effort: effort as string | null };
    }
    case "threads.list": {
      const agent = AGENTS.find((a) => a === v.agent);
      const limit = v.limit === undefined ? 50 : v.limit;
      if (!agent || typeof limit !== "number" || !Number.isInteger(limit) || limit < 1 || limit > 200) {
        return null;
      }
      return { type: "threads.list", session, agent, limit };
    }
    default:
      return null;
  }
}

/** The part of a tool's output a trail line carries: 12 lines or 2,000 characters. */
export function previewOutput(full: string): OutputPreview {
  const lines = full.split("\n");
  let text = lines.slice(0, 12).join("\n");
  if (text.length > 2000) {
    text = text.slice(0, 2000);
  }
  return { text, length: full.length, truncated: text.length < full.length };
}

/** The first line that says something, for a tool's summary. */
export function firstLine(full: string, max = 160): string {
  const line = full.split("\n").find((l) => l.trim().length > 0)?.trim() ?? "";
  return line.length > max ? `${line.slice(0, max - 1)}…` : line;
}
