/* 2041 Create: the brief (plan 2026-12-15, Phase 1).

   One place to say what an agent should do, with the screenshots, files and
   folders it should read, and where it runs. Native owns everything with
   consequences: the bytes of each attachment (pasted, dropped or chosen, it
   copies them into the brief's own folder), the menus, the agent's command
   and the new tab. The page shows the brief and asks; it never receives a
   path to act on, and it sends back only ids native gave it and the text.

   Native → page: window.AurelianCreate.setState / setAppearance / focus /
                  submitResult / setDropActive / insertText
   Page → native: window.webkit.messageHandlers.create.postMessage({action, …}) */

type AttachmentKind = "image" | "file" | "folder";

interface BriefAttachment {
  id: string;
  name: string;
  kind: AttachmentKind;
  /** A size, or "folder, by path": data, shown in mono. */
  detail: string;
  /** A small picture for an image, as a PNG or JPEG data URL. */
  thumb?: string;
}

type RoomKind = "checking" | "worktree" | "clone" | "unavailable";

interface BriefState {
  /** Here: the folder itself. Room: a copy of its own (plan Phase 2). */
  where: "here" | "room";
  template: { name: string; result: string };
  room: { kind: RoomKind; base: string; reason: string };
  project: { title: string; path: string };
  agent: { id: string; title: string };
  attachments: BriefAttachment[];
  /** Copies still being made. */
  busy: number;
  /** The last refusal or failure, in plain words; "" for none. */
  notice: string;
  maxText: number;
}

interface CreateAppearance {
  theme: string;
  zoom: number;
  hairlines: boolean;
  /** Height of the window header's lane, which the page leaves clear. */
  lane: number;
}

interface CreateMessage {
  action: "ready" | "close" | "pickProject" | "pickAgent" | "attach" | "remove" | "paste" | "submit" | "setWhere" | "pickTemplate";
  id?: string;
  where?: "here" | "room";
  text?: string;
  request?: number;
  /** Where a menu opens: the control's rect, in page points. */
  rect?: { x: number; y: number; width: number; height: number };
}

const CREATE_THEMES: readonly string[] = ["sumi", "light", "dark", "graphite", "carbon"];
const ATTACHMENT_KINDS: readonly string[] = ["image", "file", "folder"];
const THUMB_PREFIXES: readonly string[] = ["data:image/png;base64,", "data:image/jpeg;base64,"];
const DEFAULT_MAX_TEXT = 32000;
const ROOM_KINDS: readonly string[] = ["checking", "worktree", "clone", "unavailable"];

function isText(value: unknown): value is string {
  return typeof value === "string";
}

function isCount(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value) && value >= 0;
}

/** What native sent, held to its shape: anything malformed falls back or drops out. */
function sanitizeState(raw: unknown): BriefState {
  const source = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const project = (source.project && typeof source.project === "object" ? source.project : {}) as Record<string, unknown>;
  const agent = (source.agent && typeof source.agent === "object" ? source.agent : {}) as Record<string, unknown>;
  const attachments: BriefAttachment[] = [];
  if (Array.isArray(source.attachments)) {
    for (const item of source.attachments) {
      if (!item || typeof item !== "object") continue;
      const a = item as Record<string, unknown>;
      if (!isText(a.id) || !a.id || !isText(a.name) || !isText(a.kind) || !ATTACHMENT_KINDS.includes(a.kind)) continue;
      const attachment: BriefAttachment = {
        id: a.id,
        name: a.name,
        kind: a.kind as AttachmentKind,
        detail: isText(a.detail) ? a.detail : "",
      };
      if (isText(a.thumb) && THUMB_PREFIXES.some((prefix) => (a.thumb as string).startsWith(prefix))) {
        attachment.thumb = a.thumb;
      }
      attachments.push(attachment);
    }
  }
  const template = (source.template && typeof source.template === "object" ? source.template : {}) as Record<string, unknown>;
  const room = (source.room && typeof source.room === "object" ? source.room : {}) as Record<string, unknown>;
  return {
    where: source.where === "room" ? "room" : "here",
    template: {
      name: isText(template.name) && template.name ? template.name : "Cold review",
      result: isText(template.result) ? template.result : "",
    },
    room: {
      kind: isText(room.kind) && ROOM_KINDS.includes(room.kind) ? room.kind as RoomKind : "checking",
      base: isText(room.base) ? room.base : "",
      reason: isText(room.reason) ? room.reason : "",
    },
    project: {
      title: isText(project.title) && project.title ? project.title : "Home",
      path: isText(project.path) ? project.path : "",
    },
    agent: {
      id: isText(agent.id) ? agent.id : "",
      title: isText(agent.title) && agent.title ? agent.title : "Agent",
    },
    attachments,
    busy: isCount(source.busy) ? Math.floor(source.busy) : 0,
    notice: isText(source.notice) ? source.notice : "",
    maxText: isCount(source.maxText) && source.maxText > 0 ? Math.floor(source.maxText) : DEFAULT_MAX_TEXT,
  };
}

/** Why Create cannot run yet, in plain words; null when it can. */
function submitBlockedReason(text: string, state: BriefState, pending: boolean): string | null {
  if (pending) return "Starting…";
  if (state.busy > 0) return state.busy === 1 ? "Copying an attachment…" : `Copying ${state.busy} attachments…`;
  if (state.where === "room" && state.room.kind === "checking") return "Checking the folder…";
  // The consequence line says why a folder cannot be a room.
  if (state.where === "room" && state.room.kind === "unavailable") return "";
  const trimmed = text.trim();
  if (!trimmed) return "";
  if (trimmed.length > state.maxText) return `A brief is ${state.maxText} characters at most.`;
  return null;
}

/** What Create will do, said before it is pressed. */
function consequenceText(state: BriefState): string {
  const where = state.project.title;
  if (state.where === "room") {
    const copies = state.attachments.some((a) => a.kind !== "folder") ? " Attachments are copied into the room." : "";
    switch (state.room.kind) {
      case "checking":
        return `Checking ${where}…`;
      case "unavailable":
        return state.room.reason || `${where} cannot be a room.`;
      case "worktree": {
        const base = state.room.base ? `${state.room.base}’s` : "the";
        return `${state.agent.title} starts in a new room: a worktree of ${where} on its own branch, from ${base} last commit. Uncommitted changes stay out; your checkout is not touched.${copies}`;
      }
      case "clone":
        return `${state.agent.title} starts in a new room: an instant copy of ${where}. The folder itself is not touched.${copies}`;
    }
  }
  if (state.attachments.length === 0) {
    return `${state.agent.title} starts in ${where}, in a new tab.`;
  }
  return `${state.agent.title} starts in ${where}, in a new tab. Attachments are copies kept by 2041; folders are read in place.`;
}

/** The detail beside an attachment's name, as native gave it. */
function attachmentLabel(attachment: BriefAttachment): string {
  return attachment.detail ? `${attachment.name} · ${attachment.detail}` : attachment.name;
}

/** ⌘↵ submits, Esc closes; nothing else is taken from the text box. */
function keyIntent(event: { key: string; metaKey: boolean; ctrlKey: boolean; altKey: boolean; shiftKey: boolean; isComposing?: boolean }): "submit" | "close" | null {
  if (event.isComposing) return null;
  if (event.key === "Enter" && event.metaKey && !event.ctrlKey && !event.altKey) return "submit";
  if (event.key === "Escape" && !event.metaKey && !event.ctrlKey && !event.altKey && !event.shiftKey) return "close";
  return null;
}

/** A paste the page hands to native: anything carrying files. Text stays in the page. */
function pasteGoesToNative(types: readonly string[]): boolean {
  return types.includes("Files");
}

function createThemeToken(theme: unknown): string {
  return isText(theme) && CREATE_THEMES.includes(theme) ? theme : "dark";
}

// Exposed for node tests, which load this file without a DOM.
(globalThis as Record<string, unknown>).AurelianCreateModel = {
  sanitizeState,
  submitBlockedReason,
  consequenceText,
  attachmentLabel,
  keyIntent,
  pasteGoesToNative,
  createThemeToken,
};

/* 12×12, stroke 0.7, round caps: the sidebar's own marks. */
const CREATE_MARK =
  `viewBox="0 0 12 12" fill="none" stroke="currentColor" stroke-width="0.8" stroke-linecap="round" stroke-linejoin="round"`;
const CREATE_GLYPHS: Record<string, string> = {
  chevron: `<svg ${CREATE_MARK}><path d="M3.2 4.6 L6 7.4 L8.8 4.6"/></svg>`,
  plus: `<svg ${CREATE_MARK}><line x1="6" y1="2.5" x2="6" y2="9.5"/><line x1="2.5" y1="6" x2="9.5" y2="6"/></svg>`,
  close: `<svg ${CREATE_MARK}><line x1="3.4" y1="3.4" x2="8.6" y2="8.6"/><line x1="8.6" y1="3.4" x2="3.4" y2="8.6"/></svg>`,
  file: `<svg ${CREATE_MARK}><path d="M3 1.8 H7 L9 3.8 V10.2 H3 Z"/><line x1="4.4" y1="6" x2="7.6" y2="6"/><line x1="4.4" y1="7.8" x2="7.6" y2="7.8"/></svg>`,
  folder: `<svg ${CREATE_MARK}><path d="M1.55 3.3 h2.7 l0.85 1.15 H10.45 V9.6 H1.55 Z"/></svg>`,
  door: `<svg ${CREATE_MARK}><path d="M3 10.2 V2.2 H8.6 V10.2"/><line x1="1.8" y1="10.2" x2="10.2" y2="10.2"/><circle cx="7.1" cy="6.4" r="0.35"/></svg>`,
  image: `<svg ${CREATE_MARK}><rect x="1.6" y="2.2" width="8.8" height="7.6" rx="0.6"/><circle cx="4.2" cy="4.8" r="0.9"/><path d="M1.8 8.8 L5 6.2 L7.2 7.8 L8.4 7 L10.2 8.4"/></svg>`,
};

function postCreate(message: CreateMessage): void {
  const handlers = (window as unknown as {
    webkit?: { messageHandlers?: { create?: { postMessage(body: unknown): void } } };
  }).webkit?.messageHandlers;
  handlers?.create?.postMessage(message);
}

function rectOfElement(element: Element): { x: number; y: number; width: number; height: number } {
  const r = element.getBoundingClientRect();
  return { x: r.left, y: r.top, width: r.width, height: r.height };
}

function createBoot(): void {
  const root = document.documentElement;
  const byId = (id: string): HTMLElement => {
    const element = document.getElementById(id);
    if (!element) throw new Error(`create.html is missing #${id}`);
    return element;
  };
  const projectButton = byId("project");
  const projectTitle = byId("projectTitle");
  const projectPath = byId("projectPath");
  const composer = byId("composer");
  const textBox = byId("text") as HTMLTextAreaElement;
  const attachmentsHost = byId("attachments");
  const agentButton = byId("agent");
  const agentTitle = byId("agentTitle");
  const attachButton = byId("attach");
  const status = byId("status");
  const submitButton = byId("submit") as HTMLButtonElement;
  const whereHere = byId("whereHere");
  const whereRoom = byId("whereRoom");
  const whereRoomLabel = byId("whereRoomLabel");
  const consequence = byId("consequence");
  const notice = byId("notice");

  document.querySelectorAll("[data-glyph]").forEach((host) => {
    const name = host.getAttribute("data-glyph");
    if (name && CREATE_GLYPHS[name]) host.innerHTML = CREATE_GLYPHS[name];
  });

  let state: BriefState = sanitizeState({});
  let pendingRequest = 0;
  let nextRequest = 1;
  let localNotice = "";

  function showNotice(text: string): void {
    notice.textContent = text;
    notice.hidden = text.length === 0;
  }

  function fitText(): void {
    textBox.style.height = "auto";
    textBox.style.height = `${textBox.scrollHeight}px`;
  }

  function refreshSubmit(): void {
    const blocked = submitBlockedReason(textBox.value, state, pendingRequest !== 0);
    submitButton.disabled = blocked !== null;
    status.textContent = blocked ?? "";
  }

  function attachmentNode(attachment: BriefAttachment): HTMLElement {
    const remove = document.createElement("button");
    remove.type = "button";
    remove.className = "attachment-remove";
    remove.title = `Remove ${attachment.name}`;
    remove.setAttribute("aria-label", `Remove ${attachment.name}`);
    remove.innerHTML = CREATE_GLYPHS.close;
    remove.addEventListener("click", () => postCreate({ action: "remove", id: attachment.id }));

    const name = document.createElement("span");
    name.className = "attachment-name";
    name.textContent = attachment.name;
    const detail = document.createElement("span");
    detail.className = "attachment-detail";
    detail.textContent = attachment.detail;

    if (attachment.kind === "image") {
      const card = document.createElement("div");
      card.className = "attachment-card";
      card.title = attachmentLabel(attachment);
      const thumb = document.createElement("div");
      thumb.className = "attachment-thumb";
      if (attachment.thumb) {
        const image = document.createElement("img");
        image.alt = attachment.name;
        image.src = attachment.thumb;
        thumb.appendChild(image);
      } else {
        thumb.innerHTML = CREATE_GLYPHS.image;
      }
      const caption = document.createElement("div");
      caption.className = "attachment-caption";
      caption.append(name, detail);
      card.append(thumb, caption, remove);
      return card;
    }
    const chip = document.createElement("div");
    chip.className = "attachment-chip";
    chip.title = attachmentLabel(attachment);
    const glyph = document.createElement("span");
    glyph.className = "attachment-glyph";
    glyph.innerHTML = attachment.kind === "folder" ? CREATE_GLYPHS.folder : CREATE_GLYPHS.file;
    chip.append(glyph, name, detail, remove);
    return chip;
  }

  function render(): void {
    projectTitle.textContent = state.project.title;
    projectPath.textContent = state.project.path;
    agentTitle.textContent = state.agent.title;
    const inRoom = state.where === "room";
    whereHere.setAttribute("aria-pressed", inRoom ? "false" : "true");
    whereRoom.setAttribute("aria-pressed", inRoom ? "true" : "false");
    whereRoomLabel.textContent = inRoom ? `Room · ${state.template.name}` : "Room";
    attachmentsHost.replaceChildren(...state.attachments.map(attachmentNode));
    consequence.textContent = consequenceText(state);
    showNotice(localNotice || state.notice);
    refreshSubmit();
  }

  function submit(): void {
    if (submitBlockedReason(textBox.value, state, pendingRequest !== 0) !== null) return;
    pendingRequest = nextRequest++;
    localNotice = "";
    showNotice("");
    refreshSubmit();
    postCreate({ action: "submit", request: pendingRequest, text: textBox.value });
  }

  textBox.addEventListener("input", () => {
    fitText();
    if (localNotice) {
      localNotice = "";
      showNotice(state.notice);
    }
    refreshSubmit();
  });
  document.addEventListener("keydown", (event) => {
    const intent = keyIntent(event);
    if (intent === "submit") {
      event.preventDefault();
      submit();
    } else if (intent === "close") {
      event.preventDefault();
      postCreate({ action: "close" });
    }
  });
  textBox.addEventListener("paste", (event) => {
    const types = Array.from(event.clipboardData?.types ?? []);
    if (pasteGoesToNative(types)) {
      // Native reads the pasteboard itself: real file paths, or the picture's bytes.
      event.preventDefault();
      postCreate({ action: "paste" });
    }
  });
  // Drops are taken natively before they reach the page; never let one navigate it.
  document.addEventListener("dragover", (event) => event.preventDefault());
  document.addEventListener("drop", (event) => event.preventDefault());

  projectButton.addEventListener("click", () => postCreate({ action: "pickProject", rect: rectOfElement(projectButton) }));
  agentButton.addEventListener("click", () => postCreate({ action: "pickAgent", rect: rectOfElement(agentButton) }));
  attachButton.addEventListener("click", () => postCreate({ action: "attach" }));
  whereHere.addEventListener("click", () => postCreate({ action: "setWhere", where: "here" }));
  whereRoom.addEventListener("click", () => postCreate({ action: "pickTemplate", rect: rectOfElement(whereRoom) }));
  submitButton.addEventListener("click", () => submit());

  (window as unknown as Record<string, unknown>).AurelianCreate = {
    setAppearance(appearance: CreateAppearance): void {
      root.dataset.theme = createThemeToken(appearance.theme);
      root.dataset.hairlines = appearance.hairlines ? "on" : "off";
      const zoom = isCount(appearance.zoom) && appearance.zoom > 0 ? appearance.zoom : 1;
      root.style.setProperty("--sb-zoom", String(zoom));
      const lane = isCount(appearance.lane) ? appearance.lane : 0;
      root.style.setProperty("--create-lane", `${lane}px`);
      fitText();
    },
    setState(raw: unknown): void {
      state = sanitizeState(raw);
      render();
    },
    /** Keyboard focus to the brief, the caret at its end. */
    focus(): void {
      textBox.focus();
      const end = textBox.value.length;
      textBox.setSelectionRange(end, end);
    },
    /** Native's answer to a submit, by its request number. */
    submitResult(request: unknown, ok: unknown, message: unknown): void {
      if (request !== pendingRequest) return;
      pendingRequest = 0;
      if (ok === true) {
        textBox.value = "";
        localNotice = "";
        fitText();
      } else {
        localNotice = isText(message) && message ? message : "The brief could not start.";
      }
      render();
    },
    setDropActive(active: unknown): void {
      composer.classList.toggle("is-dropping", active === true);
    },
    /** Text native read from a paste that carried no files after all. */
    insertText(text: unknown): void {
      if (!isText(text) || !text) return;
      textBox.focus();
      textBox.setRangeText(text, textBox.selectionStart, textBox.selectionEnd, "end");
      fitText();
      refreshSubmit();
    },
  };

  render();
  fitText();
  postCreate({ action: "ready" });
}

if (typeof document !== "undefined") {
  createBoot();
}
