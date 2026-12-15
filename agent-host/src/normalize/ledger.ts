/**
 * What a turn did, for its receipt (files changed, commands run), and every
 * tool's full output, kept in the host so the page can ask for it when a line
 * is expanded. Outputs are bounded so a long conversation can't grow without
 * limit: the oldest go first.
 */

import type { ToolLine } from "../tools.ts";

const MAX_OUTPUTS = 400;
const MAX_OUTPUT_CHARS = 2_000_000;

export class TurnLedger {
  changed: string[] = [];
  ran: string[] = [];
  private readonly outputs = new Map<string, string>();

  startTurn(): void {
    this.changed = [];
    this.ran = [];
  }

  recordCall(line: ToolLine): void {
    if (line.changes && !this.changed.includes(line.changes)) {
      this.changed.push(line.changes);
    }
    if (line.runs) {
      this.ran.push(line.runs);
    }
  }

  keepOutput(id: string, text: string): void {
    this.outputs.delete(id);
    this.outputs.set(id, text.length > MAX_OUTPUT_CHARS ? text.slice(0, MAX_OUTPUT_CHARS) : text);
    while (this.outputs.size > MAX_OUTPUTS) {
      const oldest = this.outputs.keys().next().value;
      if (oldest === undefined) {
        break;
      }
      this.outputs.delete(oldest);
    }
  }

  output(id: string): string | null {
    return this.outputs.get(id) ?? null;
  }
}

/** Text from a tool result in either agent's shape: a string, or content blocks. */
export function resultText(result: unknown): string {
  if (typeof result === "string") {
    return result;
  }
  if (Array.isArray(result)) {
    return result
      .map((block) => {
        if (typeof block === "string") {
          return block;
        }
        if (block && typeof block === "object") {
          const b = block as { type?: unknown; text?: unknown };
          if (b.type === "text" && typeof b.text === "string") {
            return b.text;
          }
          if (b.type === "image") {
            return "[image]";
          }
        }
        return "";
      })
      .filter(Boolean)
      .join("\n");
  }
  if (result && typeof result === "object") {
    const r = result as { content?: unknown; output?: unknown };
    if (r.content !== undefined) {
      return resultText(r.content);
    }
    if (typeof r.output === "string") {
      return r.output;
    }
  }
  return "";
}
