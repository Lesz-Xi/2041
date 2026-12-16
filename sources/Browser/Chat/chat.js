"use strict";
/**
 * A Chat tab's page (docs/plans/2026-12-15-chat-mode.md, §2 and Phase 3).
 *
 * The real object is the turn: the request in the user's words, the trail of
 * what the agent did (one line per step while it works, folded to a summary
 * when it's done), the answer as a document, and a receipt after success.
 * A permission interrupts the trail where it happens.
 *
 * Two parts: SumiChatModel, pure (events in, state out), which the tests run
 * without a page; and the view, which draws the state and sends the user's
 * actions to the host.
 *
 * Bridge, addressed by chat so that several can share a page (one page per
 * window, sumi-electron.md §7):
 *   inbound  window.SumiChats[chat].boot(info), .apply(events), .notice(text), .copied(),
 *            .look({theme, paper}), .draft(text), .connectTools(shown),
 *            .placeOptions(options), .place({folder, cwd, room}), .roomFailed({message, text})
 *   outbound window.webkit.messageHandlers[handler].postMessage({...extra, chat, action, sessionSecret})
 */
const SumiChatModel = (() => {
    const str = (v) => (typeof v === "string" ? v : null);
    const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : 0);
    const strings = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === "string") : []);
    function preview(v) {
        if (!v || typeof v !== "object") {
            return null;
        }
        const p = v;
        return typeof p.text === "string" ? { text: p.text, length: num(p.length), truncated: p.truncated === true } : null;
    }
    function create() {
        return {
            status: "starting",
            stoppedReason: null,
            agent: "Twin-Sparrow",
            model: null,
            effort: null,
            models: null,
            modelsError: null,
            recentModels: [],
            cwd: "",
            folder: "",
            turns: [],
            queued: [],
            notice: null,
        };
    }
    /** The turn the agent is working on, if any. */
    function live(state) {
        for (let i = state.turns.length - 1; i >= 0; i--) {
            const turn = state.turns[i];
            if (turn.startedAt > 0 && !turn.finished) {
                return turn;
            }
        }
        return null;
    }
    function isWorking(state) {
        return state.turns.some((t) => !t.finished);
    }
    /** The user sent something: a turn appears at once, waiting for the agent. */
    function request(state, text) {
        state.turns.push({ request: text, items: [], startedAt: 0, finished: null, permission: null, toggled: [] });
    }
    function step(turn, id) {
        if (!turn || !id) {
            return null;
        }
        for (const item of turn.items) {
            if (item.kind === "step" && item.id === id) {
                return item;
            }
        }
        return null;
    }
    function anyStep(state, id) {
        for (let i = state.turns.length - 1; i >= 0; i--) {
            const found = step(state.turns[i], id);
            if (found) {
                return found;
            }
        }
        return null;
    }
    function finishTurn(turn, ok, error, changed, ran, now) {
        for (const item of turn.items) {
            if (item.kind === "step" && item.status === "running") {
                item.status = "failed";
                item.summary = "Stopped";
            }
            if (item.kind === "thinking") {
                item.done = true;
            }
        }
        turn.permission = null;
        turn.finished = { ok, error, changed, ran, ms: Math.max(0, now - (turn.startedAt || now)) };
    }
    /** One event from the host. Returns true when what's drawn changes. */
    function apply(state, event, now) {
        const turn = live(state);
        switch (event.type) {
            case "session.started":
                state.status = "ready";
                state.stoppedReason = null;
                state.model = str(event.model) ?? state.model;
                return true;
            case "models": {
                const list = Array.isArray(event.models) ? event.models.map(chatModel).filter((m) => m !== null) : [];
                state.models = list;
                state.modelsError = list.length ? null : str(event.error) ?? "This agent offers no models here.";
                return true;
            }
            case "model.changed":
                state.model = str(event.model) ?? state.model;
                state.effort = str(event.effort);
                return true;
            case "turn.started": {
                const waiting = state.turns.find((t) => t.startedAt === 0 && !t.finished);
                if (waiting) {
                    waiting.startedAt = now;
                }
                else {
                    const request = str(event.request) ?? "";
                    state.turns.push({ request, items: [], startedAt: now, finished: null, permission: null, toggled: [] });
                }
                return true;
            }
            case "history": {
                // What came before, for a page that has nothing yet: it never
                // replaces a conversation the page is already showing.
                if (state.turns.length || !Array.isArray(event.entries)) {
                    return false;
                }
                let timed = false;
                for (const entry of event.entries) {
                    const e = entry && typeof entry === "object" ? entry : null;
                    const inner = e?.event && typeof e.event === "object" ? e.event : null;
                    if (inner && typeof inner.type === "string" && inner.type !== "history") {
                        timed = timed || num(e?.at) > 0;
                        apply(state, inner, num(e?.at) || now);
                    }
                }
                if (!timed) {
                    // No times kept: a receipt says what was done, not how long it took.
                    for (const turn of state.turns) {
                        if (turn.finished) {
                            turn.finished.ms = null;
                        }
                    }
                }
                return true;
            }
            case "text.delta": {
                const text = str(event.text);
                if (!turn || !text) {
                    return false;
                }
                const last = turn.items[turn.items.length - 1];
                if (last && last.kind === "prose") {
                    last.text += text;
                }
                else {
                    turn.items.push({ kind: "prose", text });
                }
                return true;
            }
            case "thinking.delta": {
                const text = str(event.text);
                if (!turn || !text) {
                    return false;
                }
                const last = turn.items[turn.items.length - 1];
                if (last && last.kind === "thinking" && !last.done) {
                    last.text += text;
                }
                else {
                    turn.items.push({ kind: "thinking", text, done: false, ms: null, open: false });
                }
                return true;
            }
            case "thinking.done": {
                if (!turn) {
                    return false;
                }
                const ms = typeof event.ms === "number" && Number.isFinite(event.ms) ? event.ms : null;
                const last = turn.items[turn.items.length - 1];
                if (last && last.kind === "thinking" && !last.done) {
                    last.done = true;
                    last.ms = ms;
                }
                else {
                    turn.items.push({ kind: "thinking", text: "", done: true, ms, open: false });
                }
                return true;
            }
            case "tool.started": {
                const id = str(event.id);
                if (!turn || !id) {
                    return false;
                }
                turn.items.push({
                    kind: "step",
                    id,
                    toolKind: str(event.kind) ?? "other",
                    name: str(event.name) ?? "",
                    title: str(event.title) ?? str(event.name) ?? "Tool",
                    target: str(event.target),
                    status: "running",
                    summary: "",
                    output: null,
                    full: null,
                    open: false,
                });
                return true;
            }
            case "tool.updated": {
                const found = step(turn, str(event.id));
                if (!found) {
                    return false;
                }
                found.output = preview(event.output) ?? found.output;
                return true;
            }
            case "tool.finished": {
                const found = anyStep(state, str(event.id));
                if (!found) {
                    return false;
                }
                found.status = event.ok === false ? "failed" : "ok";
                found.summary = str(event.summary) ?? "";
                found.output = preview(event.output) ?? found.output;
                return true;
            }
            case "tool.output": {
                const found = anyStep(state, str(event.id));
                if (!found) {
                    return false;
                }
                found.full = str(event.text) ?? found.output?.text ?? "";
                found.open = true;
                return true;
            }
            case "permission.requested": {
                const id = str(event.id);
                if (!turn || !id) {
                    return false;
                }
                turn.permission = {
                    id,
                    tool: str(event.tool) ?? "",
                    toolKind: str(event.kind) ?? "other",
                    command: str(event.command),
                    path: str(event.path),
                    reason: str(event.reason),
                    canRemember: event.canRemember === true,
                };
                return true;
            }
            case "turn.finished": {
                if (!turn) {
                    return false;
                }
                finishTurn(turn, event.ok === true, str(event.error), strings(event.changed), strings(event.ran), now);
                return true;
            }
            case "error": {
                const text = str(event.message) ?? "Something went wrong.";
                const waiting = turn ? null : state.turns.find((t) => t.startedAt === 0 && !t.finished);
                if (turn) {
                    turn.items.push({ kind: "note", text, tone: "ink" });
                }
                else if (waiting) {
                    // The agent refused the request before starting it.
                    waiting.startedAt = now;
                    finishTurn(waiting, false, text, [], [], now);
                    state.queued = state.queued.filter((q) => q !== waiting.request);
                }
                else {
                    state.notice = text;
                }
                return true;
            }
            case "session.ended":
            case "host.stopped": {
                // "stopped" and a plain SIGTERM are how an agent ends when asked; anything else is said.
                const reason = str(event.reason);
                const said = reason && reason !== "stopped" && reason !== "signal SIGTERM" ? ` (${reason})` : "";
                state.status = "stopped";
                state.stoppedReason = event.type === "host.stopped" ? "The agent host stopped." : `The agent stopped${said}.`;
                // What was waiting goes back to the composer, not into a stopped agent.
                state.queued = [];
                for (const t of state.turns) {
                    if (!t.finished) {
                        finishTurn(t, false, state.stoppedReason, [], [], now);
                    }
                }
                return true;
            }
            default:
                return false;
        }
    }
    /** The user answered the question on the card. */
    function answer(state, decision) {
        const turn = live(state);
        const permission = turn?.permission;
        if (!turn || !permission) {
            return null;
        }
        turn.permission = null;
        const said = decision === "once" ? "Allowed once" : decision === "project" ? "Always allowed in this project" : "Not allowed";
        turn.items.push({ kind: "note", text: said, tone: "quiet" });
        return permission.id;
    }
    /** Takes back the messages waiting behind the live turn, oldest first. */
    function unqueue(state) {
        const texts = state.queued;
        state.queued = [];
        state.turns = state.turns.filter((t) => !(t.startedAt === 0 && !t.finished && texts.includes(t.request)));
        return texts;
    }
    /**
     * Whether a line is drawn. While a card asks, a step that hasn't finished
     * isn't: its title says what it did ("Ran", "Wrote"), and it hasn't done it
     * yet. The card stands in for it until it's answered.
     */
    function shown(turn, item) {
        return !(item.kind === "step" && item.status === "running" && turn.permission);
    }
    /** A model from the host, held to its shape. */
    function chatModel(raw) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const m = raw;
        const id = str(m.id);
        if (!id || (m.provider !== "Claude" && m.provider !== "ChatGPT")) {
            return null;
        }
        const efforts = strings(m.efforts).filter((e) => EFFORT_NAMES[e] !== undefined);
        return {
            id,
            name: (str(m.name) ?? id).slice(0, 80),
            provider: m.provider,
            description: (str(m.description) ?? "").slice(0, 200),
            efforts,
            defaultEffort: efforts.includes(str(m.defaultEffort) ?? "") ? str(m.defaultEffort) : null,
        };
    }
    /** Efforts as the card says them. */
    const EFFORT_NAMES = {
        off: "Off", minimal: "Minimal", low: "Low", medium: "Medium", high: "High", xhigh: "Extra High", max: "Max",
    };
    function effortName(effort) {
        return effort ? EFFORT_NAMES[effort] ?? effort : "";
    }
    /** The model's name, once the agent has said it; its id's last part before. */
    function modelName(state, id = state.model) {
        if (!id) {
            return "";
        }
        return state.models?.find((m) => m.id === id)?.name ?? id.split("/").pop() ?? id;
    }
    /** The card's sections: Recent, then the agent's Claude and ChatGPT models; a search keeps what holds every word. */
    function modelSections(state, query = "") {
        const all = state.models ?? [];
        const words = query.toLowerCase().split(/\s+/).filter(Boolean);
        const holds = (m) => {
            const hay = `${m.name} ${m.id} ${m.provider}`.toLowerCase();
            return words.every((word) => hay.includes(word));
        };
        const sections = [];
        if (!words.length) {
            const recent = state.recentModels.map((id) => all.find((m) => m.id === id)).filter((m) => !!m);
            if (recent.length) {
                sections.push({ title: "Recent", models: recent });
            }
        }
        for (const provider of ["Claude", "ChatGPT"]) {
            const models = all.filter((m) => m.provider === provider && holds(m));
            if (models.length) {
                sections.push({ title: provider, models });
            }
        }
        return sections;
    }
    /** The effort to keep when switching to `model`: the current one if it takes it, else its default. */
    function effortFor(state, model) {
        return state.effort && model.efforts.includes(state.effort) ? state.effort : model.defaultEffort;
    }
    /** What the card asks. */
    function question(permission) {
        return permission.toolKind === "shell"
            ? "Run this command?"
            : permission.toolKind === "edit"
                ? "Change this file?"
                : `Allow ${permission.tool}?`;
    }
    /**
     * The chat's state for its tab, the way an agent in a terminal reports it
     * (OSC 21337): waiting, with the question; working; idle; or failed, with
     * why. Null before anything has happened.
     */
    function status(state) {
        const turn = live(state);
        if (turn?.permission) {
            const what = turn.permission.command ?? turn.permission.path ?? "";
            return { state: "waiting", detail: what ? `${question(turn.permission)} ${what}` : question(turn.permission) };
        }
        if (isWorking(state)) {
            return { state: "working", detail: "" };
        }
        const last = state.turns[state.turns.length - 1];
        if (!last?.finished) {
            return null;
        }
        return last.finished.ok ? { state: "idle", detail: "" } : { state: "failed", detail: last.finished.error ?? "" };
    }
    /** Consecutive steps, thoughts and notes form a group; prose ends one. */
    function groups(turn) {
        const out = [];
        let current = null;
        let count = 0;
        for (const item of turn.items) {
            if (item.kind === "prose") {
                current = null;
                out.push(item);
                continue;
            }
            if (!current) {
                current = { index: count++, items: [] };
                out.push(current);
            }
            current.items.push(item);
        }
        return out;
    }
    const PHRASES = {
        read: ["read", "file"],
        search: ["searched", "time"],
        edit: ["changed", "file"],
        shell: ["ran", "command"],
        web: ["fetched", "page"],
        mcp: ["used", "tool"],
        agent: ["asked", "agent"],
        other: ["used", "tool"],
    };
    function seconds(ms) {
        const s = Math.max(1, Math.round(ms / 1000));
        if (s < 60) {
            return `${s} s`;
        }
        const m = Math.floor(s / 60);
        return s % 60 ? `${m} min ${s % 60} s` : `${m} min`;
    }
    /** The titles a step has when it plainly ran a command, or read or changed a file. */
    const NAMED_TITLES = { shell: ["Ran"], read: ["Read"], edit: ["Wrote", "Edited"] };
    const MAX_NAME = 40;
    /**
     * What a step alone of its kind is called in the folded line (Chief,
     * 2026-12-16): the command it ran, or the file it read or changed, by name.
     * Null when it should be counted: another kind of step (reading a command's
     * output, listing a folder), no target, more than one line, or too long.
     */
    function stepName(step) {
        const titles = NAMED_TITLES[step.toolKind];
        const target = typeof step.target === "string" ? step.target.trim() : "";
        if (!titles || !titles.includes(step.title) || !target || /[\r\n]/.test(target)) {
            return null;
        }
        const name = step.toolKind === "shell" ? target : (target.replace(/\/+$/, "").split("/").pop() ?? "");
        return name && name.length <= MAX_NAME ? name : null;
    }
    /**
     * A folded group in one line: "Read 3 files and ran 2 commands · thought
     * for 9 s", naming a step when it is the only one of its kind: "Ran ls,
     * changed planets.md and read planets.md".
     */
    function summarize(items) {
        const counts = new Map();
        const firsts = new Map();
        let thought = 0;
        let thoughts = 0;
        let timed = 0;
        for (const item of items) {
            if (item.kind === "step") {
                const key = PHRASES[item.toolKind] ? item.toolKind : "other";
                counts.set(key, (counts.get(key) ?? 0) + 1);
                if (!firsts.has(key)) {
                    firsts.set(key, item);
                }
            }
            else if (item.kind === "thinking") {
                thoughts += 1;
                if (item.ms !== null) {
                    timed += 1;
                    thought += item.ms;
                }
            }
        }
        const parts = [];
        for (const [kind, n] of counts) {
            const [verb, noun] = PHRASES[kind];
            const lone = n === 1 ? firsts.get(kind) : undefined;
            const name = lone ? stepName(lone) : null;
            const what = name ?? (kind === "search" ? (n === 1 ? "once" : `${n} times`) : `${n} ${noun}${n === 1 ? "" : "s"}`);
            parts.push(`${verb} ${what}`);
        }
        let text = parts.length > 1 ? `${parts.slice(0, -1).join(", ")} and ${parts[parts.length - 1]}` : parts[0] ?? "";
        if (thoughts) {
            const said = timed ? `thought for ${seconds(thought)}` : "thought";
            text = text ? `${text} · ${said}` : said;
        }
        return text ? text[0].toUpperCase() + text.slice(1) : "Worked";
    }
    /** The receipt, only after success: what changed, what ran, how long. */
    function receipt(turn) {
        const f = turn.finished;
        if (!f || !f.ok || (!f.changed.length && !f.ran.length)) {
            return null;
        }
        return { changed: f.changed, ran: f.ran.length, ms: f.ms };
    }
    return {
        create, apply, request, answer, unqueue, groups, summarize, receipt, seconds, live, isWorking, shown, question, status,
        effortName, modelName, modelSections, effortFor,
    };
})();
/** Themes the page draws by name; light and dark follow the web view's appearance. */
const NAMED_THEMES = ["sumi", "graphite", "carbon"];
/** The chat's papers (papers.css); "none" draws none. */
const PAPERS = ["none", "stipple", "felt", "washi", "inkstone"];
function documentFrame() {
    return {
        root: document.body,
        stateEl: document.body,
        lookEl: document.documentElement,
        events: document,
        viewportHeight: () => window.innerHeight,
        nearEnd: (slack) => window.innerHeight + window.scrollY >= document.body.scrollHeight - slack,
        scrollToEnd: () => window.scrollTo(0, document.body.scrollHeight),
    };
}
/** The page's own bridge: WebKit's message handler, with the page's secret. */
function webkitBridge() {
    return {
        post(action, extra) {
            const handlers = window.webkit?.messageHandlers;
            // Who is speaking comes last, so no payload can claim to be another chat.
            handlers?.[SUMI_CHAT_BRIDGE.handler]?.postMessage({
                ...extra,
                chat: SUMI_CHAT_BRIDGE.chat,
                action,
                sessionSecret: SUMI_CHAT_BRIDGE.secret,
            });
        },
    };
}
function mountChat(frame, bridge) {
    const byId = (part) => {
        const element = frame.root.querySelector(`[data-part="${part}"]`);
        if (!element) {
            throw new Error(`Chat is missing its ${part}`);
        }
        return element;
    };
    const body = frame.stateEl;
    const turnsEl = byId("sumi-turns");
    const markEl = byId("sumi-mark");
    const noticeEl = byId("sumi-notice");
    const input = byId("sumi-input");
    const send = byId("sumi-send");
    const agentEl = byId("sumi-agent");
    const cardEl = byId("sumi-model-card");
    const placeEl = byId("sumi-place");
    const placeMenuEl = byId("sumi-place-menu");
    const connectEl = byId("sumi-connect");
    // ── Where a new chat runs, and Connect your tools (Phase 7) ──
    /** Before the first message: this folder, or a new room made when it is sent. */
    let place = "folder";
    let placeOpen = false;
    let placeMenuShown = false;
    let roomOption = null;
    let roomTitle = "";
    let connectTools = false;
    function drawPlace() {
        const where = state.folder ? `This Mac · ${state.folder}` : "This Mac";
        const choosable = placeOpen && state.turns.length === 0 && state.status !== "missing";
        placeEl.textContent = roomTitle ? `${where} · room` : place === "room" ? `${where} · a new room` : where;
        placeEl.title = roomTitle ? `${state.cwd}\n${roomTitle}` : state.cwd;
        placeEl.disabled = !choosable;
        placeEl.classList.toggle("is-choosable", choosable);
        if (!choosable && placeMenuShown) {
            closePlaceMenu();
        }
        connectEl.hidden = !(connectTools && state.turns.length === 0 && state.status !== "missing");
    }
    function drawPlaceMenu() {
        placeMenuEl.replaceChildren();
        const option = (value, title, detail, enabled) => {
            const button = el("button", `place-option${place === value ? " is-chosen" : ""}`);
            button.type = "button";
            button.setAttribute("role", "menuitemradio");
            button.setAttribute("aria-checked", String(place === value));
            button.disabled = !enabled;
            button.append(el("span", "place-option-title", title), el("span", "place-option-detail", detail));
            button.addEventListener("click", () => {
                place = value;
                post("place", { place: value });
                closePlaceMenu();
                drawPlace();
                input.focus();
            });
            placeMenuEl.appendChild(button);
        };
        option("folder", state.folder ? `This folder · ${state.folder}` : "This folder", "The chat works in the folder itself.", true);
        if (roomOption) {
            option("room", "A new room", roomOption.detail, roomOption.available);
        }
        else {
            placeMenuEl.appendChild(el("div", "place-option-detail", "Asking what a room would be…"));
        }
    }
    function openPlaceMenu() {
        placeMenuShown = true;
        placeMenuEl.hidden = false;
        placeEl.setAttribute("aria-expanded", "true");
        if (!roomOption) {
            post("placeOptions");
        }
        drawPlaceMenu();
    }
    function closePlaceMenu() {
        placeMenuShown = false;
        placeMenuEl.hidden = true;
        placeEl.setAttribute("aria-expanded", "false");
    }
    placeEl.addEventListener("click", () => (placeMenuShown ? closePlaceMenu() : openPlaceMenu()));
    connectEl.addEventListener("click", () => post("connectTools"));
    frame.events.addEventListener("mousedown", (event) => {
        if (placeMenuShown && !placeMenuEl.contains(event.target) && !placeEl.contains(event.target)) {
            closePlaceMenu();
        }
    });
    /** Words put in the box: at the start when it is empty, else after what is there. */
    function putDraft(text) {
        input.value = input.value.trim() ? `${input.value.replace(/\s+$/, "")} ${text}` : text;
        resize();
        input.focus();
        input.setSelectionRange(input.value.length, input.value.length);
        send.disabled = !input.value.trim() || state.status === "missing";
    }
    const stoppedEl = byId("sumi-stopped");
    const stoppedText = byId("sumi-stopped-text");
    const restart = byId("sumi-restart");
    const state = SumiChatModel.create();
    const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
    let copyButton = null;
    function post(action, extra = {}) {
        bridge.post(action, extra);
    }
    // ── The model card (Chief, 2026-12-16) ──
    // The chat's own agent's models, Claude's and ChatGPT's, and the effort its
    // turns run at. A choice applies from the next turn.
    let cardOpen = false;
    let cardQuery = "";
    let cardActive = 0;
    /** The composer's label: the model, its agent, and the effort, quieter. */
    function drawModelLabel() {
        const name = SumiChatModel.modelName(state);
        agentEl.replaceChildren();
        agentEl.append(name ? `${name} · ${state.agent}` : state.agent);
        if (state.effort) {
            agentEl.append(el("span", "agent-effort", SumiChatModel.effortName(state.effort)));
        }
        agentEl.setAttribute("aria-expanded", cardOpen ? "true" : "false");
        agentEl.disabled = state.status === "missing";
        if (cardOpen) {
            drawCard();
        }
    }
    function openCard() {
        if (cardOpen || state.status === "missing") {
            return;
        }
        cardOpen = true;
        cardQuery = "";
        cardActive = 0;
        if (state.models === null || state.modelsError) {
            state.modelsError = null;
            post("models");
        }
        cardEl.hidden = false;
        placeCard();
        drawModelLabel();
        cardEl.querySelector(".model-search")?.focus();
    }
    /** Found live: an empty chat's composer sits mid-window, and a card opening up was cut off.
     *  It opens toward the side with more room, no taller than that room. */
    function placeCard() {
        const box = cardEl.parentElement?.getBoundingClientRect();
        if (!box) {
            return;
        }
        const above = box.top - 12;
        const below = frame.viewportHeight() - box.bottom - 12;
        const down = below > above;
        cardEl.classList.toggle("opens-down", down);
        cardEl.style.maxHeight = `${Math.max(160, Math.min(420, down ? below : above))}px`;
    }
    function closeCard(refocus = true) {
        if (!cardOpen) {
            return;
        }
        cardOpen = false;
        cardEl.hidden = true;
        cardEl.replaceChildren();
        drawModelLabel();
        if (refocus) {
            input.focus();
        }
    }
    function choose(model, effort) {
        const chosen = effort === undefined ? SumiChatModel.effortFor(state, model) : effort;
        state.model = model.id;
        state.effort = chosen;
        state.recentModels = [model.id, ...state.recentModels.filter((id) => id !== model.id)].slice(0, 4);
        post("setModel", { model: model.id, effort: chosen });
        drawModelLabel();
    }
    function drawCard() {
        const hadFocus = document.activeElement?.classList.contains("model-search") ?? false;
        cardEl.replaceChildren();
        const search = el("input", "model-search");
        search.type = "search";
        search.placeholder = "Search models";
        search.setAttribute("aria-label", "Search models");
        search.spellcheck = false;
        search.value = cardQuery;
        search.maxLength = 80;
        search.addEventListener("input", () => {
            cardQuery = search.value;
            cardActive = 0;
            drawCard();
        });
        search.addEventListener("keydown", (event) => cardKey(event));
        cardEl.append(search);
        const list = el("div", "model-list");
        list.setAttribute("role", "listbox");
        const sections = SumiChatModel.modelSections(state, cardQuery);
        const rows = [];
        if (state.models === null) {
            list.append(el("div", "model-empty", "Asking the agent for its models…"));
        }
        else if (state.modelsError) {
            list.append(el("div", "model-empty", state.modelsError));
        }
        else if (!sections.length) {
            list.append(el("div", "model-empty", "No model by that name."));
        }
        for (const section of sections) {
            list.append(el("div", "model-section", section.title));
            for (const model of section.models) {
                const index = rows.length;
                const row = el("button", `model-row${index === cardActive ? " is-active" : ""}`);
                row.type = "button";
                row.setAttribute("role", "option");
                row.setAttribute("aria-selected", model.id === state.model ? "true" : "false");
                row.title = model.description ? `${model.name} — ${model.description}` : model.name;
                row.append(el("span", "model-name", model.name));
                if (model.id === state.model) {
                    row.append(el("span", "model-check", "✓"));
                }
                row.append(el("span", "model-provider", model.provider));
                row.addEventListener("mouseenter", () => {
                    cardActive = index;
                    list.querySelectorAll(".model-row").forEach((r, i) => r.classList.toggle("is-active", i === index));
                });
                row.addEventListener("click", () => {
                    choose(model);
                    closeCard();
                });
                list.append(row);
                rows.push({ model, node: row });
            }
        }
        cardEl.append(list);
        cardEl.rows = rows;
        // Effort: the current model's, as stops along a line, lowest first.
        const current = state.models?.find((m) => m.id === state.model);
        if (current && current.efforts.length) {
            const effort = el("div", "model-effort");
            const head = el("div", "model-effort-head");
            head.append(el("span", "", "Effort"), el("span", "model-effort-value", SumiChatModel.effortName(state.effort ?? current.defaultEffort) || "Default"));
            effort.append(head);
            const stops = el("div", "model-effort-stops");
            stops.setAttribute("role", "radiogroup");
            stops.setAttribute("aria-label", "Effort");
            const at = current.efforts.indexOf(state.effort ?? current.defaultEffort ?? "");
            current.efforts.forEach((level, i) => {
                const stop = el("button", `model-effort-stop${i <= at ? " is-on" : ""}${i === at ? " is-current" : ""}`);
                stop.type = "button";
                stop.setAttribute("role", "radio");
                stop.setAttribute("aria-checked", i === at ? "true" : "false");
                stop.setAttribute("aria-label", SumiChatModel.effortName(level));
                stop.title = SumiChatModel.effortName(level);
                stop.addEventListener("click", () => {
                    choose(current, level);
                    drawCard();
                });
                stops.append(stop);
            });
            effort.append(stops);
            cardEl.append(effort);
        }
        if (hadFocus) {
            search.focus();
            search.setSelectionRange(search.value.length, search.value.length);
        }
    }
    /** ↑↓ move, ⏎ chooses, ⎋ closes. */
    function cardKey(event) {
        const rows = cardEl.rows ?? [];
        if (event.key === "Escape") {
            event.preventDefault();
            event.stopPropagation();
            closeCard();
        }
        else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
            event.preventDefault();
            if (rows.length) {
                cardActive = (cardActive + (event.key === "ArrowDown" ? 1 : rows.length - 1)) % rows.length;
                rows.forEach((r, i) => r.node.classList.toggle("is-active", i === cardActive));
                rows[cardActive].node.scrollIntoView({ block: "nearest" });
            }
        }
        else if (event.key === "Enter") {
            event.preventDefault();
            const row = rows[cardActive];
            if (row) {
                choose(row.model);
                closeCard();
            }
        }
    }
    agentEl.addEventListener("click", () => (cardOpen ? closeCard() : openCard()));
    frame.events.addEventListener("mousedown", (event) => {
        if (cardOpen && !cardEl.contains(event.target) && !agentEl.contains(event.target)) {
            closeCard(false);
        }
    });
    // Theme: Sumi and the paired themes by name, as the host says; otherwise the
    // web view follows the window's appearance.
    const dark = window.matchMedia("(prefers-color-scheme: dark)");
    let namedTheme = null;
    const applyTheme = () => (frame.lookEl.dataset.theme = namedTheme ?? (dark.matches ? "dark" : "light"));
    dark.addEventListener("change", applyTheme);
    applyTheme();
    const applyLook = (look) => {
        namedTheme = typeof look.theme === "string" && NAMED_THEMES.includes(look.theme) ? look.theme : null;
        applyTheme();
        if (typeof look.paper === "string" && PAPERS.includes(look.paper)) {
            frame.lookEl.dataset.paper = look.paper;
        }
    };
    // A fresh page: the mark is drawn in one breath as the chat opens.
    markEl.innerHTML = SumiMark.svg(88, { label: "Sumi", draw: !reducedMotion.matches });
    // ── Drawing ──
    const el = (tag, className = "", text = "") => {
        const node = document.createElement(tag);
        if (className) {
            node.className = className;
        }
        if (text) {
            node.textContent = text;
        }
        return node;
    };
    const GLYPHS = {
        read: '<path d="M4 2.5h5l3 3v8H4z M9 2.5v3h3"/>',
        search: '<circle cx="7" cy="7" r="3.5"/><path d="M9.6 9.6 13 13"/>',
        edit: '<path d="M3 13l1-3 6.5-6.5 2 2L6 12z"/>',
        shell: '<path d="M3 4.5 6 7.5 3 10.5 M7.5 11h5"/>',
        web: '<circle cx="8" cy="8" r="5"/><path d="M3 8h10 M8 3c2 2.5 2 7.5 0 10 M8 3c-2 2.5-2 7.5 0 10"/>',
        mcp: '<path d="M6 3v3 M10 3v3 M4.5 6h7v2.5a3.5 3.5 0 0 1-7 0z M8 12v2"/>',
        agent: '<circle cx="5.5" cy="8" r="2.5"/><circle cx="10.5" cy="8" r="2.5"/>',
        other: '<circle cx="8" cy="8" r="1.5"/>',
    };
    const glyph = (kind) => `<svg class="glyph" viewBox="0 0 16 16" width="14" height="14" aria-hidden="true">${GLYPHS[kind] ?? GLYPHS.other}</svg>`;
    /** The working mark, turning in phase with the clock, so a redraw doesn't restart it. */
    function working() {
        const phase = -Math.round(performance.now() % 2400);
        return `<span class="line-mark is-working" style="--sumi-phase: ${phase}ms">${SumiMark.svg(12)}</span>`;
    }
    function firstLine(text, max = 120) {
        const line = text.split("\n").find((l) => l.trim()) ?? "";
        return line.length > max ? `${line.slice(0, max - 1)}…` : line.trim();
    }
    function drawStep(turn, item, live) {
        const line = el("div", `line step is-${item.status}`);
        const head = el("button", "line-head");
        head.type = "button";
        head.innerHTML =
            item.status === "running" && live ? working() : `<span class="line-mark">${glyph(item.toolKind)}</span>`;
        head.append(el("span", "line-title", item.title));
        if (item.target) {
            head.append(el("code", "line-target", item.target));
        }
        if (item.status === "failed") {
            head.append(el("span", "line-status", item.summary || "Failed"));
        }
        else if (item.status === "ok" && item.summary && item.toolKind !== "edit") {
            head.append(el("span", "line-summary", item.summary));
        }
        head.addEventListener("click", () => {
            item.open = !item.open;
            redraw(turn);
        });
        line.append(head);
        if (item.open && item.output) {
            const pre = el("pre", "line-output", item.full ?? item.output.text);
            line.append(pre);
            if (item.output.truncated && item.full === null) {
                const more = el("button", "line-more", `Show all (${item.output.length.toLocaleString()} characters)`);
                more.type = "button";
                more.addEventListener("click", () => post("toolOutput", { id: item.id }));
                line.append(more);
            }
        }
        return line;
    }
    function drawThought(turn, item, live) {
        const line = el("div", "line thinking");
        const head = el("button", "line-head");
        head.type = "button";
        const thinking = !item.done && live;
        head.innerHTML = thinking ? working() : `<span class="line-mark">${glyph("other")}</span>`;
        const said = item.ms !== null ? `Thought for ${SumiChatModel.seconds(item.ms)}` : "Thought";
        head.append(el("span", "line-title", thinking ? "Thinking" : said));
        if (item.text) {
            head.append(el("span", "line-summary", firstLine(item.text)));
        }
        head.addEventListener("click", () => {
            item.open = !item.open;
            redraw(turn);
        });
        line.append(head);
        if (item.open && item.text) {
            line.append(el("div", "line-thought", item.text));
        }
        return line;
    }
    function drawPermission(permission) {
        const card = el("div", "permission");
        card.setAttribute("role", "group");
        const question = SumiChatModel.question(permission);
        const head = el("div", "permission-head");
        head.append(el("span", "ember"), el("span", "permission-question", question));
        if (permission.toolKind === "shell" && permission.command) {
            const terminal = el("button", "permission-terminal", "Open in terminal");
            terminal.type = "button";
            terminal.addEventListener("click", () => post("openTerminal", { command: permission.command }));
            head.append(terminal);
        }
        card.append(head);
        const what = permission.command ?? permission.path;
        if (what) {
            card.append(el("pre", "permission-what", permission.command ? `$ ${what}` : what));
        }
        if (permission.reason) {
            card.append(el("div", "permission-why", permission.reason));
        }
        const choices = el("ol", "choices");
        choiceList(permission).forEach((choice, i) => {
            const li = el("li", `choice${i === 0 ? " is-default" : ""}`);
            const button = el("button", "choice-button");
            button.type = "button";
            button.append(el("span", "choice-n", String(i + 1)), el("span", "choice-label", choice.label));
            if (choice.key) {
                button.append(el("span", "choice-key", choice.key));
            }
            button.addEventListener("click", () => decide(choice.decision));
            li.append(button);
            choices.append(li);
        });
        card.append(choices);
        return card;
    }
    function choiceList(permission) {
        const list = [
            { decision: "once", label: "Allow once", key: "⏎" },
        ];
        if (permission.canRemember) {
            list.push({ decision: "project", label: "Always allow in this project", key: "" });
        }
        list.push({ decision: "deny", label: "Don't allow, and say what to do instead", key: "esc" });
        return list;
    }
    function drawReceipt(turn) {
        const r = SumiChatModel.receipt(turn);
        if (!r) {
            return null;
        }
        const line = el("div", "receipt");
        if (r.changed.length) {
            line.append(el("span", "", "Changed "));
            r.changed.slice(0, 4).forEach((path, i, shown) => {
                const name = path.split("/").pop() || path;
                const file = el("button", "receipt-file", name);
                file.type = "button";
                file.title = path;
                file.addEventListener("click", () => post("openFile", { path }));
                line.append(file);
                if (i < shown.length - 1) {
                    line.append(el("span", "", i === shown.length - 2 && r.changed.length <= 4 ? " and " : ", "));
                }
            });
            if (r.changed.length > 4) {
                line.append(el("span", "", ` and ${r.changed.length - 4} more`));
            }
        }
        if (r.ran) {
            line.append(el("span", "", `${r.changed.length ? " · ran" : "Ran"} ${r.ran} command${r.ran === 1 ? "" : "s"}`));
        }
        if (r.ms !== null) {
            line.append(el("span", "receipt-time", ` · ${SumiChatModel.seconds(r.ms)}`));
        }
        return line;
    }
    function drawTurn(turn) {
        const article = el("article", "turn");
        if (turn.request) {
            article.append(el("div", "request", turn.request));
        }
        // A question on the card means the agent waits for the user: nothing works.
        const live = !turn.finished && turn.startedAt > 0 && !turn.permission;
        if (!turn.finished && turn.startedAt === 0) {
            const other = SumiChatModel.live(state);
            article.append(el("div", "queued", other && other !== turn ? "Queued" : "Starting…"));
        }
        for (const part of SumiChatModel.groups(turn)) {
            if ("kind" in part) {
                const prose = el("div", "prose sumi-prose");
                prose.innerHTML = SumiMarkdown.render(part.text).html;
                decorateCode(prose);
                article.append(prose);
                continue;
            }
            const group = el("div", "group");
            const toggled = turn.toggled.includes(part.index);
            const open = turn.finished ? toggled : !toggled;
            if (turn.finished) {
                const summary = el("button", `group-summary${open ? " is-open" : ""}`, SumiChatModel.summarize(part.items));
                summary.type = "button";
                summary.setAttribute("aria-expanded", String(open));
                summary.addEventListener("click", () => {
                    turn.toggled = toggled ? turn.toggled.filter((i) => i !== part.index) : [...turn.toggled, part.index];
                    redraw(turn);
                });
                group.append(summary);
            }
            if (open) {
                const lines = el("div", "lines");
                for (const item of part.items) {
                    if (!SumiChatModel.shown(turn, item)) {
                        continue;
                    }
                    if (item.kind === "step") {
                        lines.append(drawStep(turn, item, live));
                    }
                    else if (item.kind === "thinking") {
                        lines.append(drawThought(turn, item, live));
                    }
                    else if (item.kind === "note") {
                        lines.append(el("div", `line note is-${item.tone}`, item.text));
                    }
                }
                group.append(lines);
            }
            article.append(group);
        }
        if (turn.permission) {
            article.append(drawPermission(turn.permission));
        }
        if (turn.finished && !turn.finished.ok && turn.finished.error) {
            article.append(el("div", "failure", turn.finished.error));
        }
        const receipt = drawReceipt(turn);
        if (receipt) {
            article.append(receipt);
        }
        return article;
    }
    function decorateCode(root) {
        for (const block of Array.from(root.querySelectorAll(".code"))) {
            const bar = el("div", "code-bar");
            const label = block.querySelector(".code-lang");
            if (label) {
                bar.append(label);
            }
            const copy = el("button", "code-copy", "Copy");
            copy.type = "button";
            copy.addEventListener("click", () => {
                copyButton = copy;
                post("copyText", { text: block.querySelector("code")?.textContent ?? "" });
            });
            bar.append(copy);
            block.prepend(bar);
        }
    }
    function nearBottom() {
        return frame.nearEnd(120);
    }
    /** Finished turns, as drawn. The live turn is drawn afresh each time. */
    const drawn = new Map();
    function turnNode(turn) {
        const kept = turn.finished ? drawn.get(turn) : undefined;
        if (kept) {
            return kept;
        }
        const node = drawTurn(turn);
        if (turn.finished) {
            drawn.set(turn, node);
        }
        return node;
    }
    /** Draws the state. `changed` is a finished turn the user just opened or closed. */
    /** What was last said; history sets it without saying it, so a reopened chat raises nothing. */
    let statusSaid = "";
    function reportStatus(quietly = false) {
        const now = SumiChatModel.status(state);
        const key = now ? `${now.state}\n${now.detail}` : "";
        if (key === statusSaid) {
            return;
        }
        statusSaid = key;
        if (now && !quietly) {
            post("status", { state: now.state, detail: now.detail.slice(0, 200) });
        }
    }
    function redraw(changed) {
        const follow = nearBottom();
        if (changed) {
            drawn.delete(changed);
        }
        body.classList.toggle("is-empty", state.turns.length === 0);
        const nodes = state.turns.map(turnNode);
        // Leaves kept turns where they are, so a selection or a scrolled output survives.
        const keep = new Set(nodes);
        for (const child of Array.from(turnsEl.children)) {
            if (!keep.has(child)) {
                child.remove();
            }
        }
        nodes.forEach((node, i) => {
            if (turnsEl.children[i] !== node) {
                turnsEl.insertBefore(node, turnsEl.children[i] ?? null);
            }
        });
        for (const turn of drawn.keys()) {
            if (!state.turns.includes(turn)) {
                drawn.delete(turn);
            }
        }
        const working = SumiChatModel.isWorking(state);
        input.placeholder = state.turns.length ? "Reply, or say what to do next" : "What would you like to make?";
        send.disabled = !input.value.trim() || state.status === "missing";
        drawModelLabel();
        stoppedEl.hidden = state.status !== "stopped";
        stoppedText.textContent = state.stoppedReason ?? "The agent stopped.";
        noticeEl.hidden = !state.notice;
        noticeEl.textContent = state.notice ?? "";
        drawPlace();
        body.classList.toggle("is-working", working);
        reportStatus();
        if (follow) {
            frame.scrollToEnd();
        }
    }
    // ── Actions ──
    function sendNow(text) {
        SumiChatModel.request(state, text);
        post("prompt", { text });
    }
    function submit() {
        const text = input.value.trim();
        if (!text || state.status === "missing") {
            return;
        }
        input.value = "";
        resize();
        state.notice = null;
        if (SumiChatModel.isWorking(state)) {
            // Waits for the turn in progress, then goes as its own turn.
            state.queued.push(text);
            SumiChatModel.request(state, text);
            redraw();
            return;
        }
        sendNow(text);
        redraw();
    }
    function sendQueued() {
        const text = state.queued.shift();
        if (text === undefined) {
            return;
        }
        // Its turn is already drawn, waiting; the agent starts it now.
        post("prompt", { text });
    }
    function decide(decision) {
        const id = SumiChatModel.answer(state, decision);
        if (!id) {
            return;
        }
        post("answer", { id, decision });
        redraw();
        if (decision === "deny") {
            input.focus();
        }
    }
    function resize() {
        input.style.height = "auto";
        input.style.height = `${Math.min(input.scrollHeight, Math.round(frame.viewportHeight() * 0.4))}px`;
    }
    input.addEventListener("input", () => {
        resize();
        send.disabled = !input.value.trim() || state.status === "missing";
    });
    send.addEventListener("click", submit);
    restart.addEventListener("click", () => post("restart"));
    frame.events.addEventListener("keydown", (rawEvent) => {
        const event = rawEvent;
        const turn = SumiChatModel.live(state);
        const permission = turn?.permission ?? null;
        const empty = !input.value.trim();
        if (permission && empty && !event.metaKey && !event.ctrlKey && !event.altKey) {
            const list = choiceList(permission);
            const digit = Number(event.key);
            if (Number.isInteger(digit) && digit >= 1 && digit <= list.length) {
                event.preventDefault();
                decide(list[digit - 1].decision);
                return;
            }
            if (event.key === "Enter" && !event.shiftKey) {
                event.preventDefault();
                decide("once");
                return;
            }
        }
        if (event.key === "Escape") {
            event.preventDefault();
            if (permission) {
                decide("deny");
            }
            else if (turn) {
                post("abort");
                const waiting = SumiChatModel.unqueue(state);
                if (waiting.length) {
                    input.value = [...waiting, input.value].filter((t) => t.trim()).join("\n\n");
                    resize();
                    redraw();
                    input.focus();
                }
            }
            return;
        }
        if (event.key === "Enter" && !event.shiftKey && !event.isComposing && event.target === input) {
            event.preventDefault();
            submit();
        }
    });
    // Links in answers: in-page anchors scroll; the rest go to the host.
    turnsEl.addEventListener("click", (event) => {
        const target = event.target instanceof Element ? event.target : null;
        const anchor = target?.closest("a");
        if (!anchor || !turnsEl.contains(anchor)) {
            return;
        }
        event.preventDefault();
        const href = anchor.getAttribute("href") ?? "";
        if (href.startsWith("#")) {
            turnsEl.querySelector(`[id="${CSS.escape(href.slice(1))}"]`)?.scrollIntoView({ block: "start" });
        }
        else if (href) {
            post("openLink", { href });
        }
    });
    // ── The bridge ──
    const api = {
        boot(info) {
            const i = info && typeof info === "object" ? info : {};
            if (i.state === "missing") {
                state.status = "missing";
                state.notice = "This chat isn't there any more.";
            }
            else if (i.state === "no-folder") {
                state.status = "missing";
                state.notice = `The folder this chat works in isn't there any more${typeof i.cwd === "string" ? `: ${i.cwd}` : ""}.`;
            }
            else {
                state.agent = i.agent === "claude" ? "Claude" : i.agent === "codex" ? "Codex" : "Twin-Sparrow";
                state.model = typeof i.model === "string" ? i.model : state.model;
                state.effort = typeof i.effort === "string" ? i.effort : state.effort;
                state.recentModels = Array.isArray(i.recentModels) ? i.recentModels.filter((m) => typeof m === "string").slice(0, 4) : [];
                applyLook(i);
                state.cwd = typeof i.cwd === "string" ? i.cwd : "";
                state.folder = typeof i.folder === "string" ? i.folder : "";
                place = i.place === "room" ? "room" : "folder";
                placeOpen = i.placeOpen === true;
                connectTools = i.connectTools === true;
                drawPlace();
                if (typeof i.draft === "string" && i.draft) {
                    putDraft(i.draft);
                }
                // The in-use guard: until the first message, say what it will continue.
                if (i.fork === true) {
                    state.notice = "This session was in use elsewhere, so the chat continues it as a copy. The original stays as it is.";
                }
            }
            redraw();
            input.focus();
        },
        apply(events) {
            if (!Array.isArray(events)) {
                return;
            }
            let changed = false;
            for (const event of events) {
                if (event && typeof event === "object" && typeof event.type === "string") {
                    if (event.type === "history") {
                        // What came before is drawn, but not announced again.
                        changed = SumiChatModel.apply(state, event, Date.now()) || changed;
                        reportStatus(true);
                        continue;
                    }
                    const before = SumiChatModel.isWorking(state);
                    if (event.type === "tool.output") {
                        drawn.clear();
                    }
                    changed = SumiChatModel.apply(state, event, Date.now()) || changed;
                    if (before && event.type === "turn.finished" && state.queued.length) {
                        sendQueued();
                    }
                }
            }
            if (changed) {
                redraw();
            }
        },
        notice(text) {
            state.notice = typeof text === "string" ? text : null;
            redraw();
        },
        look(look) {
            if (look && typeof look === "object") {
                applyLook(look);
            }
        },
        draft(text) {
            if (typeof text === "string" && text) {
                putDraft(text);
            }
        },
        connectTools(shown) {
            connectTools = shown === true;
            drawPlace();
        },
        placeOptions(options) {
            const room = options && typeof options === "object" ? options.room : null;
            if (room && typeof room === "object") {
                const r = room;
                roomOption = { available: r.available === true, detail: typeof r.detail === "string" ? r.detail : "" };
            }
            if (placeMenuShown) {
                drawPlaceMenu();
            }
        },
        place(moved) {
            const m = moved && typeof moved === "object" ? moved : {};
            state.folder = typeof m.folder === "string" ? m.folder : state.folder;
            state.cwd = typeof m.cwd === "string" ? m.cwd : state.cwd;
            roomTitle = typeof m.room === "string" ? m.room : "";
            placeOpen = false;
            drawPlace();
        },
        roomFailed(failure) {
            const f = failure && typeof failure === "object" ? failure : {};
            // The message never went: take back its turn, and give back its words.
            const words = [typeof f.text === "string" ? f.text : "", ...state.queued].filter((t) => t.trim());
            state.turns = [];
            state.queued = [];
            place = "folder";
            state.notice = typeof f.message === "string" ? f.message : "The room couldn't be made.";
            input.value = words.join("\n\n");
            resize();
            redraw();
            input.focus();
        },
        copied() {
            if (copyButton) {
                const button = copyButton;
                button.textContent = "Copied";
                window.setTimeout(() => (button.textContent = "Copy"), 1200);
            }
        },
    };
    redraw();
    post("ready");
    return api;
}
function windowShell(template, host) {
    const page = window;
    const chats = (page.SumiChats ?? (page.SumiChats = {}));
    const roots = new Map();
    /** Where each hidden chat was scrolled; Infinity for "at its end". */
    const scrolled = new Map();
    let shown = null;
    const STATE = ["is-empty", "is-working"];
    // The paper and the dock key off body's classes: they follow the chat shown.
    const mirror = new MutationObserver(() => mirrorState());
    const mirrorState = () => {
        const root = shown ? roots.get(shown) : undefined;
        for (const name of STATE) {
            document.body.classList.toggle(name, root?.classList.contains(name) ?? false);
        }
    };
    const atEnd = () => window.innerHeight + window.scrollY >= document.body.scrollHeight - 2;
    function frameFor(chat, root) {
        return {
            root,
            stateEl: root,
            // A window's chats wear the app's one theme and paper.
            lookEl: document.documentElement,
            // Only the chat shown hears the keyboard and outside clicks.
            events: {
                addEventListener(type, listener) {
                    document.addEventListener(type, (event) => {
                        if (shown === chat) {
                            listener(event);
                        }
                    });
                },
            },
            viewportHeight: () => window.innerHeight,
            nearEnd: (slack) => shown === chat
                ? window.innerHeight + window.scrollY >= document.body.scrollHeight - slack
                : scrolled.get(chat) === Infinity,
            scrollToEnd: () => {
                if (shown === chat) {
                    window.scrollTo(0, document.body.scrollHeight);
                }
                else {
                    scrolled.set(chat, Infinity);
                }
            },
        };
    }
    return {
        mount(chat, handler, secret) {
            if (roots.has(chat)) {
                return;
            }
            const root = document.createElement("div");
            root.className = "chat-root is-empty";
            root.hidden = true;
            root.append(template.content.cloneNode(true));
            // A copy's ids would repeat another chat's: parts are found by data-part.
            root.querySelectorAll("[id]").forEach((element) => element.removeAttribute("id"));
            host.append(root);
            roots.set(chat, root);
            scrolled.set(chat, Infinity);
            const bridge = {
                post(action, extra) {
                    const handlers = window.webkit?.messageHandlers;
                    handlers?.[handler]?.postMessage({ ...extra, chat, action, sessionSecret: secret });
                },
            };
            chats[chat] = mountChat(frameFor(chat, root), bridge);
        },
        show(chat) {
            const root = roots.get(chat);
            if (!root || shown === chat) {
                return;
            }
            if (shown) {
                scrolled.set(shown, atEnd() ? Infinity : window.scrollY);
                const previous = roots.get(shown);
                if (previous) {
                    previous.hidden = true;
                }
            }
            shown = chat;
            root.hidden = false;
            mirror.disconnect();
            mirror.observe(root, { attributes: true, attributeFilter: ["class"] });
            mirrorState();
            const y = scrolled.get(chat) ?? Infinity;
            window.scrollTo(0, y === Infinity ? document.body.scrollHeight : y);
        },
        unmount(chat) {
            roots.get(chat)?.remove();
            roots.delete(chat);
            scrolled.delete(chat);
            delete chats[chat];
            if (shown === chat) {
                shown = null;
                mirror.disconnect();
                mirrorState();
            }
        },
    };
}
const sumiChatTemplate = typeof document !== "undefined" ? document.getElementById("sumi-chat-template") : null;
if (typeof HTMLTemplateElement !== "undefined" && sumiChatTemplate instanceof HTMLTemplateElement) {
    // A window's page: the host mounts and shows its chats through SumiShell.
    window.SumiShell = windowShell(sumiChatTemplate, document.getElementById("sumi-chats") ?? document.body);
    // The host mounts chats only once the shell is there to take them.
    const handlers = window.webkit?.messageHandlers;
    handlers?.[SUMI_SHELL_BRIDGE.handler]?.postMessage({ action: "shell.ready", sessionSecret: SUMI_SHELL_BRIDGE.secret });
}
else if (typeof document !== "undefined" && document.getElementById("sumi-chat")) {
    // A chat alone in its page: the document is its frame. The host calls it
    // by its id, as it will when a window's chats share one page.
    const page = window;
    const chats = (page.SumiChats ?? (page.SumiChats = {}));
    chats[SUMI_CHAT_BRIDGE.chat] = mountChat(documentFrame(), webkitBridge());
}
