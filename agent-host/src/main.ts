/**
 * `node src/main.ts`: the agent host as a process. Commands on stdin, events
 * on stdout, one JSON object per line; diagnostics on stderr. The app starts
 * one for all its chats (iTermAgentHost) and ends it by closing stdin.
 *
 * SUMI_TWIN_SPARROW and SUMI_CLAUDE override where the agents are found.
 */

import { TwinSparrowSession } from "./sessions/twin-sparrow.ts";
import { Host, type SessionFactory } from "./host.ts";
import { CodexSession } from "./sessions/codex.ts";
import { JsonLineReader, toLine } from "./jsonl.ts";
import { listThreads } from "./threads.ts";

// The Claude Agent SDK is a dependency (npm ci in agent-host); Twin-Sparrow
// needs nothing installed. Loaded here, a missing SDK fails Claude's
// conversations with a reason rather than the host.
const claude = await import("./sessions/claude.ts").catch((error: unknown) => {
  process.stderr.write(`Claude is unavailable: ${error instanceof Error ? error.message : String(error)}\n`);
  return null;
});

const factory: SessionFactory = (command, context) => {
  const options = {
    session: command.session,
    cwd: command.cwd,
    ...(command.model ? { model: command.model } : {}),
    ...(command.effort ? { effort: command.effort } : {}),
    ...(command.resume ? { resume: command.resume } : {}),
  };
  if (command.agent === "twin-sparrow") {
    return new TwinSparrowSession(options, context);
  }
  // Twin-Sparrow never forks (parseCommand refuses it); the others can.
  const fork = command.fork ? { fork: true } : {};
  if (command.agent === "codex") {
    return new CodexSession({ ...options, ...fork }, context);
  }
  if (!claude) {
    throw new Error("the Claude Agent SDK isn't installed (run npm ci in agent-host)");
  }
  return new claude.ClaudeSession({ ...options, ...fork }, context);
};

const host = new Host(
  factory,
  (event) => process.stdout.write(toLine(event)),
  (message) => process.stderr.write(`${message}\n`),
  listThreads,
);

const commands = new JsonLineReader(
  (value) => host.handle(value),
  (line) => host.handleLine(line),
);
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk: string) => commands.push(chunk));
process.stdin.on("end", () => {
  commands.end();
  host.stopAll();
  setTimeout(() => process.exit(0), 2000).unref();
});
for (const signal of ["SIGTERM", "SIGINT"] as const) {
  process.on(signal, () => {
    host.stopAll();
    setTimeout(() => process.exit(0), 1000).unref();
  });
}
