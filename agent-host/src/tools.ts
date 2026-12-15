/**
 * A tool call as one line of the trail (docs/plans/2026-12-15-chat-mode.md,
 * §2.4): its kind, what it did in plain words, and what it did it to. Both
 * agents' tool names map here; anything unknown is "other", shown by name.
 */

import type { ToolKind } from "./events.ts";

export interface ToolLine {
  kind: ToolKind;
  title: string;
  target: string | null;
  /** A file the call creates or changes, for the turn's receipt. */
  changes: string | null;
  /** A command the call runs, for the turn's receipt. */
  runs: string | null;
}

type Input = { [key: string]: unknown };

function str(input: Input, ...keys: string[]): string | null {
  for (const key of keys) {
    const value = input[key];
    if (typeof value === "string" && value.trim()) {
      return value.trim();
    }
  }
  return null;
}

function host(url: string | null): string | null {
  if (!url) {
    return null;
  }
  try {
    return new URL(url).host || url;
  } catch {
    return url;
  }
}

function line(kind: ToolKind, title: string, target: string | null, extra: Partial<ToolLine> = {}): ToolLine {
  return { kind, title, target, changes: null, runs: null, ...extra };
}

/** `mcp__server__tool` → ["server", "tool"]. */
function mcpParts(name: string): [string, string] | null {
  const match = /^mcp__(.+?)__(.+)$/.exec(name);
  return match ? [match[1], match[2]] : null;
}

export function describeTool(name: string, rawInput: unknown): ToolLine {
  const input: Input = rawInput && typeof rawInput === "object" ? (rawInput as Input) : {};
  const mcp = mcpParts(name);
  if (mcp) {
    return line("mcp", "Used", `${mcp[0]} · ${mcp[1]}`);
  }
  switch (name.toLowerCase()) {
    // Reading
    case "read":
    case "notebookread":
      return line("read", "Read", str(input, "file_path", "path", "notebook_path"));
    case "ls":
      return line("read", "Listed", str(input, "path") ?? ".");
    // Searching
    case "grep":
    case "glob":
    case "find": {
      const pattern = str(input, "pattern", "query", "glob");
      const where = str(input, "path");
      return line("search", "Searched for", pattern ? (where ? `${pattern} in ${where}` : pattern) : where);
    }
    // Changing files
    case "write": {
      const path = str(input, "file_path", "path");
      return line("edit", "Wrote", path, { changes: path });
    }
    case "edit":
    case "multiedit":
    case "notebookedit": {
      const path = str(input, "file_path", "path", "notebook_path");
      return line("edit", "Edited", path, { changes: path });
    }
    // Commands
    case "bash": {
      const command = str(input, "command");
      return line("shell", "Ran", command, { runs: command });
    }
    case "bashoutput":
      return line("shell", "Read the output of", str(input, "bash_id", "shell_id"));
    case "killshell":
    case "killbash":
      return line("shell", "Stopped", str(input, "shell_id", "bash_id"));
    // The web
    case "webfetch":
    case "web_fetch":
    case "fetch":
      return line("web", "Fetched", host(str(input, "url")));
    case "websearch":
    case "web_search":
      return line("web", "Searched the web for", str(input, "query"));
    // Other agents
    case "task":
    case "agent":
    case "subagent":
      return line("agent", "Asked an agent to", str(input, "description", "prompt"));
    default:
      return line("other", name, null);
  }
}
