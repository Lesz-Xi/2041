/* 2041 Library: the arcs Twin-Sparrow keeps in its session index
   (~/.twin-sparrow/agent/session-library.json, version 1).

   It opens where you are: native passes the active tab's folder, and the
   page shows that folder's arcs (by path, not name), grouped by day, with
   quiet arcs (greetings, bare commands) folded to a count. Tab switches to
   all projects. Native reads the index off the main thread and hands it
   here as text; the page validates it, since another program wrote it.
   Native paints the ground; ink comes from tokens.css. Plan §5.1a. */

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
  /** The session file's size; the index always writes it, older readers may not. */
  sizeBytes?: number;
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
const THEMES: readonly string[] = ["sumi", "light", "dark", "graphite", "carbon"];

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
    (arc.sizeBytes === undefined || isFiniteNumber(arc.sizeBytes)) &&
    typeof recall === "object" &&
    recall !== null &&
    Array.isArray(recall.files) &&
    recall.files.every(isString) &&
    isOptionalString(recall.goal) &&
    isOptionalString(recall.goalSource) &&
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

function countText(count: number): string {
  return `${count.toLocaleString("en-US")} arc${count === 1 ? "" : "s"}`;
}

/** Only the four themes the tokens define; anything else reads as dark. */
function themeToken(theme: unknown): string {
  return isString(theme) && THEMES.includes(theme) ? theme : "dark";
}

function trimSlashes(path: string): string {
  return path.length > 1 ? path.replace(/\/+$/, "") : path;
}

/** A folder holds the arcs started in it or anywhere below it: by path, never by name. */
function inFolder(arc: LibraryArc, root: string): boolean {
  const folder = trimSlashes(root);
  return arc.cwd === folder || arc.cwd.startsWith(`${folder}/`);
}

function folderName(path: string): string {
  const parts = trimSlashes(path).split("/");
  return parts[parts.length - 1] || path;
}

/** The home folder as ~, the way the sidebar writes paths. */
function displayPath(path: string, home: string): string {
  const folder = trimSlashes(path);
  const base = trimSlashes(home);
  if (base && base !== "/" && (folder === base || folder.startsWith(`${base}/`))) {
    return `~${folder.slice(base.length)}`;
  }
  return folder;
}

/**
 * Other folders that carry the scope's name (a project that moved, or a
 * copy), largest first. Each count is what choosing that folder shows: its
 * arcs and its subfolders' (the scope's own rule). A same-name folder
 * inside another one is part of it, not a second entry.
 */
function sameNameFolders(
  arcs: readonly LibraryArc[],
  root: string,
): { folder: string; count: number }[] {
  const name = folderName(root);
  const candidates = [
    ...new Set(
      arcs
        .filter((arc) => !inFolder(arc, root) && folderName(arc.cwd) === name)
        .map((arc) => trimSlashes(arc.cwd)),
    ),
  ];
  const outermost = candidates.filter(
    (folder) => !candidates.some((other) => other !== folder && folder.startsWith(`${other}/`)),
  );
  return outermost
    .map((folder) => ({ folder, count: arcs.filter((arc) => inFolder(arc, folder)).length }))
    .sort((a, b) => b.count - a.count || a.folder.localeCompare(b.folder));
}

interface DayGroup {
  key: string;
  label: string;
  /** Arcs worth coming back to, newest first. */
  arcs: LibraryArc[];
  /** Greetings, bare commands and empty arcs: folded to a count. */
  quiet: LibraryArc[];
}

const MONTHS = [
  "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December",
];
const DAY_MS = 86_400_000;

function startOfDay(date: Date): number {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
}

/**
 * Today, Yesterday, This week, then one group per month (with the year once
 * it is not this year), in local time. Expects arcs newest first and keeps
 * that order inside each group.
 */
function dayGroups(arcs: readonly LibraryArc[], now: Date): DayGroup[] {
  const today = startOfDay(now);
  const groups: DayGroup[] = [];
  const byKey = new Map<string, DayGroup>();
  for (const arc of arcs) {
    const when = new Date(arc.modified);
    if (Number.isNaN(when.getTime())) continue;
    // Rounded: a daylight-saving day is 23 or 25 hours long.
    const daysAgo = Math.round((today - startOfDay(when)) / DAY_MS);
    let key: string;
    let label: string;
    if (daysAgo <= 0) {
      key = "today";
      label = "Today";
    } else if (daysAgo === 1) {
      key = "yesterday";
      label = "Yesterday";
    } else if (daysAgo < 7) {
      key = "week";
      label = "This week";
    } else {
      key = `${when.getFullYear()}-${when.getMonth()}`;
      label = MONTHS[when.getMonth()] + (when.getFullYear() === now.getFullYear() ? "" : ` ${when.getFullYear()}`);
    }
    let group = byKey.get(key);
    if (!group) {
      group = { key, label, arcs: [], quiet: [] };
      byKey.set(key, group);
      groups.push(group);
    }
    (arc.kind === "arc" ? group.arcs : group.quiet).push(arc);
  }
  return groups;
}

function quietText(count: number): string {
  return `${count} quiet`;
}

/**
 * What the arrow keys walk, in screen order: each day's arcs, then its quiet
 * line, then (when that line is open) its quiet arcs. Keys are stable across
 * renders: an arc by its path, a quiet line by its day.
 */
type NavItem =
  | { kind: "arc"; key: string; path: string }
  | { kind: "quiet"; key: string; day: string }
  | { kind: "tidy"; key: string };

function navItems(groups: readonly DayGroup[], openQuiet: ReadonlySet<string>): NavItem[] {
  const items: NavItem[] = [];
  const arcItem = (arc: LibraryArc): NavItem => ({ kind: "arc", key: `arc:${arc.path}`, path: arc.path });
  for (const group of groups) {
    for (const arc of group.arcs) items.push(arcItem(arc));
    if (group.quiet.length > 0) {
      items.push({ kind: "quiet", key: `quiet:${group.key}`, day: group.key });
      if (openQuiet.has(group.key)) for (const arc of group.quiet) items.push(arcItem(arc));
    }
  }
  return items;
}

/** The index `delta` steps from `current`, held at the ends; from nothing, the first or last. */
function moveIndex(count: number, current: number, delta: number): number {
  if (count === 0) return -1;
  if (current < 0) return delta < 0 ? count - 1 : 0;
  return Math.max(0, Math.min(count - 1, current + delta));
}

/**
 * What to select: the first preferred key still on screen (the arc you were
 * on, or the tab's own arc), else the first arc, else the first line.
 */
function pickSelection(items: readonly NavItem[], preferred: readonly (string | null)[]): string | null {
  const keys = new Set(items.map((item) => item.key));
  for (const key of preferred) if (key && keys.has(key)) return key;
  return (items.find((item) => item.kind === "arc") ?? items[0])?.key ?? null;
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : String(n);
}

/** Today, Yesterday, else "Oct 28" (with the year once it is not this year). */
function dayWord(date: Date, now: Date): string {
  const daysAgo = Math.round((startOfDay(now) - startOfDay(date)) / DAY_MS);
  if (daysAgo <= 0) return "Today";
  if (daysAgo === 1) return "Yesterday";
  const month = MONTHS[date.getMonth()].slice(0, 3);
  return `${month} ${date.getDate()}${date.getFullYear() === now.getFullYear() ? "" : ` ${date.getFullYear()}`}`;
}

function clock(date: Date): string {
  return `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

function sizeText(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

const GOAL_SOURCES: Record<string, string> = {
  "first-prompt": "first prompt",
  compaction: "compaction",
  "opening-command": "opening command",
};

/** The reading pane, from the index alone: nothing in it is generated. */
interface ArcDetails {
  folder: string;
  title: string;
  /** "Today 13:48 → 14:12 · 9 prompts · 1.2 MB" */
  facts: string;
  goal?: string;
  /** Where the goal came from, so it can be weighed. */
  goalSource?: string;
  leftOff: { who: "You" | "Twin"; text: string }[];
  /** At most three: the index keeps the last three files an arc changed. */
  files: string[];
  note?: string;
}

function arcDetails(arc: LibraryArc, now: Date, home: string): ArcDetails {
  const created = new Date(arc.created);
  const modified = new Date(arc.modified);
  const parts: string[] = [];
  if (!Number.isNaN(created.getTime()) && !Number.isNaN(modified.getTime())) {
    const start = `${dayWord(created, now)} ${clock(created)}`;
    const end = startOfDay(created) === startOfDay(modified) ? clock(modified) : `${dayWord(modified, now)} ${clock(modified)}`;
    parts.push(start === `${dayWord(modified, now)} ${clock(modified)}` ? start : `${start} → ${end}`);
  }
  parts.push(`${arc.prompts} prompt${arc.prompts === 1 ? "" : "s"}`);
  if (isFiniteNumber(arc.sizeBytes) && arc.sizeBytes >= 0) parts.push(sizeText(arc.sizeBytes));
  const leftOff: ArcDetails["leftOff"] = [];
  if (arc.recall.lastAsk) leftOff.push({ who: "You", text: arc.recall.lastAsk });
  if (arc.recall.lastReply) leftOff.push({ who: "Twin", text: arc.recall.lastReply });
  const source = arc.recall.goalSource ? GOAL_SOURCES[arc.recall.goalSource] : undefined;
  const title = arcTitle(arc);
  // Unnamed, the title is the goal; the section would only repeat it.
  const goal = arc.recall.goal && arc.recall.goal !== title ? arc.recall.goal : undefined;
  return {
    folder: displayPath(arc.cwd, home),
    title,
    facts: parts.join(" · "),
    ...(goal ? { goal } : {}),
    ...(goal && source ? { goalSource: source } : {}),
    leftOff,
    files: arc.recall.files.slice(-3),
    ...(arc.note ? { note: arc.note } : {}),
  };
}

/** Search terms: words, or "a phrase" in quotes; matched without case. */
function queryTerms(query: string): string[] {
  const terms: string[] = [];
  const pattern = /"([^"]*)"|(\S+)/g;
  let match: RegExpExecArray | null;
  while ((match = pattern.exec(query)) !== null) {
    const term = (match[1] ?? match[2] ?? "").trim().toLowerCase();
    if (term) terms.push(term);
  }
  return terms;
}

/** Every term in what you would recall an arc by: name, goal, prompts, last exchange, note, files, project. */
function matchesTerms(arc: LibraryArc, terms: readonly string[]): boolean {
  if (terms.length === 0) return true;
  const said = [arc.name, arc.recall.goal, arc.searchText, arc.recall.lastAsk, arc.recall.lastReply, arc.note, arc.project, ...arc.recall.files]
    .filter(isString)
    .join("\n")
    .toLowerCase();
  return terms.every((term) => said.includes(term));
}

function noMatchText(query: string, scoped: boolean): string {
  return `No arc mentions “${query.trim()}”${scoped ? "; Tab searches every project." : "."}`;
}

/** Tidy's thresholds (plan §5.5): heavy is over 20 MB; idle is untouched for 30 days. */
const HEAVY_BYTES = 20 * 1024 * 1024;
const IDLE_DAYS = 30;
const TIDY_NOTE = "Kept 30 days, then moved to the Trash.";

interface TidyGroups {
  /** Greetings, bare commands and empty arcs, newest first: chosen to start with. */
  nothing: LibraryArc[];
  /** Real arcs over 20 MB and idle 30 days or more, largest first: left for you to choose. */
  heavy: LibraryArc[];
}

/** What Tidy offers, from what the index records. An arc open in a tab is never offered. */
function tidyGroups(arcs: readonly LibraryArc[], now: Date, live: ReadonlySet<string>): TidyGroups {
  const idleBefore = now.getTime() - IDLE_DAYS * DAY_MS;
  const closed = arcs.filter((arc) => !live.has(arc.path));
  return {
    nothing: closed.filter((arc) => arc.kind !== "arc"),
    heavy: closed
      .filter((arc) => arc.kind === "arc" && (arc.sizeBytes ?? 0) > HEAVY_BYTES && new Date(arc.modified).getTime() <= idleBefore)
      .sort((a, b) => (b.sizeBytes ?? 0) - (a.sizeBytes ?? 0)),
  };
}

/** The list's last line when there is something to tidy, else "". */
function tidyLineText(groups: TidyGroups): string {
  const nothing = groups.nothing.length;
  if (nothing > 0) return `${nothing.toLocaleString("en-US")} ${nothing === 1 ? "arc holds" : "arcs hold"} nothing · Tidy`;
  const heavy = groups.heavy.length;
  return heavy > 0 ? `${heavy.toLocaleString("en-US")} heavy, idle ${heavy === 1 ? "arc" : "arcs"} · Tidy` : "";
}

/** Tidy's action: exactly what it removes. */
function removeText(arcs: readonly LibraryArc[]): string {
  if (arcs.length === 0) return "Nothing chosen";
  return `Remove ${countText(arcs.length)} · ${sizeText(arcs.reduce((sum, arc) => sum + (arc.sizeBytes ?? 0), 0))}`;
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
  inFolder,
  folderName,
  displayPath,
  sameNameFolders,
  dayGroups,
  quietText,
  navItems,
  moveIndex,
  pickSelection,
  arcDetails,
  queryTerms,
  matchesTerms,
  noMatchText,
  tidyGroups,
  tidyLineText,
  removeText,
};

/**
 * What the page asks of native. Native checks every path against the
 * library's folders and every text against its limits before acting.
 */
interface LibraryMessage {
  action: "ready" | "close" | "resume" | "reveal" | "rename" | "note" | "remove" | "restore";
  path?: string;
  /** Remove and restore: one arc, or Tidy's batch. */
  paths?: string[];
  name?: string;
  text?: string;
  /** Matches the answer (actionResult) to the request. */
  request?: number;
}

function postToNative(message: LibraryMessage): void {
  const handlers = (window as unknown as {
    webkit?: { messageHandlers?: { library?: { postMessage(body: unknown): void } } };
  }).webkit?.messageHandlers;
  handlers?.library?.postMessage(message);
}

/** A row: title, recall line, and on the right its age (or, in Tidy's heavy group, its size). */
function arcRow(arc: LibraryArc, now: Date, key: string, live: boolean, aside?: string): HTMLElement {
  const row = document.createElement("li");
  row.className = (arc.kind === "arc" ? "arc" : "arc arc--quiet") + (live ? " arc--live" : "");
  row.setAttribute("role", "option");
  row.setAttribute("aria-selected", "false");
  row.dataset.key = key;
  const title = document.createElement("span");
  title.className = "arc-title";
  title.textContent = arcTitle(arc);
  const recall = document.createElement("span");
  recall.className = "arc-recall";
  recall.textContent = live ? `Open in a tab · ${arcRecallLine(arc)}` : arcRecallLine(arc);
  const age = document.createElement("time");
  age.className = "arc-age";
  age.dateTime = arc.modified;
  age.textContent = aside ?? arcAge(arc.modified, now);
  row.append(title, age, recall);
  return row;
}

function paneText(className: string, text: string): HTMLElement {
  const p = document.createElement("p");
  p.className = className;
  p.textContent = text;
  return p;
}

/** One section of the reading pane: a label, an optional provenance word, its content. */
function paneSection(label: string, provenance: string | undefined, body: HTMLElement[]): HTMLElement {
  const section = document.createElement("section");
  section.className = "reading-section";
  const heading = document.createElement("h3");
  heading.className = "reading-label";
  heading.textContent = provenance ? `${label} · ${provenance}` : label;
  section.append(heading, ...body);
  return section;
}

function textButton(className: string, label: string, onClick: () => void): HTMLButtonElement {
  const button = document.createElement("button");
  button.type = "button";
  button.tabIndex = -1;
  button.className = className;
  button.textContent = label;
  button.addEventListener("click", onClick);
  return button;
}

/** The page's view of where it is: one folder (scope), or every project. */
interface LibraryScope {
  root: string;
  home: string;
}

/** A native request awaiting its answer; `label` is how notices name it (“Title”, or "311 arcs"). */
type PendingAction = { kind: "rename" | "note" | "remove" | "restore"; paths: string[]; label: string };

const UNDO_MS = 6000;
const NOTICE_MS = 2500;
// Native's limits (iTermSessionLibraryActions), shown as the editors' own.
const NAME_LIMIT = 200;
const NOTE_LIMIT = 2000;

function boot(): void {
  const root = document.documentElement;
  const byId = (id: string): HTMLElement | null => document.getElementById(id);
  const library = byId("library");
  const list = byId("list");
  const queryBox = byId("query") as HTMLInputElement | null;
  const title = byId("title");
  const path = byId("path");
  const count = byId("count");
  const hint = byId("hint");
  const status = byId("status");
  const notice = byId("notice");
  const groupsBox = byId("groups");
  const elsewhere = byId("elsewhere");
  const pane = byId("reading");
  const tidyAction = byId("tidyAction") as HTMLButtonElement | null;
  if (!library || !list || !queryBox || !title || !path || !count || !hint || !status || !notice || !groupsBox || !elsewhere || !pane || !tidyAction) return;

  let index: IndexState = { kind: "waiting" };
  let scope: LibraryScope | null = null;
  // Tab's switch to every project; each open (setScope) starts from the folder again.
  let showAll = false;
  const openQuiet = new Set<string>();
  // The selection, by key ("arc:<path>" or "quiet:<day>"), so it outlives renders.
  let selected: string | null = null;
  // The tab's own arc, preferred when the Library opens.
  let activeArc: string | null = null;
  // For ~ in paths, whatever the scope.
  let home = "";
  // Arcs open in a tab (announced by their TUI): Resume goes there; Remove waits.
  let live = new Set<string>();
  let terms: string[] = [];
  // From the last render: what the keys walk, and where each item is drawn.
  let items: NavItem[] = [];
  const drawn = new Map<string, HTMLElement>();
  const arcsByPath = new Map<string, LibraryArc>();
  const quietCounts = new Map<string, number>();
  // Inline editing in the pane, and native requests awaiting an answer.
  let editing: "name" | "note" | null = null;
  const requests = new Map<number, PendingAction>();
  let nextRequest = 1;
  // Where focus goes back to when an editor closes: the search box or the list.
  let editReturn: HTMLElement = queryBox;
  // Tidy (§5.5): the scope's candidates and which are chosen, by path. Fresh
  // means the choice is the default one (everything that holds nothing).
  let tidy: { chosen: Set<string>; fresh: boolean; returnTo: string | null } | null = null;
  // The last removal (one arc or a batch), undoable for a few seconds.
  let undo: { held: string[]; originals: string[]; label: string } | null = null;
  let undoTimer: ReturnType<typeof setTimeout> | null = null;
  let noticeTimer: ReturnType<typeof setTimeout> | null = null;
  // Where the selection goes once a removed line leaves the index, and the
  // line it returns to once an undone one is back. Each waits for the index.
  let landing: { from: string; to: string | null } | null = null;
  let returning: string | null = null;

  const setStatus = (text: string): void => {
    status.textContent = text;
    status.hidden = text === "";
  };

  let noticeShown = { text: "", error: false, undoable: false };
  const showNotice = (text: string, options: { error?: boolean; undoable?: boolean } = {}): void => {
    noticeShown = { text, error: options.error === true, undoable: options.undoable === true };
    if (noticeTimer) clearTimeout(noticeTimer);
    noticeTimer = null;
    notice.replaceChildren();
    notice.hidden = text === "";
    notice.className = options.error ? "library-notice library-notice--error" : "library-notice";
    if (!text) return;
    const words = document.createElement("span");
    words.textContent = text;
    notice.append(words);
    if (options.undoable) notice.append(textButton("notice-undo", "Undo", () => undoRemoval()));
    if (!options.error) {
      noticeTimer = setTimeout(() => showNotice(""), options.undoable ? UNDO_MS : NOTICE_MS);
    }
  };

  const currentItem = (): NavItem | undefined => items.find((candidate) => candidate.key === selected);
  const currentArc = (): LibraryArc | undefined => {
    const item = currentItem();
    return item?.kind === "arc" ? arcsByPath.get(item.path) : undefined;
  };

  const send = (kind: PendingAction["kind"], paths: string[], label: string, extra: Partial<LibraryMessage> = {}): void => {
    const request = nextRequest++;
    requests.set(request, { kind, paths, label });
    const target = kind === "remove" || kind === "restore" ? { paths } : { path: paths[0] };
    postToNative({ action: kind, ...target, request, ...extra });
  };
  const pending = (arcPath: string): boolean => [...requests.values()].some((asked) => asked.paths.includes(arcPath));

  const resume = (arc: LibraryArc): void => {
    // Native goes to its tab when it is open, or resumes it in a new one, and closes the Library.
    postToNative({ action: "resume", path: arc.path });
  };

  const remove = (arc: LibraryArc): void => {
    // Once is enough: the line stays until the index catches up.
    if (pending(arc.path)) return;
    if (live.has(arc.path)) {
      showNotice("It is open in a tab; close it there to remove it.", { error: true });
      return;
    }
    const arcItems = items.filter((item) => item.kind === "arc");
    const from = `arc:${arc.path}`;
    const at = arcItems.findIndex((item) => item.key === from);
    landing = { from, to: (arcItems[at + 1] ?? arcItems[at - 1])?.key ?? null };
    const label = `“${arcTitle(arc)}”`;
    send("remove", [arc.path], label);
    showNotice(`Removing ${label}…`);
  };

  function undoRemoval(): void {
    if (!undo) return;
    const { held, originals, label } = undo;
    undo = null;
    if (undoTimer) clearTimeout(undoTimer);
    returning = `arc:${originals[0]}`;
    send("restore", held, label);
    showNotice(`Restoring ${label}…`);
  }

  const finishEdit = (value: string | null): void => {
    const arc = currentArc();
    const kind = editing;
    editing = null;
    const before = (kind === "name" ? arc?.name : arc?.note) ?? "";
    if (arc && kind && value !== null && value.trim() !== before.trim()) {
      if (kind === "name") send("rename", [arc.path], `“${arcTitle(arc)}”`, { name: value });
      else send("note", [arc.path], `“${arcTitle(arc)}”`, { text: value });
      showNotice("Saving…");
    }
    drawPane();
    editReturn.focus();
  };

  const startEditing = (kind: "name" | "note"): void => {
    if (tidy || !currentArc()) return;
    editReturn = document.activeElement === queryBox ? queryBox : groupsBox;
    editing = kind;
    drawPane();
  };

  /**
   * An inline editor: Enter or leaving it saves, Esc cancels; keys stay with
   * it meanwhile. The window losing focus is not leaving it: the editor waits.
   */
  const editor = (className: string, value: string, placeholder: string, limit: number): HTMLInputElement => {
    const input = document.createElement("input");
    input.type = "text";
    input.className = className;
    input.value = value;
    input.placeholder = placeholder;
    input.maxLength = limit;
    input.spellcheck = false;
    input.addEventListener("keydown", (event) => {
      if (event.isComposing) return;
      event.stopPropagation();
      if (event.key === "Enter") {
        event.preventDefault();
        finishEdit(input.value);
      } else if (event.key === "Escape") {
        event.preventDefault();
        finishEdit(null);
      } else if (event.metaKey && event.key.toLowerCase() === "r") {
        // ⌘R is the menu's Reset for the terminal behind; here it is nothing.
        event.preventDefault();
      }
    });
    input.addEventListener("blur", () => {
      if (editing !== null && document.hasFocus()) finishEdit(input.value);
    });
    return input;
  };

  /** The reading pane for the selection: what the index holds, then what you can do. */
  const drawPane = (): void => {
    pane.replaceChildren();
    const item = currentItem();
    if (item?.kind === "quiet") {
      pane.append(paneText("reading-quiet", `${quietText(quietCounts.get(item.day) ?? 0)}: greetings and commands with no prompt after them. Enter opens them.`));
      return;
    }
    if (item?.kind === "tidy") {
      pane.append(paneText("reading-quiet", "Tidy shows what to remove before anything moves: the arcs that hold nothing, and heavy ones left idle a month. Enter opens it."));
      return;
    }
    const arc = currentArc();
    if (!arc) return;
    const details = arcDetails(arc, new Date(), home);
    const isLive = live.has(arc.path);
    pane.append(paneText("reading-folder", details.folder));
    let focusTarget: HTMLInputElement | null = null;
    if (editing === "name") {
      focusTarget = editor("reading-title-edit", arc.name ?? "", details.title, NAME_LIMIT);
      pane.append(focusTarget);
    } else {
      const heading = document.createElement("h2");
      heading.className = "reading-title";
      heading.textContent = details.title;
      pane.append(heading);
    }
    pane.append(paneText("reading-facts", details.facts));
    if (details.goal) pane.append(paneSection("Goal", details.goalSource, [paneText("reading-goal", details.goal)]));
    if (details.leftOff.length > 0) {
      pane.append(paneSection("Left off", undefined, details.leftOff.map(({ who, text }) => {
        const line = document.createElement("p");
        line.className = "reading-line";
        const speaker = document.createElement("span");
        speaker.className = "reading-who";
        speaker.textContent = who;
        const said = document.createElement("span");
        said.textContent = text;
        line.append(speaker, said);
        return line;
      })));
    }
    if (details.files.length > 0) {
      pane.append(paneSection("Files", undefined, details.files.map((file) => paneText("reading-file", file))));
    }
    if (editing === "note") {
      focusTarget = editor("reading-note-edit", arc.note ?? "", "A line to remember it by", NOTE_LIMIT);
      pane.append(paneSection("Note", undefined, [focusTarget]));
    } else if (details.note) {
      pane.append(paneSection("Note", undefined, [paneText("reading-note", details.note)]));
    }
    if (tidy) {
      // In Tidy the pane is for review; the choice is made in the list.
      pane.append(paneText("reading-tidy", tidy.chosen.has(arc.path) ? "In the removal. Space leaves it out." : "Not in the removal. Space adds it."));
      return;
    }
    const actions = document.createElement("div");
    actions.className = "reading-actions";
    actions.append(
      textButton("reading-action reading-action--primary", isLive ? "Go to its tab ↵" : "Resume ↵", () => resume(arc)),
      textButton("reading-action", "Rename ⌘R", () => startEditing("name")),
      textButton("reading-action", arc.note ? "Edit note N" : "Add a note N", () => startEditing("note")),
      textButton("reading-action", "Reveal", () => postToNative({ action: "reveal", path: arc.path })),
    );
    const removeButton = textButton("reading-action", "Remove ⌘⌫", () => remove(arc));
    if (isLive) {
      removeButton.disabled = true;
      removeButton.title = "Open in a tab; close it there to remove it.";
    }
    actions.append(removeButton);
    pane.append(actions);
    focusTarget?.focus();
  };

  /**
   * Marks the selected line; touches two lines, not the list. In Tidy the
   * line you are on is a hairline cursor, since the band means chosen.
   */
  const mark = (key: string | null, reveal: "nearest" | "center" | null): void => {
    const cursorClass = tidy ? "is-cursor" : "is-selected";
    const before = selected ? drawn.get(selected) : undefined;
    if (before) {
      before.classList.remove(cursorClass);
      if (!tidy) before.setAttribute("aria-selected", "false");
    }
    selected = key;
    const after = key ? drawn.get(key) : undefined;
    if (after) {
      after.classList.add(cursorClass);
      if (!tidy) after.setAttribute("aria-selected", "true");
      if (after.id) {
        queryBox.setAttribute("aria-activedescendant", after.id);
        groupsBox.setAttribute("aria-activedescendant", after.id);
      }
      if (reveal) after.scrollIntoView({ block: reveal });
    }
  };

  /** Moves the selection and fills the pane for it; an editor closes when the arc changes. */
  const select = (key: string | null, reveal: "nearest" | "center" | null): void => {
    if (key !== selected) editing = null;
    mark(key, reveal);
    drawPane();
  };

  const render = (preferred: readonly (string | null)[], reveal: "nearest" | "center" | null): void => {
    const now = new Date();
    groupsBox.replaceChildren();
    elsewhere.replaceChildren();
    drawn.clear();
    arcsByPath.clear();
    quietCounts.clear();
    items = [];
    if (index.kind !== "ready") {
      tidy = null;
      queryBox.hidden = false;
      tidyAction.hidden = true;
      title.textContent = "Library";
      path.textContent = "";
      count.textContent = "";
      hint.textContent = "";
      setStatus(statusText(index));
      select(null, null);
      return;
    }
    const all = index.arcs;
    const here = scope;
    let scoped = here !== null && !showAll;
    let arcs = scoped && here ? all.filter((arc) => inFolder(arc, here.root)) : all;
    let scopeNotice = "";
    if (scoped && here && arcs.length === 0) {
      scopeNotice = `No arcs in ${displayPath(here.root, here.home)} yet; showing all projects.`;
      scoped = false;
      arcs = all;
    }
    title.textContent = scoped && here ? folderName(here.root) : "All projects";
    path.textContent = scoped && here ? displayPath(here.root, here.home) : "";
    hint.textContent = here ? (scoped ? "Tab · all projects" : "Tab · this folder") : "";
    queryBox.hidden = tidy !== null;
    tidyAction.hidden = tidy === null;
    groupsBox.setAttribute("aria-multiselectable", String(tidy !== null));
    let rowId = 0;
    const draw = (element: HTMLElement, key: string, selectOnClick = true): HTMLElement => {
      element.id = `item-${rowId++}`;
      drawn.set(key, element);
      if (selectOnClick) {
        element.addEventListener("click", () => {
          focusList();
          if (tidy) toggleChosen(key);
          else select(key, null);
        });
      }
      return element;
    };

    if (tidy) {
      // Tidy: the scope's candidates in two groups; the band marks what is chosen.
      const current = tidy;
      const groups = tidyGroups(arcs, now, live);
      const offered = [...groups.nothing, ...groups.heavy];
      if (current.fresh) {
        current.chosen = new Set(groups.nothing.map((arc) => arc.path));
        current.fresh = false;
      }
      // Only what is still offered stays chosen: an arc removed or opened meanwhile drops out.
      for (const chosenPath of [...current.chosen]) {
        if (!offered.some((arc) => arc.path === chosenPath)) current.chosen.delete(chosenPath);
      }
      const chosenArcs = offered.filter((arc) => current.chosen.has(arc.path));
      tidyAction.textContent = chosenArcs.length > 0 ? `${removeText(chosenArcs)} ⌘⌫` : removeText(chosenArcs);
      tidyAction.disabled = chosenArcs.length === 0;
      count.textContent = "Esc · back";
      setStatus(scopeNotice || (offered.length === 0 ? "Nothing to tidy here." : TIDY_NOTE));
      const groupOf = (label: string, members: readonly LibraryArc[], aside: (arc: LibraryArc) => string | undefined): void => {
        if (members.length === 0) return;
        const section = document.createElement("section");
        section.className = "day";
        const heading = document.createElement("h2");
        heading.className = "day-label";
        heading.textContent = `${label} · ${members.length.toLocaleString("en-US")}`;
        const ol = document.createElement("ol");
        ol.className = "arcs";
        for (const arc of members) {
          arcsByPath.set(arc.path, arc);
          const key = `arc:${arc.path}`;
          const row = draw(arcRow(arc, now, key, false, aside(arc)), key);
          const chosen = current.chosen.has(arc.path);
          if (chosen) row.classList.add("is-chosen");
          row.setAttribute("aria-selected", String(chosen));
          ol.append(row);
        }
        section.append(heading, ol);
        groupsBox.append(section);
      };
      groupOf("Nothing to come back to", groups.nothing, () => undefined);
      groupOf("Heavy and idle", groups.heavy, (arc) => sizeText(arc.sizeBytes ?? 0));
      items = offered.map((arc): NavItem => ({ kind: "arc", key: `arc:${arc.path}`, path: arc.path }));
    } else {
      const found = arcs.filter((arc) => matchesTerms(arc, terms));
      count.textContent = countText(found.length);
      setStatus(scopeNotice || (terms.length > 0 && found.length === 0 ? noMatchText(queryBox.value, scoped) : statusText(index)));

      const groups = dayGroups(found, now);
      items = navItems(groups, openQuiet);
      for (const group of groups) {
        const section = document.createElement("section");
        section.className = "day";
        const label = document.createElement("h2");
        label.className = "day-label";
        label.textContent = group.label;
        section.append(label);
        const listOf = (members: readonly LibraryArc[], className: string): HTMLElement => {
          const ol = document.createElement("ol");
          ol.className = className;
          for (const arc of members) {
            arcsByPath.set(arc.path, arc);
            const key = `arc:${arc.path}`;
            const row = draw(arcRow(arc, now, key, live.has(arc.path)), key);
            row.addEventListener("dblclick", () => resume(arc));
            ol.append(row);
          }
          return ol;
        };
        if (group.arcs.length > 0) section.append(listOf(group.arcs, "arcs"));
        if (group.quiet.length > 0) {
          quietCounts.set(group.key, group.quiet.length);
          const open = openQuiet.has(group.key);
          const key = `quiet:${group.key}`;
          const toggle = textButton("quiet-toggle", quietText(group.quiet.length), () => toggleQuiet(group.key, key));
          toggle.setAttribute("aria-expanded", String(open));
          section.append(draw(toggle, key));
          if (open) section.append(listOf(group.quiet, "arcs arcs--quiet"));
        }
        groupsBox.append(section);
      }

      // After the last group, when there is something to tidy: one quiet line, a stop of its own.
      const tidyLine = terms.length === 0 ? tidyLineText(tidyGroups(arcs, now, live)) : "";
      if (tidyLine) {
        elsewhere.append(draw(textButton("elsewhere-link tidy-link", tidyLine, () => enterTidy()), "tidy", false));
        items.push({ kind: "tidy", key: "tidy" });
      }
      if (scoped && here && terms.length === 0) {
        const current = here;
        for (const { folder, count: n } of sameNameFolders(all, current.root)) {
          const more = textButton("elsewhere-link", `${n.toLocaleString("en-US")} more in ${displayPath(folder, current.home)}`, () => {
            scope = { root: folder, home: current.home };
            openQuiet.clear();
            render([], null);
            list.scrollTop = 0;
          });
          elsewhere.append(more);
        }
      }
    }
    const editingKey = editing ? selected : null;
    // The old lines are gone; nothing is marked yet.
    selected = null;
    const next = pickSelection(items, preferred);
    if (editingKey !== null && next === editingKey) {
      // Typing goes on: the pane, and what is in its editor, are left as they are.
      mark(next, reveal);
    } else {
      editing = null;
      select(next, reveal);
    }
  };

  function toggleQuiet(day: string, key: string): void {
    if (openQuiet.has(day)) openQuiet.delete(day);
    else openQuiet.add(day);
    render([key], "nearest");
  }

  const focusList = (): void => {
    groupsBox.focus({ preventScroll: true });
  };

  /** Tidy: in or out of the removal, and the cursor goes there. */
  const toggleChosen = (key: string): void => {
    if (!tidy || !key.startsWith("arc:")) return;
    const arcPath = key.slice("arc:".length);
    if (tidy.chosen.has(arcPath)) tidy.chosen.delete(arcPath);
    else tidy.chosen.add(arcPath);
    render([key], null);
  };

  const enterTidy = (): void => {
    editing = null;
    tidy = { chosen: new Set(), fresh: true, returnTo: selected };
    queryBox.value = "";
    terms = [];
    list.scrollTop = 0;
    render([], "nearest");
    focusList();
  };

  const exitTidy = (): void => {
    const back = tidy?.returnTo ?? null;
    tidy = null;
    list.scrollTop = 0;
    render([back], "center");
    queryBox.focus();
  };

  /** Tidy's one step: everything chosen, in one request, undone as one. */
  const removeChosen = (): void => {
    const current = tidy;
    if (!current) return;
    const chosen = items.flatMap((item) => (item.kind === "arc" && current.chosen.has(item.path) ? [item.path] : []));
    if (chosen.length === 0) return;
    const label = countText(chosen.length);
    send("remove", chosen, label);
    showNotice(`Removing ${label}…`);
    exitTidy();
  };

  tidyAction.addEventListener("click", () => removeChosen());

  queryBox.addEventListener("input", () => {
    terms = queryTerms(queryBox.value);
    list.scrollTop = 0;
    render([selected], "nearest");
  });

  (window as unknown as Record<string, unknown>).AurelianLibrary = {
    setAppearance(appearance: LibraryAppearance): void {
      root.dataset.theme = themeToken(appearance.theme);
      root.dataset.hairlines = appearance.hairlines ? "on" : "off";
      const zoom = isFiniteNumber(appearance.zoom) && appearance.zoom > 0 ? appearance.zoom : 1;
      root.style.setProperty("--sb-zoom", String(zoom));
      const lane = isFiniteNumber(appearance.lane) && appearance.lane > 0 ? appearance.lane : 0;
      root.style.setProperty("--lib-lane", `${lane}px`);
    },
    /**
     * Where the Library opens: the active tab's folder ("" for every project)
     * and, when that tab is a Twin-Sparrow session, its arc, selected first.
     * Each open starts afresh: no query, no editor.
     */
    setScope(folder: string, homeFolder: string, arc?: string): void {
      home = isString(homeFolder) ? homeFolder : "";
      scope = isString(folder) && folder.startsWith("/") ? { root: trimSlashes(folder), home } : null;
      activeArc = isString(arc) && arc.startsWith("/") ? `arc:${arc}` : null;
      showAll = false;
      openQuiet.clear();
      editing = null;
      tidy = null;
      queryBox.value = "";
      terms = [];
      list.scrollTop = 0;
      render([activeArc], "center");
    },
    /** Arcs open in a tab right now (their session files). */
    setLive(paths: unknown): void {
      live = new Set(Array.isArray(paths) ? paths.filter((p): p is string => isString(p) && p.startsWith("/")) : []);
      render([selected], null);
    },
    setIndex(raw: string): void {
      index = isString(raw) ? parseLibraryIndex(raw) : { kind: "corrupt" };
      // A refresh keeps the line you are on; the first read lands on the tab's arc.
      const was = selected;
      render([returning, was, landing?.to ?? null, activeArc], was ? null : "center");
      if (returning !== null && selected === returning) returning = null;
      // The removed line has left: its landing is used, or was not needed.
      const removed = landing?.from;
      if (removed !== undefined && !items.some((item) => item.key === removed)) landing = null;
      // A selection moved by an undo or a removal is brought into view; one left alone is not.
      if (was !== null && selected !== was && selected !== null) drawn.get(selected)?.scrollIntoView({ block: "nearest" });
    },
    setIndexState(kind: string, reason?: string): void {
      if (kind === "missing") index = { kind: "missing" };
      else if (kind === "newer") index = { kind: "newer" };
      else if (kind === "corrupt") index = { kind: "corrupt" };
      else index = { kind: "unreadable", reason: isString(reason) && reason ? reason : "unknown error" };
      render([], null);
    },
    /**
     * Native's answer to a request: what happened, said plainly. For a
     * removal, `held` lists where each arc that moved is held, so whatever
     * moved can be undone, even when some of a batch did not.
     */
    actionResult(request: number, ok: boolean, message: string, held?: unknown): void {
      const asked = requests.get(request);
      if (!asked) return;
      requests.delete(request);
      const heldPaths = Array.isArray(held) ? held.filter((p): p is string => isString(p) && p.startsWith("/")) : [];
      if (asked.kind === "remove") {
        undo = heldPaths.length > 0 ? { held: heldPaths, originals: asked.paths, label: ok ? asked.label : countText(heldPaths.length) } : null;
        if (undoTimer) clearTimeout(undoTimer);
        undoTimer = setTimeout(() => {
          undo = null;
          // An error stays on screen; its Undo does not outlive the undo.
          if (noticeShown.error && noticeShown.undoable) showNotice(noticeShown.text, { error: true });
        }, UNDO_MS);
      }
      if (!ok) {
        landing = null;
        returning = null;
        showNotice(isString(message) && message ? message : "That did not work.", { error: true, undoable: asked.kind === "remove" && undo !== null });
        return;
      }
      if (asked.kind === "remove") {
        showNotice(`Removed ${asked.label}`, { undoable: undo !== null });
      } else if (asked.kind === "restore") {
        showNotice(`Restored ${asked.label}.`);
      } else {
        showNotice(asked.kind === "rename" ? "Renamed." : "Noted.");
      }
    },
    focus(): void {
      queryBox.focus();
    },
  };

  const step = (delta: number): void => {
    const at = items.findIndex((item) => item.key === selected);
    const next = moveIndex(items.length, at, delta);
    if (next >= 0) select(items[next].key, "nearest");
    // The keys that walk the list take you into it, where N (and in Tidy, Space) work.
    if (document.activeElement !== groupsBox) focusList();
  };

  document.addEventListener("keydown", (event) => {
    if (event.isComposing || editing) return;
    const plain = !event.metaKey && !event.ctrlKey && !event.altKey;
    const inList = document.activeElement === groupsBox;
    if (event.key === "Escape") {
      event.preventDefault();
      // Tidy steps back to the list; then the query clears; then the Library closes.
      if (tidy) {
        exitTidy();
      } else if (queryBox.value) {
        queryBox.value = "";
        terms = [];
        render([selected], "nearest");
      } else {
        postToNative({ action: "close" });
      }
    } else if (event.key === "Tab" && plain && scope) {
      // As in /resume: Tab switches between this folder and every project.
      event.preventDefault();
      showAll = !showAll;
      if (tidy) tidy.fresh = true;
      list.scrollTop = 0;
      render([selected], "nearest");
    } else if (plain && (event.key === "ArrowDown" || event.key === "ArrowUp")) {
      event.preventDefault();
      const atTop = items.findIndex((item) => item.key === selected) <= 0;
      // Up from the first line goes back to the search box.
      if (event.key === "ArrowUp" && atTop && inList && !tidy) queryBox.focus();
      else step(event.key === "ArrowDown" ? 1 : -1);
    } else if (plain && (event.key === "PageDown" || event.key === "PageUp")) {
      event.preventDefault();
      step(event.key === "PageDown" ? 10 : -10);
    } else if (plain && (event.key === "Home" || event.key === "End")) {
      event.preventDefault();
      step(event.key === "End" ? items.length : -items.length);
    } else if (plain && event.key === "Enter") {
      event.preventDefault();
      // In Tidy nothing moves on a stray Enter: ⌘⌫ removes.
      const item = tidy ? undefined : currentItem();
      if (item?.kind === "quiet") toggleQuiet(item.day, item.key);
      else if (item?.kind === "tidy") enterTidy();
      else if (item?.kind === "arc") {
        const arc = currentArc();
        if (arc) resume(arc);
      }
    } else if (tidy && plain && event.key === " ") {
      event.preventDefault();
      if (selected) toggleChosen(selected);
    } else if (event.metaKey && event.key === "Backspace" && (tidy || !queryBox.value)) {
      // ⌘⌫ removes (in Tidy, everything chosen), but never while it would edit the query.
      event.preventDefault();
      if (tidy) {
        removeChosen();
      } else {
        const arc = currentArc();
        if (arc) remove(arc);
      }
    } else if (event.metaKey && !event.shiftKey && event.key.toLowerCase() === "r") {
      // Rename. Always taken: in the menu ⌘R resets the terminal behind the Library.
      event.preventDefault();
      startEditing("name");
    } else if (event.metaKey && !event.shiftKey && event.key.toLowerCase() === "z" && undo) {
      event.preventDefault();
      undoRemoval();
    } else if (!tidy && plain && inList && event.key.toLowerCase() === "n" && currentArc()) {
      // In the list (not the search box), N edits the note.
      event.preventDefault();
      startEditing("note");
    } else if (!tidy && plain && (event.key.length === 1 || event.key === "Backspace") && document.activeElement !== queryBox) {
      // Typing anywhere else searches, and Backspace edits the search.
      queryBox.focus();
    }
  });
  render([], null);
  postToNative({ action: "ready" });
}

if (typeof document !== "undefined") {
  boot();
}
