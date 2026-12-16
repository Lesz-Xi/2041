/**
 * A Codex conversation: `codex app-server`, Codex's own JSON-RPC over stdio
 * (docs/plans/2026-12-15-chat-mode.md, Phase 4b). It runs the codex the user
 * installed and signed in to; Sumi reads nothing under ~/.codex, and the
 * history of a reopened chat comes from Codex (thread/read).
 *
 * Codex asks before every command it doesn't already trust (approvalPolicy
 * "untrusted") and writes only inside the chat's folder (sandbox
 * "workspace-write"): the closest Codex comes to "asks before edits".
 */

import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import type { PermissionDecision } from "../events.ts";
import { JsonLineReader, toLine } from "../jsonl.ts";
import { codexModelChoices } from "../models.ts";
import { CodexNormalizer, isUnanswerableRequest, type CodexEntry } from "../normalize/codex.ts";
import { agentEnvironment } from "./environment.ts";
import type { AgentSession, SessionContext } from "./types.ts";

export interface CodexOptions {
  session: string;
  cwd: string;
  model?: string;
  /** The reasoning effort turns run at; Codex's default for the model when unset. */
  effort?: string;
  /** A thread to continue (session.started's `resume`: Codex's thread id). */
  resume?: string;
  /**
   * Continue `resume` as a new thread (thread/fork), leaving the original as
   * it was. Forked at the first prompt, so a chat only opened to be read
   * makes no copy.
   */
  fork?: boolean;
  /** The launcher; SUMI_CODEX, else codex on the PATH. */
  command?: string;
  /** Sees every raw entry, for the recorder. */
  onEntry?: (entry: CodexEntry) => void;
}

export function codexCommand(): string {
  return process.env.SUMI_CODEX || "codex";
}

export class CodexSession implements AgentSession {
  private readonly options: CodexOptions;
  private readonly context: SessionContext;
  private readonly normalizer: CodexNormalizer;
  private readonly child: ChildProcessWithoutNullStreams;
  private readonly pending = new Map<number, string>();
  private threadId: string | null = null;
  /** The thread params Codex starts, resumes or forks with. */
  private readonly thread: { [key: string]: unknown };
  /** Asked for thread/fork, and waiting for its answer. */
  private forking = false;
  /** What the next turns run on (the model card); Codex keeps a turn's choice for the turns after. */
  private model: string | null;
  private effort: string | null;
  /** Prompts written before Codex had its thread: sent once it has. */
  private readonly early: string[] = [];
  private ended = false;
  private requestId = 0;

  constructor(options: CodexOptions, context: SessionContext) {
    this.options = options;
    this.model = options.model ?? null;
    this.effort = options.effort ?? null;
    this.context = context;
    this.normalizer = new CodexNormalizer(options.session, options.cwd);
    this.child = spawn(options.command ?? codexCommand(), ["app-server"], {
      cwd: options.cwd,
      env: { ...agentEnvironment(), SUMI_AGENT_HOST: "1" },
      stdio: ["pipe", "pipe", "pipe"],
    });
    const reader = new JsonLineReader(
      (line) => this.receive(line),
      (bad) => context.log(`codex: not JSON: ${bad.slice(0, 200)}`),
    );
    this.child.stdout.setEncoding("utf8");
    this.child.stdout.on("data", (chunk: string) => reader.push(chunk));
    this.child.stdout.on("end", () => reader.end());
    this.child.stderr.setEncoding("utf8");
    this.child.stderr.on("data", (chunk: string) => context.log(`codex: ${chunk.trimEnd().slice(0, 500)}`));
    this.child.stdin.on("error", (error) => context.log(`codex: stdin: ${error.message}`));
    this.child.on("error", (error) => {
      context.emit({ type: "error", session: options.session, message: `Codex didn't start: ${error.message}` });
      this.finish("failed to start");
    });
    this.child.on("exit", (code, signal) => this.finish(signal ? `signal ${signal}` : `exit ${code ?? 0}`));
    this.call("initialize", { clientInfo: { name: "sumi", title: "Sumi", version: "1" }, capabilities: null });
    this.notify("initialized", undefined);
    this.thread = {
      cwd: options.cwd,
      approvalPolicy: "untrusted",
      sandbox: "workspace-write",
      ...(options.model ? { model: options.model } : {}),
    };
    if (options.resume && options.fork) {
      return; // Forked at the first prompt.
    }
    this.call(options.resume ? "thread/resume" : "thread/start", options.resume ? { threadId: options.resume, ...this.thread } : this.thread);
  }

  prompt(text: string): void {
    this.take({ kind: "prompt", text, at: Date.now() });
    if (!this.threadId) {
      this.early.push(text);
      if (this.options.resume && this.options.fork && !this.forking) {
        this.forking = true;
        this.call("thread/fork", { threadId: this.options.resume, ...this.thread, ...(this.model ? { model: this.model } : {}) });
      }
      return;
    }
    this.send(text);
  }

  private send(text: string): void {
    if (!this.threadId) {
      return;
    }
    const input = [{ type: "text", text, text_elements: [] }];
    const turn = this.normalizer.currentTurn;
    // During a turn Codex takes it as more of the same turn (turn/steer).
    if (turn) {
      this.call("turn/steer", { threadId: this.threadId, input, expectedTurnId: turn });
    } else {
      this.call("turn/start", {
        threadId: this.threadId,
        input,
        ...(this.model ? { model: this.model } : {}),
        ...(this.effort ? { effort: this.effort } : {}),
      });
    }
  }

  abort(): void {
    const turn = this.normalizer.currentTurn;
    if (this.threadId && turn) {
      this.call("turn/interrupt", { threadId: this.threadId, turnId: turn });
    }
  }

  answer(id: string, decision: PermissionDecision): void {
    const response = this.normalizer.answer(id, decision);
    if (!response) {
      this.context.emit({ type: "error", session: this.options.session, message: `No question is waiting with id ${id}.` });
      return;
    }
    this.write(response);
  }

  output(id: string): string | null {
    return this.normalizer.output(id);
  }

  history(): void {
    if (!this.threadId && !this.options.resume) {
      this.context.emit({ type: "history", session: this.options.session, entries: [] });
      return;
    }
    // Answered by a history event (CodexNormalizer.replay).
    this.call("thread/read", { threadId: this.threadId ?? this.options.resume, includeTurns: true });
  }

  models(): void {
    // Answered by a models event, from model/list (receive).
    this.call("model/list", {});
  }

  setModel(model: string, effort: string | null): void {
    // Codex takes them on the next turn/start and keeps them after.
    this.model = model;
    this.effort = effort;
    this.context.emit({ type: "model.changed", session: this.options.session, model, effort });
  }

  stop(): void {
    if (!this.ended) {
      this.child.kill("SIGTERM");
    }
  }

  private receive(value: unknown): void {
    const line = value && typeof value === "object" ? (value as { [key: string]: unknown }) : null;
    if (!line) {
      return;
    }
    // A response to one of ours: say which method it answers.
    if (line.method === undefined && typeof line.id === "number" && this.pending.has(line.id)) {
      const answers = this.pending.get(line.id);
      this.pending.delete(line.id);
      if (answers === "model/list") {
        const error = line.error && typeof line.error === "object" ? String((line.error as { message?: unknown }).message ?? "model/list failed") : null;
        this.context.emit({ type: "models", session: this.options.session, models: error ? [] : codexModelChoices(line.result), error });
        return;
      }
      const result = line.result as { thread?: { id?: unknown } } | undefined;
      if ((answers === "thread/start" || answers === "thread/resume" || answers === "thread/fork") && typeof result?.thread?.id === "string") {
        this.threadId = result.thread.id;
      }
      // A fork that failed says so (an error event); its prompts go with it,
      // and the next prompt asks again.
      if (answers === "thread/fork" && !this.threadId) {
        this.forking = false;
        this.early.length = 0;
      }
      this.take({ kind: "rpc", line: { ...line, answers }, at: Date.now() });
      if (this.threadId && this.early.length) {
        for (const text of this.early.splice(0)) {
          this.send(text);
        }
      }
      return;
    }
    const unanswerable = isUnanswerableRequest(line);
    if (unanswerable !== null) {
      this.write({ id: unanswerable, error: { code: -32601, message: "Sumi can't answer this request." } });
    }
    this.take({ kind: "rpc", line, at: Date.now() });
  }

  private take(entry: CodexEntry): void {
    this.options.onEntry?.(entry);
    for (const event of this.normalizer.accept(entry)) {
      this.context.emit(event);
    }
  }

  private call(method: string, params: unknown): void {
    this.requestId += 1;
    this.pending.set(this.requestId, method);
    this.write({ id: this.requestId, method, params });
  }

  private notify(method: string, params: unknown): void {
    this.write(params === undefined ? { method } : { method, params });
  }

  private write(message: unknown): void {
    if (this.ended || !this.child.stdin.writable) {
      return;
    }
    this.child.stdin.write(toLine(message));
  }

  private finish(reason: string): void {
    if (this.ended) {
      return;
    }
    this.ended = true;
    this.take({ kind: "exit", reason, at: Date.now() });
  }
}
