/** One running agent conversation, whichever agent it is. */

import type { HostEvent, PermissionDecision } from "../events.ts";

export interface AgentSession {
  /** Send what the user wrote. During a turn it waits for that turn to end. */
  prompt(text: string): void;
  /** Stop the turn in progress (esc). */
  abort(): void;
  /** Answer a permission.requested event. */
  answer(id: string, decision: PermissionDecision, note?: string): void;
  /** A tool's full output, kept here so it never fills the transcript. */
  output(id: string): string | null;
  /** Emit the conversation so far as one history event. */
  history(): void;
  /** Emit the models its agent can run, as one models event (the model card). */
  models(): void;
  /** Run the next turns on `model`, at `effort` when it takes one; answered with model.changed. */
  setModel(model: string, effort: string | null): void;
  /** End the conversation and its process. */
  stop(): void;
}

export interface SessionContext {
  emit(event: HostEvent): void;
  /** Diagnostics for the host's log (stderr), never shown as chat. */
  log(message: string): void;
}
