/**
 * Files rail TypeScript surface (Hara / japanese-design).
 * No status dots; monochrome status whisper; thin scrollbar (CSS).
 */

export type GitStatus = "modified" | "added" | "untracked" | "deleted" | "";

export interface FileRow {
  name: string;
  path: string;
  isDirectory?: boolean;
  depth?: number;
  expanded?: boolean;
  inert?: boolean;
  root?: boolean;
  sectionHeader?: boolean;
  sectionKey?: string;
  gitStatus?: GitStatus | string;
  contextSourceKind?: string;
}

export interface FilesRailState {
  theme: "light" | "dark";
  selectedPath?: string;
  openEditors: FileRow[];
  sections: {
    openEditorsExpanded: boolean;
    changesExpanded: boolean;
    projectExpanded: boolean;
  };
  items: FileRow[];
  emptyDetail?: string;
}

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        filesRail?: { postMessage: (msg: unknown) => void };
      };
    };
    FilesRail?: {
      setState: (state: FilesRailState) => void;
    };
  }
}

const ICONS = {
  chevron: `<svg viewBox="0 0 10 10" aria-hidden="true"><path d="M3.2 1.5L7.2 5 3.2 8.5" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  folder: `<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M1.5 3.5h4l1 1.2H12.5v7.3H1.5V3.5z" fill="currentColor" opacity="0.9"/></svg>`,
  file: `<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M3.2 1.5h5.2L10.8 4v8.5H3.2V1.5z" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M8.2 1.5V4h2.6" fill="none" stroke="currentColor" stroke-width="1.2"/></svg>`,
  code: `<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M5 3.5L2.5 7 5 10.5M9 3.5L11.5 7 9 10.5" fill="none" stroke="currentColor" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
};

function post(msg: Record<string, unknown>): void {
  try {
    window.webkit?.messageHandlers?.filesRail?.postMessage(msg);
  } catch {
    /* preview / browser */
  }
}

function iconFor(row: FileRow): string {
  if (row.isDirectory || row.root) return ICONS.folder;
  const kind = row.contextSourceKind || "";
  const ext = (row.path.split(".").pop() || "").toLowerCase();
  if (
    kind === "canvas-artifact" ||
    kind === "plan" ||
    ["swift", "m", "h", "ts", "tsx", "js", "jsx", "py", "rs", "go", "c", "cpp"].includes(ext)
  ) {
    return ICONS.code;
  }
  return ICONS.file;
}

function statusLabel(status?: string): string {
  if (!status) return "";
  switch (status) {
    case "added":
      return "added";
    case "untracked":
      return "untracked";
    case "deleted":
      return "deleted";
    case "modified":
      return "modified";
    default:
      return status;
  }
}

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string,
  attrs?: Record<string, string>
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      node.setAttribute(k, v);
    }
  }
  return node;
}

let current: FilesRailState = {
  theme: "dark",
  openEditors: [],
  sections: {
    openEditorsExpanded: true,
    changesExpanded: true,
    projectExpanded: true,
  },
  items: [],
};

function partitionItems(items: FileRow[]): {
  changesTitle: string;
  changeRows: FileRow[];
  projectRows: FileRow[];
} {
  const changeRows: FileRow[] = [];
  const projectRows: FileRow[] = [];
  let changesTitle = "Changes";
  let inChanges = false;

  for (const item of items) {
    if (item.sectionHeader) {
      const name = (item.name || "").toLowerCase();
      if (name.startsWith("changes")) {
        changesTitle = item.name;
        inChanges = true;
        continue;
      }
      if (name.startsWith("project") || name.startsWith("browse")) {
        inChanges = false;
        continue;
      }
    }
    if (inChanges) changeRows.push(item);
    else projectRows.push(item);
  }
  return { changesTitle, changeRows, projectRows };
}

function makeRow(row: FileRow, opts: { selected?: boolean } = {}): HTMLElement {
  const isSection = !!row.sectionHeader;
  const node = el("div", `row${isSection ? " section" : ""}${row.inert ? " inert" : ""}${row.root ? " root" : ""}${opts.selected ? " selected" : ""}`);

  const depth = Math.max(0, row.depth || 0);
  if (!isSection && depth > 0) {
    const pad = el("div", "indent");
    pad.style.width = `${depth * 12}px`;
    node.appendChild(pad);
  }

  if (isSection || row.isDirectory) {
    const chev = el("span", `chevron${row.expanded ? " expanded" : ""}`);
    chev.innerHTML = ICONS.chevron;
    node.appendChild(chev);
  } else if (!row.gitStatus) {
    const spacer = el("span", "chevron");
    spacer.style.visibility = "hidden";
    spacer.innerHTML = ICONS.chevron;
    node.appendChild(spacer);
  }

  if (!isSection) {
    const icon = el("span", "icon");
    icon.innerHTML = iconFor(row);
    node.appendChild(icon);
  }

  const name = el("span", "name");
  name.textContent = row.name || "";
  if (row.path) name.title = row.path;
  node.appendChild(name);

  // Status whisper only — no dots
  const status = statusLabel(row.gitStatus);
  if (status && !isSection) {
    const st = el("span", "status");
    st.textContent = status;
    node.appendChild(st);
  }

  if (isSection && row.sectionKey) {
    node.addEventListener("click", () => {
      post({ action: "toggleSection", sectionKey: row.sectionKey });
    });
  } else if (!row.inert && row.path) {
    node.addEventListener("click", () => {
      post({
        action: "click",
        path: row.path,
        isDirectory: !!row.isDirectory,
      });
    });
    node.addEventListener("contextmenu", (e) => {
      e.preventDefault();
      post({
        action: "contextMenu",
        path: row.path,
        isDirectory: !!row.isDirectory,
        x: e.clientX,
        y: e.clientY,
      });
    });
  }

  return node;
}

function sectionHeader(title: string, key: string, expanded: boolean): FileRow {
  return {
    name: title,
    path: "",
    sectionHeader: true,
    sectionKey: key,
    expanded,
    inert: false,
  };
}

function render(): void {
  document.documentElement.setAttribute("data-theme", current.theme);
  const root = document.getElementById("tree");
  if (!root) return;
  root.replaceChildren();

  const { changesTitle, changeRows, projectRows } = partitionItems(current.items || []);
  const sec = current.sections || {
    openEditorsExpanded: true,
    changesExpanded: true,
    projectExpanded: true,
  };
  const selected = current.selectedPath || "";

  // Open editors
  root.appendChild(
    makeRow(sectionHeader("Open editors", "openEditors", sec.openEditorsExpanded))
  );
  if (sec.openEditorsExpanded) {
    const editors = current.openEditors || [];
    if (editors.length === 0) {
      root.appendChild(
        makeRow({
          name: "No open files",
          path: "",
          depth: 1,
          inert: true,
        })
      );
    } else {
      for (const row of editors) {
        root.appendChild(
          makeRow(
            { ...row, depth: row.depth ?? 1 },
            { selected: !!row.path && row.path === selected }
          )
        );
      }
    }
  }

  // Changes
  if (changeRows.length > 0) {
    root.appendChild(
      makeRow(sectionHeader(changesTitle, "changes", sec.changesExpanded))
    );
    if (sec.changesExpanded) {
      for (const row of changeRows) {
        root.appendChild(makeRow(row, { selected: !!row.path && row.path === selected }));
      }
    }
  }

  // Project
  let projectTitle = "Project";
  for (const row of projectRows) {
    if (row.root && row.name) {
      const base = row.name.split("/").pop() || row.name;
      projectTitle = base;
      break;
    }
  }

  if (projectRows.length > 0 || (current.items || []).length > 0) {
    root.appendChild(
      makeRow(sectionHeader(projectTitle, "project", sec.projectExpanded))
    );
    if (sec.projectExpanded) {
      for (const row of projectRows) {
        root.appendChild(makeRow(row, { selected: !!row.path && row.path === selected }));
      }
    }
  }

  if (
    (!current.items || current.items.length === 0) &&
    (!current.openEditors || current.openEditors.length === 0) &&
    current.emptyDetail
  ) {
    const empty = el("div", "empty");
    empty.textContent = current.emptyDetail;
    root.appendChild(empty);
  }
}

function setState(state: FilesRailState): void {
  current = {
    theme: state.theme === "light" ? "light" : "dark",
    selectedPath: state.selectedPath || "",
    openEditors: state.openEditors || [],
    sections: {
      openEditorsExpanded: state.sections?.openEditorsExpanded !== false,
      changesExpanded: state.sections?.changesExpanded !== false,
      projectExpanded: state.sections?.projectExpanded !== false,
    },
    items: state.items || [],
    emptyDetail: state.emptyDetail || "",
  };
  render();
}

window.FilesRail = { setState };

// Ready handshake
post({ action: "ready" });
