/**
 * The agent host: one per window. Commands come in as JSON lines, events go
 * out as JSON lines, and each conversation is a session keyed by the app's
 * own id. Which agent runs a session is the factory's business, so the host
 * can be tested without starting one (tests/aurelian_agent_host_test.mjs).
 */

import { parseCommand, type AgentId, type HostCommand, type HostEvent } from "./events.ts";
import type { AgentSession, SessionContext } from "./sessions/types.ts";
import type { ThreadLister } from "./threads.ts";

export type StartCommand = Extract<HostCommand, { type: "session.start" }>;
export type SessionFactory = (command: StartCommand, context: SessionContext) => AgentSession;

export class Host {
  private readonly sessions = new Map<string, AgentSession>();
  private readonly factory: SessionFactory;
  private readonly emitEvent: (event: HostEvent) => void;
  private readonly log: (message: string) => void;
  private readonly lister: ThreadLister | null;

  constructor(
    factory: SessionFactory,
    emit: (event: HostEvent) => void,
    log: (message: string) => void,
    lister: ThreadLister | null = null,
  ) {
    this.factory = factory;
    this.emitEvent = emit;
    this.log = log;
    this.lister = lister;
  }

  /** One line from the app. */
  handleLine(line: string): void {
    let value: unknown;
    try {
      value = JSON.parse(line);
    } catch {
      this.emitEvent({ type: "error", session: null, message: "The host got a line that isn't JSON." });
      return;
    }
    this.handle(value);
  }

  handle(value: unknown): void {
    const command = parseCommand(value);
    if (!command) {
      const type = value && typeof value === "object" ? String((value as { type?: unknown }).type) : typeof value;
      this.emitEvent({ type: "error", session: null, message: `The host can't do "${type}" as sent.` });
      return;
    }
    if (command.type === "session.start") {
      this.start(command);
      return;
    }
    if (command.type === "threads.list") {
      this.listThreads(command.session, command.agent, command.limit);
      return;
    }
    const session = this.sessions.get(command.session);
    if (!session) {
      this.emitEvent({ type: "error", session: command.session, message: "No conversation has that id." });
      return;
    }
    switch (command.type) {
      case "prompt":
        session.prompt(command.text);
        break;
      case "abort":
        session.abort();
        break;
      case "permission.answer":
        session.answer(command.id, command.decision, command.note);
        break;
      case "tool.output":
        this.emitEvent({ type: "tool.output", session: command.session, id: command.id, text: session.output(command.id) });
        break;
      case "history":
        session.history();
        break;
      case "models.list":
        session.models();
        break;
      case "model.set":
        session.setModel(command.model, command.effort);
        break;
      case "session.stop":
        session.stop();
        break;
    }
  }

  /** An agent's own sessions, answered on the asker's channel; a failure says why, never throws. */
  private listThreads(session: string, agent: AgentId, limit: number): void {
    if (!this.lister) {
      this.emitEvent({ type: "threads", session, agent, entries: [], error: "This host lists no threads." });
      return;
    }
    this.lister(agent, limit).then(
      (entries) => this.emitEvent({ type: "threads", session, agent, entries, error: null }),
      (error: unknown) =>
        this.emitEvent({ type: "threads", session, agent, entries: [], error: error instanceof Error ? error.message : String(error) }),
    );
  }

  /** The app is going away: end every conversation. */
  stopAll(): void {
    for (const session of this.sessions.values()) {
      session.stop();
    }
  }

  private start(command: StartCommand): void {
    if (this.sessions.has(command.session)) {
      this.emitEvent({ type: "error", session: command.session, message: "A conversation with that id is already running." });
      return;
    }
    const id = command.session;
    const context: SessionContext = {
      emit: (event) => {
        if (event.type === "session.ended") {
          this.sessions.delete(id);
        }
        this.emitEvent(event);
      },
      log: (message) => this.log(`[${id}] ${message}`),
    };
    try {
      this.sessions.set(id, this.factory(command, context));
    } catch (error) {
      this.emitEvent({ type: "error", session: id, message: `The conversation didn't start: ${error instanceof Error ? error.message : String(error)}` });
    }
  }
}
