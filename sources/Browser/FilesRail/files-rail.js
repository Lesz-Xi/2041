/**
 * Files rail — icons, folder tints, open-with destinations.
 * Compiled companion to files-rail.ts
 */
(function () {
  "use strict";

  var SVG = {
    chevron:
      '<svg viewBox="0 0 10 10" aria-hidden="true"><path d="M3.2 1.5L7.2 5 3.2 8.5" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    folder:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M1.5 3.5h4l1 1.2H12.5v7.3H1.5V3.5z" fill="currentColor" opacity="0.92"/></svg>',
    file:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M3.2 1.5h5.2L10.8 4v8.5H3.2V1.5z" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M8.2 1.5V4h2.6" fill="none" stroke="currentColor" stroke-width="1.2"/></svg>',
    code:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M5 3.5L2.5 7 5 10.5M9 3.5L11.5 7 9 10.5" fill="none" stroke="currentColor" stroke-width="1.2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    html:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M2.5 3.5h9v7h-9v-7z" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M4.5 6.2l1.4 1.3-1.4 1.3M9.5 6.2L8.1 7.5l1.4 1.3" fill="none" stroke="currentColor" stroke-width="1.15" stroke-linecap="round"/></svg>',
    braces:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M5 3.2C3.8 3.2 3.2 4 3.2 5.2V6.2C3.2 6.9 2.8 7 2.4 7c.4 0 .8.1.8.8v1C3.2 10 3.8 10.8 5 10.8M9 3.2c1.2 0 1.8.8 1.8 2v1c0 .7.4.8.8.8-.4 0-.8.1-.8.8v1c0 1.2-.6 2-1.8 2" fill="none" stroke="currentColor" stroke-width="1.2" stroke-linecap="round"/></svg>',
    md:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M2.8 3.2h8.4v7.6H2.8V3.2z" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M4.2 9V5.2L5.8 7.4 7.4 5.2V9M8.6 9V6.6h1.6" fill="none" stroke="currentColor" stroke-width="1.1" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    photo:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><rect x="2.2" y="3.2" width="9.6" height="7.6" rx="1" fill="none" stroke="currentColor" stroke-width="1.2"/><circle cx="5.2" cy="6" r="1" fill="currentColor"/><path d="M2.8 9.4l2.4-2.2 1.6 1.4 2-1.8 2.4 2.6" fill="none" stroke="currentColor" stroke-width="1.1" stroke-linejoin="round"/></svg>',
    css:
      '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M3 3.5h8M5 7h6M4 10.5h7" fill="none" stroke="currentColor" stroke-width="1.25" stroke-linecap="round"/></svg>',
  };

  function post(msg) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.filesRail) {
        window.webkit.messageHandlers.filesRail.postMessage(msg);
      }
    } catch (e) {}
  }

  function basename(path) {
    if (!path) return "";
    var parts = path.replace(/\/+$/, "").split("/");
    return parts[parts.length - 1] || path;
  }

  function extOf(path) {
    var name = basename(path);
    var i = name.lastIndexOf(".");
    if (i <= 0) return "";
    return name.slice(i + 1).toLowerCase();
  }

  function folderRole(name) {
    var n = (name || "").toLowerCase();
    if (n === "node_modules" || n === ".npm" || n === "bower_components") return "node";
    if (n === ".git" || n === ".github" || n === ".gitlab") return "git";
    if (n === ".agents" || n === ".claude" || n === ".aurelian" || n === ".cursor" || n === ".grok") return "agents";
    if (n === "apps" || n === "src" || n === "packages" || n === "lib" || n === "source" || n === "sources") return "apps";
    if (n === "docs" || n === "notes" || n === "documentation" || n === "wiki") return "docs";
    if (n === "assets" || n === "images" || n === "img" || n === "media" || n === "static" || n === "public") return "assets";
    if (n === "config" || n === "configs" || n === ".config" || n === "scripts" || n === "tools" || n === "build") return "config";
    return "default";
  }

  function fileKind(path, contextKind) {
    if (contextKind === "canvas-artifact" || contextKind === "plan" || contextKind === "design-model") return "code";
    var ext = extOf(path);
    var name = basename(path).toLowerCase();
    if (ext === "html" || ext === "htm") return "html";
    if (ext === "ts" || ext === "tsx" || name === "tsconfig.json" || name.indexOf("tsconfig.") === 0) return "ts";
    if (ext === "js" || ext === "jsx" || ext === "mjs" || ext === "cjs") return "js";
    if (ext === "json" || ext === "jsonc" || ext === "yaml" || ext === "yml") return "json";
    if (ext === "md" || ext === "markdown" || ext === "mdx" || ext === "txt") return "md";
    if (ext === "css" || ext === "scss" || ext === "sass" || ext === "less") return "css";
    if (["png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "tiff", "ico"].indexOf(ext) >= 0) return "img";
    if (["swift", "m", "h", "c", "cpp", "py", "rs", "go", "java", "kt", "rb", "php", "sh", "zsh"].indexOf(ext) >= 0) return "code";
    return "file";
  }

  function iconMeta(row) {
    if (row.isDirectory || row.root) {
      var role = folderRole(row.name || basename(row.path));
      return { svg: SVG.folder, cls: "folder-" + role };
    }
    var kind = fileKind(row.path, row.contextSourceKind);
    var map = {
      html: { svg: SVG.html, cls: "kind-html" },
      ts: { svg: SVG.code, cls: "kind-ts" },
      js: { svg: SVG.code, cls: "kind-js" },
      json: { svg: SVG.braces, cls: "kind-json" },
      md: { svg: SVG.md, cls: "kind-md" },
      css: { svg: SVG.css, cls: "kind-css" },
      img: { svg: SVG.photo, cls: "kind-img" },
      code: { svg: SVG.code, cls: "kind-code" },
      file: { svg: SVG.file, cls: "" },
    };
    return map[kind] || map.file;
  }

  function isPreviewable(path, isDirectory) {
    if (isDirectory || !path) return false;
    var kind = fileKind(path, "");
    return kind === "html" || kind === "md" || kind === "img" || kind === "css" || kind === "json" || kind === "ts" || kind === "js" || kind === "code";
  }

  function isHtml(path) {
    var e = extOf(path);
    return e === "html" || e === "htm";
  }

  function statusLabel(status) {
    if (!status) return "";
    return status;
  }

  function el(tag, className) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    return node;
  }

  var current = {
    theme: "dark",
    openEditors: [],
    sections: {
      openEditorsExpanded: true,
      changesExpanded: true,
      projectExpanded: true,
    },
    items: [],
    selectedPath: "",
    emptyDetail: "",
  };

  var openMenuPath = null;

  function partitionItems(items) {
    var changeRows = [];
    var projectRows = [];
    var changesTitle = "Changes";
    var inChanges = false;
    for (var i = 0; i < items.length; i++) {
      var item = items[i];
      if (item.sectionHeader) {
        var name = (item.name || "").toLowerCase();
        if (name.indexOf("changes") === 0) {
          changesTitle = item.name;
          inChanges = true;
          continue;
        }
        if (name.indexOf("project") === 0 || name.indexOf("browse") === 0) {
          inChanges = false;
          continue;
        }
      }
      if (inChanges) changeRows.push(item);
      else projectRows.push(item);
    }
    return { changesTitle: changesTitle, changeRows: changeRows, projectRows: projectRows };
  }

  function sectionHeader(title, key, expanded) {
    return {
      name: title,
      path: "",
      sectionHeader: true,
      sectionKey: key,
      expanded: expanded,
      inert: false,
    };
  }

  function hideOpenMenu() {
    openMenuPath = null;
    var menu = document.getElementById("openMenu");
    if (menu) menu.classList.remove("visible");
  }

  function showOpenMenu(path, anchorEl) {
    openMenuPath = path;
    var menu = document.getElementById("openMenu");
    if (!menu) return;
    var pathEl = menu.querySelector(".om-path");
    if (pathEl) pathEl.textContent = basename(path);

    var browserRow = menu.querySelector('[data-target="browser"]');
    if (browserRow) {
      browserRow.style.display = isHtml(path) ? "flex" : "none";
    }

    menu.classList.add("visible");
    var rect = anchorEl.getBoundingClientRect();
    var mw = menu.offsetWidth || 180;
    var mh = menu.offsetHeight || 120;
    var left = Math.min(rect.left, window.innerWidth - mw - 8);
    var top = rect.bottom + 4;
    if (top + mh > window.innerHeight - 8) {
      top = Math.max(8, rect.top - mh - 4);
    }
    menu.style.left = Math.max(8, left) + "px";
    menu.style.top = top + "px";
  }

  function makeRow(row, selected) {
    var isSection = !!row.sectionHeader;
    var classes = "row";
    if (isSection) classes += " section";
    if (row.inert) classes += " inert";
    if (row.root) classes += " root";
    if (selected) classes += " selected";
    var node = el("div", classes);

    var depth = Math.max(0, row.depth || 0);
    if (!isSection && depth > 0) {
      var pad = el("div", "indent");
      pad.style.width = depth * 12 + "px";
      node.appendChild(pad);
    }

    if (isSection || row.isDirectory) {
      var chev = el("span", "chevron" + (row.expanded ? " expanded" : ""));
      chev.innerHTML = SVG.chevron;
      node.appendChild(chev);
    } else if (!row.gitStatus) {
      var spacer = el("span", "chevron");
      spacer.style.visibility = "hidden";
      spacer.innerHTML = SVG.chevron;
      node.appendChild(spacer);
    }

    if (!isSection) {
      var meta = iconMeta(row);
      var icon = el("span", "icon" + (meta.cls ? " " + meta.cls : ""));
      icon.innerHTML = meta.svg;
      node.appendChild(icon);
    }

    var name = el("span", "name");
    name.textContent = row.name || "";
    if (row.path) name.title = row.path;
    node.appendChild(name);

    var status = statusLabel(row.gitStatus);
    if (status && !isSection) {
      var st = el("span", "status");
      st.textContent = status;
      node.appendChild(st);
    }

    if (isSection && row.sectionKey) {
      node.addEventListener("click", function () {
        hideOpenMenu();
        post({ action: "toggleSection", sectionKey: row.sectionKey });
      });
    } else if (!row.inert && row.path) {
      node.addEventListener("click", function (e) {
        e.stopPropagation();
        if (row.isDirectory) {
          hideOpenMenu();
          post({ action: "click", path: row.path, isDirectory: true });
          return;
        }
        // Double-click or alt/option: open with last/default target immediately.
        if (e.detail >= 2 || e.altKey || e.metaKey) {
          hideOpenMenu();
          current.selectedPath = row.path;
          post({ action: "openWith", path: row.path, target: "card" });
          return;
        }
        if (isPreviewable(row.path, false)) {
          // Local selection only — never post select-before-push (native used to
          // re-render and destroy the open plate).
          current.selectedPath = row.path;
          var rows = document.querySelectorAll("#tree .row.selected");
          for (var i = 0; i < rows.length; i++) rows[i].classList.remove("selected");
          node.classList.add("selected");
          post({ action: "select", path: row.path });
          showOpenMenu(row.path, node);
          return;
        }
        hideOpenMenu();
        post({ action: "click", path: row.path, isDirectory: false });
      });
      node.addEventListener("contextmenu", function (ev) {
        ev.preventDefault();
        hideOpenMenu();
        post({
          action: "contextMenu",
          path: row.path,
          isDirectory: !!row.isDirectory,
          x: ev.clientX,
          y: ev.clientY,
        });
      });
    }

    return node;
  }

  function render() {
    document.documentElement.setAttribute("data-theme", current.theme);
    var root = document.getElementById("tree");
    if (!root) return;
    while (root.firstChild) root.removeChild(root.firstChild);

    var parts = partitionItems(current.items || []);
    var sec = current.sections || {
      openEditorsExpanded: true,
      changesExpanded: true,
      projectExpanded: true,
    };
    var selected = current.selectedPath || "";

    root.appendChild(
      makeRow(sectionHeader("Open editors", "openEditors", sec.openEditorsExpanded), false)
    );
    if (sec.openEditorsExpanded) {
      var editors = current.openEditors || [];
      if (editors.length === 0) {
        root.appendChild(makeRow({ name: "No open files", path: "", depth: 1, inert: true }, false));
      } else {
        for (var e = 0; e < editors.length; e++) {
          var er = editors[e];
          if (er.depth == null) er = Object.assign({}, er, { depth: 1 });
          root.appendChild(makeRow(er, !!(er.path && er.path === selected)));
        }
      }
    }

    if (parts.changeRows.length > 0) {
      root.appendChild(
        makeRow(sectionHeader(parts.changesTitle, "changes", sec.changesExpanded), false)
      );
      if (sec.changesExpanded) {
        for (var c = 0; c < parts.changeRows.length; c++) {
          var cr = parts.changeRows[c];
          root.appendChild(makeRow(cr, !!(cr.path && cr.path === selected)));
        }
      }
    }

    var projectTitle = "Project";
    for (var p = 0; p < parts.projectRows.length; p++) {
      var pr = parts.projectRows[p];
      if (pr.root && pr.name) {
        var bits = pr.name.split("/");
        projectTitle = bits[bits.length - 1] || pr.name;
        break;
      }
    }

    if (parts.projectRows.length > 0 || (current.items || []).length > 0) {
      root.appendChild(
        makeRow(sectionHeader(projectTitle, "project", sec.projectExpanded), false)
      );
      if (sec.projectExpanded) {
        for (var q = 0; q < parts.projectRows.length; q++) {
          var qr = parts.projectRows[q];
          root.appendChild(makeRow(qr, !!(qr.path && qr.path === selected)));
        }
      }
    }

    if (
      (!current.items || current.items.length === 0) &&
      (!current.openEditors || current.openEditors.length === 0) &&
      current.emptyDetail
    ) {
      var empty = el("div", "empty");
      empty.textContent = current.emptyDetail;
      root.appendChild(empty);
    }
  }

  function setState(state) {
    var keepMenuPath = openMenuPath;
    current = {
      theme: state && state.theme === "light" ? "light" : "dark",
      selectedPath: (state && state.selectedPath) || keepMenuPath || "",
      openEditors: (state && state.openEditors) || [],
      sections: {
        openEditorsExpanded:
          !state || !state.sections || state.sections.openEditorsExpanded !== false,
        changesExpanded:
          !state || !state.sections || state.sections.changesExpanded !== false,
        projectExpanded:
          !state || !state.sections || state.sections.projectExpanded !== false,
      },
      items: (state && state.items) || [],
      emptyDetail: (state && state.emptyDetail) || "",
    };
    // Only force-close the open plate when the tree root/items change, not on
    // every open-editors tick — handled by caller clearing openMenuPath when needed.
    if (!keepMenuPath) {
      hideOpenMenu();
    }
    render();
    if (keepMenuPath) {
      // Re-anchor menu after re-render if path still selected.
      var selected = document.querySelector("#tree .row.selected");
      if (selected) {
        openMenuPath = keepMenuPath;
        showOpenMenu(keepMenuPath, selected);
      } else {
        hideOpenMenu();
      }
    }
  }

  function ensureOpenMenu() {
    if (document.getElementById("openMenu")) return;
    var menu = el("div", "");
    menu.id = "openMenu";
    menu.innerHTML =
      '<div class="om-header">Open with</div>' +
      '<div class="om-path"></div>' +
      '<div class="om-row" data-target="card">Preview card</div>' +
      '<div class="om-row" data-target="tab">TUI preview</div>';
    document.body.appendChild(menu);
    menu.addEventListener("mousedown", function (ev) {
      ev.stopPropagation();
    });
    menu.addEventListener("click", function (ev) {
      ev.stopPropagation();
      var row = ev.target.closest(".om-row");
      if (!row || !openMenuPath) return;
      var target = row.getAttribute("data-target");
      var path = openMenuPath;
      hideOpenMenu();
      post({ action: "openWith", path: path, target: target });
    });
  }

  // Dismiss open plate on outside mousedown (after row click completes).
  document.addEventListener(
    "mousedown",
    function (ev) {
      var menu = document.getElementById("openMenu");
      if (!menu || !menu.classList.contains("visible")) return;
      if (menu.contains(ev.target)) return;
      // Delay so the same gesture's row click can open the plate first.
      if (ev.target.closest && ev.target.closest(".row")) return;
      hideOpenMenu();
    },
    true
  );

  ensureOpenMenu();
  window.FilesRail = { setState: setState };
  post({ action: "ready" });
})();
