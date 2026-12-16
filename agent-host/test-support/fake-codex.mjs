#!/usr/bin/env node
// A stand-in for `codex app-server`, for tests/aurelian_agent_host_test.mjs:
// it answers the session's JSON-RPC requests with made-up threads, so
// CodexSession can be driven without Codex. Every request it receives goes to
// stderr, which the session passes on to its log.
import { createInterface } from "node:readline";

const out = (value) => process.stdout.write(`${JSON.stringify(value)}\n`);
const log = (value) => process.stderr.write(`fake ${JSON.stringify(value)}\n`);

const lines = createInterface({ input: process.stdin });
lines.on("line", (line) => {
  const message = JSON.parse(line);
  if (typeof message.method !== "string" || message.id === undefined) {
    return; // A notification (initialized) or an answer.
  }
  log({ method: message.method, params: message.params ?? null });
  const thread = (id) => ({ thread: { id, turns: [] }, model: "fake-model" });
  switch (message.method) {
    case "thread/start":
      out({ id: message.id, result: thread("thread-new") });
      break;
    case "thread/resume":
    case "thread/read":
      out({ id: message.id, result: thread(message.params.threadId) });
      break;
    case "thread/fork":
      out({ id: message.id, result: thread("thread-fork") });
      break;
    default:
      out({ id: message.id, result: {} });
  }
});
