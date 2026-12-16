/**
 * A Claude conversation through the Claude Agent SDK, run on the `claude`
 * Chief installed and signed in to himself (docs/plans/2026-12-15-chat-mode.md,
 * §4: Sumi offers no claude.ai login and reads no credentials).
 *
 * The prompt is a stream, so one query() serves the whole conversation.
 * Permission mode is "default", so every question reaches canUseTool and goes
 * to the user as permission.requested; nothing is approved by a classifier
 * behind their back. "Always allow in this project" returns Claude's own
 * suggested rules, which Claude writes to its settings: Sumi keeps no second
 * permission store.
 */

import { getSessionMessages, query } from "@anthropic-ai/claude-agent-sdk";
import type { CanUseTool, EffortLevel, PermissionResult, PermissionUpdate, Query, SDKUserMessage } from "@anthropic-ai/claude-agent-sdk";
import { homedir } from "node:os";
import type { PermissionDecision } from "../events.ts";
import { claudeModelChoices } from "../models.ts";
import { ClaudeNormalizer, type ClaudeEntry } from "../normalize/claude.ts";
import { agentEnvironment } from "./environment.ts";
import type { AgentSession, SessionContext } from "./types.ts";

export interface ClaudeOptions {
  session: string;
  cwd: string;
  model?: string;
  /** A session id to continue (session.started's `resume`). */
  resume?: string;
  /** Continue `resume` as a new session (its own id), leaving the original as it was. */
  fork?: boolean;
  /** How hard Claude works at each turn; the composer's effort. Claude's default when unset or not Claude's. */
  effort?: string;
  /** The `claude` executable; SUMI_CLAUDE, else ~/.local/bin/claude. */
  executable?: string;
  /** True loads no settings, hooks or CLAUDE.md and saves nothing (recording, tests). */
  isolated?: boolean;
  /** Sees every raw entry, for the recorder. */
  onEntry?: (entry: ClaudeEntry) => void;
}

const CLAUDE_EFFORTS: readonly string[] = ["low", "medium", "high", "xhigh", "max"];

/** An effort Claude takes (another agent's, like "minimal", isn't). */
function isClaudeEffort(effort: string | null | undefined): effort is EffortLevel {
  return typeof effort === "string" && CLAUDE_EFFORTS.includes(effort);
}

export function claudeExecutable(): string {
  return process.env.SUMI_CLAUDE || `${homedir()}/.local/bin/claude`;
}

/** User messages for query(), one at a time, until the conversation ends. */
class PromptStream implements AsyncIterable<SDKUserMessage> {
  private readonly waiting: SDKUserMessage[] = [];
  private wake: (() => void) | null = null;
  private closed = false;

  push(text: string): void {
    this.waiting.push({ type: "user", message: { role: "user", content: text }, parent_tool_use_id: null });
    this.wake?.();
  }

  close(): void {
    this.closed = true;
    this.wake?.();
  }

  async *[Symbol.asyncIterator](): AsyncIterator<SDKUserMessage> {
    while (true) {
      const next = this.waiting.shift();
      if (next) {
        yield next;
        continue;
      }
      if (this.closed) {
        return;
      }
      await new Promise<void>((resolve) => {
        this.wake = resolve;
      });
      this.wake = null;
    }
  }
}

interface PendingPermission {
  resolve: (result: PermissionResult) => void;
  suggestions: PermissionUpdate[] | undefined;
}

export class ClaudeSession implements AgentSession {
  private readonly options: ClaudeOptions;
  private readonly context: SessionContext;
  private readonly normalizer: ClaudeNormalizer;
  private readonly prompts = new PromptStream();
  private readonly abortController = new AbortController();
  private readonly pending = new Map<string, PendingPermission>();
  private readonly conversation: Query;
  private ended = false;

  constructor(options: ClaudeOptions, context: SessionContext) {
    this.options = options;
    this.context = context;
    this.normalizer = new ClaudeNormalizer(options.session);
    this.conversation = query({
      prompt: this.prompts,
      options: {
        cwd: options.cwd,
        pathToClaudeCodeExecutable: options.executable ?? claudeExecutable(),
        includePartialMessages: true,
        permissionMode: "default",
        canUseTool: this.canUseTool,
        thinking: { type: "adaptive", display: "summarized" },
        abortController: this.abortController,
        env: agentEnvironment(),
        stderr: (data: string) => context.log(`claude: ${data.trimEnd()}`),
        ...(options.model ? { model: options.model } : {}),
        ...(options.resume ? { resume: options.resume } : {}),
        // A new session id; session.started (after the first prompt) says it.
        ...(options.resume && options.fork ? { forkSession: true } : {}),
        ...(isClaudeEffort(options.effort) ? { effort: options.effort } : {}),
        ...(options.isolated ? { settingSources: [], persistSession: false } : {}),
      },
    });
    void this.run();
  }

  prompt(text: string): void {
    this.take({ kind: "prompt", text, at: Date.now() });
    this.prompts.push(text);
  }

  models(): void {
    const session = this.options.session;
    this.conversation.supportedModels().then(
      (models) => this.context.emit({ type: "models", session, models: claudeModelChoices(models), error: null }),
      (error: unknown) => this.context.emit({ type: "models", session, models: [], error: error instanceof Error ? error.message : String(error) }),
    );
  }

  setModel(model: string, effort: string | null): void {
    const session = this.options.session;
    const change = async (): Promise<void> => {
      await this.conversation.setModel(model);
      if (isClaudeEffort(effort)) {
        await this.conversation.applyFlagSettings({ effortLevel: effort });
      }
    };
    change().then(
      () => this.context.emit({ type: "model.changed", session, model, effort }),
      (error: unknown) => this.context.emit({ type: "error", session, message: `The model didn't change: ${error instanceof Error ? error.message : String(error)}` }),
    );
  }

  abort(): void {
    this.denyAll("Stopped.");
    this.conversation.interrupt().catch((error: unknown) => this.context.log(`claude: interrupt failed: ${String(error)}`));
  }

  answer(id: string, decision: PermissionDecision, note?: string): void {
    const pending = this.pending.get(id);
    if (!pending) {
      this.context.emit({ type: "error", session: this.options.session, message: `No question is waiting with id ${id}.` });
      return;
    }
    this.pending.delete(id);
    if (decision === "deny") {
      pending.resolve({ behavior: "deny", message: note ? `The user didn't allow this: ${note}` : "The user didn't allow this." });
    } else if (decision === "project" && pending.suggestions?.length) {
      pending.resolve({ behavior: "allow", updatedPermissions: pending.suggestions });
    } else {
      pending.resolve({ behavior: "allow" });
    }
  }

  output(id: string): string | null {
    return this.normalizer.output(id);
  }

  history(): void {
    // Claude's own code reads its session store; Sumi never opens ~/.claude.
    const session = this.options.session;
    const resume = this.options.resume;
    if (!resume) {
      this.context.emit({ type: "history", session, entries: [] });
      return;
    }
    getSessionMessages(resume, { dir: this.options.cwd })
      .then((messages) => this.context.emit({ type: "history", session, entries: this.normalizer.replay(messages) }))
      .catch((error: unknown) => {
        this.context.log(`claude: history: ${error instanceof Error ? error.message : String(error)}`);
        this.context.emit({ type: "history", session, entries: [] });
      });
  }

  stop(): void {
    this.denyAll("The conversation ended.");
    this.prompts.close();
    this.abortController.abort();
  }

  private readonly canUseTool: CanUseTool = (toolName, input, options) =>
    new Promise<PermissionResult>((resolve) => {
      const id = options.toolUseID;
      this.pending.set(id, { resolve, suggestions: options.suggestions });
      options.signal.addEventListener("abort", () => {
        if (this.pending.delete(id)) {
          resolve({ behavior: "deny", message: "Stopped.", interrupt: true });
        }
      });
      this.take({
        kind: "permission",
        id,
        toolName,
        input,
        reason: options.decisionReason ?? null,
        blockedPath: options.blockedPath ?? null,
        canRemember: Boolean(options.suggestions?.length),
        at: Date.now(),
      });
    });

  private async run(): Promise<void> {
    let reason = "done";
    try {
      for await (const message of this.conversation) {
        this.take({ kind: "sdk", message, at: Date.now() });
      }
    } catch (error) {
      reason = this.abortController.signal.aborted ? "stopped" : "error";
      if (reason === "error") {
        this.take({ kind: "error", message: `Claude: ${error instanceof Error ? error.message : String(error)}`, at: Date.now() });
      }
    } finally {
      this.ended = true;
      this.denyAll("The conversation ended.");
      this.take({ kind: "end", reason, at: Date.now() });
    }
  }

  private denyAll(message: string): void {
    for (const [id, pending] of this.pending) {
      this.pending.delete(id);
      pending.resolve({ behavior: "deny", message });
    }
  }

  private take(entry: ClaudeEntry): void {
    if (this.ended && entry.kind !== "end") {
      return;
    }
    this.options.onEntry?.(entry);
    for (const event of this.normalizer.accept(entry)) {
      this.context.emit(event);
    }
  }
}
