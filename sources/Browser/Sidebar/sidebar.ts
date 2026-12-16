/**
 * Aurelian Sidebar TypeScript surface (Hara / japanese-design).
 * Sumi × Factory (plan 2026-12-15-chat-mode, Phase 5b, canvas n1250f7): Search
 * or jump to, New chat, Rooms, then Projects (+), each holding its chats and
 * terminals, and Today, the day's chats with the one waiting on you first.
 * A thread is one of Sumi's chats; a chat tab is its thread's row.
 * While Settings is open, the rail is its index instead (plan 2026-12-15, Phase 3):
 * Back to work, the search, and the pages; the page itself is native's, in the well.
 * Native owns menus, popovers, persistence, Open Quickly, and Settings.
 *
 * Bridge: inbound  window.AurelianSidebar.setState(state)
 *         outbound window.webkit.messageHandlers.sidebar.postMessage({action,...})
 */

// graphite and carbon are 2041's paired whole-window themes: the dark plate,
// inked from their own ramp (sidebar.css). sumi is the default, a light theme
// with its own hierarchy (tokens.css, sidebar.css).
type SidebarTheme = "sumi" | "light" | "dark" | "graphite" | "carbon";
type NodeKindFilter = "all" | "shell" | "agent";
type ProjectKind = "local" | "github" | "quickstart";

interface PrimaryAction {
  id: string;
  label: string;
  glyph: string; // key into GLYPHS
}

interface TerminalNodeRow {
  id: string;
  title: string;
  subtitle?: string;
  live?: boolean;
  attention?: boolean;
  active?: boolean;
  color?: string; // hex; fills the leading circular marker when present
  editing?: boolean;
  kind?: string; // @"shell" | @"agent" | ...
  pinned?: boolean;
  attentionState?: string; // AttentionState; anything else shows no mark
  attentionReason?: string; // the agent's one line while it needs you
}

interface OperatorRow {
  id: string;
  title: string;
  subtitle?: string;
  live?: boolean;
  attention?: boolean;
  active?: boolean;
  color?: string;
}

interface ProjectRow {
  id: string;
  title: string;
  color?: string; // persisted Project color, independent of session Tab Colors
  collapsed?: boolean;
  kind?: ProjectKind;
  subtitle?: string; // path, or "owner/repo" for github projects (shown as a tooltip)
  items: TerminalNodeRow[];
  editing?: boolean;
  pinned?: boolean;
}

/** A room: a copy of a folder where an agent works apart (plan Phase 2). */
interface RoomRow {
  id: string;
  title: string;
  subtitle?: string;
  /** waiting: a tab needs you; working: a tab is open; finished: its finding is in, or Chief said so. */
  state?: "waiting" | "working" | "finished" | "idle";
  /** The room's finding is in its .context folder. */
  finding?: boolean;
  /** While waiting: the agent's one line. */
  reason?: string;
}

/** A thread: one of Sumi's chats (plan 2026-12-15-chat-mode, Phase 5b). */
interface ThreadRow {
  id: string;
  title: string;
  subtitle: string;
  /** When it was last active, in milliseconds since 1970. */
  updated: number;
  /** A tab shows it; active: this window's front tab does. */
  open: boolean;
  active: boolean;
  projectId?: string;
  attentionState?: string;
  attentionReason?: string;
  /** An agent's own session, not yet a chat (Phase 5c): opening it continues it in one. */
  outside?: boolean;
  agent?: string;
  /** Written to moments ago, so maybe open elsewhere: it opens as a copy, or (canOpen false) not yet. */
  inUse?: boolean;
  canOpen?: boolean;
}

/** A page of Settings, as the index lists it (iTermWorkspaceSettingsController). */
interface SettingsIndexPage {
  id: string;
  group: string;
  title: string;
  glyph: string;
}

interface SettingsIndex {
  open: boolean;
  page: string;
  pages: SettingsIndexPage[];
}

interface SidebarState {
  revision?: number;
  theme: SidebarTheme;
  workspaceName?: string;
  profileName?: string; // legacy alias for workspaceName
  facet?: string; // native still sends it; the facets went with Phase 5b
  primaryActions: PrimaryAction[];
  projects: ProjectRow[];
  unfiled: TerminalNodeRow[];
  operators?: OperatorRow[];
  nodesFilter: NodeKindFilter;
  emptyProjectsHint?: string;
  zoom?: number;
  // Draw the structural rules (the Hairlines switch); off by default.
  hairlines?: boolean;
  // The Create brief is open: its row in the rail shows pressed.
  createOpen?: boolean;
  rooms?: RoomRow[];
  threads?: ThreadRow[];
  /** What the New chat row says ⌘T does ("⌘T"), or nothing. */
  newChatShortcut?: string;
  // Settings is open: the rail is its index.
  settings?: SettingsIndex;
}

interface SidebarMessage {
  action: string;
  [key: string]: unknown;
}

type RenameSection = "node" | "project";

interface ActiveRename {
  key: string;
  section: RenameSection;
  id: string;
  value: string;
  settled: boolean;
}

/* Sidecar chrome: 12×12, stroke 0.7, round caps — same optical weight as
   ph--sidebar-simple-thin and SF Symbols at 12pt / light / small. */
const MARK =
  `viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="0.7" stroke-linecap="round" stroke-linejoin="round"`;

const GLYPHS: Record<string, string> = {
  sidebar: `<svg ${MARK}><rect x="1.3125" y="2.0625" width="9.375" height="7.875" rx="0.6"/><line x1="8.0625" y1="2.0625" x2="8.0625" y2="9.9375"/></svg>`,
  // The Library: a clock turning back, "earlier work", not a search.
  history: `<svg ${MARK}><path d="M2.35 4.35 A4.1 4.1 0 1 1 1.95 6.75"/><path d="M1.55 2.75 L2.35 4.35 L4.05 3.85"/><path d="M6 3.75 V6 L7.55 7.05"/></svg>`,
  plusSmall: `<svg ${MARK}><line x1="6" y1="2.6" x2="6" y2="9.4"/><line x1="2.6" y1="6" x2="9.4" y2="6"/></svg>`,
  doc: `<svg ${MARK}><path d="M3 1.8 H7 L9 3.8 V10.2 H3 Z"/><line x1="4.4" y1="6" x2="7.6" y2="6"/><line x1="4.4" y1="7.8" x2="7.6" y2="7.8"/></svg>`,
  plus: `<svg ${MARK}><circle cx="6" cy="6" r="4.35"/><line x1="6" y1="3.75" x2="6" y2="8.25"/><line x1="3.75" y1="6" x2="8.25" y2="6"/></svg>`,
  folderPlus: `<svg ${MARK}><path d="M1.55 3.55 h2.7 l0.85 1.15 H10.45 V9.85 H1.55 Z"/><line x1="8.35" y1="6.15" x2="8.35" y2="8.85"/><line x1="7" y1="7.5" x2="9.7" y2="7.5"/></svg>`,
  files: `<svg ${MARK}><rect x="1.55" y="2.35" width="5.1" height="7.4" rx="0.6"/><rect x="7.35" y="4.15" width="3.1" height="5.6" rx="0.5"/><line x1="2.55" y1="4.35" x2="5.15" y2="4.35"/><line x1="2.55" y1="5.85" x2="5.15" y2="5.85"/></svg>`,
  filter: `<svg viewBox="0 0 256 256" fill="currentColor" aria-hidden="true" xmlns="http://www.w3.org/2000/svg"><path d="M200,136a8,8,0,0,1-8,8H64a8,8,0,0,1,0-16H192A8,8,0,0,1,200,136Zm32-56H24a8,8,0,0,0,0,16H232a8,8,0,0,0,0-16Zm-80,96H104a8,8,0,0,0,0,16h48a8,8,0,0,0,0-16Z"/></svg>`,
  kebab: `<svg viewBox="0 0 12 12" fill="currentColor"><circle cx="6" cy="2.7" r="0.85"/><circle cx="6" cy="6" r="0.85"/><circle cx="6" cy="9.3" r="0.85"/></svg>`,
  chevron: `<svg ${MARK}><path d="M2.35 3.15 L5.65 6 L2.35 8.85"/><line x1="6.15" y1="9.15" x2="10.15" y2="9.15"/></svg>`,
  dotsNine: `<svg class="marker-svg" viewBox="0 0 256 256" fill="currentColor" aria-hidden="true" xmlns="http://www.w3.org/2000/svg"><path d="M72,60A12,12,0,1,1,60,48,12,12,0,0,1,72,60Zm56-12a12,12,0,1,0,12,12A12,12,0,0,0,128,48Zm68,24a12,12,0,1,0-12-12A12,12,0,0,0,196,72ZM60,116a12,12,0,1,0,12,12A12,12,0,0,0,60,116Zm68,0a12,12,0,1,0,12,12A12,12,0,0,0,128,116Zm68,0a12,12,0,1,0,12,12A12,12,0,0,0,196,116ZM60,184a12,12,0,1,0,12,12A12,12,0,0,0,60,184Zm68,0a12,12,0,1,0,12,12A12,12,0,0,0,128,184Zm68,0a12,12,0,1,0,12,12A12,12,0,0,0,196,184Z"/></svg>`,
  github: `<svg ${MARK}><circle cx="3.8" cy="2.75" r="1.1"/><circle cx="3.8" cy="9.25" r="1.1"/><circle cx="8.55" cy="6" r="1.1"/><line x1="3.8" y1="3.85" x2="3.8" y2="8.15"/><path d="M3.8 6 C3.8 7.05 4.75 6.75 5.55 6.65 C6.85 6.5 7.55 6.35 7.6 6.15"/></svg>`,
  workspace: `<svg ${MARK}><rect x="1.85" y="1.85" width="3.35" height="3.35" rx="0.5"/><rect x="6.8" y="1.85" width="3.35" height="3.35" rx="0.5"/><rect x="1.85" y="6.8" width="3.35" height="3.35" rx="0.5"/><rect x="6.8" y="6.8" width="3.35" height="3.35" rx="0.5"/></svg>`,
  operator: `<svg ${MARK}><circle cx="6" cy="4.05" r="1.65"/><path d="M2.75 10.05 C3.05 8.25 4.3 7.35 6 7.35 S8.95 8.25 9.25 10.05"/></svg>`,
  create: `<svg ${MARK}><rect x="1.85" y="1.85" width="8.3" height="8.3" rx="1.35"/><line x1="6" y1="3.85" x2="6" y2="8.15"/><line x1="3.85" y1="6" x2="8.15" y2="6"/></svg>`,
};

// Who needs you (iTermWorkspaceAttention): the agent's reported state, as one
// mark on its row. "resting" is reserved for sessions that rest (plan idea 2);
// native does not send it yet.
type AttentionState = "waiting" | "working" | "done" | "failed" | "resting";

// Phosphor Light (MIT, @phosphor-icons/core 2.1.1), 256 grid, filled outlines
// in currentColor. The three states that need you share the seal; a part that
// moves on its own (the question mark, the check, the steam) is its own path.
const ATTENTION_SEAL = `<path d="M224.42,104.2c-3.9-4.07-7.93-8.27-9.55-12.18-1.5-3.63-1.58-9-1.67-14.68-.14-9.38-.3-20-7.42-27.12S188,42.94,178.66,42.8c-5.68-.09-11-.17-14.68-1.67-3.91-1.62-8.11-5.65-12.18-9.55C145.16,25.22,137.64,18,128,18s-17.16,7.22-23.8,13.58c-4.07,3.9-8.27,7.93-12.18,9.55-3.63,1.5-9,1.58-14.68,1.67-9.38.14-20,.3-27.12,7.42S42.94,68,42.8,77.34c-.09,5.68-.17,11-1.67,14.68-1.62,3.91-5.65,8.11-9.55,12.18C25.22,110.84,18,118.36,18,128s7.22,17.16,13.58,23.8c3.9,4.07,7.93,8.27,9.55,12.18,1.5,3.63,1.58,9,1.67,14.68.14,9.38.3,20,7.42,27.12S68,213.06,77.34,213.2c5.68.09,11,.17,14.68,1.67,3.91,1.62,8.11,5.65,12.18,9.55C110.84,230.78,118.36,238,128,238s17.16-7.22,23.8-13.58c4.07-3.9,8.27-7.93,12.18-9.55,3.63-1.5,9-1.58,14.68-1.67,9.38-.14,20-.3,27.12-7.42s7.28-17.74,7.42-27.12c.09-5.68.17-11,1.67-14.68,1.62-3.91,5.65-8.11,9.55-12.18C230.78,145.16,238,137.64,238,128S230.78,110.84,224.42,104.2Zm-8.66,39.3c-4.67,4.86-9.5,9.9-12,15.9-2.38,5.74-2.48,12.52-2.58,19.08-.11,7.44-.23,15.14-3.9,18.82s-11.38,3.79-18.82,3.9c-6.56.1-13.34.2-19.08,2.58-6,2.48-11,7.31-15.91,12-5.25,5-10.68,10.24-15.49,10.24s-10.24-5.21-15.5-10.24c-4.86-4.67-9.9-9.5-15.9-12-5.74-2.38-12.52-2.48-19.08-2.58-7.44-.11-15.14-.23-18.82-3.9s-3.79-11.38-3.9-18.82c-.1-6.56-.2-13.34-2.58-19.08-2.48-6-7.31-11-12-15.91C35.21,138.24,30,132.81,30,128s5.21-10.24,10.24-15.5c4.67-4.86,9.5-9.9,12-15.9,2.38-5.74,2.48-12.52,2.58-19.08.11-7.44.23-15.14,3.9-18.82s11.38-3.79,18.82-3.9c6.56-.1,13.34-.2,19.08-2.58,6-2.48,11-7.31,15.91-12C117.76,35.21,123.19,30,128,30s10.24,5.21,15.5,10.24c4.86,4.67,9.9,9.5,15.9,12,5.74,2.38,12.52,2.48,19.08,2.58,7.44.11,15.14.23,18.82,3.9s3.79,11.38,3.9,18.82c.1,6.56.2,13.34,2.58,19.08,2.48,6,7.31,11,12,15.91,5,5.25,10.24,10.68,10.24,15.49S220.79,138.24,215.76,143.5Z"/>`;
// Working is the Design Lab's Tell, thinking: twelve dots on a ring, dot k at
// k·30° from twelve o'clock, in the Lab's inline proportions (ring 7.5 and
// dots 1.4 of 22px). A brightness runs round them and each dot swells and
// leans along it as it passes (sidebar.css, attention-think). Each dot carries
// the Lab's still pose, its wave at t = 0.8 s, which is what reduced motion
// shows.
const ATTENTION_TELL_DOTS = 12;

function attentionTellStillPose(k: number): { b: number; s: number; lean: number } {
  const ph = (0.8 * 1.1 - k / ATTENTION_TELL_DOTS) % 1;
  const w = Math.exp(-Math.pow(((ph + 1) % 1) * 6, 2) * 0.35);
  return { b: 0.25 + 0.75 * w, s: 0.8 + 0.5 * w, lean: 0.12 * w };
}

const ATTENTION_TELL = Array.from({ length: ATTENTION_TELL_DOTS }, (_, k) => {
  const { b, s, lean } = attentionTellStillPose(k);
  const pose = `--k: ${k}; --b: ${b.toFixed(3)}; --s: ${s.toFixed(3)}; --lean: ${(lean * 180 / Math.PI).toFixed(2)}deg`;
  return `<g transform="rotate(${k * 30} 128 128)"><circle class="tell-dot" cx="128" cy="40" r="16" style="${pose}"/></g>`;
}).join("");

const ATTENTION_ICONS: Record<AttentionState, string> = {
  waiting: `${ATTENTION_SEAL}<path class="mark" d="M138,180a10,10,0,1,1-10-10A10,10,0,0,1,138,180Zm28-72c0,16.92-13.89,31-32,33.58V144a6,6,0,0,1-12,0v-8a6,6,0,0,1,6-6c14.34,0,26-9.87,26-22s-11.66-22-26-22-26,9.87-26,22v4a6,6,0,0,1-12,0v-4c0-18.75,17-34,38-34S166,89.25,166,108Z"/>`,
  done: `${ATTENTION_SEAL}<path class="check" d="M172.24,99.76a6,6,0,0,1,0,8.48l-56,56a6,6,0,0,1-8.48,0l-24-24a6,6,0,0,1,8.48-8.48L112,151.51l51.76-51.75A6,6,0,0,1,172.24,99.76Z"/>`,
  failed: `${ATTENTION_SEAL}<path class="mark" d="M122,136V80a6,6,0,0,1,12,0v56a6,6,0,0,1-12,0Zm16,36a10,10,0,1,1-10-10A10,10,0,0,1,138,172Z"/>`,
  working: ATTENTION_TELL,
  resting: `<path class="steam" d="M82,56V24a6,6,0,0,1,12,0V56a6,6,0,0,1-12,0Zm38,6a6,6,0,0,0,6-6V24a6,6,0,0,0-12,0V56A6,6,0,0,0,120,62Zm32,0a6,6,0,0,0,6-6V24a6,6,0,0,0-12,0V56A6,6,0,0,0,152,62Z"/><path d="M246,120v8a38,38,0,0,1-36.94,38,94.55,94.55,0,0,1-31.13,44H208a6,6,0,0,1,0,12H32a6,6,0,0,1,0-12H62.07A94.34,94.34,0,0,1,26,136V88a6,6,0,0,1,6-6H208A38,38,0,0,1,246,120Zm-44,16V94H38v42a82.27,82.27,0,0,0,46.67,74h70.66A82.27,82.27,0,0,0,202,136Zm32-16a26,26,0,0,0-20-25.29V136a93.18,93.18,0,0,1-1.69,17.64A26,26,0,0,0,234,128Z"/>`,
};

const ATTENTION_LABELS: Record<AttentionState, string> = {
  waiting: "Waiting for you",
  working: "Working",
  done: "Done",
  failed: "Failed",
  resting: "Resting",
};
// A collapsed project shows its most urgent session's mark.
const ATTENTION_URGENCY: AttentionState[] = ["waiting", "failed", "done", "working", "resting"];
// Looping marks share one clock per state, so two waiting rows move together
// and a re-render does not restart them.
const ATTENTION_PERIOD_MS: Partial<Record<AttentionState, number>> = {
  waiting: 2400,
  working: 909,
  resting: 2600,
};
// The mark each row showed at the last render: only a change plays its
// arrival. Nothing plays until the first rows have been shown once.
const shownAttention = new Map<string, AttentionState | "">();
let attentionPrimed = false;
// Rows are rebuilt on every push, which would restart (or, without the
// arrive class, cut short) a mark's arrival. For this long after a change a
// re-render resumes the arrival where it was instead.
const ATTENTION_ARRIVAL_MS = 900;
const attentionArrivedAt = new Map<string, number>();

function attentionStateOf(value: unknown): AttentionState | null {
  return value === "waiting" || value === "working" || value === "done" ||
    value === "failed" || value === "resting" ? value : null;
}

function attentionNeedsYou(state: AttentionState | null): boolean {
  return state === "waiting" || state === "done" || state === "failed";
}

function mostUrgentAttention(rows: TerminalNodeRow[]): AttentionState | null {
  const present = new Set(rows.map((row) => attentionStateOf(row.attentionState)));
  return ATTENTION_URGENCY.find((state) => present.has(state)) ?? null;
}

// Sessions and projects that no longer exist drop out of the bookkeeping, so
// it stays the size of the sidebar rather than of every session ever seen.
function forgetAttentionOfGoneRows(): void {
  const live = new Set<string>(allNodes().map((row) => row.id));
  for (const project of current.projects) live.add(`project:${project.id}`);
  for (const key of shownAttention.keys()) {
    if (!live.has(key)) {
      shownAttention.delete(key);
      attentionArrivedAt.delete(key);
    }
  }
}

function makeAttentionMark(key: string, state: AttentionState, reason?: string): HTMLElement {
  const mark = el("span", `attention-mark ${state}`);
  const now = Date.now();
  if (attentionPrimed && shownAttention.get(key) !== state) {
    attentionArrivedAt.set(key, now);
  }
  const arrivedAt = attentionArrivedAt.get(key);
  if (arrivedAt !== undefined && now - arrivedAt < ATTENTION_ARRIVAL_MS) {
    mark.classList.add("arrive");
    mark.style.setProperty("--arrive-shift", `${arrivedAt - now}ms`);
  }
  shownAttention.set(key, state);
  mark.innerHTML = `<svg viewBox="0 0 256 256" aria-hidden="true">${ATTENTION_ICONS[state]}</svg>`;
  const period = ATTENTION_PERIOD_MS[state];
  if (period) mark.style.setProperty("--phase", `${-(now % period)}ms`);
  const label = reason ? `${ATTENTION_LABELS[state]}: ${reason}` : ATTENTION_LABELS[state];
  mark.setAttribute("role", "img");
  mark.setAttribute("aria-label", label);
  mark.title = label;
  return mark;
}

const w = window as unknown as {
  webkit?: { messageHandlers?: { sidebar?: { postMessage: (m: unknown) => void } } };
  AurelianSidebar?: {
    setState: (s: SidebarState) => void;
    commitActiveRenameAndNewSession: () => boolean;
    focusSettingsSearch: () => void;
    focusJump: () => void;
  };
};

function post(msg: SidebarMessage): void {
  try {
    w.webkit?.messageHandlers?.sidebar?.postMessage(msg);
  } catch {
    /* preview / plain browser */
  }
}

function rectOf(node: HTMLElement): {
  left: number;
  top: number;
  width: number;
  height: number;
  innerHeight: number;
} {
  const r = node.getBoundingClientRect();
  return {
    left: r.left,
    top: r.top,
    width: r.width,
    height: r.height,
    innerHeight: window.innerHeight,
  };
}

// Keep the element factory in a lexical binding. A top-level function becomes
// a writable window property in classic scripts; WebKit can then replace that
// property with a live input element during inline editing, poisoning every
// later render with "el is not a function".
const el = <K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string
): HTMLElementTagNameMap[K] => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
};

function glyph(name: string): HTMLElement {
  const span = el("span", "glyph");
  span.innerHTML = GLYPHS[name] || "";
  return span;
}

let measureCtx: CanvasRenderingContext2D | null = null;

function measureTextWidth(text: string, font: string): number {
  if (!measureCtx) {
    const canvas = document.createElement("canvas");
    measureCtx = canvas.getContext("2d");
  }
  if (!measureCtx) return text.length * 6;
  measureCtx.font = font;
  return measureCtx.measureText(text).width;
}

/** Sidecar `_directoryLabel` uses NSLineBreakByTruncatingMiddle. */
function truncateMiddle(text: string, maxWidth: number, font: string): string {
  if (maxWidth <= 0 || measureTextWidth(text, font) <= maxWidth) return text;
  const ellipsis = "…";
  let lo = 0;
  let hi = text.length;
  let best = ellipsis;
  while (lo <= hi) {
    const keep = (lo + hi) >> 1;
    if (keep < 2) {
      hi = keep - 1;
      continue;
    }
    const head = Math.ceil(keep / 2);
    const tail = Math.floor(keep / 2);
    const candidate = text.slice(0, head) + ellipsis + text.slice(text.length - tail);
    if (measureTextWidth(candidate, font) <= maxWidth) {
      best = candidate;
      lo = keep + 1;
    } else {
      hi = keep - 1;
    }
  }
  return best;
}

function applyMiddleTruncate(node: HTMLElement): void {
  const full = node.dataset.full || "";
  if (!full) return;
  const width = node.clientWidth;
  if (width <= 0) {
    node.textContent = full;
    return;
  }
  const style = getComputedStyle(node);
  const font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
  node.textContent = truncateMiddle(full, width, font);
}

function fillSubtitle(node: HTMLElement, text: string): void {
  node.dataset.full = text;
  node.title = text;
  node.textContent = text;
  requestAnimationFrame(() => applyMiddleTruncate(node));
}

const subtitleObserver = new ResizeObserver((entries) => {
  for (const entry of entries) {
    applyMiddleTruncate(entry.target as HTMLElement);
  }
});

let current: SidebarState = {
  theme: "dark",
  workspaceName: "Aurelian",
  primaryActions: [],
  projects: [],
  unfiled: [],
  operators: [],
  nodesFilter: "all",
  zoom: 1,
};
let activeRename: ActiveRename | null = null;
let activeRenameFinisher: ((cancel: boolean, createNewSession?: boolean) => boolean) | null = null;
let rendering = false;
let renderGeneration = 0;
let lastAppliedStateRevision = 0;

function allNodes(): TerminalNodeRow[] {
  const rows: TerminalNodeRow[] = [];
  for (const project of current.projects) {
    rows.push(...project.items);
  }
  rows.push(...current.unfiled);
  return rows;
}

function renameKey(section: RenameSection, id: string): string {
  return `${section}:${id}`;
}

function beginRename(section: RenameSection, id: string, fallbackValue: string): ActiveRename {
  const key = renameKey(section, id);
  if (!activeRename || activeRename.key !== key) {
    activeRename = { key, section, id, value: fallbackValue, settled: false };
  }
  return activeRename;
}

function stateContainsActiveRename(state: SidebarState): boolean {
  if (!activeRename) return false;
  if (activeRename.section === "project") {
    return state.projects.some((project) =>
      project.id === activeRename?.id && project.editing === true
    );
  }
  return state.unfiled.some((row) => row.id === activeRename?.id && row.editing === true) ||
    state.projects.some((project) => project.items.some((row) =>
      row.id === activeRename?.id && row.editing === true
    ));
}

function settleRenameLocally(rename: ActiveRename, cancel: boolean): void {
  const settleNode = (row: TerminalNodeRow): TerminalNodeRow => {
    if (rename.section !== "node" || row.id !== rename.id) return row;
    return {
      ...row,
      title: cancel ? row.title : rename.value,
      editing: false,
    };
  };

  current = {
    ...current,
    projects: current.projects.map((project) => {
      if (rename.section === "project" && project.id === rename.id) {
        return {
          ...project,
          title: cancel ? project.title : rename.value,
          editing: false,
        };
      }
      return { ...project, items: project.items.map(settleNode) };
    }),
    unfiled: current.unfiled.map(settleNode),
  };
  activeRename = null;
  activeRenameFinisher = null;
  render();
}

function makeRenameInput(
  section: RenameSection,
  id: string,
  fallbackValue: string
): HTMLInputElement {
  const rename = beginRename(section, id, fallbackValue);
  const inputGeneration = renderGeneration;
  const input = el("input", "rename");
  input.type = "text";
  input.value = rename.value;
  input.spellcheck = false;

  input.addEventListener("input", () => {
    if (activeRename?.key === rename.key && !activeRename.settled) {
      activeRename.value = input.value;
    }
  });

  const finish = (cancel: boolean, createNewSession = false): boolean => {
    if (!activeRename || activeRename.key !== rename.key || activeRename.settled) return false;
    activeRename.value = input.value;
    activeRename.settled = true;
    if (cancel) {
      post({ action: "renameCancel", section, id });
    } else {
      post({
        action: createNewSession ? "renameCommitAndNewSession" : "renameCommit",
        section,
        id,
        title: input.value,
      });
    }
    // Native remains authoritative, but the disposable editing projection must
    // not linger while its bridge round-trip is queued. A later native state
    // either confirms this optimistic teardown or corrects it.
    settleRenameLocally(activeRename, cancel);
    return true;
  };
  // AppKit consumes Command-T as a menu key equivalent before WKWebView can
  // dispatch keydown. Native calls this current-generation finisher first,
  // preserving the exact draft before it re-enters the canonical New Tab path.
  activeRenameFinisher = finish;

  input.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      finish(false);
    } else if (event.key === "Escape") {
      event.preventDefault();
      finish(true);
    } else if (event.metaKey && !event.altKey && !event.ctrlKey && !event.shiftKey &&
               event.key.toLowerCase() === "t") {
      // WKWebView owns focus while inline rename is active. Finish the rename
      // first, then explicitly route the standard macOS New Tab shortcut back
      // to native so WebKit cannot consume it as a browser command.
      event.preventDefault();
      event.stopPropagation();
      if (!finish(false, true)) {
        post({ action: "newSessionShortcut" });
      }
    }
  });
  input.addEventListener("blur", () => {
    // Native state refreshes replace the DOM. A programmatic replacement is
    // not a user commit; preserve the draft for the replacement input. The
    // generation check remains correct even if WebKit dispatches blur later.
    if (!rendering && inputGeneration === renderGeneration) finish(false);
  });
  return input;
}

/* ── Row builders ───────────────────────────────────────────── */

function railTitle(title: string): string {
  const trimmed = (title || "").replace(/\s+\([^)]*zsh\)\s*$/i, "").trim();
  return trimmed || title || "";
}

// The rail is translucent. These are conservative backgrounds for its
// selected/hovered rows, which are harder to read against than the canvas.
// Preserve the chosen hue while moving only as far toward white/black as a
// 3.2:1 icon contrast floor requires in either appearance.
function sidebarThemeFrom(value: unknown): SidebarTheme {
  return value === "sumi" || value === "light" || value === "graphite" || value === "carbon" ? value : "dark";
}

/** Sumi and Light draw ink on a pale ground; the rest are dark. */
function isLightTheme(theme: SidebarTheme): boolean {
  return theme === "sumi" || theme === "light";
}

function markerColorForTheme(hex: string, theme: SidebarTheme): string {
  const rgb = [1, 3, 5].map((start) => parseInt(hex.slice(start, start + 2), 16));
  const dark = !isLightTheme(theme);
  const surface = dark ? [66, 66, 66] : [207, 207, 207];
  const target = dark ? 255 : 0;
  const luminance = (channels: number[]): number => {
    const linear = channels.map((value) => {
      const s = value / 255;
      return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
  };
  const background = luminance(surface);
  const contrast = (channels: number[]): number => {
    const foreground = luminance(channels);
    return (Math.max(foreground, background) + 0.05) /
      (Math.min(foreground, background) + 0.05);
  };
  if (contrast(rgb) >= 3.2) return hex;
  let low = 0;
  let high = 1;
  for (let i = 0; i < 16; i++) {
    const middle = (low + high) / 2;
    const candidate = rgb.map((channel) => Math.round(channel + (target - channel) * middle));
    if (contrast(candidate) >= 3.2) high = middle;
    else low = middle;
  }
  return `#${rgb.map((channel) => Math.round(channel + (target - channel) * high)
    .toString(16).padStart(2, "0")).join("")}`;
}

function makeTerminalNodeRow(row: TerminalNodeRow, nested = false): HTMLElement {
  const node = el("div", `row recent${row.active ? " active" : ""}${nested ? " nested" : ""}`);

  if (row.editing) {
    const input = makeRenameInput("node", row.id, row.title || "");
    node.appendChild(input);
    requestAnimationFrame(() => {
      input.focus();
      input.select();
    });
    return node;
  }

  // Leading square mark — Phosphor dots-nine (aurelian_icon/dots-nine.svg).
  const rawColor = typeof row.color === "string" ? row.color.trim() : "";
  const color = /^#[0-9a-fA-F]{6}$/.test(rawColor) ? rawColor : "";
  const markerClasses = ["marker"];
  if (color) {
    markerClasses.push("custom");
  } else if (row.attention) {
    markerClasses.push("attention");
  } else if (row.active) {
    markerClasses.push("active");
  } else if (row.live) {
    markerClasses.push("live");
  }
  if (row.active) markerClasses.push("is-active");
  const marker = el("span", markerClasses.join(" "));
  marker.innerHTML = GLYPHS.dotsNine;
  if (color) {
    marker.style.setProperty("--marker-color", markerColorForTheme(color, current.theme));
    marker.setAttribute("data-color", color);
    marker.title = `Tab color ${color}`;
  }
  node.appendChild(marker);

  const text = el("div", "rtext");
  const title = el("div", "rtitle");
  const shown = railTitle(row.title || "");
  title.textContent = shown;
  if (row.title && row.title !== shown) title.title = row.title;
  text.appendChild(title);
  const attention = attentionStateOf(row.attentionState);
  const reason = attentionNeedsYou(attention) && row.attentionReason ? row.attentionReason : "";
  if (reason) {
    // While the session needs you, its second line says why; the path returns
    // when the mark clears.
    const sub = el("div", "rsub reason");
    sub.textContent = reason;
    text.appendChild(sub);
  } else if (row.subtitle) {
    const sub = el("div", "rsub");
    fillSubtitle(sub, row.subtitle);
    subtitleObserver.observe(sub);
    text.appendChild(sub);
  }
  node.appendChild(text);

  if (attention) {
    node.appendChild(makeAttentionMark(row.id, attention, reason || undefined));
  } else {
    shownAttention.set(row.id, "");
    attentionArrivedAt.delete(row.id);
  }

  const kebab = el("span", "kebab");
  kebab.innerHTML = GLYPHS.kebab;
  kebab.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "rowMenu", section: "node", id: row.id, rect: rectOf(kebab) });
  });
  node.appendChild(kebab);

  node.addEventListener("click", () => post({ action: "rowClick", section: "node", id: row.id }));
  node.addEventListener("contextmenu", (e) => {
    e.preventDefault();
    post({ action: "rowMenu", section: "node", id: row.id, rect: rectOf(node) });
  });
  return node;
}

function makeProjectSection(project: ProjectRow, reorderable = false): HTMLElement {
  const section = el("div", "section group");
  const header = el("div", "project-header");

  const rawProjectColor = typeof project.color === "string" ? project.color.trim() : "";
  const projectColor = /^#[0-9a-fA-F]{6}$/.test(rawProjectColor) ? rawProjectColor : "";
  const chevron = el("span", `chevron${project.collapsed ? " collapsed" : ""}${projectColor ? " custom" : ""}`);
  chevron.innerHTML = GLYPHS.chevron;
  if (projectColor) {
    chevron.style.setProperty("--project-color", markerColorForTheme(projectColor, current.theme));
    chevron.setAttribute("data-color", projectColor);
  }
  chevron.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "toggleProjectCollapse", id: project.id });
  });
  header.appendChild(chevron);

  if (project.kind === "github") {
    const badge = el("span", "glyph project-kind");
    badge.innerHTML = GLYPHS.github;
    header.appendChild(badge);
  }

  if (project.editing) {
    const input = makeRenameInput("project", project.id, project.title || "");
    header.appendChild(input);
    requestAnimationFrame(() => {
      input.focus();
      input.select();
    });
    input.addEventListener("click", (e) => e.stopPropagation());
  } else {
    const title = el("span", "title");
    title.textContent = project.title || "Project";
    if (project.subtitle) title.title = project.subtitle;
    header.appendChild(title);
    // Collapsed, the project speaks for its chats and sessions; open, each row does.
    const threads = projectThreads(project.id);
    const urgent = project.collapsed ? mostUrgentAttention([...project.items, ...threads.map(threadAsAttentionRow)]) : null;
    if (urgent) {
      header.appendChild(makeAttentionMark(`project:${project.id}`, urgent));
    } else {
      shownAttention.set(`project:${project.id}`, "");
      attentionArrivedAt.delete(`project:${project.id}`);
    }
    // Its thread count, as the design has it: the chats kept in this project.
    if (threads.length) {
      const count = el("span", "count");
      count.textContent = String(threads.length);
      count.title = `${threads.length} chat${threads.length === 1 ? "" : "s"}`;
      header.appendChild(count);
    }
  }

  const addBtn = el("span", "filter");
  addBtn.innerHTML = GLYPHS.plus;
  addBtn.title = "New terminal node in this project";
  addBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "projectPrimaryAction", id: project.id, rect: rectOf(addBtn) });
  });
  header.appendChild(addBtn);

  if (!project.editing) {
    const kebab = el("span", "filter project-kebab");
    kebab.innerHTML = GLYPHS.kebab;
    kebab.title = "Project options";
    kebab.addEventListener("click", (e) => {
      e.stopPropagation();
      post({ action: "rowMenu", section: "project", id: project.id, rect: rectOf(kebab) });
    });
    header.appendChild(kebab);
  }

  header.addEventListener("click", () => post({ action: "toggleProjectCollapse", id: project.id }));
  section.appendChild(header);

  if (!project.collapsed) {
    // Its chats, the latest few, then its terminals.
    const threads = projectThreads(project.id).slice(0, MAX_PROJECT_THREADS);
    const items = project.items;
    for (const thread of threads) section.appendChild(makeThreadRow(thread, true));
    for (const r of items) section.appendChild(makeTerminalNodeRow(r, true));
    if (!threads.length && !items.length) {
      const hint = el("div", "empty-hint");
      hint.textContent = "No chats or terminals yet — click + for a terminal.";
      section.appendChild(hint);
    }
  }
  if (reorderable && !project.editing) armReorder(header, section, "projects", project.id);
  return section;
}

// ── Drag to reorder (unpinned Projects, Recents) ─────────────────────────
// Pointer-driven inside the page: an HTML5 drag would start an AppKit drag
// session that could drop a row onto the terminal. While a drag is live,
// incoming state is held so a background re-render cannot pull the row out
// from under the pointer. The drop renders the new order at once and reports
// the visible order to native, which owns persistence and merging.
type ReorderSection = "projects" | "recents" | "rooms";

interface ReorderUnit {
  id: string;
  node: HTMLElement;
}

interface ActiveReorder {
  section: ReorderSection;
  units: ReorderUnit[];
  handle: HTMLElement;
  pointerId: number;
  from: number;
  to: number;
  startY: number; // scroll-content coordinates
  started: boolean;
  tops: number[]; // scroll-content coordinates at lift
  heights: number[];
}

const REORDER_THRESHOLD_PX = 4;
const REORDER_EDGE_PX = 28;
const REORDER_SCROLL_STEP_PX = 10;
const PENDING_ORDER_TTL_MS = 2000;

let reorderUnits: Record<ReorderSection, ReorderUnit[]> = { projects: [], recents: [], rooms: [] };
let activeReorder: ActiveReorder | null = null;
let renderHeldForReorder = false;
let suppressClickAfterReorder = false;
let pendingOrder: { section: ReorderSection; ids: string[] } | null = null;
let pendingOrderTimer: number | undefined;

// Pure: `ids` with the entry at `from` moved to `to`.
function movedIds(ids: string[], from: number, to: number): string[] {
  const out = ids.slice();
  const [moved] = out.splice(from, 1);
  out.splice(to, 0, moved);
  return out;
}

// Pure: where the dragged unit lands — the number of other units whose
// midpoint (measured at lift) lies above the dragged unit's current centre.
function reorderTargetIndex(midpoints: number[], from: number, center: number): number {
  let index = 0;
  for (let i = 0; i < midpoints.length; i++) {
    if (i !== from && midpoints[i] < center) index++;
  }
  return index;
}

// Pure: rows ranked by `ids`; rows it does not mention follow in their order.
function rowsInOrder<T extends { id: string }>(rows: T[], ids: string[]): T[] {
  const rank = new Map<string, number>();
  ids.forEach((id, index) => rank.set(id, index));
  const placed = rows.filter((row) => rank.has(row.id))
    .sort((a, b) => (rank.get(a.id) ?? 0) - (rank.get(b.id) ?? 0));
  return placed.concat(rows.filter((row) => !rank.has(row.id)));
}

// Pure: whether `rows` already list the ids they share with `ids` in that order.
function sharesOrder(rows: { id: string }[], ids: string[]): boolean {
  const present = new Set(rows.map((row) => row.id));
  const expected = ids.filter((id) => present.has(id));
  const wanted = new Set(expected);
  const actual = rows.map((row) => row.id).filter((id) => wanted.has(id));
  return actual.length === expected.length && actual.every((id, index) => id === expected[index]);
}

function rowsOfSection(section: ReorderSection): { id: string }[] {
  if (section === "rooms") return roomRows();
  return section === "projects" ? unpinnedProjects() : recentSessions();
}

function withPendingOrder<T extends { id: string }>(section: ReorderSection, rows: T[]): T[] {
  return pendingOrder && pendingOrder.section === section ? rowsInOrder(rows, pendingOrder.ids) : rows;
}

function clearPendingOrder(): void {
  pendingOrder = null;
  if (pendingOrderTimer !== undefined) {
    clearTimeout(pendingOrderTimer);
    pendingOrderTimer = undefined;
  }
}

function setPendingOrder(section: ReorderSection, ids: string[]): void {
  clearPendingOrder();
  pendingOrder = { section, ids };
  // Native normally echoes the order within a frame. If it never does (it
  // rejected the move), show what native says rather than a private order.
  pendingOrderTimer = setTimeout(() => {
    pendingOrderTimer = undefined;
    if (pendingOrder) {
      pendingOrder = null;
      render();
    }
  }, PENDING_ORDER_TTL_MS);
}

function scrollContentY(clientY: number): number {
  const scroll = document.getElementById("scroll");
  return scroll ? clientY - scroll.getBoundingClientRect().top + scroll.scrollTop : clientY;
}

function armReorder(handle: HTMLElement, unit: HTMLElement, section: ReorderSection, id: string): void {
  reorderUnits[section].push({ id, node: unit });
  unit.setAttribute("data-reorder", section);
  handle.addEventListener("pointerdown", (event: PointerEvent) => {
    if (event.button !== 0 || activeReorder || activeRename) return;
    const target = event.target as HTMLElement | null;
    if (target?.closest?.(".kebab, .filter, .chevron, input")) return;
    const units = reorderUnits[section];
    const from = units.findIndex((candidate) => candidate.id === id);
    if (from < 0 || units.length < 2) return;
    activeReorder = {
      section,
      units,
      handle,
      pointerId: event.pointerId,
      from,
      to: from,
      startY: scrollContentY(event.clientY),
      started: false,
      tops: [],
      heights: [],
    };
  });
}

function liftReorder(drag: ActiveReorder): void {
  const scroll = document.getElementById("scroll");
  const originTop = scroll ? scroll.getBoundingClientRect().top - scroll.scrollTop : 0;
  for (const unit of drag.units) {
    const rect = unit.node.getBoundingClientRect();
    drag.tops.push(rect.top - originTop);
    drag.heights.push(rect.height);
  }
  drag.started = true;
  try {
    drag.handle.setPointerCapture(drag.pointerId);
  } catch {
    /* pointer already released */
  }
  document.documentElement.classList.add("reordering");
  drag.units[drag.from].node.classList.add("dragging");
}

// How far neighbours shift to close the lifted unit's gap: its height plus the
// spacing after it (before it, for the last unit).
function reorderPitch(drag: ActiveReorder): number {
  const { tops, heights, from } = drag;
  if (from + 1 < tops.length) return tops[from + 1] - tops[from];
  if (from > 0) return tops[from] + heights[from] - (tops[from - 1] + heights[from - 1]);
  return heights[from];
}

function trackReorder(event: PointerEvent): void {
  const drag = activeReorder;
  if (!drag || event.pointerId !== drag.pointerId) return;
  if (!drag.started) {
    if (Math.abs(scrollContentY(event.clientY) - drag.startY) < REORDER_THRESHOLD_PX) return;
    liftReorder(drag);
  }
  event.preventDefault();
  const scroll = document.getElementById("scroll");
  if (scroll) {
    const bounds = scroll.getBoundingClientRect();
    if (event.clientY < bounds.top + REORDER_EDGE_PX) scroll.scrollTop -= REORDER_SCROLL_STEP_PX;
    else if (event.clientY > bounds.bottom - REORDER_EDGE_PX) scroll.scrollTop += REORDER_SCROLL_STEP_PX;
  }
  const delta = scrollContentY(event.clientY) - drag.startY;
  const midpoints = drag.tops.map((top, index) => top + drag.heights[index] / 2);
  drag.to = reorderTargetIndex(midpoints, drag.from, midpoints[drag.from] + delta);
  const pitch = reorderPitch(drag);
  drag.units.forEach((unit, index) => {
    let offset = 0;
    if (index === drag.from) offset = delta;
    else if (drag.from < drag.to && index > drag.from && index <= drag.to) offset = -pitch;
    else if (drag.to < drag.from && index >= drag.to && index < drag.from) offset = pitch;
    unit.node.style.transform = offset ? `translateY(${offset}px)` : "";
  });
}

function finishReorder(event: PointerEvent | null, commit: boolean): void {
  const drag = activeReorder;
  if (!drag || (event && event.pointerId !== drag.pointerId)) return;
  activeReorder = null;
  if (!drag.started) return;
  // Transitions live under .reordering; drop it first so nothing animates
  // back from a stale offset.
  document.documentElement.classList.remove("reordering");
  for (const unit of drag.units) {
    unit.node.classList.remove("dragging");
    unit.node.style.transform = "";
  }
  // The click that ends a drag must not also open or collapse the row.
  suppressClickAfterReorder = true;
  if (commit && drag.to !== drag.from) {
    const ids = movedIds(drag.units.map((unit) => unit.id), drag.from, drag.to);
    setPendingOrder(drag.section, ids);
    post({ action: "reorderSidebar", section: drag.section, ids });
    renderHeldForReorder = false;
    render();
    return;
  }
  if (renderHeldForReorder) {
    renderHeldForReorder = false;
    render();
  }
}

// A re-render replaces the nodes a pending (not yet lifted) drag points at.
function abandonReorderForRender(): void {
  if (activeReorder && !activeReorder.started) activeReorder = null;
}

function wireReorder(): void {
  document.addEventListener("pointermove", trackReorder);
  document.addEventListener("pointerup", (event) => finishReorder(event, true));
  document.addEventListener("pointercancel", (event) => finishReorder(event, false));
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && activeReorder?.started) {
      event.preventDefault();
      finishReorder(null, false);
    }
  });
  // A new press starts fresh; a click with no new press is the drag's own.
  document.addEventListener("pointerdown", () => { suppressClickAfterReorder = false; }, true);
  document.addEventListener("click", (event) => {
    if (!suppressClickAfterReorder) return;
    suppressClickAfterReorder = false;
    event.stopPropagation();
    event.preventDefault();
  }, true);
}

/** The New chat and Rooms rows: what ⌘T does, and how many rooms, with the ember while one waits. */
function renderToprail(): void {
  const shortcut = document.getElementById("newChatShortcut");
  if (shortcut) shortcut.textContent = current.newChatShortcut ?? "";
  const rooms = roomRows();
  const toggle = document.getElementById("roomsToggle");
  if (toggle) toggle.setAttribute("aria-expanded", roomsOpen ? "true" : "false");
  const count = document.getElementById("roomsCount");
  if (count) count.textContent = rooms.length ? String(rooms.length) : "";
  const ember = document.getElementById("roomsEmber");
  if (ember) ember.hidden = !rooms.some((room) => room.state === "waiting");
}

/* ── Render ─────────────────────────────────────────────────── */

function makeEyebrow(label: string): HTMLElement {
  const eye = el("div", "eyebrow");
  const title = el("span", "title");
  title.textContent = label;
  eye.appendChild(title);
  return eye;
}

/** Projects' header: its + adds a project (a folder, or a GitHub repository). */
function makeProjectsEyebrow(): HTMLElement {
  const eye = makeEyebrow("Projects");
  const add = el("span", "filter");
  add.innerHTML = GLYPHS.plusSmall;
  add.title = "Add a project";
  add.setAttribute("role", "button");
  add.setAttribute("aria-label", "Add a project");
  add.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "addProject", rect: rectOf(add) });
  });
  eye.appendChild(add);
  return eye;
}

function pinnedProjects(): ProjectRow[] {
  return current.projects.filter((project) => project.pinned);
}

function unpinnedProjects(): ProjectRow[] {
  return current.projects.filter((project) => !project.pinned);
}

function pinnedSessions(): TerminalNodeRow[] {
  const out: TerminalNodeRow[] = [];
  const seen = new Set<string>();
  const take = (row: TerminalNodeRow): void => {
    if (!row.pinned || seen.has(row.id)) return;
    seen.add(row.id);
    out.push(row);
  };
  for (const project of current.projects) {
    for (const row of project.items) take(row);
  }
  for (const row of current.unfiled) take(row);
  return out;
}

function recentSessions(): TerminalNodeRow[] {
  return current.unfiled.filter((row) => !row.pinned);
}

/* ── Threads (plan 2026-12-15-chat-mode, Phase 5b) ──────────── */

declare const SumiMark: { svg(size: number, options?: { label?: string; draw?: boolean }) : string } | undefined;

const MAX_THREAD_TITLE = 80;
const MAX_PROJECT_THREADS = 5;
const MAX_JUMP_QUERY = 200;
/** Rooms' list opens under its row, as the design has it; its count and ember say when to look. */
let roomsOpen = false;
/** What the search field holds, lowercased; empty shows the index. */
let jumpQuery = "";

/** A thread from native, held to its shape; null when it has no id. */
function sanitizeThread(raw: unknown): ThreadRow | null {
  if (!raw || typeof raw !== "object") return null;
  const t = raw as Record<string, unknown>;
  if (typeof t.id !== "string" || !t.id) return null;
  const title = typeof t.title === "string" && t.title.trim() ? t.title.trim() : "New chat";
  return {
    id: t.id,
    title: title.length > MAX_THREAD_TITLE ? `${title.slice(0, MAX_THREAD_TITLE - 1)}…` : title,
    subtitle: typeof t.subtitle === "string" ? t.subtitle : "",
    updated: typeof t.updated === "number" && Number.isFinite(t.updated) ? t.updated : 0,
    open: t.open === true,
    active: t.active === true,
    projectId: typeof t.projectId === "string" && t.projectId ? t.projectId : undefined,
    attentionState: typeof t.attentionState === "string" ? t.attentionState : undefined,
    attentionReason: typeof t.attentionReason === "string" ? t.attentionReason : undefined,
    outside: t.outside === true,
    agent: typeof t.agent === "string" ? t.agent : undefined,
    // A boolean, or a number from a boxed BOOL: only false (or 0) can't open.
    inUse: t.inUse === true || t.inUse === 1,
    canOpen: !(t.canOpen === false || t.canOpen === 0),
  };
}

const AGENT_NAMES: Record<string, string> = { "twin-sparrow": "Twin-Sparrow", claude: "Claude", codex: "Codex" };

function threadRows(): ThreadRow[] {
  return current.threads ?? [];
}

/** A project's chats and agents' sessions, newest first. */
function projectThreads(projectId: string): ThreadRow[] {
  return threadRows()
    .filter((thread) => thread.projectId === projectId)
    .sort((a, b) => b.updated - a.updated);
}

/** A thread as the attention helpers read rows. */
function threadAsAttentionRow(thread: ThreadRow): TerminalNodeRow {
  return { id: `thread:${thread.id}`, title: thread.title, attentionState: thread.attentionState };
}

function isWaiting(thread: ThreadRow): boolean {
  return attentionStateOf(thread.attentionState) === "waiting";
}

/** The day's threads: those active today, and any waiting on you, waiting first, then latest. */
function todayThreads(nowMs: number = Date.now()): ThreadRow[] {
  if (!threadRows().length) return [];
  const now = new Date(nowMs);
  const sameDay = (ms: number): boolean => {
    const d = new Date(ms);
    return d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() && d.getDate() === now.getDate();
  };
  return threadRows()
    .filter((thread) => isWaiting(thread) || sameDay(thread.updated))
    .sort((a, b) => Number(isWaiting(b)) - Number(isWaiting(a)) || b.updated - a.updated);
}

/** How long ago, as the design writes it: now, 2m, 1h, 3d. */
function ago(ms: number, now: number = Date.now()): string {
  const seconds = Math.max(0, Math.floor((now - ms) / 1000));
  if (seconds < 60) return "now";
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return `${minutes}m`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours}h`;
  return `${Math.floor(hours / 24)}d`;
}

/** A thread's row: the ember while it waits on you, the mark turning while it works, its title and its time. */
function makeThreadRow(thread: ThreadRow, nested = false): HTMLElement {
  const unavailable = thread.canOpen === false;
  const node = el("div", `row thread${thread.active ? " active" : ""}${nested ? " nested" : ""}${thread.open ? " open" : ""}${thread.outside ? " outside" : ""}${unavailable ? " unavailable" : ""}`);
  node.setAttribute("role", "button");
  node.tabIndex = 0;
  if (unavailable) node.setAttribute("aria-disabled", "true");
  const attention = attentionStateOf(thread.attentionState);
  const lead = el("span", `thread-mark${attention === "waiting" ? " waiting" : ""}`);
  if (attention === "working" && typeof SumiMark !== "undefined") {
    const phase = -Math.round(performance.now() % 2400);
    lead.classList.add("working");
    lead.style.setProperty("--sumi-phase", `${phase}ms`);
    lead.innerHTML = SumiMark.svg(10);
  }
  node.appendChild(lead);
  const text = el("div", "rtext");
  const title = el("div", "rtitle");
  title.textContent = thread.title;
  // An agent's own session says whose it is, and what opening it does: it
  // continues it in a chat, or, while it is in use elsewhere, a copy of it.
  const opens = unavailable ? "in use elsewhere · opens once it isn't" : thread.inUse ? "in use elsewhere · opens as a copy" : "opens as a chat";
  const origin = thread.outside && thread.agent ? `\n${AGENT_NAMES[thread.agent] ?? thread.agent} session · ${opens}` : "";
  title.title = `${thread.subtitle ? `${thread.title}\n${thread.subtitle}` : thread.title}${origin}`;
  text.appendChild(title);
  if (attention === "waiting" && thread.attentionReason) {
    const sub = el("div", "rsub reason");
    sub.textContent = thread.attentionReason;
    text.appendChild(sub);
  }
  node.appendChild(text);
  const time = el("span", `thread-time${thread.outside && thread.inUse ? " in-use" : ""}`);
  time.textContent = thread.outside && thread.inUse ? "in use" : ago(thread.updated);
  node.appendChild(time);
  const open = (): void => {
    if (!unavailable) post({ action: "openThread", id: thread.id });
  };
  node.addEventListener("click", open);
  node.addEventListener("keydown", (event) => {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      open();
    }
  });
  return node;
}

/** What the search finds: chats, terminals and rooms whose name or place holds every word. */
function jumpMatches(query: string): { threads: ThreadRow[]; nodes: TerminalNodeRow[]; rooms: RoomRow[] } {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const holds = (...texts: (string | undefined)[]): boolean => {
    const hay = texts.filter(Boolean).join(" ").toLowerCase();
    return words.every((word) => hay.includes(word));
  };
  return {
    threads: threadRows().filter((t) => holds(t.title, t.subtitle)),
    nodes: allNodes().filter((n) => holds(n.title, n.subtitle)),
    rooms: roomRows().filter((r) => holds(r.title, r.subtitle)),
  };
}

function renderJumpResults(scroll: HTMLElement): void {
  const found = jumpMatches(jumpQuery);
  const section = el("div", "section");
  section.appendChild(makeEyebrow("Results"));
  scroll.appendChild(section);
  for (const thread of found.threads) scroll.appendChild(makeThreadRow(thread));
  for (const row of found.nodes) scroll.appendChild(makeTerminalNodeRow(row));
  for (const room of found.rooms) scroll.appendChild(makeRoomRow(room));
  if (!found.threads.length && !found.nodes.length && !found.rooms.length) {
    const hint = el("div", "empty-hint");
    hint.textContent = "Nothing here has that name.";
    section.appendChild(hint);
  }
}

function roomRows(): RoomRow[] {
  return current.rooms ?? [];
}

const ROOM_STATES: readonly string[] = ["waiting", "working", "finished", "idle"];

/** A room from native, held to its shape; null when it has no id. */
function sanitizeRoom(raw: unknown): RoomRow | null {
  if (!raw || typeof raw !== "object") return null;
  const room = raw as Record<string, unknown>;
  if (typeof room.id !== "string" || !room.id) return null;
  const state = typeof room.state === "string" && ROOM_STATES.includes(room.state) ? room.state as RoomRow["state"] : "idle";
  return {
    id: room.id,
    title: typeof room.title === "string" ? room.title : "",
    subtitle: typeof room.subtitle === "string" ? room.subtitle : "",
    state,
    finding: room.finding === true,
    reason: typeof room.reason === "string" ? room.reason : "",
  };
}

function makeRoomRow(room: RoomRow): HTMLElement {
  const state = room.state && ROOM_STATES.includes(room.state) ? room.state : "idle";
  const node = el("div", `row room room-${state}`);
  const mark = el("span", `room-mark ${state}`);
  mark.setAttribute("aria-hidden", "true");
  node.appendChild(mark);

  const text = el("div", "rtext");
  const title = el("div", "rtitle");
  const shown = railTitle(room.title || "Room");
  title.textContent = shown;
  if (room.title && room.title !== shown) title.title = room.title;
  text.appendChild(title);
  const reason = state === "waiting" && room.reason ? room.reason : "";
  if (reason || room.subtitle) {
    const sub = el("div", reason ? "rsub reason" : "rsub");
    if (reason) {
      sub.textContent = reason;
    } else {
      fillSubtitle(sub, room.subtitle || "");
      subtitleObserver.observe(sub);
    }
    text.appendChild(sub);
  }
  node.appendChild(text);

  if (state === "waiting") {
    const aside = el("span", "room-aside waiting");
    aside.textContent = "needs you";
    node.appendChild(aside);
  } else if (room.finding) {
    const aside = el("span", "room-aside");
    aside.innerHTML = GLYPHS.doc;
    aside.appendChild(document.createTextNode("finding"));
    aside.title = "Its finding is in";
    node.appendChild(aside);
  }

  const kebab = el("span", "kebab");
  kebab.innerHTML = GLYPHS.kebab;
  kebab.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "rowMenu", section: "room", id: room.id, rect: rectOf(kebab) });
  });
  node.appendChild(kebab);
  node.addEventListener("click", () => post({ action: "rowClick", section: "room", id: room.id }));
  node.addEventListener("contextmenu", (e) => {
    e.preventDefault();
    post({ action: "rowMenu", section: "room", id: room.id, rect: rectOf(node) });
  });
  return node;
}

function renderWorkspaceIndex(scroll: HTMLElement): void {
  reorderUnits = { projects: [], recents: [], rooms: [] };
  // Rooms, once its row opens it: what is happening away from here. The row
  // above is its heading, and carries its +.
  if (roomsOpen) {
    const rooms = withPendingOrder("rooms", roomRows());
    const roomsSection = el("div", "section rooms-list");
    if (rooms.length) {
      for (const room of rooms) {
        const node = makeRoomRow(room);
        if (rooms.length > 1) armReorder(node, node, "rooms", room.id);
        roomsSection.appendChild(node);
      }
    } else {
      const hint = el("div", "empty-hint");
      hint.textContent = "No rooms yet.";
      roomsSection.appendChild(hint);
    }
    scroll.appendChild(roomsSection);
  }

  const pinned = pinnedProjects();
  const pinnedNodes = pinnedSessions();
  if (pinned.length || pinnedNodes.length) {
    const section = el("div", "section");
    section.appendChild(makeEyebrow("Pinned"));
    scroll.appendChild(section);
    for (const project of pinned) scroll.appendChild(makeProjectSection(project));
    for (const row of pinnedNodes) scroll.appendChild(makeTerminalNodeRow(row));
  }

  const projects = withPendingOrder("projects", unpinnedProjects());
  const projectsSection = el("div", "section");
  projectsSection.appendChild(makeProjectsEyebrow());
  scroll.appendChild(projectsSection);
  if (projects.length) {
    for (const project of projects) scroll.appendChild(makeProjectSection(project, projects.length > 1));
  } else if (!pinned.length && current.emptyProjectsHint) {
    const hint = el("div", "empty-hint");
    hint.textContent = current.emptyProjectsHint;
    projectsSection.appendChild(hint);
  }

  // Today: the day's chats, the one waiting on you first.
  const today = todayThreads();
  const todaySection = el("div", "section loose");
  todaySection.appendChild(makeEyebrow("Today"));
  if (today.length) {
    for (const thread of today) todaySection.appendChild(makeThreadRow(thread));
  } else {
    const hint = el("div", "empty-hint");
    hint.textContent = "No chats yet today. ⌘T starts one.";
    todaySection.appendChild(hint);
  }
  scroll.appendChild(todaySection);
}

/* ── Settings index ─────────────────────────────────────────── */

const SETTINGS_GROUPS: readonly string[] = ["You", "Work", "Projects", "More"];
const MAX_SETTINGS_QUERY = 200;

/* The index's marks, from the Settings sketch: 12×12, stroke 0.8. */
const SETTINGS_GLYPHS: Record<string, string> = {
  back: `<svg ${MARK}><path d="M7.2 2.8 L4 6 L7.2 9.2"/></svg>`,
  find: `<svg ${MARK}><circle cx="5.2" cy="5.2" r="3.2"/><line x1="7.6" y1="7.6" x2="10.2" y2="10.2"/></svg>`,
  sliders: `<svg ${MARK}><line x1="2" y1="3.5" x2="10" y2="3.5"/><circle cx="4.5" cy="3.5" r="1.2"/><line x1="2" y1="8.5" x2="10" y2="8.5"/><circle cx="7.5" cy="8.5" r="1.2"/></svg>`,
  palette: `<svg ${MARK}><path d="M6 1.5 C3.4 1.5 1.5 3.4 1.5 5.9 C1.5 8.5 3.5 10.5 6 10.5 C6.7 10.5 7.1 10 7.1 9.4 C7.1 8.9 6.8 8.6 6.8 8.1 C6.8 7.5 7.2 7.1 7.8 7.1 H8.8 C9.8 7.1 10.5 6.4 10.5 5.4 C10.5 3.2 8.5 1.5 6 1.5 Z"/><circle cx="3.8" cy="6.2" r="0.62" fill="currentColor" stroke="none"/><circle cx="4.5" cy="3.9" r="0.62" fill="currentColor" stroke="none"/><circle cx="6.9" cy="3.4" r="0.62" fill="currentColor" stroke="none"/><circle cx="8.7" cy="4.9" r="0.62" fill="currentColor" stroke="none"/></svg>`,
  terminal: `<svg ${MARK}><rect x="1.4" y="2.2" width="9.2" height="7.6" rx="0.8"/><path d="M3.4 4.8 L5 6 L3.4 7.2"/><line x1="5.8" y1="7.4" x2="8" y2="7.4"/></svg>`,
  keyboard: `<svg ${MARK}><rect x="1.2" y="3" width="9.6" height="6" rx="0.8"/><line x1="3" y1="7.2" x2="9" y2="7.2"/><line x1="3" y1="5" x2="3.4" y2="5"/><line x1="5" y1="5" x2="5.4" y2="5"/><line x1="7" y1="5" x2="7.4" y2="5"/></svg>`,
  create: `<svg ${MARK}><rect x="1.85" y="1.85" width="8.3" height="8.3" rx="1"/><line x1="6" y1="3.85" x2="6" y2="8.15"/><line x1="3.85" y1="6" x2="8.15" y2="6"/></svg>`,
  door: `<svg ${MARK}><path d="M3 10.2 V2.2 H8.6 V10.2"/><line x1="1.8" y1="10.2" x2="10.2" y2="10.2"/><circle cx="7.1" cy="6.4" r="0.35"/></svg>`,
  person: `<svg ${MARK}><circle cx="6" cy="4.05" r="1.65"/><path d="M2.75 10.05 C3.05 8.25 4.3 7.35 6 7.35 S8.95 8.25 9.25 10.05"/></svg>`,
  plug: `<svg ${MARK}><path d="M4 1.8 V4 M8 1.8 V4"/><path d="M2.8 4 H9.2 V5.6 A3.2 3.2 0 0 1 2.8 5.6 Z"/><line x1="6" y1="8.8" x2="6" y2="10.4"/></svg>`,
  prompt: `<svg ${MARK}><path d="M2.35 3.15 L5.65 6 L2.35 8.85"/><line x1="6.15" y1="9.15" x2="10.15" y2="9.15"/></svg>`,
  dots: `<svg ${MARK}><circle cx="3" cy="6" r="0.5"/><circle cx="6" cy="6" r="0.5"/><circle cx="9" cy="6" r="0.5"/></svg>`,
};

/** The search keeps its text and focus across native's pushes: one field, kept. */
let settingsSearchInput: HTMLInputElement | null = null;

function settingsOpen(): boolean {
  return current.settings?.open === true;
}

function sanitizeSettingsIndex(raw: unknown): SettingsIndex | undefined {
  if (!raw || typeof raw !== "object") return undefined;
  const index = raw as Record<string, unknown>;
  if (index.open !== true) return undefined;
  const pages: SettingsIndexPage[] = [];
  if (Array.isArray(index.pages)) {
    for (const item of index.pages) {
      if (!item || typeof item !== "object") continue;
      const page = item as Record<string, unknown>;
      if (typeof page.id !== "string" || !page.id) continue;
      pages.push({
        id: page.id,
        group: typeof page.group === "string" && SETTINGS_GROUPS.includes(page.group) ? page.group : "More",
        title: typeof page.title === "string" && page.title ? page.title : page.id,
        glyph: typeof page.glyph === "string" ? page.glyph : "",
      });
    }
  }
  return { open: true, page: typeof index.page === "string" ? index.page : "", pages };
}

function settingsSearchField(): HTMLInputElement {
  if (settingsSearchInput) return settingsSearchInput;
  const input = el("input", "settings-search-input") as HTMLInputElement;
  input.type = "search";
  input.placeholder = "Search settings";
  input.spellcheck = false;
  input.autocomplete = "off";
  input.maxLength = MAX_SETTINGS_QUERY;
  input.setAttribute("aria-label", "Search settings");
  input.addEventListener("input", () => post({ action: "settingsSearch", query: input.value.slice(0, MAX_SETTINGS_QUERY) }));
  input.addEventListener("keydown", (event) => {
    if (event.key !== "Escape") return;
    event.preventDefault();
    event.stopPropagation();
    if (input.value) {
      input.value = "";
      post({ action: "settingsSearch", query: "" });
    } else {
      post({ action: "settingsClose" });
    }
  });
  settingsSearchInput = input;
  return input;
}

function focusSettingsSearch(): void {
  if (!settingsOpen()) return;
  const input = settingsSearchField();
  input.focus();
  input.select();
}

function renderSettingsIndex(scroll: HTMLElement): void {
  const index = current.settings!;
  const hadFocus = document.activeElement === settingsSearchInput;

  const back = el("button", "settings-back");
  back.setAttribute("type", "button");
  const backGlyph = el("span", "glyph");
  backGlyph.innerHTML = SETTINGS_GLYPHS.back;
  const backLabel = el("span");
  backLabel.textContent = "Back to work";
  back.append(backGlyph, backLabel);
  back.addEventListener("click", () => post({ action: "settingsClose" }));
  scroll.appendChild(back);

  const search = el("label", "settings-search");
  const searchGlyph = el("span", "glyph");
  searchGlyph.innerHTML = SETTINGS_GLYPHS.find;
  const key = el("span", "settings-search-key");
  key.textContent = "⌘F";
  key.setAttribute("aria-hidden", "true");
  search.append(searchGlyph, settingsSearchField(), key);
  scroll.appendChild(search);

  for (const group of SETTINGS_GROUPS) {
    const pages = index.pages.filter((page) => page.group === group);
    if (!pages.length) continue;
    const section = el("div", "section settings-group");
    section.appendChild(makeEyebrow(group));
    for (const page of pages) {
      const row = el("button", "settings-nav");
      row.setAttribute("type", "button");
      const selected = page.id === index.page;
      row.setAttribute("aria-current", selected ? "page" : "false");
      const glyph = el("span", "glyph");
      glyph.innerHTML = SETTINGS_GLYPHS[page.glyph] ?? SETTINGS_GLYPHS.dots;
      const title = el("span", "settings-nav-title");
      title.textContent = page.title;
      if (page.group === "Projects") title.title = page.title;
      row.append(glyph, title);
      row.addEventListener("click", () => {
        // A page chosen ends the search; native shows the page whole.
        if (settingsSearchInput) settingsSearchInput.value = "";
        post({ action: "settingsShowPage", page: page.id });
      });
      section.appendChild(row);
    }
    scroll.appendChild(section);
  }
  if (hadFocus) settingsSearchInput?.focus();
}

function renderScroll(): void {
  const scroll = document.getElementById("scroll");
  if (!scroll) return;
  scroll.querySelectorAll(".rsub").forEach((node) => subtitleObserver.unobserve(node));
  abandonReorderForRender();
  scroll.replaceChildren();
  if (settingsOpen()) {
    renderSettingsIndex(scroll);
    return;
  }
  if (jumpQuery) {
    renderJumpResults(scroll);
  } else {
    renderWorkspaceIndex(scroll);
  }
}

function render(): void {
  renderGeneration += 1;
  rendering = true;
  try {
    document.documentElement.setAttribute("data-theme", current.theme);
    const zoom = typeof current.zoom === "number" && Number.isFinite(current.zoom) && current.zoom > 0
      ? current.zoom
      : 1;
    document.documentElement.style.setProperty("--sb-zoom", String(zoom));
    document.documentElement.setAttribute("data-hairlines", current.hairlines ? "on" : "off");
    document.documentElement.setAttribute("data-settings", settingsOpen() ? "open" : "closed");
    renderToprail();
    renderScroll();
    if (allNodes().length) attentionPrimed = true;
    forgetAttentionOfGoneRows();
  } finally {
    rendering = false;
  }
}

function wireChrome(): void {
  const collapse = document.getElementById("collapse");
  if (collapse) {
    collapse.innerHTML = GLYPHS.sidebar;
    collapse.addEventListener("click", () => post({ action: "toggleCollapse" }));
  }
  const searchTrigger = document.getElementById("searchTrigger");
  if (searchTrigger) {
    // Opens the Library; the id and action keep "search" from Open Quickly days.
    searchTrigger.innerHTML = GLYPHS.history;
    searchTrigger.addEventListener("click", () => post({ action: "openSearch" }));
  }
  const filesTrigger = document.getElementById("filesTrigger");
  if (filesTrigger) {
    filesTrigger.innerHTML = GLYPHS.files;
    filesTrigger.addEventListener("click", () => post({ action: "toggleFiles" }));
  }
  const newFolder = document.getElementById("newFolder");
  if (newFolder) {
    newFolder.innerHTML = GLYPHS.folderPlus;
    newFolder.addEventListener("click", (e) => {
      e.stopPropagation();
      post({ action: "addProject", rect: rectOf(newFolder) });
    });
  }
  const newChat = document.getElementById("newChatAction");
  if (newChat) {
    const host = newChat.querySelector("[data-glyph]");
    if (host) host.innerHTML = GLYPHS.plusSmall;
    // As ⌘T's New Chat: in this window's folder, with the agent last chosen.
    newChat.addEventListener("click", () => post({ action: "newChat" }));
  }
  const roomsToggle = document.getElementById("roomsToggle");
  if (roomsToggle) {
    const host = roomsToggle.querySelector("[data-glyph]");
    if (host) host.innerHTML = SETTINGS_GLYPHS.door;
    roomsToggle.addEventListener("click", () => {
      roomsOpen = !roomsOpen;
      render();
    });
  }
  const newRoom = document.getElementById("newRoom");
  if (newRoom) {
    newRoom.innerHTML = GLYPHS.plusSmall;
    // Opens the brief in Room mode, as the Rooms header's + did.
    newRoom.addEventListener("click", (e) => {
      e.stopPropagation();
      post({ action: "newRoom" });
    });
  }
  wireJump();
  document.addEventListener("keydown", (event) => {
    if (settingsOpen()) {
      // ⌘F finds a setting; Esc goes back to work (the search's own Esc first clears it).
      if (event.key.toLowerCase() === "f" && event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey) {
        event.preventDefault();
        focusSettingsSearch();
      } else if (event.key === "Escape" && event.target !== settingsSearchInput) {
        event.preventDefault();
        post({ action: "settingsClose" });
      }
      return;
    }
  });
}

/** Search or jump to: filters chats, terminals and rooms by name; ⏎ opens the first, ⎋ clears. */
function wireJump(): void {
  const input = document.getElementById("jumpInput") as HTMLInputElement | null;
  const field = document.getElementById("jump");
  if (!input || !field) return;
  const glyphHost = field.querySelector("[data-glyph]");
  if (glyphHost) glyphHost.innerHTML = SETTINGS_GLYPHS.find;
  input.maxLength = MAX_JUMP_QUERY;
  input.addEventListener("input", () => {
    jumpQuery = input.value.trim().slice(0, MAX_JUMP_QUERY);
    renderScroll();
  });
  input.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      input.value = "";
      jumpQuery = "";
      input.blur();
      renderScroll();
      // Back to the tab you were in.
      post({ action: "jumpDone" });
    } else if (event.key === "Enter" && jumpQuery) {
      event.preventDefault();
      const first = document.querySelector<HTMLElement>("#scroll .row");
      first?.click();
    }
  });
}

function setState(state: SidebarState): void {
  const revision = typeof state.revision === "number" && Number.isFinite(state.revision)
    ? state.revision
    : null;
  if (revision !== null && revision <= lastAppliedStateRevision) {
    return;
  }
  if (revision !== null) {
    lastAppliedStateRevision = revision;
  }
  current = {
    theme: sidebarThemeFrom(state.theme),
    workspaceName: state.workspaceName || state.profileName || "Aurelian",
    profileName: state.profileName || "",
    primaryActions: Array.isArray(state.primaryActions) ? state.primaryActions : [],
    projects: Array.isArray(state.projects) ? state.projects : [],
    unfiled: Array.isArray(state.unfiled) ? state.unfiled : [],
    operators: Array.isArray(state.operators) ? state.operators : [],
    nodesFilter: state.nodesFilter || "all",
    emptyProjectsHint: state.emptyProjectsHint || "",
    zoom: typeof state.zoom === "number" && Number.isFinite(state.zoom) ? state.zoom : 1,
    hairlines: state.hairlines === true,
    createOpen: state.createOpen === true,
    rooms: Array.isArray(state.rooms) ? state.rooms.map(sanitizeRoom).filter((room): room is RoomRow => room !== null) : [],
    threads: Array.isArray(state.threads) ? state.threads.map(sanitizeThread).filter((thread): thread is ThreadRow => thread !== null) : [],
    newChatShortcut: typeof state.newChatShortcut === "string" ? state.newChatShortcut.slice(0, 8) : "",
    settings: sanitizeSettingsIndex(state.settings),
  };
  // Each time Settings opens, its search starts empty.
  if (!current.settings && settingsSearchInput) settingsSearchInput.value = "";
  if (activeRename && !stateContainsActiveRename(current)) {
    activeRename = null;
    activeRenameFinisher = null;
  }
  if (pendingOrder && sharesOrder(rowsOfSection(pendingOrder.section), pendingOrder.ids)) {
    clearPendingOrder();
  }
  if (activeReorder?.started) {
    renderHeldForReorder = true;
    return;
  }
  render();
}

/** ⇧⌘O: the cursor into Search or jump to, its text selected to type over. */
function focusJump(): void {
  const input = document.getElementById("jumpInput") as HTMLInputElement | null;
  if (!input || settingsOpen()) return;
  input.focus();
  input.select();
}

function commitActiveRenameAndNewSession(): boolean {
  return activeRenameFinisher?.(false, true) ?? false;
}

w.AurelianSidebar = { setState, commitActiveRenameAndNewSession, focusSettingsSearch, focusJump };

wireChrome();
wireReorder();
post({ action: "ready" });
