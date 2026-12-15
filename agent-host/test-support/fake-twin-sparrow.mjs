#!/usr/bin/env node
// A stand-in for `tws --mode rpc`, for tests/aurelian_agent_host_test.mjs: it
// speaks Twin-Sparrow's RPC lines from a script, so the real host process can
// be driven end to end without a model. Everything it receives, and how it
// was started, goes to stderr, which the host passes on to its own log.
import { createInterface } from "node:readline";

const out = (value) => process.stdout.write(`${JSON.stringify(value)}\n`);
const log = (value) => process.stderr.write(`fake ${JSON.stringify(value)}\n`);

log({ argv: process.argv.slice(2), CLAUDECODE: process.env.CLAUDECODE ?? null, token: process.env.CLAUDE_CODE_MESSAGING_TOKEN ?? null, host: process.env.SUMI_AGENT_HOST ?? null });

const lines = createInterface({ input: process.stdin });
lines.on("line", (line) => {
  const command = JSON.parse(line);
  log({ received: command });
  switch (command.type) {
    case "get_state":
      out({ id: command.id, type: "response", command: "get_state", success: true, data: { sessionId: "fake-session", model: { provider: "fake", id: "model-1" } } });
      break;
    case "prompt":
      out({ id: command.id, type: "response", command: "prompt", success: true });
      out({ type: "agent_start" });
      out({ type: "tool_execution_start", toolCallId: "t1", toolName: "bash", args: { command: "echo hi" } });
      out({ type: "extension_ui_request", id: "d1", method: "confirm", title: "sumi.permission", message: JSON.stringify({ tool: "bash", toolCallId: "t1", input: { command: "echo hi" } }) });
      out({ type: "extension_ui_request", id: "d2", method: "select", title: "Another extension", options: ["a", "b"] });
      break;
    case "extension_ui_response":
      if (command.id === "d1") {
        const allowed = command.confirmed === true;
        out({ type: "tool_execution_end", toolCallId: "t1", toolName: "bash", isError: !allowed, result: { content: [{ type: "text", text: allowed ? "hi\n" : "Blocked" }] } });
        out({ type: "message_update", assistantMessageEvent: { type: "text_delta", contentIndex: 0, delta: allowed ? "It said hi." : "Not run." } });
        out({ type: "message_end", message: { role: "assistant", stopReason: "stop", usage: { input: 3, output: 4, cacheRead: 0, cacheWrite: 0, cost: { total: 0 } } } });
        out({ type: "agent_end" });
      }
      break;
    default:
      break;
  }
});
lines.on("close", () => process.exit(0));
process.on("SIGTERM", () => process.exit(0));
