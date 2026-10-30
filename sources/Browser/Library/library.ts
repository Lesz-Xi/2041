/* 2041 Library: the arcs Twin-Sparrow keeps in its session index
   (~/.twin-sparrow/agent/session-library.json, version 1).

   Native reads the index off the main thread and hands it here as text;
   this page validates it (an index is data another program wrote), lists
   the arcs newest first, and asks native to close on Esc. Native paints
   the ground; ink comes from tokens.css. Search, the reading pane and the
   arc actions arrive with the full surface (plan P5). */

type ArcKind = "arc" | "greeting" | "command-only" | "empty";

interface LibraryArc {
  id: string;
  path: string;
  cwd: string;
  project: string;
  name?: string;
  created: string;
  modified: string;
  prompts: number;
  messages: number;
  kind: ArcKind;
  recall: {
    goal?: string;
    goalSource?: string;
    lastAsk?: string;
    lastReply?: string;
    files: string[];
  };
  note?: string;
  searchText: string;
  removedAt?: string;
}

/** What the page can say about the index, and nothing it cannot. */
type IndexState =
  | { kind: "waiting" }
  | { kind: "missing" }
  | { kind: "unreadable"; reason: string }
  | { kind: "newer" }
  | { kind: "corrupt" }
  | { kind: "ready"; arcs: LibraryArc[]; dropped: number };

interface LibraryAppearance {
  theme: string;
  zoom: number;
  hairlines: boolean;
  /** Height of the window header's lane, which the page leaves clear. */
  lane: number;
}

const LIBRARY_VERSION = 1;
const ARC_KINDS: readonly string[] = ["arc", "greeting", "command-only", "empty"];
const THEMES: readonly string[] = ["light", "dark", "graphite", "carbon"];

function isString(value: unknown): value is string {
  return typeof value === "string";
}

function isOptionalString(value: unknown): boolean {
  return value === undefined || typeof value === "string";
}

function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/** One entry of the index, checked field by field; the index contract is Twin-Sparrow's LibraryEntry. */
function isLibraryArc(value: unknown): value is LibraryArc {
  if (typeof value !== "object" || value === null) return false;
  const arc = value as Record<string, unknown>;
  const recall = arc.recall as Record<string, unknown> | null | undefined;
  return (
    isString(arc.id) &&
    isString(arc.path) &&
    isString(arc.cwd) &&
    isString(arc.project) &&
    isString(arc.created) &&
    isString(arc.modified) &&
    isFiniteNumber(arc.prompts) &&
    isFiniteNumber(arc.messages) &&
    isString(arc.kind) &&
    ARC_KINDS.includes(arc.kind) &&
    isString(arc.searchText) &&
    isOptionalString(arc.name) &&
    isOptionalString(arc.note) &&
    isOptionalString(arc.removedAt) &&
    typeof recall === "object" &&
    recall !== null &&
    Array.isArray(recall.files) &&
    recall.files.every(isString) &&
    isOptionalString(recall.goal) &&
    isOptionalString(recall.lastAsk) &&
    isOptionalString(recall.lastReply)
  );
}

/**
 * Reads the index text. Invalid entries are dropped and counted, never
 * shown; removed arcs (in the holding folder) are left out; newest first.
 */
function parseLibraryIndex(raw: string): IndexState {
  let data: unknown;
  try {
    data = JSON.parse(raw);
  } catch {
    return { kind: "corrupt" };
  }
  if (typeof data !== "object" || data === null) return { kind: "corrupt" };
  const index = data as Record<string, unknown>;
  if (isFiniteNumber(index.version) && index.version > LIBRARY_VERSION) {
    return { kind: "newer" };
  }
  if (index.version !== LIBRARY_VERSION || !Array.isArray(index.entries)) {
    return { kind: "corrupt" };
  }
  const valid = index.entries.filter(isLibraryArc);
  const arcs = valid
    .filter((arc) => !arc.removedAt)
    // ISO timestamps sort lexically.
    .sort((a, b) => (a.modified < b.modified ? 1 : a.modified > b.modified ? -1 : 0));
  return { kind: "ready", arcs, dropped: index.entries.length - valid.length };
}

/** A name Chief gave it, else the goal it set out with. */
function arcTitle(arc: LibraryArc): string {
  return arc.name || arc.recall.goal || "No prompt";
}

/** The second line: where it left off, or what kind of nothing it holds. */
function arcRecallLine(arc: LibraryArc): string {
  if (arc.kind === "greeting") return "Greeting only";
  if (arc.prompts === 0) return "No prompt";
  return arc.recall.lastAsk || arc.recall.lastReply || "";
}

/** Compact age, as /resume shows it: now, 7m, 3h, 2d, 3w, 4mo, 1y. */
function arcAge(modified: string, now: Date): string {
  const time = new Date(modified).getTime();
  if (Number.isNaN(time)) return "";
  const minutes = Math.floor((now.getTime() - time) / 60000);
  if (minutes < 1) return "now";
  if (minutes < 60) return `${minutes}m`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours}h`;
  const days = Math.floor(hours / 24);
  if (days < 7) return `${days}d`;
  if (days < 30) return `${Math.floor(days / 7)}w`;
  if (days < 365) return `${Math.floor(days / 30)}mo`;
  return `${Math.floor(days / 365)}y`;
}

/** The status line for a state; empty when the list speaks for itself. */
function statusText(state: IndexState): string {
  switch (state.kind) {
    case "waiting":
      return "";
    case "missing":
      return "No library index yet. Run “twin-sparrow library index” once to build it.";
    case "unreadable":
      return `The library index could not be read: ${state.reason}`;
    case "newer":
      return "This library index was written by a newer Twin-Sparrow. Update 2041 to read it.";
    case "corrupt":
      return "The library index is damaged. Run “twin-sparrow library index” to rebuild it.";
    case "ready":
      return state.arcs.length === 0 ? "No arcs yet." : "";
  }
}

function countText(state: IndexState): string {
  if (state.kind !== "ready") return "";
  const n = state.arcs.length;
  return `${n.toLocaleString("en-US")} arc${n === 1 ? "" : "s"}`;
}

/** Only the four themes the tokens define; anything else reads as dark. */
function themeToken(theme: unknown): string {
  return isString(theme) && THEMES.includes(theme) ? theme : "dark";
}

// Exposed for node tests, which load this file without a DOM.
(globalThis as Record<string, unknown>).AurelianLibraryModel = {
  parseLibraryIndex,
  isLibraryArc,
  arcTitle,
  arcRecallLine,
  arcAge,
  statusText,
  countText,
  themeToken,
};

interface LibraryMessage {
  action: "ready" | "close";
}

function postToNative(message: LibraryMessage): void {
  const handlers = (window as unknown as {
    webkit?: { messageHandlers?: { library?: { postMessage(body: unknown): void } } };
  }).webkit?.messageHandlers;
  handlers?.library?.postMessage(message);
}

function renderArcs(list: HTMLElement, arcs: readonly LibraryArc[], now: Date): void {
  const fragment = document.createDocumentFragment();
  for (const arc of arcs) {
    const row = document.createElement("li");
    row.className = arc.kind === "arc" ? "arc" : "arc arc--quiet";
    const title = document.createElement("span");
    title.className = "arc-title";
    title.textContent = arcTitle(arc);
    const recall = document.createElement("span");
    recall.className = "arc-recall";
    recall.textContent = arcRecallLine(arc);
    const age = document.createElement("time");
    age.className = "arc-age";
    age.dateTime = arc.modified;
    age.textContent = arcAge(arc.modified, now);
    row.append(title, age, recall);
    fragment.append(row);
  }
  list.replaceChildren(fragment);
}

function boot(): void {
  const root = document.documentElement;
  const count = document.getElementById("count");
  const status = document.getElementById("status");
  const list = document.getElementById("arcs");
  if (!count || !status || !list) return;

  let state: IndexState = { kind: "waiting" };
  const show = (next: IndexState): void => {
    state = next;
    count.textContent = countText(state);
    status.textContent = statusText(state);
    status.hidden = status.textContent === "";
    renderArcs(list, state.kind === "ready" ? state.arcs : [], new Date());
  };

  (window as unknown as Record<string, unknown>).AurelianLibrary = {
    setAppearance(appearance: LibraryAppearance): void {
      root.dataset.theme = themeToken(appearance.theme);
      root.dataset.hairlines = appearance.hairlines ? "on" : "off";
      const zoom = isFiniteNumber(appearance.zoom) && appearance.zoom > 0 ? appearance.zoom : 1;
      root.style.setProperty("--sb-zoom", String(zoom));
      const lane = isFiniteNumber(appearance.lane) && appearance.lane > 0 ? appearance.lane : 0;
      root.style.setProperty("--lib-lane", `${lane}px`);
    },
    setIndex(raw: string): void {
      show(isString(raw) ? parseLibraryIndex(raw) : { kind: "corrupt" });
    },
    setIndexState(kind: string, reason?: string): void {
      if (kind === "missing") show({ kind: "missing" });
      else if (kind === "newer") show({ kind: "newer" });
      else if (kind === "corrupt") show({ kind: "corrupt" });
      else show({ kind: "unreadable", reason: isString(reason) && reason ? reason : "unknown error" });
    },
    focus(): void {
      document.getElementById("library")?.focus();
    },
  };

  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && !event.isComposing) {
      event.preventDefault();
      postToNative({ action: "close" });
    }
  });
  show(state);
  postToNative({ action: "ready" });
}

if (typeof document !== "undefined") {
  boot();
}
