/**
 * `node src/main.ts`: the agent host as a process. Commands on stdin, events
 * on stdout, one JSON object per line; diagnostics on stderr. The app starts
 * one per window and ends it by closing stdin.
 *
 * SUMI_TWIN_SPARROW and SUMI_CLAUDE override where the agents are found.
 */

import { ClaudeSession } from "./sessions/claude.ts";
import { TwinSparrowSession } from "./sessions/twin-sparrow.ts";
import { Host, type SessionFactory } from "./host.ts";
import { JsonLineReader, toLine } from "./jsonl.ts";

const factory: SessionFactory = (command, context) => {
  const options = { session: command.session, cwd: command.cwd, ...(command.model ? { model: command.model } : {}) };
  return command.agent === "claude" ? new ClaudeSession(options, context) : new TwinSparrowSession(options, context);
};

const host = new Host(
  factory,
  (event) => process.stdout.write(toLine(event)),
  (message) => process.stderr.write(`${message}\n`),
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
