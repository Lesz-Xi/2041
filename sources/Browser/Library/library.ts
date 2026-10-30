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

function arcRow(arc: LibraryArc, now: Date): HTMLElement {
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
  return row;
}

function arcList(arcs: readonly LibraryArc[], now: Date, className: string): HTMLElement {
  const list = document.createElement("ol");
  list.className = className;
  for (const arc of arcs) list.append(arcRow(arc, now));
  return list;
}

/** The page's view of where it is: one folder (scope), or every project. */
interface LibraryScope {
  root: string;
  home: string;
}

function boot(): void {
  const root = document.documentElement;
  const library = document.getElementById("library");
  const title = document.getElementById("title");
  const path = document.getElementById("path");
  const count = document.getElementById("count");
  const hint = document.getElementById("hint");
  const status = document.getElementById("status");
  const groupsBox = document.getElementById("groups");
  const elsewhere = document.getElementById("elsewhere");
  if (!library || !title || !path || !count || !hint || !status || !groupsBox || !elsewhere) return;

  let index: IndexState = { kind: "waiting" };
  let scope: LibraryScope | null = null;
  // Tab's switch to every project; each open (setScope) starts from the folder again.
  let showAll = false;
  const openQuiet = new Set<string>();

  const setStatus = (text: string): void => {
    status.textContent = text;
    status.hidden = text === "";
  };

  const render = (): void => {
    const now = new Date();
    groupsBox.replaceChildren();
    elsewhere.replaceChildren();
    if (index.kind !== "ready") {
      title.textContent = "Library";
      path.textContent = "";
      count.textContent = "";
      hint.textContent = "";
      setStatus(statusText(index));
      return;
    }
    const all = index.arcs;
    const here = scope;
    let scoped = here !== null && !showAll;
    let arcs = scoped && here ? all.filter((arc) => inFolder(arc, here.root)) : all;
    let notice = "";
    if (scoped && here && arcs.length === 0) {
      notice = `No arcs in ${displayPath(here.root, here.home)} yet; showing all projects.`;
      scoped = false;
      arcs = all;
    }
    title.textContent = scoped && here ? folderName(here.root) : "All projects";
    path.textContent = scoped && here ? displayPath(here.root, here.home) : "";
    count.textContent = countText(arcs.length);
    hint.textContent = here ? (scoped ? "Tab · all projects" : "Tab · this folder") : "";
    setStatus(notice || statusText(index));

    for (const group of dayGroups(arcs, now)) {
      const section = document.createElement("section");
      section.className = "day";
      const label = document.createElement("h2");
      label.className = "day-label";
      label.textContent = group.label;
      section.append(label);
      if (group.arcs.length > 0) section.append(arcList(group.arcs, now, "arcs"));
      if (group.quiet.length > 0) {
        const open = openQuiet.has(group.key);
        const toggle = document.createElement("button");
        toggle.type = "button";
        toggle.className = "quiet-toggle";
        toggle.textContent = quietText(group.quiet.length);
        toggle.setAttribute("aria-expanded", String(open));
        toggle.addEventListener("click", () => {
          if (openQuiet.has(group.key)) openQuiet.delete(group.key);
          else openQuiet.add(group.key);
          render();
        });
        section.append(toggle);
        if (open) section.append(arcList(group.quiet, now, "arcs arcs--quiet"));
      }
      groupsBox.append(section);
    }

    if (scoped && here) {
      const current = here;
      for (const { folder, count: n } of sameNameFolders(all, current.root)) {
        const more = document.createElement("button");
        more.type = "button";
        more.className = "elsewhere-link";
        more.textContent = `${n.toLocaleString("en-US")} more in ${displayPath(folder, current.home)}`;
        more.addEventListener("click", () => {
          scope = { root: folder, home: current.home };
          openQuiet.clear();
          render();
          library.scrollTop = 0;
        });
        elsewhere.append(more);
      }
    }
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
    /** Where the Library opens: the active tab's folder, or "" for every project. */
    setScope(folder: string, home: string): void {
      scope = isString(folder) && folder.startsWith("/")
        ? { root: trimSlashes(folder), home: isString(home) ? home : "" }
        : null;
      showAll = false;
      openQuiet.clear();
      render();
      library.scrollTop = 0;
    },
    setIndex(raw: string): void {
      index = isString(raw) ? parseLibraryIndex(raw) : { kind: "corrupt" };
      render();
    },
    setIndexState(kind: string, reason?: string): void {
      if (kind === "missing") index = { kind: "missing" };
      else if (kind === "newer") index = { kind: "newer" };
      else if (kind === "corrupt") index = { kind: "corrupt" };
      else index = { kind: "unreadable", reason: isString(reason) && reason ? reason : "unknown error" };
      render();
    },
    focus(): void {
      library.focus();
    },
  };

  document.addEventListener("keydown", (event) => {
    if (event.isComposing) return;
    if (event.key === "Escape") {
      event.preventDefault();
      postToNative({ action: "close" });
    } else if (event.key === "Tab" && !event.metaKey && !event.ctrlKey && !event.altKey && scope) {
      // As in /resume: Tab switches between this folder and every project.
      event.preventDefault();
      showAll = !showAll;
      render();
      library.scrollTop = 0;
    }
  });
  render();
  postToNative({ action: "ready" });
}

if (typeof document !== "undefined") {
  boot();
}
