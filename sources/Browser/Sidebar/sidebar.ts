/**
 * Aurelian Sidebar TypeScript surface (Hara / japanese-design).
 * Projects hierarchy: Profile / Create / Search top rail, then Projects
 * (named containers of Terminal nodes) and a trailing Unfiled catch-all.
 * Monochrome; one status accent (attention dot), or a custom per-node color.
 * Native owns menus, popovers, persistence, and the bottom-anchored Settings
 * control.
 *
 * Bridge: inbound  window.AurelianSidebar.setState(state)
 *         outbound window.webkit.messageHandlers.sidebar.postMessage({action,...})
 */

type SidebarTheme = "light" | "dark";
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
}

interface ProjectRow {
  id: string;
  title: string;
  collapsed?: boolean;
  kind?: ProjectKind;
  subtitle?: string; // path, or "owner/repo" for github projects (shown as a tooltip)
  items: TerminalNodeRow[];
  editing?: boolean;
}

interface SidebarState {
  revision?: number;
  theme: SidebarTheme;
  profileName?: string;
  primaryActions: PrimaryAction[];
  projects: ProjectRow[];
  unfiled: TerminalNodeRow[];
  nodesFilter: NodeKindFilter;
  emptyProjectsHint?: string;
  searchQuery?: string;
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

/** 12-dot circular spinner matching circular.png — SVG so recolor is reliable in WKWebView. */
function circularMarkerSvg(): string {
  const cx = 48;
  const cy = 48;
  const ringR = 34;
  const dotR = 6;
  const dots: string[] = [];
  for (let i = 0; i < 12; i++) {
    // Start at top, clockwise — matches the circular.png asset.
    const ang = ((-90 + i * 30) * Math.PI) / 180;
    const x = cx + ringR * Math.cos(ang);
    const y = cy + ringR * Math.sin(ang);
    dots.push(`<circle cx="${x.toFixed(2)}" cy="${y.toFixed(2)}" r="${dotR}" fill="currentColor"/>`);
  }
  return `<svg class="marker-svg" viewBox="0 0 96 96" width="15" height="15" aria-hidden="true" xmlns="http://www.w3.org/2000/svg">${dots.join("")}</svg>`;
}

const GLYPHS: Record<string, string> = {
  sidebar: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><path d="M4,3 H6.2 V13 H4 A2,2 0 0 1 2,11 V5 A2,2 0 0 1 4,3 Z" fill="currentColor" stroke="none"/><rect x="2" y="3" width="12" height="10" rx="2"/><line x1="6.2" y1="3.4" x2="6.2" y2="12.6"/></svg>`,
  search: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.35"><circle cx="7" cy="7" r="4.2"/><line x1="10.2" y1="10.2" x2="13.5" y2="13.5" stroke-linecap="round"/></svg>`,
  plus: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4"><circle cx="8" cy="8" r="6.3"/><line x1="8" y1="5.2" x2="8" y2="10.8" stroke-linecap="round"/><line x1="5.2" y1="8" x2="10.8" y2="8" stroke-linecap="round"/></svg>`,
  filter: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><line x1="3" y1="5" x2="13" y2="5"/><line x1="5" y1="8" x2="11" y2="8"/><line x1="7" y1="11" x2="9" y2="11"/></svg>`,
  kebab: `<svg viewBox="0 0 16 16" fill="currentColor"><circle cx="8" cy="3.5" r="1.25"/><circle cx="8" cy="8" r="1.25"/><circle cx="8" cy="12.5" r="1.25"/></svg>`,
  chevron: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4"><path d="M5.5 3.5l5 4.5-5 4.5" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  github: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"><circle cx="5" cy="3.6" r="1.5"/><circle cx="5" cy="12.4" r="1.5"/><circle cx="11.5" cy="8" r="1.5"/><line x1="5" y1="5.1" x2="5" y2="10.9"/><path d="M5,8 C5,9.4 6.3,9 7.3,8.9 C9,8.7 10,8.5 10.1,8.2" fill="none"/></svg>`,
};

const w = window as unknown as {
  webkit?: { messageHandlers?: { sidebar?: { postMessage: (m: unknown) => void } } };
  AurelianSidebar?: {
    setState: (s: SidebarState) => void;
    commitActiveRenameAndNewSession: () => boolean;
  };
};

function post(msg: SidebarMessage): void {
  try {
    w.webkit?.messageHandlers?.sidebar?.postMessage(msg);
  } catch {
    /* preview / plain browser */
  }
}

function rectOf(node: HTMLElement): { x: number; y: number; w: number; h: number } {
  const r = node.getBoundingClientRect();
  return { x: r.left, y: r.top, w: r.width, h: r.height };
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

function monogram(name: string): string {
  const trimmed = (name || "").trim();
  if (!trimmed) return "?";
  const parts = trimmed.split(/\s+/);
  const first = parts[0]?.[0] || "";
  const last = parts.length > 1 ? parts[parts.length - 1]?.[0] || "" : "";
  return (first + last).toUpperCase() || "?";
}

let current: SidebarState = {
  theme: "dark",
  profileName: "",
  primaryActions: [],
  projects: [],
  unfiled: [],
  nodesFilter: "all",
};
let searchQuery = "";
let activeRename: ActiveRename | null = null;
let activeRenameFinisher: ((cancel: boolean, createNewSession?: boolean) => boolean) | null = null;
let rendering = false;
let renderGeneration = 0;
let lastAppliedStateRevision = 0;

function matches(text: string | undefined): boolean {
  if (!searchQuery) return true;
  return (text || "").toLowerCase().includes(searchQuery);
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

function makeTerminalNodeRow(row: TerminalNodeRow): HTMLElement {
  const node = el("div", `row recent${row.active ? " active" : ""}`);

  if (row.editing) {
    const input = makeRenameInput("node", row.id, row.title || "");
    node.appendChild(input);
    requestAnimationFrame(() => {
      input.focus();
      input.select();
    });
    return node;
  }

  // Leading circular marker — 12-dot spinner matching circular.png.
  // Inline SVG (not CSS mask of a black PNG): WKWebView luminance masks made
  // the asset invisible; SVG currentColor recolors reliably.
  const color = typeof row.color === "string" && row.color.trim() ? row.color.trim() : "";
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
  marker.innerHTML = circularMarkerSvg();
  if (color) {
    marker.style.color = color;
    marker.setAttribute("data-color", color);
    marker.title = `Color ${color}`;
  }
  node.appendChild(marker);

  const text = el("div", "rtext");
  const title = el("div", "rtitle");
  title.textContent = row.title || "";
  text.appendChild(title);
  if (row.subtitle) {
    const sub = el("div", "rsub");
    sub.textContent = row.subtitle;
    text.appendChild(sub);
  }
  node.appendChild(text);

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

function makeProjectSection(project: ProjectRow): HTMLElement {
  const section = el("div", "section group");
  // Project identity row (Conductor-like monogram + semibold title), not a mono eyebrow.
  const header = el("div", "project-header");

  const chevron = el("span", `chevron${project.collapsed ? " collapsed" : ""}`);
  chevron.innerHTML = GLYPHS.chevron;
  chevron.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "toggleProjectCollapse", id: project.id });
  });
  header.appendChild(chevron);

  const avatar = el("span", "avatar");
  avatar.textContent = monogram(project.title || "P");
  header.appendChild(avatar);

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
    if (project.items.length) {
      const count = el("span", "count");
      count.textContent = String(project.items.length);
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
    const items = project.items.filter((r) => matches(r.title) || matches(r.subtitle));
    if (items.length) {
      for (const r of items) section.appendChild(makeTerminalNodeRow(r));
    } else {
      const hint = el("div", "empty-hint");
      hint.textContent = "No sessions yet — click + to add one.";
      section.appendChild(hint);
    }
  }
  return section;
}

/* ── Top rail (static-feeling; re-rendered on setState, not on search) ─ */

function renderTopRail(): void {
  const profile = document.getElementById("profile");
  if (profile) {
    profile.replaceChildren();
    const avatar = el("span", "avatar");
    avatar.textContent = monogram(current.profileName || "");
    profile.appendChild(avatar);
    const name = el("span", "label");
    name.textContent = current.profileName || "Profile";
    profile.appendChild(name);
    profile.onclick = () => post({ action: "profileClick" });
  }

  const createRow = document.getElementById("createRow");
  if (createRow) {
    createRow.replaceChildren();
    for (const a of current.primaryActions) {
      const row = el("div", "action");
      row.appendChild(glyph(a.glyph));
      const label = el("span", "label");
      label.textContent = a.label;
      row.appendChild(label);
      row.addEventListener("click", () => post({ action: "primaryAction", id: a.id, rect: rectOf(row) }));
      createRow.appendChild(row);
    }
  }
}

/* ── Render ─────────────────────────────────────────────────── */

function renderScroll(): void {
  const scroll = document.getElementById("scroll");
  if (!scroll) return;
  scroll.replaceChildren();

  // Projects
  const projectsSection = el("div", "section");
  const projectsEye = el("div", "eyebrow");
  const projectsTitle = el("span", "title");
  projectsTitle.textContent = "Projects";
  projectsEye.appendChild(projectsTitle);
  const filterBtn = el("span", `filter${current.nodesFilter !== "all" ? " on" : ""}`);
  filterBtn.innerHTML = GLYPHS.filter;
  filterBtn.title = "Filter terminal nodes";
  filterBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "nodesFilter", rect: rectOf(filterBtn), current: current.nodesFilter });
  });
  projectsEye.appendChild(filterBtn);
  const addProjectBtn = el("span", "filter");
  addProjectBtn.innerHTML = GLYPHS.plus;
  addProjectBtn.title = "Add project";
  addProjectBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "addProject", rect: rectOf(addProjectBtn) });
  });
  projectsEye.appendChild(addProjectBtn);
  projectsSection.appendChild(projectsEye);
  scroll.appendChild(projectsSection);

  if (current.projects.length) {
    for (const p of current.projects) scroll.appendChild(makeProjectSection(p));
  } else if (!searchQuery && current.emptyProjectsHint) {
    const hint = el("div", "empty-hint");
    hint.textContent = current.emptyProjectsHint;
    projectsSection.appendChild(hint);
  }

  // Unfiled — permanent catch-all for sessions with no project; only shown
  // once something actually lands there (nothing is ever manually "added").
  if (current.unfiled.length) {
    const unfiledSection = el("div", "section");
    const unfiledEye = el("div", "eyebrow");
    const unfiledTitle = el("span", "title");
    unfiledTitle.textContent = "Unfiled";
    unfiledEye.appendChild(unfiledTitle);
    unfiledSection.appendChild(unfiledEye);
    const items = current.unfiled.filter((r) => matches(r.title) || matches(r.subtitle));
    for (const r of items) unfiledSection.appendChild(makeTerminalNodeRow(r));
    scroll.appendChild(unfiledSection);
  }
}

function render(): void {
  renderGeneration += 1;
  rendering = true;
  try {
    document.documentElement.setAttribute("data-theme", current.theme);
    renderTopRail();
    renderScroll();
  } finally {
    rendering = false;
  }
}

/* ── Static chrome (collapse + search) ──────────────────────── */

function wireChrome(): void {
  const collapse = document.getElementById("collapse");
  if (collapse) {
    collapse.innerHTML = GLYPHS.sidebar;
    collapse.addEventListener("click", () => post({ action: "toggleCollapse" }));
  }
  const searchIcon = document.getElementById("searchIcon");
  if (searchIcon) searchIcon.innerHTML = GLYPHS.search;
  const search = document.getElementById("search") as HTMLInputElement | null;
  if (search) {
    search.addEventListener("input", () => {
      searchQuery = search.value.trim().toLowerCase();
      renderScroll();
      post({ action: "searchChanged", query: search.value });
    });
  }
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
    theme: state.theme === "light" ? "light" : "dark",
    profileName: state.profileName || "",
    primaryActions: Array.isArray(state.primaryActions) ? state.primaryActions : [],
    projects: Array.isArray(state.projects) ? state.projects : [],
    unfiled: Array.isArray(state.unfiled) ? state.unfiled : [],
    nodesFilter: state.nodesFilter || "all",
    emptyProjectsHint: state.emptyProjectsHint || "",
    searchQuery: state.searchQuery || "",
  };
  if (activeRename && !stateContainsActiveRename(current)) {
    activeRename = null;
    activeRenameFinisher = null;
  }
  const search = document.getElementById("search") as HTMLInputElement | null;
  if (search && typeof state.searchQuery === "string" && document.activeElement !== search) {
    search.value = state.searchQuery;
    searchQuery = state.searchQuery.trim().toLowerCase();
  }
  render();
}

function commitActiveRenameAndNewSession(): boolean {
  return activeRenameFinisher?.(false, true) ?? false;
}

w.AurelianSidebar = { setState, commitActiveRenameAndNewSession };

wireChrome();
post({ action: "ready" });
