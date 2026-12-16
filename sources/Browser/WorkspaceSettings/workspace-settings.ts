/* 2041 Settings: the page (plan 2026-12-15, Phase 3).

   Native keeps one table of 2041's settings (iTermWorkspaceSettingsController)
   and sends it here whole; the page draws the page the index chose, or what
   the search finds across every page. It never stores a value: a change is a
   request ({action: "set", key, value}), checked natively against its row
   before the setting's owner takes it, and the table comes back drawn from
   the owners again. When the same rows come back, they are updated in place,
   so a slider being dragged or a field being typed in is never rebuilt under
   the pointer or the caret.

   Native → page: window.AurelianSettings.setState / setAppearance / notice
   Page → native: window.webkit.messageHandlers.settings.postMessage({action, …}) */

type SettingsControl = "looks" | "choice" | "segments" | "swatches" | "papers" | "slider" | "toggle" | "text" | "action" | "info" | "link";

interface SettingsOption {
  value: string;
  title: string;
}

interface SettingsRow {
  key: string;
  page: string;
  section: string;
  title: string;
  detail: string;
  control: SettingsControl;
  options: SettingsOption[];
  min: number;
  max: number;
  step: number;
  unit: string;
  placeholder: string;
  maxLength: number;
  actionTitle: string;
  link: string;
  value: string | number | boolean | null;
  meta: string;
}

interface SettingsPage {
  id: string;
  group: string;
  title: string;
  detail: string;
}

interface SettingsState {
  pages: SettingsPage[];
  rows: SettingsRow[];
  page: string;
  query: string;
}

interface SettingsAppearance {
  theme?: unknown;
  zoom?: unknown;
  hairlines?: unknown;
  lane?: unknown;
}

interface SettingsMessage {
  action: "ready" | "close" | "showPage" | "set" | "perform" | "search";
  page?: string;
  key?: string;
  value?: string | number | boolean;
}

const SETTINGS_CONTROLS: readonly string[] = ["looks", "choice", "segments", "swatches", "papers", "slider", "toggle", "text", "action", "info", "link"];
/** The papers a tile may wear (papers.css). */
const SETTINGS_PAPERS: readonly string[] = ["none", "stipple", "felt", "washi", "inkstone"];
const SETTINGS_THEMES: readonly string[] = ["sumi", "light", "dark", "graphite", "carbon"];
const MAX_ROWS = 2000;

function isString(value: unknown): value is string {
  return typeof value === "string";
}

function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

function text(value: unknown, fallback = ""): string {
  return isString(value) ? value : fallback;
}

function sanitizeOption(raw: unknown): SettingsOption | null {
  if (!raw || typeof raw !== "object") return null;
  const option = raw as Record<string, unknown>;
  if (!isString(option.value)) return null;
  return { value: option.value, title: text(option.title, option.value) };
}

function sanitizeRow(raw: unknown): SettingsRow | null {
  if (!raw || typeof raw !== "object") return null;
  const row = raw as Record<string, unknown>;
  if (!isString(row.key) || !row.key || !isString(row.page) || !row.page) return null;
  if (!isString(row.control) || !SETTINGS_CONTROLS.includes(row.control)) return null;
  const value = row.value;
  return {
    key: row.key,
    page: row.page,
    section: text(row.section),
    title: text(row.title),
    detail: text(row.detail),
    control: row.control as SettingsControl,
    options: Array.isArray(row.options)
      ? row.options.map(sanitizeOption).filter((o): o is SettingsOption => o !== null)
      : [],
    min: isFiniteNumber(row.min) ? row.min : 0,
    max: isFiniteNumber(row.max) ? row.max : 100,
    step: isFiniteNumber(row.step) && row.step > 0 ? row.step : 1,
    unit: text(row.unit),
    placeholder: text(row.placeholder),
    maxLength: isFiniteNumber(row.maxLength) && row.maxLength > 0 ? Math.floor(row.maxLength) : 200,
    actionTitle: text(row.actionTitle, "Open"),
    link: text(row.link),
    value: isString(value) || typeof value === "boolean" || isFiniteNumber(value) ? value : null,
    meta: text(row.meta),
  };
}

function sanitizePage(raw: unknown): SettingsPage | null {
  if (!raw || typeof raw !== "object") return null;
  const page = raw as Record<string, unknown>;
  if (!isString(page.id) || !page.id) return null;
  return { id: page.id, group: text(page.group), title: text(page.title, page.id), detail: text(page.detail) };
}

function sanitizeState(raw: unknown): SettingsState {
  const source = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const pages = Array.isArray(source.pages)
    ? source.pages.map(sanitizePage).filter((p): p is SettingsPage => p !== null)
    : [];
  const rows = Array.isArray(source.rows)
    ? source.rows.slice(0, MAX_ROWS).map(sanitizeRow).filter((r): r is SettingsRow => r !== null)
    : [];
  const page = isString(source.page) && pages.some((p) => p.id === source.page)
    ? source.page
    : pages.length ? pages[0].id : "";
  return { pages, rows, page, query: text(source.query).trim() };
}

function rowsForPage(state: SettingsState, page: string): SettingsRow[] {
  return state.rows.filter((row) => row.page === page);
}

/** Every row whose words hold each word of the query, in the index's order. */
function searchRows(state: SettingsState, query: string): SettingsRow[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const pageTitle = new Map(state.pages.map((p) => [p.id, p.title] as [string, string]));
  const order = new Map(state.pages.map((p, i) => [p.id, i] as [string, number]));
  return state.rows
    .filter((row) => row.control !== "link")
    .filter((row) => {
      const haystack = [row.title, row.detail, row.section, row.meta, pageTitle.get(row.page) ?? "",
        ...row.options.map((o) => o.title)].join(" ").toLowerCase();
      return words.every((word) => haystack.includes(word));
    })
    .sort((a, b) => (order.get(a.page) ?? 0) - (order.get(b.page) ?? 0));
}

/** A slider's value as it is read: 100%, 3 lines. */
function formatValue(row: SettingsRow, value: unknown): string {
  const number = isFiniteNumber(value) ? value : row.min;
  const shown = Math.round(number * 100) / 100;
  if (row.unit === " lines" && shown === 1) return "1 line";
  return `${shown}${row.unit}`;
}

/** Where a slider's value sits along its track, 0–100. */
function fillPercent(row: SettingsRow, value: unknown): number {
  const number = isFiniteNumber(value) ? value : row.min;
  if (row.max <= row.min) return 0;
  return Math.min(100, Math.max(0, ((number - row.min) / (row.max - row.min)) * 100));
}

function settingsThemeToken(theme: unknown): string {
  return isString(theme) && SETTINGS_THEMES.includes(theme) ? theme : "dark";
}

/** What a key press means on the page: Esc closes; ⌘F finds. */
function keyIntent(event: { key: string; metaKey: boolean; ctrlKey: boolean; altKey: boolean; shiftKey: boolean; isComposing?: boolean }): "close" | "search" | null {
  if (event.isComposing) return null;
  if (event.key === "Escape" && !event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey) return "close";
  if (event.key.toLowerCase() === "f" && event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey) return "search";
  return null;
}

/** What the page shows, without the values: when it matches, values update in place. */
function structureOf(state: SettingsState): string {
  const rows = state.query ? searchRows(state, state.query) : rowsForPage(state, state.page);
  return JSON.stringify([
    state.query ? `?${state.query}` : state.page,
    rows.map((r) => [r.key, r.control, r.title, r.detail, r.section, r.options.map((o) => o.value + o.title), r.actionTitle]),
    state.pages.map((p) => [p.id, p.title, p.detail]),
  ]);
}

(globalThis as Record<string, unknown>).AurelianSettingsModel = {
  sanitizeState,
  rowsForPage,
  searchRows,
  formatValue,
  fillPercent,
  settingsThemeToken,
  keyIntent,
  structureOf,
};

/* 12×12, stroke 0.8, round caps: the sidebar's own marks. */
const SETTINGS_MARK =
  `viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="0.8" stroke-linecap="round" stroke-linejoin="round"`;
const SETTINGS_GLYPHS: Record<string, string> = {
  chevronDown: `<svg ${SETTINGS_MARK}><path d="M3.5 4.8 L6 7.3 L8.5 4.8"/></svg>`,
  chevronRight: `<svg ${SETTINGS_MARK}><path d="M4.8 2.8 L8 6 L4.8 9.2"/></svg>`,
};

function postSettings(message: SettingsMessage): void {
  const handlers = (window as unknown as {
    webkit?: { messageHandlers?: { settings?: { postMessage(body: unknown): void } } };
  }).webkit?.messageHandlers;
  handlers?.settings?.postMessage(message);
}

function settingsBoot(): void {
  const root = document.documentElement;
  const pageHost = document.getElementById("page");
  const well = document.getElementById("well");
  if (!pageHost || !well) throw new Error("workspace-settings.html is missing #page or #well");

  let state: SettingsState = sanitizeState(null);
  let drawn = "";
  const updaters = new Map<string, (row: SettingsRow) => void>();
  const notices = new Map<string, HTMLElement>();

  const el = <K extends keyof HTMLElementTagNameMap>(tag: K, className = ""): HTMLElementTagNameMap[K] => {
    const node = document.createElement(tag);
    if (className) node.className = className;
    return node;
  };

  const set = (row: SettingsRow, value: string | number | boolean): void => {
    postSettings({ action: "set", key: row.key, value });
  };

  /** Focus is on the control, or the pointer holds it: native's echo must not move it. */
  const isHeld = (node: Element): boolean => document.activeElement === node;

  function looksControl(row: SettingsRow): HTMLElement {
    const host = el("div", "looks");
    host.setAttribute("role", "group");
    host.setAttribute("aria-label", row.title);
    const tiles = row.options.map((option) => {
      const tile = el("button", `look look-${option.value}`);
      tile.type = "button";
      const plate = el("span", "look-plate");
      const rail = el("span", "look-rail");
      [20, 16, 18, 14].forEach((width, i) => {
        const line = el("span", i === 0 ? "look-line lead" : "look-line");
        line.style.width = `calc(${width}px * var(--z))`;
        rail.appendChild(line);
      });
      const sheet = el("span", "look-sheet");
      [40, 52, 30].forEach((width, i) => {
        const line = el("span", i === 0 ? "look-line lead" : "look-line");
        line.style.width = `calc(${width}px * var(--z))`;
        sheet.appendChild(line);
      });
      plate.append(rail, sheet);
      const label = el("span", "look-label");
      label.textContent = option.title;
      tile.append(plate, label);
      tile.addEventListener("click", () => set(row, option.value));
      host.appendChild(tile);
      return { tile, option };
    });
    updaters.set(row.key, (next) => {
      for (const { tile, option } of tiles) tile.setAttribute("aria-pressed", next.value === option.value ? "true" : "false");
    });
    return host;
  }

  function choiceControl(row: SettingsRow): HTMLElement {
    const host = el("span", "select");
    const select = el("select");
    select.setAttribute("aria-label", row.title);
    for (const option of row.options) {
      const node = el("option");
      node.value = option.value;
      node.textContent = option.title;
      select.appendChild(node);
    }
    select.addEventListener("change", () => set(row, select.value));
    const chevron = el("span", "select-chevron");
    chevron.innerHTML = SETTINGS_GLYPHS.chevronDown;
    host.append(select, chevron);
    updaters.set(row.key, (next) => {
      if (!isHeld(select)) select.value = isString(next.value) ? next.value : "";
    });
    return host;
  }

  function segmentsControl(row: SettingsRow): HTMLElement {
    const host = el("div", "segments");
    host.setAttribute("role", "group");
    host.setAttribute("aria-label", row.title);
    const buttons = row.options.map((option) => {
      const button = el("button");
      button.type = "button";
      button.textContent = option.title;
      button.addEventListener("click", () => set(row, option.value));
      host.appendChild(button);
      return { button, option };
    });
    updaters.set(row.key, (next) => {
      for (const { button, option } of buttons) button.setAttribute("aria-pressed", next.value === option.value ? "true" : "false");
    });
    return host;
  }

  function swatchesControl(row: SettingsRow): HTMLElement {
    const host = el("div", "swatches");
    host.setAttribute("role", "group");
    host.setAttribute("aria-label", row.title);
    const swatches = row.options.map((option) => {
      const swatch = el("button", option.value ? "swatch" : "swatch none");
      swatch.type = "button";
      swatch.title = option.title;
      swatch.setAttribute("aria-label", option.title);
      if (/^#[0-9a-f]{6}$/i.test(option.value)) swatch.style.background = option.value;
      swatch.addEventListener("click", () => set(row, option.value));
      host.appendChild(swatch);
      return { swatch, option };
    });
    updaters.set(row.key, (next) => {
      for (const { swatch, option } of swatches) swatch.setAttribute("aria-pressed", next.value === option.value ? "true" : "false");
    });
    return host;
  }

  /** The chat's papers, each tile wearing its own grain, the way Factory shows its backgrounds. */
  function papersControl(row: SettingsRow): HTMLElement {
    const host = el("div", "papers");
    host.setAttribute("role", "group");
    host.setAttribute("aria-label", row.title);
    const tiles = row.options.map((option) => {
      const tile = el("button", "paper-tile");
      tile.type = "button";
      const plate = el("span", "paper-plate wears-paper");
      if (SETTINGS_PAPERS.includes(option.value) && option.value !== "none") plate.dataset.paper = option.value;
      const label = el("span", "paper-label");
      label.textContent = option.title;
      tile.append(plate, label);
      tile.addEventListener("click", () => set(row, option.value));
      host.appendChild(tile);
      return { tile, option };
    });
    updaters.set(row.key, (next) => {
      for (const { tile, option } of tiles) tile.setAttribute("aria-pressed", next.value === option.value ? "true" : "false");
    });
    return host;
  }

  function sliderControl(row: SettingsRow): HTMLElement {
    const host = el("div", "slider");
    const input = el("input");
    input.type = "range";
    input.min = String(row.min);
    input.max = String(row.max);
    input.step = String(row.step);
    input.setAttribute("aria-label", row.title);
    const value = el("span", "meta slider-value");
    const show = (number: number): void => {
      input.style.setProperty("--fill", `${fillPercent(row, number)}%`);
      value.textContent = formatValue(row, number);
      input.setAttribute("aria-valuetext", value.textContent);
    };
    input.addEventListener("input", () => {
      const number = Number(input.value);
      show(number);
      set(row, number);
    });
    host.append(input, value);
    updaters.set(row.key, (next) => {
      if (isHeld(input)) return;
      const number = isFiniteNumber(next.value) ? next.value : row.min;
      input.value = String(number);
      show(number);
    });
    return host;
  }

  function toggleControl(row: SettingsRow): HTMLElement {
    const button = el("button", "switch");
    button.type = "button";
    button.setAttribute("role", "switch");
    button.setAttribute("aria-label", row.title);
    button.appendChild(el("span", "switch-knob"));
    let on = false;
    button.addEventListener("click", () => set(row, !on));
    updaters.set(row.key, (next) => {
      on = next.value === true;
      button.setAttribute("aria-checked", on ? "true" : "false");
    });
    return button;
  }

  function textControl(row: SettingsRow): HTMLElement {
    const input = el("input", row.key.startsWith("agents.") ? "text-input mono" : "text-input");
    input.type = "text";
    input.placeholder = row.placeholder;
    input.maxLength = row.maxLength;
    input.spellcheck = false;
    input.autocomplete = "off";
    input.setAttribute("aria-label", row.title);
    let saved = "";
    const commit = (): void => {
      if (input.value.trim() !== saved) set(row, input.value);
    };
    input.addEventListener("change", commit);
    input.addEventListener("keydown", (event) => {
      if (event.key === "Enter") {
        event.preventDefault();
        commit();
        input.blur();
      } else if (event.key === "Escape") {
        // Esc puts the field back as it was; it does not close Settings.
        event.preventDefault();
        event.stopPropagation();
        input.value = saved;
        input.blur();
      }
    });
    updaters.set(row.key, (next) => {
      saved = isString(next.value) ? next.value : "";
      if (!isHeld(input)) input.value = saved;
    });
    return input;
  }

  function actionControl(row: SettingsRow): HTMLElement {
    const button = el("button", "action-button");
    button.type = "button";
    button.textContent = row.actionTitle;
    button.addEventListener("click", () => postSettings({ action: "perform", key: row.key }));
    return button;
  }

  function linkRow(row: SettingsRow): HTMLElement {
    const node = el("button", "row link");
    node.type = "button";
    const title = el("span");
    title.textContent = row.title;
    const chevron = el("span", "link-chevron");
    chevron.innerHTML = SETTINGS_GLYPHS.chevronRight;
    node.append(title, chevron);
    node.addEventListener("click", () => postSettings({ action: "showPage", page: row.link }));
    return node;
  }

  function rowNode(row: SettingsRow): HTMLElement {
    if (row.control === "link") return linkRow(row);
    // The papers want the page's width: their tiles go under the words.
    const node = el("div", row.control === "papers" ? "row row-stacked" : "row");
    const words = el("div", "row-text");
    const title = el("span", "row-title");
    title.textContent = row.title;
    words.appendChild(title);
    if (row.detail) {
      const detail = el("span", "row-detail");
      detail.textContent = row.detail;
      words.appendChild(detail);
    }
    const notice = el("span", "row-notice");
    notice.setAttribute("role", "status");
    notice.hidden = true;
    words.appendChild(notice);
    notices.set(row.key, notice);
    node.appendChild(words);

    const control = el("div", "row-control");
    const meta = el("span", "meta");
    const showMeta = (next: SettingsRow): void => {
      meta.textContent = next.meta;
      meta.hidden = !next.meta;
    };
    control.appendChild(meta);
    switch (row.control) {
      case "looks": control.appendChild(looksControl(row)); break;
      case "choice": control.appendChild(choiceControl(row)); break;
      case "segments": control.appendChild(segmentsControl(row)); break;
      case "swatches": control.appendChild(swatchesControl(row)); break;
      case "papers": control.appendChild(papersControl(row)); break;
      case "slider": control.appendChild(sliderControl(row)); break;
      case "toggle": control.appendChild(toggleControl(row)); break;
      case "text": control.appendChild(textControl(row)); break;
      case "action": control.appendChild(actionControl(row)); break;
      case "info": break;
    }
    const valueUpdater = updaters.get(row.key);
    updaters.set(row.key, (next) => {
      showMeta(next);
      valueUpdater?.(next);
    });
    node.appendChild(control);
    return node;
  }

  function renderRows(rows: SettingsRow[], sectionOf: (row: SettingsRow) => string): void {
    let section = "";
    for (const row of rows) {
      const heading = sectionOf(row);
      if (heading && heading !== section) {
        const node = el("h2", "section-title");
        node.textContent = heading;
        pageHost!.appendChild(node);
      }
      section = heading;
      pageHost!.appendChild(rowNode(row));
    }
  }

  function rebuild(): void {
    updaters.clear();
    notices.clear();
    pageHost!.replaceChildren();
    const title = el("h1", "page-title");
    const detail = el("p", "page-detail");
    pageHost!.append(title, detail);
    if (state.query) {
      const found = searchRows(state, state.query);
      const pageTitle = new Map(state.pages.map((p) => [p.id, p.title] as [string, string]));
      title.textContent = "Search";
      detail.textContent = found.length
        ? `${found.length === 1 ? "One setting matches" : `${found.length} settings match`} “${state.query}”.`
        : `Nothing matches “${state.query}”.`;
      renderRows(found, (row) => pageTitle.get(row.page) ?? "");
    } else {
      const page = state.pages.find((p) => p.id === state.page);
      title.textContent = page?.title ?? "Settings";
      detail.textContent = page?.detail ?? "";
      detail.hidden = !detail.textContent;
      renderRows(rowsForPage(state, state.page), (row) => row.section);
    }
    well!.scrollTop = 0;
  }

  function render(): void {
    const structure = structureOf(state);
    if (structure !== drawn) {
      drawn = structure;
      rebuild();
    }
    for (const row of state.rows) {
      updaters.get(row.key)?.(row);
      const notice = notices.get(row.key);
      if (notice) notice.hidden = true;
    }
  }

  document.addEventListener("keydown", (event) => {
    const intent = keyIntent(event);
    if (!intent) return;
    event.preventDefault();
    postSettings({ action: intent === "close" ? "close" : "search" });
  });

  (window as unknown as Record<string, unknown>).AurelianSettings = {
    setAppearance(appearance: SettingsAppearance): void {
      root.dataset.theme = settingsThemeToken(appearance.theme);
      root.dataset.hairlines = appearance.hairlines === true ? "on" : "off";
      const zoom = isFiniteNumber(appearance.zoom) && appearance.zoom > 0 ? appearance.zoom : 1;
      root.style.setProperty("--sb-zoom", String(zoom));
      if (isFiniteNumber(appearance.lane) && appearance.lane > 0) {
        root.style.setProperty("--settings-lane", `${appearance.lane}px`);
      }
    },
    setState(raw: unknown): void {
      state = sanitizeState(raw);
      render();
    },
    /** Why native did not take a value, under its row. */
    notice(key: unknown, message: unknown): void {
      if (!isString(key) || !isString(message)) return;
      const notice = notices.get(key);
      if (!notice) return;
      notice.textContent = message;
      notice.hidden = !message;
    },
  };

  render();
  postSettings({ action: "ready" });
}

if (typeof document !== "undefined") {
  settingsBoot();
}
