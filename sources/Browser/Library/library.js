"use strict";
/* 2041 Library: the arcs Twin-Sparrow keeps in its session index
   (~/.twin-sparrow/agent/session-library.json, version 1).

   It opens where you are: native passes the active tab's folder, and the
   page shows that folder's arcs (by path, not name), grouped by day, with
   quiet arcs (greetings, bare commands) folded to a count. Tab switches to
   all projects. Native reads the index off the main thread and hands it
   here as text; the page validates it, since another program wrote it.
   Native paints the ground; ink comes from tokens.css. Plan §5.1a. */
const LIBRARY_VERSION = 1;
const ARC_KINDS = ["arc", "greeting", "command-only", "empty"];
const THEMES = ["light", "dark", "graphite", "carbon"];
function isString(value) {
    return typeof value === "string";
}
function isOptionalString(value) {
    return value === undefined || typeof value === "string";
}
function isFiniteNumber(value) {
    return typeof value === "number" && Number.isFinite(value);
}
/** One entry of the index, checked field by field; the index contract is Twin-Sparrow's LibraryEntry. */
function isLibraryArc(value) {
    if (typeof value !== "object" || value === null)
        return false;
    const arc = value;
    const recall = arc.recall;
    return (isString(arc.id) &&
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
        isOptionalString(recall.lastReply));
}
/**
 * Reads the index text. Invalid entries are dropped and counted, never
 * shown; removed arcs (in the holding folder) are left out; newest first.
 */
function parseLibraryIndex(raw) {
    let data;
    try {
        data = JSON.parse(raw);
    }
    catch {
        return { kind: "corrupt" };
    }
    if (typeof data !== "object" || data === null)
        return { kind: "corrupt" };
    const index = data;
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
function arcTitle(arc) {
    return arc.name || arc.recall.goal || "No prompt";
}
/** The second line: where it left off, or what kind of nothing it holds. */
function arcRecallLine(arc) {
    if (arc.kind === "greeting")
        return "Greeting only";
    if (arc.prompts === 0)
        return "No prompt";
    return arc.recall.lastAsk || arc.recall.lastReply || "";
}
/** Compact age, as /resume shows it: now, 7m, 3h, 2d, 3w, 4mo, 1y. */
function arcAge(modified, now) {
    const time = new Date(modified).getTime();
    if (Number.isNaN(time))
        return "";
    const minutes = Math.floor((now.getTime() - time) / 60000);
    if (minutes < 1)
        return "now";
    if (minutes < 60)
        return `${minutes}m`;
    const hours = Math.floor(minutes / 60);
    if (hours < 24)
        return `${hours}h`;
    const days = Math.floor(hours / 24);
    if (days < 7)
        return `${days}d`;
    if (days < 30)
        return `${Math.floor(days / 7)}w`;
    if (days < 365)
        return `${Math.floor(days / 30)}mo`;
    return `${Math.floor(days / 365)}y`;
}
/** The status line for a state; empty when the list speaks for itself. */
function statusText(state) {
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
function countText(count) {
    return `${count.toLocaleString("en-US")} arc${count === 1 ? "" : "s"}`;
}
/** Only the four themes the tokens define; anything else reads as dark. */
function themeToken(theme) {
    return isString(theme) && THEMES.includes(theme) ? theme : "dark";
}
function trimSlashes(path) {
    return path.length > 1 ? path.replace(/\/+$/, "") : path;
}
/** A folder holds the arcs started in it or anywhere below it: by path, never by name. */
function inFolder(arc, root) {
    const folder = trimSlashes(root);
    return arc.cwd === folder || arc.cwd.startsWith(`${folder}/`);
}
function folderName(path) {
    const parts = trimSlashes(path).split("/");
    return parts[parts.length - 1] || path;
}
/** The home folder as ~, the way the sidebar writes paths. */
function displayPath(path, home) {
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
function sameNameFolders(arcs, root) {
    const name = folderName(root);
    const candidates = [
        ...new Set(arcs
            .filter((arc) => !inFolder(arc, root) && folderName(arc.cwd) === name)
            .map((arc) => trimSlashes(arc.cwd))),
    ];
    const outermost = candidates.filter((folder) => !candidates.some((other) => other !== folder && folder.startsWith(`${other}/`)));
    return outermost
        .map((folder) => ({ folder, count: arcs.filter((arc) => inFolder(arc, folder)).length }))
        .sort((a, b) => b.count - a.count || a.folder.localeCompare(b.folder));
}
const MONTHS = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
];
const DAY_MS = 86400000;
function startOfDay(date) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
}
/**
 * Today, Yesterday, This week, then one group per month (with the year once
 * it is not this year), in local time. Expects arcs newest first and keeps
 * that order inside each group.
 */
function dayGroups(arcs, now) {
    const today = startOfDay(now);
    const groups = [];
    const byKey = new Map();
    for (const arc of arcs) {
        const when = new Date(arc.modified);
        if (Number.isNaN(when.getTime()))
            continue;
        // Rounded: a daylight-saving day is 23 or 25 hours long.
        const daysAgo = Math.round((today - startOfDay(when)) / DAY_MS);
        let key;
        let label;
        if (daysAgo <= 0) {
            key = "today";
            label = "Today";
        }
        else if (daysAgo === 1) {
            key = "yesterday";
            label = "Yesterday";
        }
        else if (daysAgo < 7) {
            key = "week";
            label = "This week";
        }
        else {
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
function quietText(count) {
    return `${count} quiet`;
}
function navItems(groups, openQuiet) {
    const items = [];
    const arcItem = (arc) => ({ kind: "arc", key: `arc:${arc.path}`, path: arc.path });
    for (const group of groups) {
        for (const arc of group.arcs)
            items.push(arcItem(arc));
        if (group.quiet.length > 0) {
            items.push({ kind: "quiet", key: `quiet:${group.key}`, day: group.key });
            if (openQuiet.has(group.key))
                for (const arc of group.quiet)
                    items.push(arcItem(arc));
        }
    }
    return items;
}
/** The index `delta` steps from `current`, held at the ends; from nothing, the first or last. */
function moveIndex(count, current, delta) {
    if (count === 0)
        return -1;
    if (current < 0)
        return delta < 0 ? count - 1 : 0;
    return Math.max(0, Math.min(count - 1, current + delta));
}
/**
 * What to select: the first preferred key still on screen (the arc you were
 * on, or the tab's own arc), else the first arc, else the first line.
 */
function pickSelection(items, preferred) {
    const keys = new Set(items.map((item) => item.key));
    for (const key of preferred)
        if (key && keys.has(key))
            return key;
    return (items.find((item) => item.kind === "arc") ?? items[0])?.key ?? null;
}
function pad2(n) {
    return n < 10 ? `0${n}` : String(n);
}
/** Today, Yesterday, else "Oct 28" (with the year once it is not this year). */
function dayWord(date, now) {
    const daysAgo = Math.round((startOfDay(now) - startOfDay(date)) / DAY_MS);
    if (daysAgo <= 0)
        return "Today";
    if (daysAgo === 1)
        return "Yesterday";
    const month = MONTHS[date.getMonth()].slice(0, 3);
    return `${month} ${date.getDate()}${date.getFullYear() === now.getFullYear() ? "" : ` ${date.getFullYear()}`}`;
}
function clock(date) {
    return `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}
function sizeText(bytes) {
    if (bytes < 1024)
        return `${bytes} B`;
    if (bytes < 1024 * 1024)
        return `${Math.round(bytes / 1024)} KB`;
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}
const GOAL_SOURCES = {
    "first-prompt": "first prompt",
    compaction: "compaction",
    "opening-command": "opening command",
};
function arcDetails(arc, now, home) {
    const created = new Date(arc.created);
    const modified = new Date(arc.modified);
    const parts = [];
    if (!Number.isNaN(created.getTime()) && !Number.isNaN(modified.getTime())) {
        const start = `${dayWord(created, now)} ${clock(created)}`;
        const end = startOfDay(created) === startOfDay(modified) ? clock(modified) : `${dayWord(modified, now)} ${clock(modified)}`;
        parts.push(start === `${dayWord(modified, now)} ${clock(modified)}` ? start : `${start} → ${end}`);
    }
    parts.push(`${arc.prompts} prompt${arc.prompts === 1 ? "" : "s"}`);
    if (isFiniteNumber(arc.sizeBytes) && arc.sizeBytes >= 0)
        parts.push(sizeText(arc.sizeBytes));
    const leftOff = [];
    if (arc.recall.lastAsk)
        leftOff.push({ who: "You", text: arc.recall.lastAsk });
    if (arc.recall.lastReply)
        leftOff.push({ who: "Twin", text: arc.recall.lastReply });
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
// Exposed for node tests, which load this file without a DOM.
globalThis.AurelianLibraryModel = {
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
};
function postToNative(message) {
    const handlers = window.webkit?.messageHandlers;
    handlers?.library?.postMessage(message);
}
function arcRow(arc, now, key) {
    const row = document.createElement("li");
    row.className = arc.kind === "arc" ? "arc" : "arc arc--quiet";
    row.setAttribute("role", "option");
    row.setAttribute("aria-selected", "false");
    row.dataset.key = key;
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
/** One section of the reading pane: a label, an optional provenance word, its content. */
function paneSection(label, provenance, body) {
    const section = document.createElement("section");
    section.className = "reading-section";
    const heading = document.createElement("h3");
    heading.className = "reading-label";
    heading.textContent = provenance ? `${label} · ${provenance}` : label;
    section.append(heading, ...body);
    return section;
}
function paneText(className, text) {
    const p = document.createElement("p");
    p.className = className;
    p.textContent = text;
    return p;
}
/** The reading pane for one arc, from the index alone. */
function renderPane(pane, details, quietCount) {
    pane.replaceChildren();
    if (quietCount !== null) {
        pane.append(paneText("reading-quiet", `${quietText(quietCount)}: greetings and commands with no prompt after them. Enter opens them.`));
        return;
    }
    if (!details)
        return;
    pane.append(paneText("reading-folder", details.folder));
    const title = document.createElement("h2");
    title.className = "reading-title";
    title.textContent = details.title;
    pane.append(title, paneText("reading-facts", details.facts));
    if (details.goal)
        pane.append(paneSection("Goal", details.goalSource, [paneText("reading-goal", details.goal)]));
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
    if (details.note)
        pane.append(paneSection("Note", undefined, [paneText("reading-note", details.note)]));
}
function boot() {
    const root = document.documentElement;
    const library = document.getElementById("library");
    const list = document.getElementById("list");
    const title = document.getElementById("title");
    const path = document.getElementById("path");
    const count = document.getElementById("count");
    const hint = document.getElementById("hint");
    const status = document.getElementById("status");
    const groupsBox = document.getElementById("groups");
    const elsewhere = document.getElementById("elsewhere");
    const pane = document.getElementById("reading");
    if (!library || !list || !title || !path || !count || !hint || !status || !groupsBox || !elsewhere || !pane)
        return;
    let index = { kind: "waiting" };
    let scope = null;
    // Tab's switch to every project; each open (setScope) starts from the folder again.
    let showAll = false;
    const openQuiet = new Set();
    // The selection, by key ("arc:<path>" or "quiet:<day>"), so it outlives renders.
    let selected = null;
    // The tab's own arc, preferred when the Library opens.
    let activeArc = null;
    // For ~ in paths, whatever the scope.
    let home = "";
    // From the last render: what the keys walk, and where each item is drawn.
    let items = [];
    const drawn = new Map();
    const arcsByPath = new Map();
    const quietCounts = new Map();
    const setStatus = (text) => {
        status.textContent = text;
        status.hidden = text === "";
    };
    /** Marks the selected line and fills the pane; touches two lines, not the list. */
    const select = (key, reveal) => {
        const before = selected ? drawn.get(selected) : undefined;
        if (before) {
            before.classList.remove("is-selected");
            before.setAttribute("aria-selected", "false");
        }
        selected = key;
        const after = key ? drawn.get(key) : undefined;
        if (after) {
            after.classList.add("is-selected");
            after.setAttribute("aria-selected", "true");
            if (after.id)
                groupsBox.setAttribute("aria-activedescendant", after.id);
            if (reveal)
                after.scrollIntoView({ block: reveal });
        }
        const item = items.find((candidate) => candidate.key === key);
        if (item?.kind === "quiet") {
            renderPane(pane, null, quietCounts.get(item.day) ?? 0);
        }
        else {
            const arc = item ? arcsByPath.get(item.path) : undefined;
            renderPane(pane, arc ? arcDetails(arc, new Date(), home) : null, null);
        }
    };
    const render = (preferred, reveal) => {
        const now = new Date();
        groupsBox.replaceChildren();
        elsewhere.replaceChildren();
        drawn.clear();
        arcsByPath.clear();
        quietCounts.clear();
        items = [];
        if (index.kind !== "ready") {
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
        const groups = dayGroups(arcs, now);
        items = navItems(groups, openQuiet);
        let rowId = 0;
        const draw = (element, key) => {
            element.id = `item-${rowId++}`;
            drawn.set(key, element);
            element.addEventListener("click", () => select(key, null));
            return element;
        };
        for (const group of groups) {
            const section = document.createElement("section");
            section.className = "day";
            const label = document.createElement("h2");
            label.className = "day-label";
            label.textContent = group.label;
            section.append(label);
            const listOf = (members, className) => {
                const ol = document.createElement("ol");
                ol.className = className;
                for (const arc of members) {
                    arcsByPath.set(arc.path, arc);
                    ol.append(draw(arcRow(arc, now, `arc:${arc.path}`), `arc:${arc.path}`));
                }
                return ol;
            };
            if (group.arcs.length > 0)
                section.append(listOf(group.arcs, "arcs"));
            if (group.quiet.length > 0) {
                quietCounts.set(group.key, group.quiet.length);
                const open = openQuiet.has(group.key);
                const toggle = document.createElement("button");
                toggle.type = "button";
                toggle.tabIndex = -1;
                toggle.className = "quiet-toggle";
                toggle.textContent = quietText(group.quiet.length);
                toggle.setAttribute("aria-expanded", String(open));
                const key = `quiet:${group.key}`;
                toggle.addEventListener("click", () => toggleQuiet(group.key, key));
                section.append(draw(toggle, key));
                if (open)
                    section.append(listOf(group.quiet, "arcs arcs--quiet"));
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
                    render([], null);
                    list.scrollTop = 0;
                });
                elsewhere.append(more);
            }
        }
        selected = null;
        select(pickSelection(items, preferred), reveal);
    };
    function toggleQuiet(day, key) {
        if (openQuiet.has(day))
            openQuiet.delete(day);
        else
            openQuiet.add(day);
        render([key], "nearest");
    }
    window.AurelianLibrary = {
        setAppearance(appearance) {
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
         */
        setScope(folder, homeFolder, arc) {
            home = isString(homeFolder) ? homeFolder : "";
            scope = isString(folder) && folder.startsWith("/") ? { root: trimSlashes(folder), home } : null;
            activeArc = isString(arc) && arc.startsWith("/") ? `arc:${arc}` : null;
            showAll = false;
            openQuiet.clear();
            list.scrollTop = 0;
            render([activeArc], "center");
        },
        setIndex(raw) {
            index = isString(raw) ? parseLibraryIndex(raw) : { kind: "corrupt" };
            // A refresh keeps the line you are on; the first read lands on the tab's arc.
            render([selected, activeArc], selected ? null : "center");
        },
        setIndexState(kind, reason) {
            if (kind === "missing")
                index = { kind: "missing" };
            else if (kind === "newer")
                index = { kind: "newer" };
            else if (kind === "corrupt")
                index = { kind: "corrupt" };
            else
                index = { kind: "unreadable", reason: isString(reason) && reason ? reason : "unknown error" };
            render([], null);
        },
        focus() {
            groupsBox.focus();
        },
    };
    const step = (delta) => {
        const at = items.findIndex((item) => item.key === selected);
        const next = moveIndex(items.length, at, delta);
        if (next >= 0)
            select(items[next].key, "nearest");
    };
    document.addEventListener("keydown", (event) => {
        if (event.isComposing)
            return;
        const plain = !event.metaKey && !event.ctrlKey && !event.altKey;
        if (event.key === "Escape") {
            event.preventDefault();
            postToNative({ action: "close" });
        }
        else if (event.key === "Tab" && plain && scope) {
            // As in /resume: Tab switches between this folder and every project.
            event.preventDefault();
            showAll = !showAll;
            list.scrollTop = 0;
            render([selected], "nearest");
        }
        else if (plain && (event.key === "ArrowDown" || event.key === "ArrowUp")) {
            event.preventDefault();
            step(event.key === "ArrowDown" ? 1 : -1);
        }
        else if (plain && (event.key === "PageDown" || event.key === "PageUp")) {
            event.preventDefault();
            step(event.key === "PageDown" ? 10 : -10);
        }
        else if (plain && (event.key === "Home" || event.key === "End")) {
            event.preventDefault();
            step(event.key === "End" ? items.length : -items.length);
        }
        else if (plain && event.key === "Enter") {
            const item = items.find((candidate) => candidate.key === selected);
            // Enter opens a quiet line; resuming an arc comes with the actions.
            if (item?.kind === "quiet") {
                event.preventDefault();
                toggleQuiet(item.day, item.key);
            }
        }
    });
    render([], null);
    postToNative({ action: "ready" });
}
if (typeof document !== "undefined") {
    boot();
}
