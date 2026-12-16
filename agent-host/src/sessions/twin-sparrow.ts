/**
 * A Twin-Sparrow conversation: `tws --mode rpc`, the launcher Chief's TUI
 * uses, so credentials stay with Twin-Sparrow and the host never reads them.
 * The host speaks the documented JSON lines; it imports nothing from
 * Twin-Sparrow, so the two repositories stay independent.
 */

import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { fileURLToPath } from "node:url";
import { homedir } from "node:os";
import type { PermissionDecision } from "../events.ts";
import { JsonLineReader, toLine } from "../jsonl.ts";
import { isUnanswerableDialog, TwinSparrowNormalizer, type TwinSparrowEntry } from "../normalize/twin-sparrow.ts";
import { agentEnvironment } from "./environment.ts";
import type { AgentSession, SessionContext } from "./types.ts";

export interface TwinSparrowOptions {
  session: string;
  cwd: string;
  model?: string;
  /** Twin-Sparrow's thinking level (--thinking); its own default when unset. */
  effort?: string;
  /** A session file to continue (session.started's `resume`). */
  resume?: string;
  /** The launcher; SUMI_TWIN_SPARROW, else ~/.local/bin/tws. */
  command?: string;
  /** "user" loads Chief's extensions as the TUI does; "none" only the gate (recording, tests). */
  extensions?: "user" | "none";
  /** False for a conversation that isn't saved (recording, tests). */
  persist?: boolean;
  /** Sees every raw entry, for the recorder. */
  onEntry?: (entry: TwinSparrowEntry) => void;
}

export const GATE_EXTENSION = fileURLToPath(new URL("../../twin-sparrow/sumi-permissions.ts", import.meta.url));

export function twinSparrowCommand(): string {
  return process.env.SUMI_TWIN_SPARROW || `${homedir()}/.local/bin/tws`;
}

export class TwinSparrowSession implements AgentSession {
  private readonly options: TwinSparrowOptions;
  private readonly context: SessionContext;
  private readonly normalizer: TwinSparrowNormalizer;
  private readonly child: ChildProcessWithoutNullStreams;
  private ended = false;
  private requestId = 0;

  constructor(options: TwinSparrowOptions, context: SessionContext) {
    this.options = options;
    this.context = context;
    this.normalizer = new TwinSparrowNormalizer(options.session, options.cwd);
    const args = ["--mode", "rpc", "-e", GATE_EXTENSION];
    if (options.extensions === "none") {
      args.push("--no-extensions");
    }
    if (options.resume) {
      args.push("--session", options.resume);
    } else if (options.persist === false) {
      args.push("--no-session");
    }
    if (options.model) {
      args.push("--model", options.model);
    }
    if (options.effort) {
      args.push("--thinking", options.effort);
    }
    this.child = spawn(options.command ?? twinSparrowCommand(), args, {
      cwd: options.cwd,
      env: { ...agentEnvironment(), SUMI_AGENT_HOST: "1" },
      stdio: ["pipe", "pipe", "pipe"],
    });
    const reader = new JsonLineReader(
      (line) => this.take({ kind: "rpc", line, at: Date.now() }),
      (bad) => context.log(`twin-sparrow: not JSON: ${bad.slice(0, 200)}`),
    );
    this.child.stdout.setEncoding("utf8");
    this.child.stdout.on("data", (chunk: string) => reader.push(chunk));
    this.child.stdout.on("end", () => reader.end());
    this.child.stderr.setEncoding("utf8");
    this.child.stderr.on("data", (chunk: string) => context.log(`twin-sparrow: ${chunk.trimEnd()}`));
    // A launcher that isn't there fails the write too (EPIPE): log it, don't crash.
    this.child.stdin.on("error", (error) => context.log(`twin-sparrow: stdin: ${error.message}`));
    this.child.on("error", (error) => {
      context.emit({ type: "error", session: options.session, message: `Twin-Sparrow didn't start: ${error.message}` });
      this.finish("failed to start");
    });
    this.child.on("exit", (code, signal) => this.finish(signal ? `signal ${signal}` : `exit ${code ?? 0}`));
    this.send({ type: "get_state" });
  }

  prompt(text: string): void {
    this.take({ kind: "prompt", text, at: Date.now() });
    // During a turn Twin-Sparrow queues it as a follow-up, as the TUI does.
    this.send({ type: this.normalizer.turnInProgress ? "follow_up" : "prompt", message: text });
  }

  abort(): void {
    this.send({ type: "abort" });
  }

  answer(id: string, decision: PermissionDecision): void {
    // Twin-Sparrow keeps no allow-list, so "project" is answered as "once".
    this.send({ type: "extension_ui_response", id, confirmed: decision !== "deny" });
  }

  output(id: string): string | null {
    return this.normalizer.output(id);
  }

  history(): void {
    // Answered by a history event (TwinSparrowNormalizer.replay).
    this.send({ type: "get_messages" });
  }

  models(): void {
    // Answered by a models event (TwinSparrowNormalizer, get_available_models).
    this.send({ type: "get_available_models" });
  }

  setModel(model: string, effort: string | null): void {
    // A Twin-Sparrow model is provider/id (as session.started says it).
    const slash = model.indexOf("/");
    if (slash > 0) {
      this.send({ type: "set_model", provider: model.slice(0, slash), modelId: model.slice(slash + 1) });
    }
    if (effort) {
      this.send({ type: "set_thinking_level", level: effort });
    }
    this.context.emit({ type: "model.changed", session: this.options.session, model, effort });
  }

  stop(): void {
    if (!this.ended) {
      this.child.kill("SIGTERM");
    }
  }

  private take(entry: TwinSparrowEntry): void {
    this.options.onEntry?.(entry);
    if (entry.kind === "rpc") {
      const dialog = isUnanswerableDialog(entry.line);
      if (dialog) {
        this.send({ type: "extension_ui_response", id: dialog, cancelled: true });
      }
    }
    for (const event of this.normalizer.accept(entry)) {
      this.context.emit(event);
    }
  }

  private send(command: { [key: string]: unknown }): void {
    if (this.ended || !this.child.stdin.writable) {
      return;
    }
    // A dialog's answer carries the dialog's id; a command gets one of ours.
    if (!("id" in command)) {
      this.requestId += 1;
    }
    this.child.stdin.write(toLine("id" in command ? command : { id: `sumi-${this.requestId}`, ...command }));
  }

  private finish(reason: string): void {
    if (this.ended) {
      return;
    }
    this.ended = true;
    this.take({ kind: "exit", reason, at: Date.now() });
  }
}
