/**
 * The environment an agent starts with: the host's own, minus the markers of
 * any agent session the host itself was started from. Started from a Claude
 * Code session (a terminal inside one, or a test run by one), the host would
 * otherwise hand those markers on: the child `claude` would think it was a
 * sub-session, and its socket and token would let any command an agent runs
 * talk to the parent session. Provider settings (API keys, Bedrock, models)
 * are left alone: they are the user's choice.
 */

const SESSION_MARKERS = new Set([
  "CLAUDECODE",
  "CLAUDE_PID",
  "CLAUDE_AGENT_SDK_VERSION",
  "CLAUDE_CODE_ENTRYPOINT",
  "CLAUDE_CODE_EXECPATH",
  "CLAUDE_CODE_SESSION_ID",
  "CLAUDE_CODE_SESSION_ATTENDED",
  "CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS",
  "CLAUDE_CODE_STARTER_READS_FOLDER_SETTINGS",
]);
const SESSION_MARKER_PREFIXES = ["CLAUDE_CODE_CHILD_", "CLAUDE_CODE_MESSAGING_"];

export function isSessionMarker(name: string): boolean {
  return SESSION_MARKERS.has(name) || SESSION_MARKER_PREFIXES.some((prefix) => name.startsWith(prefix));
}

export function agentEnvironment(base: NodeJS.ProcessEnv = process.env): { [name: string]: string } {
  const env: { [name: string]: string } = {};
  for (const [name, value] of Object.entries(base)) {
    if (value !== undefined && !isSessionMarker(name)) {
      env[name] = value;
    }
  }
  return env;
}
