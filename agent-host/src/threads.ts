/**
 * Threads started outside Sumi (docs/plans/2026-12-15-chat-mode.md, Phase 5c):
 * each agent's own recent sessions, so the sidebar can list them and a chat
 * can continue one.
 *
 * - Claude: the Agent SDK's listSessions. Claude's code reads its own store;
 *   Sumi never opens ~/.claude.
 * - Codex: its app-server's thread/list. Likewise for ~/.codex.
 * - Twin-Sparrow: its RPC can't list sessions, so (Chief, 2026-12-16) the host
 *   reads the opening lines of each session file in its sessions folder: the
 *   header (folder, start), any name, and the first request. Never its
 *   sign-in, and never a whole transcript.
 *
 * A thread's `resume` is what session.start takes to continue it: Claude's
 * session id, Codex's thread id, Twin-Sparrow's session file.
 */

import { spawn } from "node:child_process";
import { open, readdir, stat } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import type { AgentId, ThreadEntry } from "./events.ts";
import { JsonLineReader, toLine } from "./jsonl.ts";
import { agentEnvironment } from "./sessions/environment.ts";

export const MAX_THREADS = 50;
const MAX_TITLE = 200;
/** How much of a Twin-Sparrow session file is read: its opening lines. */
const HEAD_BYTES = 64 * 1024;
const CODEX_TIMEOUT_MS = 15_000;

/** A title on one line, as long as the sidebar can use; empty when there's nothing to say. */
export function threadTitle(text: unknown): string {
  if (typeof text !== "string") {
    return "";
  }
  const line = text
    .split(/\r?\n/)
    .map((part) => part.replace(/\s+/g, " ").trim())
    .find((part) => part.length > 0) ?? "";
  return line.length > MAX_TITLE ? `${line.slice(0, MAX_TITLE - 1)}…` : line;
}

function entry(resume: unknown, title: string, cwd: unknown, updated: unknown): ThreadEntry | null {
  if (typeof resume !== "string" || !resume || resume.length > 4096) {
    return null;
  }
  if (typeof cwd !== "string" || !cwd.startsWith("/")) {
    return null;
  }
  if (typeof updated !== "number" || !Number.isFinite(updated) || updated <= 0) {
    return null;
  }
  return { resume, title: title || "Untitled", cwd, updated: Math.round(updated) };
}

/** Newest first, at most `limit`, each once. */
function newest(entries: (ThreadEntry | null)[], limit: number): ThreadEntry[] {
  const seen = new Set<string>();
  return entries
    .filter((e): e is ThreadEntry => e !== null)
    .sort((a, b) => b.updated - a.updated)
    .filter((e) => (seen.has(e.resume) ? false : (seen.add(e.resume), true)))
    .slice(0, limit);
}

// ── Claude ─────────────────────────────────────────────────────────────────

/** What listSessions gives, as threads. */
export function claudeThreadEntries(sessions: unknown, limit = MAX_THREADS): ThreadEntry[] {
  if (!Array.isArray(sessions)) {
    return [];
  }
  return newest(
    sessions.map((s) => {
      const session = s && typeof s === "object" ? (s as { [key: string]: unknown }) : {};
      const title = threadTitle(session.customTitle) || threadTitle(session.summary) || threadTitle(session.firstPrompt);
      return entry(session.sessionId, title, session.cwd, session.lastModified);
    }),
    limit,
  );
}

export async function listClaudeThreads(limit = MAX_THREADS): Promise<ThreadEntry[]> {
  const sdk = await import("@anthropic-ai/claude-agent-sdk");
  return claudeThreadEntries(await sdk.listSessions({ limit }), limit);
}

// ── Codex ──────────────────────────────────────────────────────────────────

/** What thread/list gives, as threads: a sub-agent's or an ephemeral thread isn't one. */
export function codexThreadEntries(response: unknown, limit = MAX_THREADS): ThreadEntry[] {
  const data = response && typeof response === "object" ? (response as { data?: unknown }).data : null;
  if (!Array.isArray(data)) {
    return [];
  }
  return newest(
    data.map((t) => {
      const thread = t && typeof t === "object" ? (t as { [key: string]: unknown }) : {};
      if (thread.parentThreadId || thread.ephemeral === true) {
        return null;
      }
      const title = threadTitle(thread.name) || threadTitle(thread.preview);
      // Codex keeps seconds.
      const updated = typeof thread.updatedAt === "number" ? thread.updatedAt * 1000 : null;
      return entry(thread.id, title, thread.cwd, updated);
    }),
    limit,
  );
}

/** Asks a short-lived `codex app-server` for its threads, newest activity first. */
export function listCodexThreads(limit = MAX_THREADS, command = process.env.SUMI_CODEX || "codex"): Promise<ThreadEntry[]> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, ["app-server"], { env: { ...agentEnvironment(), SUMI_AGENT_HOST: "1" }, stdio: ["pipe", "pipe", "ignore"] });
    let settled = false;
    const finish = (result: ThreadEntry[] | Error): void => {
      if (settled) {
        return;
      }
      settled = true;
      clearTimeout(timer);
      child.stdin.end();
      child.kill();
      if (result instanceof Error) {
        reject(result);
      } else {
        resolve(result);
      }
    };
    const timer = setTimeout(() => finish(new Error("Codex didn't list its threads in time")), CODEX_TIMEOUT_MS);
    child.on("error", (error) => finish(error));
    child.on("exit", () => finish(new Error("Codex ended before listing its threads")));
    const reader = new JsonLineReader(
      (value) => {
        const message = value as { id?: unknown; result?: unknown; error?: { message?: unknown } };
        if (message.id === 1 && message.result !== undefined) {
          child.stdin.write(toLine({ method: "initialized" }));
          child.stdin.write(toLine({ id: 2, method: "thread/list", params: { limit, sortKey: "updated_at", sortDirection: "desc" } }));
        } else if (message.id === 2) {
          if (message.error) {
            finish(new Error(String(message.error.message ?? "thread/list failed")));
          } else {
            finish(codexThreadEntries(message.result, limit));
          }
        }
      },
      () => {},
    );
    child.stdout.setEncoding("utf8");
    child.stdout.on("data", (chunk: string) => reader.push(chunk));
    child.stdin.write(toLine({ id: 1, method: "initialize", params: { clientInfo: { name: "sumi", title: "Sumi", version: "1" }, capabilities: null } }));
  });
}

// ── Twin-Sparrow ───────────────────────────────────────────────────────────

/** A user message's words, as Twin-Sparrow writes them: a string, or text parts. */
function messageText(content: unknown): string {
  if (typeof content === "string") {
    return content;
  }
  if (Array.isArray(content)) {
    return content
      .map((part) => (part && typeof part === "object" && (part as { type?: unknown }).type === "text" ? (part as { text?: unknown }).text : ""))
      .filter((text): text is string => typeof text === "string")
      .join(" ");
  }
  return "";
}

/** A session file's opening lines as a thread: its header's folder, any name, the first request. */
export function twinSparrowThreadEntry(path: string, head: string, modifiedMs: number): ThreadEntry | null {
  const lines = head.split("\n");
  // The last line of a partial read may be cut short; it is only used if whole.
  let header: { [key: string]: unknown } | null = null;
  let name = "";
  let first = "";
  for (const line of lines) {
    if (!line.trim()) {
      continue;
    }
    let value: { [key: string]: unknown };
    try {
      value = JSON.parse(line) as { [key: string]: unknown };
    } catch {
      continue;
    }
    if (!header) {
      if (value.type !== "session") {
        return null;
      }
      header = value;
      continue;
    }
    if (value.type === "session_info") {
      name = threadTitle(value.name);
    } else if (!first && value.type === "message") {
      const message = value.message && typeof value.message === "object" ? (value.message as { [key: string]: unknown }) : {};
      if (message.role === "user") {
        first = threadTitle(messageText(message.content));
      }
    }
  }
  // No name and no request: an empty session, or one opened without a prompt
  // (Twin-Sparrow's own list says "(no messages)"). Not a thread to continue.
  if (!header || !(name || first)) {
    return null;
  }
  return entry(path, name || first, header.cwd, modifiedMs);
}

export function twinSparrowSessionsDirectory(): string {
  return process.env.SUMI_TWIN_SPARROW_SESSIONS || join(homedir(), ".twin-sparrow", "agent", "sessions");
}

async function readHead(path: string): Promise<string> {
  const file = await open(path, "r");
  try {
    const buffer = Buffer.alloc(HEAD_BYTES);
    const { bytesRead } = await file.read(buffer, 0, HEAD_BYTES, 0);
    return buffer.subarray(0, bytesRead).toString("utf8");
  } finally {
    await file.close();
  }
}

/** The newest session files, by when they were last written, read only as far as their opening lines. */
export async function listTwinSparrowThreads(limit = MAX_THREADS, root = twinSparrowSessionsDirectory()): Promise<ThreadEntry[]> {
  let folders: string[];
  try {
    folders = (await readdir(root, { withFileTypes: true })).filter((d) => d.isDirectory()).map((d) => join(root, d.name));
  } catch {
    return [];
  }
  const files: { path: string; modified: number }[] = [];
  for (const folder of folders) {
    let names: string[] = [];
    try {
      names = (await readdir(folder)).filter((name) => name.endsWith(".jsonl"));
    } catch {
      continue;
    }
    for (const name of names) {
      const path = join(folder, name);
      try {
        const info = await stat(path);
        if (info.isFile() && info.size > 0) {
          files.push({ path, modified: info.mtimeMs });
        }
      } catch {
        // Gone since the listing: skip it.
      }
    }
  }
  files.sort((a, b) => b.modified - a.modified);
  const entries: (ThreadEntry | null)[] = [];
  for (const file of files) {
    if (entries.filter(Boolean).length >= limit) {
      break;
    }
    try {
      entries.push(twinSparrowThreadEntry(file.path, await readHead(file.path), file.modified));
    } catch {
      // Unreadable: skip it.
    }
  }
  return newest(entries, limit);
}

/** The lister for an agent, as the host asks for it. */
export type ThreadLister = (agent: AgentId, limit: number) => Promise<ThreadEntry[]>;

export const listThreads: ThreadLister = (agent, limit) => {
  switch (agent) {
    case "claude":
      return listClaudeThreads(limit);
    case "codex":
      return listCodexThreads(limit);
    case "twin-sparrow":
      return listTwinSparrowThreads(limit);
  }
};
