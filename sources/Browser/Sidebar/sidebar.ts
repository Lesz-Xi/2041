/**
 * Aurelian Sidebar TypeScript surface (Hara / japanese-design).
 * Claude-style hierarchy: top bar (collapse + search), primary actions,
 * Pinned projects, Recent sessions, footer. Monochrome; one status accent
 * (attention dot). Native owns menus, popovers, and persistence.
 *
 * Bridge: inbound  window.AurelianSidebar.setState(state)
 *         outbound window.webkit.messageHandlers.sidebar.postMessage({action,...})
 */

type SidebarTheme = "light" | "dark";
type RecentKind = "shell" | "agent";
type RecentsFilter = "all" | "shell" | "agent";

interface PrimaryAction {
  id: string;
  label: string;
  glyph: string; // key into GLYPHS
}

interface PinnedRow {
  id: string;
  title: string;
  path?: string;
  active?: boolean;
  editing?: boolean;
}

interface RecentRow {
  id: string;
  title: string;
  subtitle?: string;
  kind?: RecentKind;
  live?: boolean;
  attention?: boolean;
  active?: boolean;
}

interface SidebarState {
  theme: SidebarTheme;
  primaryActions: PrimaryAction[];
  pinned: PinnedRow[];
  recents: RecentRow[];
  recentsFilter: RecentsFilter;
  footer: { label: string };
  emptyPinnedHint?: string;
  emptyRecentsHint?: string;
  searchQuery?: string;
}

interface SidebarMessage {
  action: string;
  [key: string]: unknown;
}

const GLYPHS: Record<string, string> = {
  sidebar: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><rect x="2" y="3" width="12" height="10" rx="2"/><line x1="6.2" y1="3.4" x2="6.2" y2="12.6"/></svg>`,
  search: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.35"><circle cx="7" cy="7" r="4.2"/><line x1="10.2" y1="10.2" x2="13.5" y2="13.5" stroke-linecap="round"/></svg>`,
  plus: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4"><circle cx="8" cy="8" r="6.3"/><line x1="8" y1="5.2" x2="8" y2="10.8" stroke-linecap="round"/><line x1="5.2" y1="8" x2="10.8" y2="8" stroke-linecap="round"/></svg>`,
  sparkle: `<svg viewBox="0 0 16 16" fill="currentColor"><path d="M8 1.6l1.3 3.4 3.4 1.3-3.4 1.3L8 11l-1.3-3.4L3.3 6.3l3.4-1.3L8 1.6z"/></svg>`,
  gear: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.25"><circle cx="8" cy="8" r="2.3"/><path d="M8 1.6v2M8 12.4v2M1.6 8h2M12.4 8h2M3.5 3.5l1.4 1.4M11.1 11.1l1.4 1.4M12.5 3.5l-1.4 1.4M4.9 11.1l-1.4 1.4"/></svg>`,
  filter: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><line x1="3" y1="5" x2="13" y2="5"/><line x1="5" y1="8" x2="11" y2="8"/><line x1="7" y1="11" x2="9" y2="11"/></svg>`,
  kebab: `<svg viewBox="0 0 16 16" fill="currentColor"><circle cx="8" cy="3.5" r="1.25"/><circle cx="8" cy="8" r="1.25"/><circle cx="8" cy="12.5" r="1.25"/></svg>`,
};

const w = window as unknown as {
  webkit?: { messageHandlers?: { sidebar?: { postMessage: (m: unknown) => void } } };
  AurelianSidebar?: { setState: (s: SidebarState) => void };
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

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function glyph(name: string): HTMLElement {
  const span = el("span", "glyph");
  span.innerHTML = GLYPHS[name] || "";
  return span;
}

let current: SidebarState = {
  theme: "dark",
  primaryActions: [],
  pinned: [],
  recents: [],
  recentsFilter: "all",
  footer: { label: "Settings" },
};
let searchQuery = "";

function matches(text: string | undefined): boolean {
  if (!searchQuery) return true;
  return (text || "").toLowerCase().includes(searchQuery);
}

/* ── Row builders ───────────────────────────────────────────── */

function makePinnedRow(row: PinnedRow): HTMLElement {
  const node = el("div", `row pinned${row.active ? " active" : ""}`);

  if (row.editing) {
    const input = el("input", "rename");
    input.type = "text";
    input.value = row.title || "";
    input.spellcheck = false;
    node.appendChild(input);
    requestAnimationFrame(() => {
      input.focus();
      input.select();
    });
    const commit = () => post({ action: "renameCommit", section: "pinned", id: row.id, title: input.value });
    input.addEventListener("keydown", (e) => {
      if (e.key === "Enter") { commit(); }
      else if (e.key === "Escape") { post({ action: "renameCancel", section: "pinned", id: row.id }); }
    });
    input.addEventListener("blur", commit);
    return node;
  }

  const text = el("div", "rtext");
  const title = el("div", "rtitle");
  title.textContent = row.title || "";
  if (row.path) node.title = row.path;
  text.appendChild(title);
  node.appendChild(text);

  const kebab = el("span", "kebab");
  kebab.innerHTML = GLYPHS.kebab;
  kebab.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "rowMenu", section: "pinned", id: row.id, rect: rectOf(kebab) });
  });
  node.appendChild(kebab);

  node.addEventListener("click", () => post({ action: "rowClick", section: "pinned", id: row.id }));
  node.addEventListener("contextmenu", (e) => {
    e.preventDefault();
    post({ action: "rowMenu", section: "pinned", id: row.id, rect: rectOf(node) });
  });
  return node;
}

function makeRecentRow(row: RecentRow): HTMLElement {
  const node = el("div", `row recent${row.active ? " active" : ""}`);

  const dot = el("span", `dot${row.attention ? " attention" : row.live ? " live" : ""}`);
  node.appendChild(dot);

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
    post({ action: "rowMenu", section: "recents", id: row.id, rect: rectOf(kebab) });
  });
  node.appendChild(kebab);

  node.addEventListener("click", () => post({ action: "rowClick", section: "recents", id: row.id }));
  node.addEventListener("contextmenu", (e) => {
    e.preventDefault();
    post({ action: "rowMenu", section: "recents", id: row.id, rect: rectOf(node) });
  });
  return node;
}

/* ── Render ─────────────────────────────────────────────────── */

function renderScroll(): void {
  const scroll = document.getElementById("scroll");
  if (!scroll) return;
  scroll.replaceChildren();

  // Primary actions
  if (current.primaryActions.length) {
    const actions = el("div", "actions");
    for (const a of current.primaryActions) {
      const row = el("div", "action");
      row.appendChild(glyph(a.glyph));
      const label = el("span", "label");
      label.textContent = a.label;
      row.appendChild(label);
      row.addEventListener("click", () => post({ action: "primaryAction", id: a.id, rect: rectOf(row) }));
      actions.appendChild(row);
    }
    scroll.appendChild(actions);
  }

  // Pinned
  const pinned = current.pinned.filter((p) => matches(p.title) || matches(p.path));
  const pinnedSection = el("div", "section");
  const pinnedEye = el("div", "eyebrow");
  const pinnedTitle = el("span", "title");
  pinnedTitle.textContent = "Pinned";
  pinnedEye.appendChild(pinnedTitle);
  pinnedSection.appendChild(pinnedEye);
  if (pinned.length) {
    for (const p of pinned) pinnedSection.appendChild(makePinnedRow(p));
  } else if (!searchQuery && current.emptyPinnedHint) {
    const hint = el("div", "empty-hint");
    hint.textContent = current.emptyPinnedHint;
    pinnedSection.appendChild(hint);
  }
  scroll.appendChild(pinnedSection);

  // Recents
  const recents = current.recents.filter(
    (r) => matches(r.title) || matches(r.subtitle)
  );
  const recentsSection = el("div", "section");
  const recentsEye = el("div", "eyebrow");
  const recentsTitle = el("span", "title");
  recentsTitle.textContent = "Recents";
  recentsEye.appendChild(recentsTitle);
  const filterBtn = el("span", `filter${current.recentsFilter !== "all" ? " on" : ""}`);
  filterBtn.innerHTML = GLYPHS.filter;
  filterBtn.title = "Filter recents";
  filterBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    post({ action: "recentsFilter", rect: rectOf(filterBtn), current: current.recentsFilter });
  });
  recentsEye.appendChild(filterBtn);
  recentsSection.appendChild(recentsEye);
  if (recents.length) {
    for (const r of recents) recentsSection.appendChild(makeRecentRow(r));
  } else if (!searchQuery && current.emptyRecentsHint) {
    const hint = el("div", "empty-hint");
    hint.textContent = current.emptyRecentsHint;
    recentsSection.appendChild(hint);
  }
  scroll.appendChild(recentsSection);
}

function renderFooter(): void {
  const footer = document.getElementById("footer");
  if (!footer) return;
  footer.replaceChildren();
  const row = el("div", "action");
  row.appendChild(glyph("gear"));
  const label = el("span", "label");
  label.textContent = current.footer?.label || "Settings";
  row.appendChild(label);
  row.addEventListener("click", () => post({ action: "footerClick", rect: rectOf(row) }));
  footer.appendChild(row);
}

function render(): void {
  document.documentElement.setAttribute("data-theme", current.theme);
  renderScroll();
  renderFooter();
}

/* ── Static chrome (icons + search) ─────────────────────────── */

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
  current = {
    theme: state.theme === "light" ? "light" : "dark",
    primaryActions: Array.isArray(state.primaryActions) ? state.primaryActions : [],
    pinned: Array.isArray(state.pinned) ? state.pinned : [],
    recents: Array.isArray(state.recents) ? state.recents : [],
    recentsFilter: state.recentsFilter || "all",
    footer: state.footer || { label: "Settings" },
    emptyPinnedHint: state.emptyPinnedHint || "",
    emptyRecentsHint: state.emptyRecentsHint || "",
    searchQuery: state.searchQuery || "",
  };
  const search = document.getElementById("search") as HTMLInputElement | null;
  if (search && typeof state.searchQuery === "string" && document.activeElement !== search) {
    search.value = state.searchQuery;
    searchQuery = state.searchQuery.trim().toLowerCase();
  }
  render();
}

w.AurelianSidebar = { setState };

wireChrome();
post({ action: "ready" });
