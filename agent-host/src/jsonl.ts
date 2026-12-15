/**
 * JSON lines over a stream: whole lines only, whatever the chunks. A line that
 * isn't JSON is handed to onBad rather than thrown, so one bad line from an
 * agent can't take the host down.
 */

export class JsonLineReader {
  private buffer = "";
  private readonly onValue: (value: unknown) => void;
  private readonly onBad: (line: string) => void;

  constructor(onValue: (value: unknown) => void, onBad: (line: string) => void) {
    this.onValue = onValue;
    this.onBad = onBad;
  }

  push(chunk: string): void {
    this.buffer += chunk;
    let newline = this.buffer.indexOf("\n");
    while (newline !== -1) {
      const line = this.buffer.slice(0, newline).replace(/\r$/, "");
      this.buffer = this.buffer.slice(newline + 1);
      this.take(line);
      newline = this.buffer.indexOf("\n");
    }
  }

  /** The stream ended: a last line without a newline still counts. */
  end(): void {
    const rest = this.buffer;
    this.buffer = "";
    this.take(rest);
  }

  private take(line: string): void {
    if (!line.trim()) {
      return;
    }
    let value: unknown;
    try {
      value = JSON.parse(line);
    } catch {
      this.onBad(line);
      return;
    }
    this.onValue(value);
  }
}

export function toLine(value: unknown): string {
  return `${JSON.stringify(value)}\n`;
}
