"use strict";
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
const GLYPHS = {
    sidebar: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><path d="M4,3 H6.2 V13 H4 A2,2 0 0 1 2,11 V5 A2,2 0 0 1 4,3 Z" fill="currentColor" stroke="none"/><rect x="2" y="3" width="12" height="10" rx="2"/><line x1="6.2" y1="3.4" x2="6.2" y2="12.6"/></svg>`,
    search: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.35"><circle cx="7" cy="7" r="4.2"/><line x1="10.2" y1="10.2" x2="13.5" y2="13.5" stroke-linecap="round"/></svg>`,
    plus: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4"><circle cx="8" cy="8" r="6.3"/><line x1="8" y1="5.2" x2="8" y2="10.8" stroke-linecap="round"/><line x1="5.2" y1="8" x2="10.8" y2="8" stroke-linecap="round"/></svg>`,
    filter: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3"><line x1="3" y1="5" x2="13" y2="5"/><line x1="5" y1="8" x2="11" y2="8"/><line x1="7" y1="11" x2="9" y2="11"/></svg>`,
    kebab: `<svg viewBox="0 0 16 16" fill="currentColor"><circle cx="8" cy="3.5" r="1.25"/><circle cx="8" cy="8" r="1.25"/><circle cx="8" cy="12.5" r="1.25"/></svg>`,
    chevron: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4"><path d="M5.5 3.5l5 4.5-5 4.5" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
    github: `<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round"><circle cx="5" cy="3.6" r="1.5"/><circle cx="5" cy="12.4" r="1.5"/><circle cx="11.5" cy="8" r="1.5"/><line x1="5" y1="5.1" x2="5" y2="10.9"/><path d="M5,8 C5,9.4 6.3,9 7.3,8.9 C9,8.7 10,8.5 10.1,8.2" fill="none"/></svg>`,
};
const w = window;
function post(msg) {
    var _a, _b, _c;
    try {
        (_c = (_b = (_a = w.webkit) === null || _a === void 0 ? void 0 : _a.messageHandlers) === null || _b === void 0 ? void 0 : _b.sidebar) === null || _c === void 0 ? void 0 : _c.postMessage(msg);
    }
    catch (_d) {
        /* preview / plain browser */
    }
}
function rectOf(node) {
    const r = node.getBoundingClientRect();
    return { x: r.left, y: r.top, w: r.width, h: r.height };
}
function el(tag, className) {
    const node = document.createElement(tag);
    if (className)
        node.className = className;
    return node;
}
function glyph(name) {
    const span = el("span", "glyph");
    span.innerHTML = GLYPHS[name] || "";
    return span;
}
function monogram(name) {
    var _a, _b;
    const trimmed = (name || "").trim();
    if (!trimmed)
        return "?";
    const parts = trimmed.split(/\s+/);
    const first = ((_a = parts[0]) === null || _a === void 0 ? void 0 : _a[0]) || "";
    const last = parts.length > 1 ? ((_b = parts[parts.length - 1]) === null || _b === void 0 ? void 0 : _b[0]) || "" : "";
    return (first + last).toUpperCase() || "?";
}
let current = {
    theme: "dark",
    profileName: "",
    primaryActions: [],
    projects: [],
    unfiled: [],
    nodesFilter: "all",
};
let searchQuery = "";
function matches(text) {
    if (!searchQuery)
        return true;
    return (text || "").toLowerCase().includes(searchQuery);
}
/* ── Row builders ───────────────────────────────────────────── */
function makeTerminalNodeRow(row) {
    const node = el("div", `row recent${row.active ? " active" : ""}`);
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
        const commit = () => post({ action: "renameCommit", section: "node", id: row.id, title: input.value });
        input.addEventListener("keydown", (e) => {
            if (e.key === "Enter") {
                commit();
            }
            else if (e.key === "Escape") {
                post({ action: "renameCancel", section: "node", id: row.id });
            }
        });
        input.addEventListener("blur", commit);
        return node;
    }
    const dot = el("span", `dot${!row.color && row.attention ? " attention" : !row.color && row.live ? " live" : ""}`);
    if (row.color) {
        dot.style.background = row.color;
    }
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
function makeProjectSection(project) {
    const section = el("div", "section group");
    const eyebrow = el("div", "eyebrow group-header");
    const chevron = el("span", `chevron${project.collapsed ? " collapsed" : ""}`);
    chevron.innerHTML = GLYPHS.chevron;
    chevron.addEventListener("click", (e) => {
        e.stopPropagation();
        post({ action: "toggleProjectCollapse", id: project.id });
    });
    eyebrow.appendChild(chevron);
    if (project.kind === "github") {
        const badge = el("span", "glyph project-kind");
        badge.innerHTML = GLYPHS.github;
        eyebrow.appendChild(badge);
    }
    if (project.editing) {
        const input = el("input", "rename");
        input.type = "text";
        input.value = project.title || "";
        input.spellcheck = false;
        eyebrow.appendChild(input);
        requestAnimationFrame(() => {
            input.focus();
            input.select();
        });
        const commit = () => post({ action: "renameCommit", section: "project", id: project.id, title: input.value });
        input.addEventListener("keydown", (e) => {
            if (e.key === "Enter") {
                commit();
            }
            else if (e.key === "Escape") {
                post({ action: "renameCancel", section: "project", id: project.id });
            }
        });
        input.addEventListener("blur", commit);
        input.addEventListener("click", (e) => e.stopPropagation());
    }
    else {
        const title = el("span", "title");
        title.textContent = project.title || "Project";
        if (project.subtitle)
            title.title = project.subtitle;
        eyebrow.appendChild(title);
        if (project.items.length) {
            const count = el("span", "count");
            count.textContent = String(project.items.length);
            eyebrow.appendChild(count);
        }
    }
    const addBtn = el("span", "filter");
    addBtn.innerHTML = GLYPHS.plus;
    addBtn.title = "New terminal node in this project";
    addBtn.addEventListener("click", (e) => {
        e.stopPropagation();
        post({ action: "projectPrimaryAction", id: project.id, rect: rectOf(addBtn) });
    });
    eyebrow.appendChild(addBtn);
    if (!project.editing) {
        const kebab = el("span", "filter project-kebab");
        kebab.innerHTML = GLYPHS.kebab;
        kebab.title = "Project options";
        kebab.addEventListener("click", (e) => {
            e.stopPropagation();
            post({ action: "rowMenu", section: "project", id: project.id, rect: rectOf(kebab) });
        });
        eyebrow.appendChild(kebab);
    }
    eyebrow.addEventListener("click", () => post({ action: "toggleProjectCollapse", id: project.id }));
    section.appendChild(eyebrow);
    if (!project.collapsed) {
        const items = project.items.filter((r) => matches(r.title) || matches(r.subtitle));
        if (items.length) {
            for (const r of items)
                section.appendChild(makeTerminalNodeRow(r));
        }
        else {
            const hint = el("div", "empty-hint");
            hint.textContent = "No sessions yet — click + to add one.";
            section.appendChild(hint);
        }
    }
    return section;
}
/* ── Top rail (static-feeling; re-rendered on setState, not on search) ─ */
function renderTopRail() {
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
function renderScroll() {
    const scroll = document.getElementById("scroll");
    if (!scroll)
        return;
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
        for (const p of current.projects)
            scroll.appendChild(makeProjectSection(p));
    }
    else if (!searchQuery && current.emptyProjectsHint) {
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
        for (const r of items)
            unfiledSection.appendChild(makeTerminalNodeRow(r));
        scroll.appendChild(unfiledSection);
    }
}
function render() {
    document.documentElement.setAttribute("data-theme", current.theme);
    renderTopRail();
    renderScroll();
}
/* ── Static chrome (collapse + search) ──────────────────────── */
function wireChrome() {
    const collapse = document.getElementById("collapse");
    if (collapse) {
        collapse.innerHTML = GLYPHS.sidebar;
        collapse.addEventListener("click", () => post({ action: "toggleCollapse" }));
    }
    const searchIcon = document.getElementById("searchIcon");
    if (searchIcon)
        searchIcon.innerHTML = GLYPHS.search;
    const search = document.getElementById("search");
    if (search) {
        search.addEventListener("input", () => {
            searchQuery = search.value.trim().toLowerCase();
            renderScroll();
            post({ action: "searchChanged", query: search.value });
        });
    }
}
function setState(state) {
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
    const search = document.getElementById("search");
    if (search && typeof state.searchQuery === "string" && document.activeElement !== search) {
        search.value = state.searchQuery;
        searchQuery = state.searchQuery.trim().toLowerCase();
    }
    render();
}
w.AurelianSidebar = { setState };
wireChrome();
post({ action: "ready" });
