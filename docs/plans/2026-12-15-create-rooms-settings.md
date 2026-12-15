# Plan: 2041 — Create, Rooms and a Settings page

**Date:** 2026-12-15
**Status:** Built and merged, 2026-12-15: Phases 1–4 (§7.1–§7.5), in PRs #24–#30. Each phase's own "not yet proven" items are listed where it is described.
**Sketch:** XI Lab Canvas, canvas "2041 · Create, Rooms, Settings" (fork: how the sidebar holds Rooms; plus Create and Settings).
**Evidence base:** this worktree at `b0ef245` (main), Chief's main checkout `~/Developer/Aurelian_v2` (branch `feat/operator-engine-recovery-authority`, uncommitted changes), the vault architecture note (`~/.twin-sparrow/agent/memory/Aurelian/2041 Architecture & Framework/`), Conductor's public changelog (v0.96–v0.105, fetched 2026-12-15) and the Conductor MCP tool schemas and environment visible to this session. Nothing here was built, run or tested.

---

## 0. What exists today (facts)

| Area | What the source says | Where |
|---|---|---|
| Create | Only an **uncommitted placeholder** in Chief's main checkout: the `engine` facet renamed to `create`, rendering the eyebrow "Create" and "Nothing here yet." `main` still has the Engine facet. | `~/Developer/Aurelian_v2/sources/Browser/Sidebar/sidebar.ts:1245` (working tree); `sources/Browser/Sidebar/sidebar.html:48` (main) |
| That branch | `feat/operator-engine-recovery-authority` is 9 commits ahead of and 61 behind `main`. It carries the Artifacts shelf (`ArtifactStore`, managed immutable payloads, import, previews). None of it is on `main`. | `git rev-list` |
| Sidebar | WKWebView page inside `iTermWorkspaceRailView`. State in via `AurelianSidebar.setState`, actions out via `messageHandlers.sidebar.postMessage({action,…})`. | `sidebar.ts:1-8`, `iTermWorkspaceRailView.m:1166,1243` |
| Drag | Pointer-driven reorder inside the page (deliberately not HTML5 drag, so a row can't drop onto the terminal) for unpinned Projects and Recents; drop posts `reorderSidebar {section, ids}`. | `sidebar.ts:779-990` |
| Projects | Registered folders, persisted in NSUserDefaults, ordered, colour, pinned, collapsed; kinds local / github / quickstart. | `sources/Aurelian/iTermAurelianProjectsModel.h` |
| Settings | The gear opens one `NSMenu` of ~40 items: theme pair, sidebar theme (7), transparency slider, app zoom slider, terminal main view (9), terminal font, cursor (3), scroll-speed slider, hairlines. iTerm2's own Settings window still exists behind it. | `iTermWorkspaceRailView.m:2767-2824`; `iTermApplicationDelegate.m:2731` |
| Library | Twin-Sparrow arcs (session files): search, resume (`tws --session '<path>'`), rename, note, remove. | commit `8f72a4c`, `sources/Browser/Library/` |
| Agents | `twin-sparrow [options] [@files...] [messages...]` takes attached files and an opening message on the command line. `claude` and `codex` are installed. | `tws --help` |
| Isolation | 2041 creates no git worktrees today; it only reads repo status. | `grep worktree sources/` |

## 1. How Conductor works (what to take, what to leave)

| Concept | Conductor | Evidence |
|---|---|---|
| Workspace | A **git worktree plus a new branch** in a repository, created from a prompt with a first chat; a per-repo setup script runs on creation and an archive script before archiving. Creation returns at once (`initializing`), then becomes ready or `failed` with a reason. | `CreateWorkspace`, `GetRepositorySettings` schemas |
| Chat | Sessions inside a workspace, each its own agent and context; settle states `idle`, `waiting_for_user`, `error`. | `CreateSession`, `WaitForSessions` |
| Sections | User-owned sidebar groups; "Create in section"; ⌘-click several workspaces and drag them into a section; sections page 10 at a time. | `CreateSection`, `MoveWorkspacesToSection`; changelog 0.104.2, 0.102 |
| Status | backlog / in-progress / in-review / done / canceled, derived from the PR unless set. | `SetWorkspaceStatus` |
| Return channel | Each workspace's gitignored `.context/`: plans, screenshots, reports, attachments; copyable between workspaces; kept when archived. | `ListWorkspaceArtifacts`, `CopyArtifacts`; changelog 0.102 |
| Composer | A full-screen prompt editor with a + menu (issues, plan mode, attachments, target branch). Pasted or dropped attachments, folders too, appear at once and you can send while they are prepared. Drafts live in an app-side folder (`draft-attachments`); sent images land in the workspace as `.context/attachments/assets/<uuid>/image.png` (observed in this workspace). | changelog 0.102, 0.104.2; session environment |
| Agent control | The app serves its tools to every agent session over MCP, authenticated by a **per-session token in the environment** next to the workspace id, path, root, default branch and port. Every create takes a client-made UUID, so a retry returns the first result instead of a duplicate. Agents ask before adding folders or projects. | session environment; tool schemas; changelog 0.101 |
| Settings | Replaces the window: Back, search, grouped navigation (Personal, Agents & environment, Projects, More); each row is a title, a one-line description and a right-aligned control; each project has a General page. | Chief's screenshot; changelog 0.98, 0.102 |

**Take:** a worktree per bounded task, `.context/` as the place work comes back to, client-made ids for safe retries, a per-session credential for agent control, and the settings row grammar.
**Leave:** the five-state PR workflow, cloud organisations, routines, model marketplace and user-named sections (see Cuts).

## 2. The decision

**Inherited representation.** Conductor's "workspace" is one word for three things: a copy of the files, a git branch and a set of chats. 2041 already uses "Workspace" three times (the facet, `iTermWorkspace` per-window tab groups, the Workspace Rail), and its Create is a facet, a list waiting for items.

**Lived transformation.** Chief writes one brief, drops in the screenshots and files it refers to, and chooses whether the answer should come from *here* or from *a separate room*. A cold reviewer or auditor then works on its own copy with no memory of the argument, and its finding comes back to a place Chief can see, without touching the working checkout.

**Real object of design.** The *brief* (words, references, where it runs) and the *room* it creates: an isolated copy of a project, a fresh agent, and the folder where its answer lands.

**Representation.**
- **Create is a verb, not a list.** One action (⇧⌘N; ⌘N stays New Window) opens a brief in the terminal well; submitting it becomes a session. The Create facet goes.
- **Rooms is a third shelf** beside Projects and Recents: what lives here (Projects), what is happening away from here (Rooms), what just happened (Recents). Rooms reorder by the same drag as Projects.
- **Settings is a place, not a menu.** It takes over the sheet the way the Library does: an index in the rail, a page in the well, Back to return.

**Name.** **Rooms** *(decided, Chief 2026-12-15)*: a room is separate, its door shuts, and a cold room is exactly what a cold review needs. Runner-up: *Studies*. Rejected: *Workspaces* (taken three times), *Bench* (2041's research already uses "Experiment Bench" for evaluation validity, a narrower promise).

**Product soul.** *One brief in; every answer comes back to a place you can see, apart from the work it judges.*
It rejects: an agent creating rooms silently; a room that writes into the main checkout; a dashboard of statuses no one asked for; settings scattered over menus.

**Cuts.**
- The Create facet and its empty list (Create becomes the ⇧⌘N action and the brief).
- The ~40-item gear menu (every item moves to Settings; parity table in §5).
- User-named sections, multi-select and the five-state PR workflow. One Rooms shelf and three room states (working, waiting on you, finished) are enough until they aren't.
- Plugins as a top-rail destination *(decided, Chief 2026-12-15)*: it moves to Settings › Plugins & MCP.
- The Engine facet on `main`: it is web-only and dead (native never sends `engines` or handles `engineClick`, so it can only say "No engines connected"). Removed with nothing lost.

**Integrations.** The brief, its attachments and the session it starts are one operation. A room's `.context/` *is* its result: the room row shows when a finding has arrived and opens it.

**Infrastructure consequences.**
- *Context:* attachments are files in the room's `.context/attachments/`, passed by path, never pasted bytes through a terminal.
- *Delegation:* a room is a bounded delegation: own copy, own agent, own output folder, explicit finish.
- *Memory:* none added. Rooms persist as a registry of facts (path, branch, base), not as memory.
- *Reviewable planning:* the cold-review template asks for its verdict as a file (`.context/review.md`), so it can be read, kept and compared.

**Evidence status.**
- Fact: Create is an uncommitted placeholder; `twin-sparrow` takes `@files`; Conductor's workspace is a worktree plus branch (tool schema).
- Inference: Conductor copies drafts from its draft folder into `.context/attachments/` on send (path observed, mechanism not read).
- Hypothesis: path-referenced attachments are read reliably by tws, claude and codex as TUIs; APFS clones are fast enough for non-git research folders. Both are tested in Phase 1 and 2 spikes.

**Tradeoff.** Rooms cost disk (a worktree is a full checkout; `node_modules`/build output are not shared) and add lifecycle work: rooms must be finished and archived, or they pile up. A third shelf also lengthens the sidebar. Moving settings out of a menu adds one step for quick changes; the rail keeps a short quick menu (theme, zoom) on right-click of the gear to soften that.

**Acceptance test.**
1. Chief pastes two screenshots and drops one PDF into Create, picks *Room · Cold review* on `Aurelian_v2`, presses ⌘↵. Within 5 s a row appears under Rooms and a terminal opens in a new worktree with the agent reading those three files.
2. `git status` in `~/Developer/Aurelian_v2` is unchanged before and after.
3. When the agent writes `.context/review.md`, the room row says so; one click opens it.
4. Every setting from the old menu is reachable in two clicks and found by Settings search; nothing from the menu is lost.

**Next move.** Chief picks the name and the sidebar way on the Canvas fork; then build Phase 1 (Create, in place) on a fresh branch off `main`.

---

## 3. Feature 1 — Create

### What Chief sees
⇧⌘N (Shell › New Brief…), or the Create row at the top of the rail, replaces the terminal well with a brief: the project's mark and name as the title, one large text field ("What do you want to work on in Aurelian_v2?"), and one control line underneath:

`[agent · model ▾]  [+]  ……  [Here ▾ | Room ▾]  [🎙]  [Create ↵]`

- **Paste** (⌘V) an image or file, **drop** files or folders anywhere on the brief, or **+ › Attach…**. Each becomes a chip or thumbnail at once and can be removed.
- **Where:** *Here* (a session in the project folder) or *Room* (a new isolated copy). Under Room: *Cold review*, *Audit*, *Research*, *Blank*, each a brief template Chief owns.
- ⌘↵ creates; Esc returns to the terminal and keeps the draft.

### Architecture

```
sidebar / ⇧⌘N ──► native CreateController ──► Create page (WKWebView, create.html/ts)
                      │  owns: draft id, attachment bytes, launch
                      ▼
   ~/Library/Application Support/2041/Drafts/<draftId>/   (copies, never moves)
                      │  on submit
                      ▼
   target root (project or room) / .context/attachments/<uuid>/<name>
                      │
                      ▼
   launch adapter: tws @a @b "brief"  |  claude "brief + paths"  |  codex …
                      │
                      ▼
   new PTYSession in the target folder, registered with the project or room
```

**Native owns bytes; the web page owns presentation.** Paste and drop are taken natively (the page's container view reads file URLs and images from `NSPasteboard`), copied into the draft folder, and only metadata goes to the page: `{id, name, kind, size, thumbURL}`. Thumbnails come through a `WKURLSchemeHandler` (`aurelian-draft://<draftId>/<id>`) that serves only that draft's folder. Large files never cross the JS bridge as base64.

**Folders are mentions, not copies**: a dropped folder is passed as its path. Copying a large tree would be slow and silently stale.

**Bridge (web → native):** `createReady`, `createSetText {text}`, `createRemoveAttachment {id}`, `createPickFiles`, `createSetTarget {projectId, where: "here"|"room", template}`, `createSetAgent {agent, model}`, `createSubmit {draftId, requestId}`, `createCancel`.
**Bridge (native → web):** `AurelianCreate.setState({draftId, project, attachments[], target, agents[], templates[], pending, error})`.

**Submit is idempotent.** `requestId` is a UUID made when the page opens; a second submit with the same id returns the first result (the Conductor pattern). A failure keeps the draft and says what failed.

**Launch adapters** (one small table, no plugin system):

| Agent | Command | Attachments |
|---|---|---|
| Twin-Sparrow | `tws @<path>… "<brief>"` | native `@files` |
| Claude Code | `claude "<brief>\n\nAttached: <paths>"` | by path |
| Codex | `codex "<brief>\n\nAttached: <paths>"` | by path |

Arguments are passed as argv to the session's command, never assembled into a shell string (no quoting injection from file names).

### Limits and trust boundary
- Per file 50 MB, per draft 200 MB, 20 items (settings, defaults shown). Over the limit: refused with the reason, nothing copied.
- File names are reduced to a safe leaf (no `/`, no `..`, no control characters); collisions get the uuid folder, never an overwrite.
- The scheme handler resolves paths with no-follow checks inside the draft folder only.
- Drafts are removed 7 days after their session starts, or at once on Discard.

### Files
New: `sources/Create/iTermCreateController.swift`, `iTermCreateDraftStore.swift`, `iTermCreateLaunchAdapter.swift`, `sources/Browser/Create/create.html|css|ts|js` (via `iTermBrowserTemplateLoader`, no inline web code).
Changed: `iTermRootTerminalView.m` (host the page in the well, like the Library), `sidebar.ts/html` (Create row; remove the facet), `PseudoTerminal.m` (⇧⌘N routing).

---

## 4. Feature 2 — Rooms

### The record
```
Room { id (uuid), projectId, title, template, kind: "worktree" | "clone" | "here",
       path, branch?, baseRef?, createdAt, state: "working" | "waiting" | "finished",
       sessionGUIDs[], order, archivedAt? }
```
Stored in `~/Library/Application Support/2041/Rooms/rooms.json` (versioned, written atomically), not in NSUserDefaults: it is structured, can grow, and must survive a defaults reset.

### Where the copy comes from
| Project | Kind | How | Note |
|---|---|---|---|
| git repository | worktree | `git worktree add -b room/<slug> <path> <base>` (base = the project's current branch by default) | Own branch, diffable, mergeable, cheap. |
| plain folder (research) | clone | APFS `clonefile` copy-on-write of the folder | Near-instant on APFS, no extra space until changed. Over a size limit: refused, offer *here*. |
| either | here | no copy; only a fresh agent in the project folder | For read-only cold reads when isolation of files isn't needed. |

Rooms live in `~/2041/Rooms/<project>/<room-slug>/` *(decided, Chief 2026-12-15)*: visible, short paths, like `~/conductor/workspaces/`. `.context/` is ignored per worktree through the repository's shared `info/exclude` (local only, never `.gitignore`), after Chief confirms once per repository.

### Lifecycle
1. **Create** (from the brief): register as `working`, create the copy, open a terminal in it, start the agent. The row appears before the copy finishes; failure turns the row to an error with the reason and a Retry that reuses the same id.
2. **Waiting:** the existing "needs you" attention state of the room's session marks the row.
3. **Finished:** when the template's result file (`.context/review.md`, `audit.md`, `notes.md`) appears, or when Chief marks it. The row shows *finding ready*.
4. **Archive:** refuses while a session is live. For a worktree, removes it only when clean, otherwise asks; never deletes the branch. `.context/` is moved to `Application Support/2041/Rooms/archive/<id>/` first, so findings outlive the copy. Undo for 6 s, as the Library does.

### Sidebar
- A **Rooms** eyebrow between Projects and Recents, with a + that opens the brief with *Room* preselected.
- Row: state mark, title, and a second line `project · room/branch`; the right edge shows *finding* when a result exists.
- **Drag:** add `"rooms"` to `ReorderSection` and reuse `armReorder`; drop posts `reorderSidebar {section:"rooms", ids}`. Native persists `order`.
- Row menu: Open terminal here, Open finding, Reveal in Finder, Copy path, Finish, Archive.

### Agent control (built in Phase 4, §7.5)
Conductor's lesson is that agents should create rooms through the app, not with raw `git worktree`.
- **Step 1, CLI:** `2041 room new|list|finish --json`, talking to the running app over a Unix socket in `~/Library/Application Support/2041/`, owner-only permissions.
- **Step 2, MCP:** a stdio adapter exposing `create_room`, `list_rooms`, `read_room_context`, `finish_room`. The app injects a per-session token into each session's environment (as Conductor does); the token is scoped to that session's project. Creating a room in *another* project, archiving and deleting stay with Chief. Every create takes a client UUID.

### Files
New: `sources/Aurelian/iTermAurelianRoomsModel.{h,m}` (registry), `iTermAurelianRoomFactory.swift` (worktree/clone/here, off the main thread), templates under `sources/Aurelian/RoomTemplates/`.
Changed: `sidebar.ts` (`RoomRow`, `rooms?: RoomRow[]` in `SidebarState`, render + reorder), `iTermWorkspaceRailView.m` (`pushSidebarState`, room actions), Create (target = room).

---

## 5. Feature 3 — Settings

### What Chief sees
Gear (or ⌘,) turns the sheet into Settings: the rail becomes the index (Back, search ⌘F, grouped pages), the well becomes the page. Each row: title, one line of description, the control on the right. Back or Esc returns to where you were.

### Pages and parity
| Group | Page | Holds (from the old menu ✓, new ✱) |
|---|---|---|
| You | General | ⇧⌘N behaviour ✱, default agent and model ✱, completion notification ✱ |
| | Appearance | Theme pair ✓, sidebar theme ✓, transparency ✓, app zoom ✓, hairlines ✓ |
| | Terminal | Main view ✓, font ✓, cursor ✓, scroll speed ✓ |
| | Keyboard | 2041 shortcuts (read-only list first) ✱ |
| Work | Create | Attachment limits ✱, brief templates ✱ |
| | Rooms | Location ✱, default kind ✱, archive behaviour ✱ |
| | Agents | Paths and default flags for tws / claude / codex ✱ |
| | Plugins & MCP | Today's Plugins destination and MCP connections, moved here (decided) ✓ |
| Projects | one page each | Name, colour, path, base branch, room setup script ✱ |
| More | Advanced | *Open iTerm2 Settings…* (the inherited window stays reachable) |

### Visual language (sketch v2, 2026-12-15, after Chief's Factory IDE reference)
Taken from the reference as qualities, not identity (no Factory colour, mark or layout copied):
- **Type at speaking volume:** page titles 40 px regular, −0.02 em; one-line descriptions under every title and row; nav 13.5 px.
- **Mono is for data only:** counts, branches, paths, sizes, shortcuts. Never for labels.
- **Square controls the height of a line:** 4–5 px radius, 1 px hairline borders; the one primary action is filled ink.
- **Rows divided by hairlines:** this is 2041's existing *Hairlines on*; with them off, the same spacing holds and nothing moves.
- **Selection by subtraction:** the chosen item is in ink, the rest in grey. The pigment (waiting orange) marks only *needs you*, as a dot.
- **Theme row as three whole-window looks** *(decided, Chief 2026-12-15)*: Light, Graphite, Carbon. Light is today's Material Light sidebar plus the White well, so it adds no new palette; *Sidebar theme* stays as an override.
- **Typeface** *(decided, Chief 2026-12-15)*: bundle **Geist and Geist Mono** for all 2041 chrome (sidebar, brief, Settings, Library). The terminal keeps its own font setting. Web surfaces load the bundled files with `@font-face` in `sources/Browser/Shared/tokens.css`; native AppKit chrome registers them once at launch (`CTFontManagerRegisterFontsForURL`). Licence read 2026-12-15 from `vercel/geist-font` `LICENSE.txt`: SIL Open Font License 1.1, © 2023 Vercel with basement.studio; bundling with software is allowed if each copy carries the copyright notice and licence (ship `LICENSE.txt` in the app's Acknowledgements), and the fonts may not be sold on their own. The sketch still shows Switzer and Paper Mono because the canvas has no Geist.
- **Group labels in sentence case** *(decided, Chief 2026-12-15)*: "Projects", "Rooms", "Recents", "You", "Work", "More" — 12 px, medium, secondary ink, no tracking, no capitals, no mono. In the app this is `.eyebrow` at `sources/Browser/Sidebar/sidebar.css:364-375` (today: `--sb-mono`, 9 px, `letter-spacing: 0.16em`, `text-transform: uppercase`), plus the matching rule in the Settings and Library pages. Mono stays for data only.
- **Appearance icon** *(decided)*: a palette, drawn in the rail's own 0.8-stroke style (sketched on the canvas), replacing the half-filled circle.

### Architecture
- **One descriptor table, one owner per value.** `iTermWorkspaceSettingsRegistry` lists each setting once: `{key, page, title, detail, control, options|range, get, set}`. Its getters and setters are the existing ones (`iTermWorkspaceSetScrollLines`, theme setters, …), so the page adds no second store.
- The page (`settings.html/ts`, WKWebView, shared `tokens.css`) is a renderer of that table. Out: `settingsSet {key, value}`; native validates the key against the table and the value against its type and range, then sets and pushes the new state. Search runs over titles and details on the page.
- The quick menu shrinks to Theme and App zoom on right-click of the gear.

### Files
New: `sources/Settings/Aurelian/iTermWorkspaceSettingsRegistry.{h,m}`, `iTermWorkspaceSettingsController.swift`, `sources/Browser/WorkspaceSettings/workspace-settings.html|css|ts|js`. (`sources/Browser/Settings/` already exists and belongs to the inherited browser's own settings page, `iTermBrowserSettingsHandler.swift` + `settings-page.html`; keep the two apart.)
Changed: `iTermWorkspaceRailView.m` (gear → Settings; menu reduced), `iTermRootTerminalView.m` (host), main menu ⌘, (2041 Settings; iTerm2's moves under Advanced).

---

## 6. The sidebar, reorganised

```
[sidebar]                         [files] [library]
  + Create                ⇧⌘N     ← the one verb
  ◫ Workspace   ◯ Operator        ← facets: what the index shows
──────────────────────────────
Projects                    ⇅
  >_ rhine-waves              4
  >_ 2041                     3
Rooms                       +
  ◐ Cold review · schematic       Aurelian_v2 · room/cold-review   finding
  ● Audit · sidebar bridge        2041 · room/audit-bridge
Recents
  …
──────────────────────────────
⚙ Settings                🎙
```

The fork on the Canvas asks one question, *where do rooms live in the rail?*, two ways:
- **A, a shelf of their own** (above): Rooms between Projects and Recents, each row naming its project.
- **B, under their project:** a room sits indented under the project it copies, marked by a door glyph; the Rooms eyebrow becomes a filter.

A keeps "away from here" visible at a glance and suits cold reviews that span projects. B keeps related work together, but rooms disappear when a project is collapsed.

---

## 7. Phases

| Phase | Scope | Depends on | Proof |
|---|---|---|---|
| 0 | **Decided: drop the placeholder.** It is not reverted in place: in `~/Developer/Aurelian_v2` its Engine→Create hunks (30 of 59 uncommitted hunks in the four sidebar files) are interleaved with other unfinished work, so a file-level revert would lose that work. Phase 1 removes the dead Engine facet from `main` itself; when that checkout's branch is committed, leave its Create/Engine hunks out (`git add -p`) or resolve them in Phase 1's favour. The unmerged Artifacts branch is not a dependency of any phase here. | — | recorded |
| 1 | **Built 2026-12-15 (see §7.1).** Create, *Here* only: brief page, draft store, paste/drop/attach, launch adapters, ⇧⌘N. Spike first: tws/claude/codex each read two images and a PDF by path. | 0 | spike log; native tests for the draft store (limits, names, collisions, cleanup); page test for the bridge; manual: acceptance steps 1–2 with *Here* |
| 2 | **Built 2026-12-15 (see §7.2).** Rooms: registry, worktree/clone/here factory, sidebar shelf + drag, lifecycle, cold-review template, Create → Room. Spike first: APFS clone time and size on a large research folder. | 1 | factory tests in a temp repo (clean/dirty archive, branch kept, `.context` kept); reorder test (extend `tests/aurelian_sidebar_*`); acceptance 1–3 |
| 3 | **Built 2026-12-15 (see §7.3).** Settings page and registry; quick menu reduced. Independent of 1–2: can run in a parallel workspace. | 0 | parity test: every old menu key present in the registry; settings set/validate tests; acceptance 4 |
| 4 | **Built 2026-12-15 (see §7.5).** Agent control: CLI, then MCP adapter with per-session tokens. | 2 | token scope tests (other project refused); idempotent create; no destructive verbs exposed |

Each phase is its own branch off `main` and its own PR. Build: `make` per `Makefile`; tests via `tools/run_tests.expect ModernTests` and the existing `tests/aurelian_*` scripts.

### 7.1 Phase 1 as built (2026-12-15)

Built in this worktree, uncommitted. What changed from the plan, and why:

- **⇧⌘N, not ⌘N.** ⌘N is New Window (`newWindow:` in `MainMenu.xib`); taking it would silently break a core shortcut. ⇧⌘N was free. *Chief can choose to move it.*
- **Here-mode attachments live in 2041's own folder**, `~/Library/Application Support/<app>/Briefs/<id>/attachments/<id>/<name>`, not in the project's `.context/`: writing into a project without consent would dirty its git status. Rooms (Phase 2) will put them in the room's `.context/`.
- **No Here/Room switch and no dictation yet.** Phase 1 only runs here, so the brief shows no control that does nothing; the Room choice arrives with Rooms. The consequence line says what Create will do.
- **Agent picker, not agent + model.** Each agent starts on its own default model; a model picker needs each CLI's model list and is deferred.
- **Geist is the web chrome's face** (sidebar, Library, brief) through `tokens.css`. Native AppKit chrome (header, menus) still uses the system face; registering Geist natively is deferred to the Settings phase, where those surfaces are redone.
- **The prompt never enters the command line.** It is written to the brief's `prompt.md` and read back with `"$(cat '…')"`; paths are quoted one by one. Tested through a real nested zsh with a hostile brief.
- **Fixed after the pre-merge audit (2026-12-15).** A tab's command line is not read by a shell: iTerm2 unescapes it as an interpolated string, then splits it treating a backslash inside single quotes as an escape. The launcher's nested POSIX quoting fell out of step with that, so an attachment named `x\'$(cmd)\'.png` ran `cmd` (reproduced with iTerm2's own parsing), and an apostrophe in a file or folder name broke the launch. The launcher now passes a constant command line; the folder, the command and the shell travel in the environment, and the shell reads each once. A brief that begins with `-` gets a leading line break, so an agent never reads it as an option.
- **Also done:** the dead Engine facet removed (web and native agree on Workspace / Operator; a saved `create` or `engine` falls back to Workspace); section labels in sentence case; the icon strip's Create opens the brief and its Appearance is a palette; Shell › New Brief… has a menu icon.

**Proof:**
- Spike: Twin-Sparrow (`@file`), Claude Code (paths in the prompt) and Codex (`-i` plus paths) each read two PNGs and a PDF with spaces in their names and returned the exact tokens.
- `tests/aurelian_create_native.swift`: 62 checks (limits, names, symlinks, FIFOs, sealing, pruning, and each agent's argv through a real shell, direct and nested, with nothing in the brief executed).
- `tests/aurelian_create_test.mjs`: 22 (page model, the page booted in a fake DOM, and contracts across the rail, strip, menu, project and fonts); all 202 Node tests pass.
- `make Development`: BUILD SUCCEEDED, 88.5 MB binary (not a stub); no new warnings in the touched files.
- The dev build launched in its own suite and ran cleanly.

**Not yet proven:** the brief opened, attached to and submitted in the running app. UI scripting is blocked here (no Accessibility for `osascript`), so that pass is Chief's: `make run`, then ⇧⌘N.

**Environment, outside this change:** the four committed Swift frameworks were rebuilt for Swift 6.4.2, so they show as modified. The build guard `last-xcode-version` (Xcode 26.6) was stamped for each verification build and restored after it. A real `make paranoid-deps` needs the five submodules initialised and a Rust toolchain on PATH; neither is present here or in the main checkout.

### 7.2 Phase 2 as built (2026-12-15)

Built on `Lesz-Xi/2041-rooms`, uncommitted. What changed from §4, and why:

- **Two kinds, not three.** A room is a **worktree** (git folder) or a **clone** (plain folder). The plan's *here* kind is the brief's existing *Here*, which makes no room; a third room kind would have been the same thing under two names.
- **A worktree starts from the last commit**, on its own branch `room/<slug>`. Uncommitted changes stay out and the checkout is never touched; the brief says so before Create is pressed. A brief written for a subfolder opens the room at the same subfolder.
- **A clone** is an APFS `clonefile` copy, on the home volume only and at most 100,000 entries; anything else is refused with the reason, and *Here* stays available.
- **`.context/` ignores itself** (`.context/.gitignore` holding `*`). The plan's shared `info/exclude` needed a write into the repository and a confirmation per repository; this needs neither and never shows in `git status`.
- **No row before the copy exists, and no Retry.** The room is registered only once it is made; if making it fails, the brief stays open with the reason and anything half-made is taken back. A row that can be in error was more surface for no gain at this size.
- **Archive keeps everything that matters, instead of a 6-second Undo.** It refuses while a tab is open in the room; moves `.context/` to `<app support>/Rooms/Archive/<id>/` first; asks before removing a worktree with changes ("Archive Anyway"); puts a clone in the Trash; never deletes the branch. Findings, branch and Trash are the undo.
- **Templates are files Chief can edit:** Markdown in `<app support>/RoomTemplates/` (Cold review → `review.md`, Audit → `audit.md`, Research → `notes.md`, Blank), seeded once, with an optional first line `<!-- result: name.md -->`. The brief's Room menu has *Edit Templates…*.
- **Finished** means the template's result file exists and was written after the room was made (a copied-in old file does not count), or Chief marked it. A row's mark, in order: *needs you* (a tab in it is waiting, with the agent's line), *working* (a tab is open), *finished*, idle.
- **A room's tabs are the room's.** A tab working inside a room is filed under the room's row, in every window, and left out of Projects and Recents, so the Operator facet does not list room agents either. Clicking the row goes to its tab (this window first), or opens a terminal there.
- **Native owns the trust boundary.** The page asks; native checks every message (a known section, a known room id, a bounded list of distinct ids). git runs by argv with a fixed environment and a timeout, never through a shell; the brief is written to the room's `.context/prompt.md`, never into argv.

**Proof:**
- `tests/aurelian_rooms_native.swift`: 61 checks in temporary repositories and folders (templates seeded and edited; worktree from the last commit with the checkout untouched; subfolder rooms; unique slugs and branches; refusals: an unborn repository, the home folder, the disk, a missing or too-large folder; archive clean, dirty until forced, branch and finding kept; store order, round trip, and an unreadable file set aside; a finding counted only when written in the room). Not covered: `.context` moved back when a worktree removal fails after the move.
- `tests/aurelian_rooms_test.mjs`: 15 (the sidebar's Rooms section booted in a fake DOM: placement, empty state, the +, marks, click and menus, shape checks, drag order; and the native contracts for filing, menu, archive, reorder and the project file). `tests/aurelian_create_test.mjs` gains Room mode (now 28). All 223 Node tests pass; the Create (62) and Library native suites still pass.
- `make Development`: BUILD SUCCEEDED, 88.9 MB binary (not a stub), `iTermRoomsStore` and `iTermRoomActions` in it; no warnings from the new code.
- The dev build launched in its own suite and ran cleanly; its files were removed after.

**Not yet proven:** making, opening, finishing and archiving a room in the running app (UI scripting is blocked here, as in Phase 1); and the plan's spike, clone time and size on a large research folder, was not run. The 100,000-entry limit stands in for it until it is.

**Known gaps, kept for later:** the room row does not show as selected when the active tab is in it; Operator's *You* row is absent while the active tab is in a room.

**Fixed after the pre-merge audit (2026-12-15):**
- git runs with the app's own PATH, then the usual package folders (`/opt/homebrew/bin`, `/usr/local/bin`, …), then the system's. Before, a `git-lfs` post-checkout hook could not find its tool and the room failed, leaving a stray branch.
- A room's folder is reserved first, by an `mkdir` that fails if it is there. Two windows making rooms of one name at once no longer share it, and a failed attempt removes only what it made: its folder, its worktree registration, and its branch if it created it. A copy is made beside the reserved folder and renamed over it.

### 7.3 Phase 3 as built (2026-12-15)

Built on `Lesz-Xi/2041-settings`, stacked on Rooms, uncommitted. What changed from §5, and why:

- **Two surfaces, one place.** As §5 says: the sidebar becomes the index (Back to work, the search, the pages by group) and the page shows right of the rail. The page is a child window, as the Library and the brief are; the code keeps web views out of the terminal's view tree on purpose ("blank terminal" bugs). So the real window buttons and the rail's own chrome stay as they are. Settings, the Library and the brief never show at once. Back to work, Esc, ⌘, again, or choosing a tab closes it, and focus returns where it was.
- **One table, one owner per value.** `iTermWorkspaceSettingsModel` (Swift, Foundation only, tested on its own) says what each control accepts. `iTermWorkspaceSettingsController` builds the rows each time from the values' owners. The rail menu's own functions are reached through `iTermWorkspaceSettingsAccess.h`, forwarders beside them in `iTermWorkspaceRailView.m`, so nothing is stored or validated twice. The page only asks; every value is checked against its row before its owner sets it. The files are in `sources/Aurelian/Settings/` beside Rooms, not `sources/Settings/` (iTerm2's own preferences).
- **Only what works is shown.** Each row is a value its owner reads, an action that does what it says, or a fact. From §5's table, these were built:

  | Page | What it shows |
  |---|---|
  | General | The agent for a brief; an open brief follows it. |
  | Appearance | Theme as three looks; sidebar theme; transparency; App zoom; hairlines. |
  | Terminal | Colours, font, cursor and scroll speed. |
  | Keyboard | 2041's shortcuts, read from the live menu bar. |
  | Create | The brief's limits; drafts, revealed in Finder. |
  | Rooms | Location, what a room starts from, templates, archived findings. |
  | Agents | The command for each agent: Twin-Sparrow, Claude Code, Codex, and Grok from the rail. These are the `NoSyncAurelianAgentCommand.<id>` overrides the rail and the brief already read. |
  | Plugins & MCP | Moved from the sidebar. |
  | Projects | One page each: name, colour, pinned, folder. |
  | Advanced | iTerm2 Settings…; 2041's own files. |

  Not built, because nothing reads them yet: ⇧⌘N behaviour, a completion notification, editable shortcuts, a model picker, a room's default kind and archive behaviour, a project's base branch and setup script.
- **The gear opens Settings; its right-click keeps a short menu** (Theme as Light / Graphite / Carbon, App zoom, Settings…). ⌘, toggles Settings, and with no window open still opens iTerm2's own. The icon strip's Appearance opens Settings › Appearance, and its Plugins opens Settings › Plugins & MCP. The sidebar's Plugins destination is gone.
- **The sidebar theme has no "Match theme" choice.** The sketch shows one. But in 2041 the sidebar theme *is* the appearance, and it is the terminal that matches it (Terminal › Colours › Match Appearance), so the row says that instead.
- **Light is Material Light with the terminal matching it (White).** It is set as Graphite and Carbon are: both keys, one change notification.
- **The well** is drawn as one tonal step from the sheet (deeper on a dark theme, brighter on a light one), the rule the terminal's own well follows, with no new colour values. Rows are apart by hairlines only when Hairlines is on; the spacing holds without them.
- **The MCP inventory keeps its truthful words** (scope, listed / disabled / invalid / not listed, the key's state, configuration errors said), and still claims no live connection. A script plugin runs only if the inventory lists it by that path.
- **The Field Guide** now says ⌘, › Appearance › Theme.
- **Not done:** registering Geist for native chrome (no native chrome was redone in this phase).

**Proof:**
- `tests/aurelian_settings_native.swift`: 51 checks. They cover choices, ranges and steps, NaN and infinity, booleans that are not numbers, one line of text, the length limit, what cannot be set, apply and perform through the table, what the page receives, and how shortcuts are written.
- `tests/aurelian_settings_test.mjs`: 29 tests. They cover the page's model; the page booted in a fake DOM (every control only asks; values update in place without rebuilding a control in hand; refusals said under their row; text sent once, Esc puts it back; search; keys); the sidebar's index; the MCP contracts carried over; and the native wiring.
- All 249 Node tests pass. Tests that pinned the old gear menu now pin the same promises in Settings: Match Appearance first, the Hairlines switch's owner, no tab style. The Create (62), Rooms (61) and Library native suites still pass.
- `make Development`: BUILD SUCCEEDED, 89.2 MB binary (not a stub), with `iTermWorkspaceSettingsController` and `iTermWorkspaceSettingsView` in it. The bundled pages match their sources, and the new code adds no warnings.
- The dev build launched in its own suite and ran cleanly; its files were removed after.

**Not yet proven:** opening Settings and using each page in the running app (UI scripting is blocked here, as in Phases 1 and 2). That pass is Chief's: `make run`, then ⌘,.

### 7.4 Audit follow-ups (2026-12-15, after merging)

The pre-merge audit's minor findings. Each was reproduced or shown in the code first, and each fix has a test that fails without it.

| Finding | What was wrong | Fix |
|---|---|---|
| Archive and ignored files | `git status --porcelain` does not list ignored files, and `git worktree remove` deletes them without `--force`. Reproduced: a room's `.env` and `dist/` went silently. | Archive reads `git status --porcelain=v1 -z --ignored` and, before removing anything, names what would be lost: uncommitted changes, files git ignores, or both. The room's own `.context` is kept and not listed, and neither is `.DS_Store`. Found while testing: the git runner trimmed its output, which cut a leading-space status code. `-z` parsing now reads git's output as written. |
| Archive's paths | Archive trusted `room.path` from `rooms.json`, a file anyone can edit, before removing or trashing it. | Only a folder strictly inside `~/2041/Rooms`, as written and with links resolved, is touched. A path outside, a `..` escape, a link pointing out and the rooms folder itself are all refused. |
| Draft pruning | A draft's age was its folder's date, which moves only when an entry is added to it directly. Nothing told pruning that another window still held a draft. | Drafts held by a store anywhere in the process are never pruned. Any other draft's age is the newest date anywhere inside it. |
| Application Support | `applicationSupportDirectory` returns nil when the folder can't be made. Settings and the brief's folder would have crashed on it. | One owner, `iTermRooms.supportFolder`, falls back to a folder of 2041's own in the temporary folder. Objective-C reaches it through `iTermAurelianFolders`. |
| Window close | `shutdown` detached the Library and the brief, but not Settings. | It detaches every child-window panel; a test derives the list of panels from the source. |

### 7.5 Phase 4 as built (2026-12-15)

The design, Chief's decisions and what was built are in `2026-12-15-phase4-agent-control.md` (§9–§11).

**What was built.**
- Settings › Agents › "Let agents make rooms" is off by default. With it on, a tab 2041 opens in a project gets a token, scoped to that project and kept in memory only.
- The token reaches the tab's environment and is never saved with an arrangement.
- `2041-room` (`Contents/MacOS`) and `2041-room mcp` offer the same four verbs: make a room, list, read a room's `.context` file, finish.
- Limits: 10 rooms per tab, 30 open agent-made rooms per project.
- Nothing archives, deletes, starts an agent or reaches another project. A room an agent made says so in its row and its menu.

**The plan's checks.**

| Check | Covered by |
|---|---|
| Another project refused | Native test |
| Idempotent create | Native test, also across the command line and MCP |
| No destructive verb | The wire's four verbs, the MCP tool list, and a contract test |

**Step 1** is PR #29, including a fix found in the live check: the switch honours `-suite`. **Step 2**, MCP, is PR #30.

**Not yet proven.**
- In the running app, a sidebar tab receiving its token and making a room. The switch and the socket were seen working in the dev copy. A real tab's room is Chief's click: §11 of the design note.
- Codex with `env_vars` in a real session.
- Twin-Sparrow needs a change to pass the two variables to MCP servers. Its agents can use the command line now.

## 8. Chief's decisions

Decided 2026-12-15: **Sidebar way A** (Rooms as their own section, between Projects and Recents); the **Create brief** and the **Settings page** as sketched; **Geist + Geist Mono**; the **three-look Theme row**; **sentence-case group labels**; the **palette icon** for Appearance.

Also decided 2026-12-15: the name **Rooms**; **Plugins moves into Settings**; the uncommitted **Create placeholder is dropped** (handled as in Phase 0, never by reverting another session's files); rooms live in **`~/2041/Rooms/`**.

Phase 4 was decided on 2026-12-15 (design note §9): off by default; no agent started; 10 rooms per tab and 30 open per project; two PRs, the CLI then MCP.

All of it is on `main`:

| Phase | PR |
|---|---|
| Phase 1 | #24 |
| Phase 2 | #25 |
| Phase 3 | #26 |
| A test fix | #27 |
| Audit follow-ups | #28 |
| Phase 4, step 1 | #29 |
| Phase 4, step 2 | #30 |
