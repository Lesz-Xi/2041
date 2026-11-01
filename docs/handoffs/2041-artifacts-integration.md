# 2041 Artifacts — integration and verification

Status at this source checkpoint: the initial Artifacts implementation and compact-header revision were built, installed, and relaunched under prior authorization. The structured-preview and paper-source-set revisions are included here and verified in the native harness; a subsequent full application build requires its own receipt. They have not been installed or relaunched. Running-app/TUI acceptance remains partial. The task-only source checkpoint excludes unrelated staged and native/sidebar work; committing or pushing does not qualify the running application.

## Implemented boundary

The first Sidecar destination is now **Artifacts**, alongside the existing Web and Design destinations. The implementation follows the revised minimal Paper direction: [2041 Design / Artifact UI Design](https://app.paper.design/file/01M638NZDW7N3F98JKKTAFD7JN/p-6-0). This is a native AppKit implementation, not an embedded Paper prototype.

- `sources/Artifacts/ArtifactStore.swift`: workspace-scoped manifest and managed file copies; UUID identities; nested folders; favorite folders; rename/move; batch import; reversible recursive removal.
- `sources/Artifacts/iTermArtifactsView.swift`: asynchronous native collection shelf, search/sort, folder navigation, multi-selection, context menus, read-only previews, Finder reveal, import/drop-in, and worker-prepared drag-out URLs.
- `sources/TerminalView/iTermRootTerminalView.{h,m}`: Artifacts destination, chrome/theme/zoom integration, explicit reference callback.
- `sources/TerminalView/PseudoTerminal.m`: current local project/cwd binding and guarded path insertion into the current agent session.

Favorites affect ordering only. Import neither attaches nor uploads files. Preview never sends a prompt or executes content. The project Files Rail remains a separate working-tree surface.

## Storage and lifecycle

Storage is `~/Library/Application Support/2041/Artifacts/<SHA256(canonical workspace path)>/`. The manifest stores logical folder membership; each imported file has a separate UUID object directory and retains its original filename and extension. Shelf rename/move does not rename the managed payload, so draft references keep their paths.

Imports stream bytes and record SHA-256, detect source size/mtime changes, flush the copy, and make the managed file read-only. File copies are snapshots, not synchronized links. Unsupported formats may be stored without claiming preview support.

Manifest writes are atomic. Transactions reload under a process-wide lock to protect multiple windows in one app process. Cross-process concurrent writers are not qualified by this implementation or its tests.

Storage directories must be current-user-owned and private. Manifest/hierarchy/name validation rejects corrupt or hostile indexes, duplicate identities, cycles, unsafe names, and unexpected filesystem types. Import refuses file symlinks, directories, devices, FIFOs, and non-file URLs. Security-scoped source access is bracketed during copying. Invalid batches roll back newly created objects.

Remove marks a recoverable batch and retains payloads; Undo restores the batch unless it would conflict with another name or a removed parent. Removal does **not** reclaim disk space, securely erase content, or delete an original. The UI remembers the most recent removal for Undo during its current workspace lifetime; no trash browser or purge mechanism is claimed. Retained removed entries still count toward the 10,000-entry manifest limit.

## Preview boundary

- Supported images: bounded ImageIO thumbnails (maximum 1024 pixels), not a full-resolution image editor.
- Markdown and supported text formats: read-only source, capped at 512 KB. Markdown additionally has an explicit Source/Preview icon toggle using bundled Markdown-it/KaTeX. `.tex` has a math-expression reading preview; full LaTeX documents show an unavailable explanation and retain Source. There is no TeX compilation or document-script execution.
- PDF: PDFKit document preview. Offscreen tests establish document loading and page count; they do not qualify every PDF rendering/interaction behavior.
- Other types: explicit unavailable-preview state; local storage/referencing remains possible.

The worker queue prepares file URLs and thumbnails. Drag initiation performs no large file reads/copies. Workspace and preview generation tokens suppress stale asynchronous results. Flow-layout delegate metrics are invalidated on width changes to avoid stale full-width rows during resize. The shelf paints a concrete surface color for readable dark/light appearances.

## Prompt reference contract and deliberate cut

The separate Twin-Sparrow receiver was inspected, not modified. Its available receiver contract does not establish rich attachment admission. Consequently this change implements **Add paths to prompt**, not attachment chips, model ingestion, or a claim that a model read the file.

The action validates the current session/tab as a non-running local Agent, rejects control-character paths, escapes each path, and calls `PTYSession.pasteString:flags:` with no appended newline. It never redirects to another agent tab and never invokes `writeTask:` to execute a command. Host branch-state classification is a guard, not a newly negotiated receiver capability; real receiving-TUI behavior remains a runtime acceptance check.

Ordinary terminal file drops retain their existing semantics, including their existing modifier-dependent behavior. There is no new global terminal-drop override.

**Cut:** no replacement Operations area, automatic context feed, background model admission, script execution, or speculative rich-attachment protocol. **Tradeoff:** managed copies duplicate disk use and paths are less polished than removable rich attachments, but their boundaries are truthful and do not require an unauthorized cross-repository change.

## Retired production functionality

- Context view/coordinator and Operations/Setup/Run/Session script controls and delegate execution/save/prompt handlers.
- Context work-record import/reset/selection UI and old artifact admit/revoke/console projection.
- Workflow-event built-in registration and status-to-Context activity projection.
- Old Context preference API/production source build entries.

`ContextWorkCoordinator.swift`, `iTermContextWorkView.swift`, `ContextWorkspaceScripts.swift`, and `RecordWorkflowEventBuiltInFunction.swift` are excluded from production Sources. Their source files were retained on disk, including pre-existing work; this is not a destructive purge of other contributors' changes. Existing `.aurelian/workspace.toml`, historical records, independent record-model code, and the Files Rail's existing ledger-derived open-editor metadata are preserved. Web and Design remain adjacent destinations, not reimplemented surfaces.

## Verification performed

| Check | Result | What it proves |
| --- | --- | --- |
| ArtifactStore standalone tests | 57 checks, zero failures | Copies, persistence on reopen, isolation, names/collisions, favorites, moves, remove/restore, batch rollback, corruption and filesystem rejection |
| Source-set standalone tests | 61 checks, zero failures | Explicit identities/order, no inferred versions, immutable paths/bytes, manifest 1/2 compatibility, failed/stale saves, removal/Undo, foreign/malformed association rejection, bounded literal parsing and honest unresolved dependencies |
| Offscreen AppKit harness, latest integration | 88 checks, zero failures | Existing shelf/preview/reference behavior; immediate frame-only resize; monochrome physical-pixel selection; selection retained through theme/zoom changes; bundled Light glyphs; icon-only preview controls with tooltips/accessibility names and explicit no-send click callback; native text scrolling; painted scrollbar width/contrast; narrow single-row footer and minimum 32-point preview targets |
| Artifact source-boundary tests | 6 passing | Production retirement, correct session paste API/guards, project selection, asynchronous drag URL path, truthful reference wording |
| Adjacent source suites | 140 passing, including the above 6 and 7 renderer tests | Existing source-boundary expectations across sidebar, browser library, header, restoration, theme, resize, and related areas |
| Browser renderer behavior/asset checks | 7 passing | Pinned asset hashes; real Markdown/math parsing; literal fenced code; rejected HTML/URLs; unsupported full TeX; input/theme/expansion bounds |
| Offscreen WebKit fixture | 10 checks, zero failures | Bundled assets/fonts; actual rendered DOM; non-executed document script; omitted active links/images; CSP enforcement independent of network failure; blocked arbitrary file fetch; theme/zoom; math/full-document distinction |
| Retained record-model XCTest files | 26 passing in an isolated bundle | Remaining tests in the two modified historical record test files; not the entire application-hosted test suite |
| Native build, earlier revision | Development arm64 `iTerm2`, both shared targets, and `ModernTests` built successfully | Earlier integrated host/test-bundle compilation; not a full application build of the latest polish or runtime acceptance |
| Swift compatibility check | New sources/harness compiled with warnings-as-errors targeting macOS 12.4 | Source/API compilation compatibility, not a macOS 12 runtime test |
| Whitespace and shell syntax | Passed | `git diff --check`; `bash -n` on both new test scripts |

The first direct attempt to load the full `ModernTests.xctest` without its app test host failed on an unavailable host symbol. It is not reported as a passing application-hosted run. The reproducible isolated runner compiles only the retained record sources and affected tests, with a FileManager host-path shim and private temporary home. It launches XCTest with a clean environment so diagnostic errors cannot echo inherited provider credentials.

Offscreen renders reviewed: shelf, text preview, image preview, PDF container, narrow/zoomed shelf, light appearance, and unavailable workspace. An offscreen render is not evidence that the installed/running app has changed. PDF content painting, actual pointer drag sessions, real focus transfer, VoiceOver traversal, import sheets, and real-TUI prompt behavior still need app-level review.

### Reproduce focused checks

From the repository root:

```bash
bash tools/test_artifacts.sh
node --test tests/aurelian_*test.mjs
bash -n tools/test_artifacts.sh tools/test_context_records_isolated.sh
git diff --check
```

`tools/test_artifacts.sh` also invokes `tools/test_context_records_isolated.sh`. These scripts use private temporary stores and do not install dependencies, launch 2041, or contact a model service.

## Compact-header installation record (before latest polish)

The prior authorized installation/relaunch is recorded under `/tmp/2041-header-install.EXfqoB`. The installed `/Applications/2O41.app` executable still has arm64 UUID `87D54E68-4521-30F5-BE30-16624A164433`, checked read-only during the polish pass. Its predecessor remains at `/Applications/.2041-rollback.xwzCzQ/2O41.app`.

Live inspection at that installation confirmed the compact Phosphor Light header and removed workspace subtitle. The Computer Use helper subsequently lost window visibility, so a real mouse-drag resize was not qualified. Frame-only resize tests are separate evidence and do not close that acceptance check.

## Latest monochrome and control polish

The approved direction reduces visible chrome without adding new features or changing import, storage, read-only preview, or prompt-reference semantics:

- Neutral selected-folder/file tones and a one-physical-pixel outline replace the gold accent. A modest selected-title weight and the outline preserve a non-color selection cue; favorites use monochrome ink.
- Folder navigation and file previews share a bundled 14-point Phosphor Light caret in a 32-point Back target. All custom Artifacts actions are transparent at rest, with shared hover/press feedback and exterior focus-ring configuration.
- Remaining text actions use 13-point regular system type to match sidebar rows; metadata uses 12 points. The latest footer revision replaces the two text descriptions with 16-point Phosphor Light icons: list-plus for **Add paths to prompt**, and folder-open for **Reveal in Finder**. The actions stay in their existing left/right positions in one row; their targets are at least 32 points and grow with chrome zoom. Full tooltips, accessible labels, context-menu wording, and existing selectors are preserved.
- The text/Markdown preview uses a native `NSScroller` with a transparent track, a 3-point painted thumb, and a 12-point interaction lane. Native clip-view scrolling is exercised. Pixel checks on the tested dark/light surfaces measure 6.28:1 and 3.35:1 thumb contrast respectively; increased-contrast mode raises the thumb opacity. Actual mouse dragging and VoiceOver traversal remain app-level acceptance work.
- Appearance/zoom reloads now restore the existing selection rather than silently clearing it.

**Cut/tradeoff:** persistent button boxes and color accents are removed; preview footer descriptions move out of the persistent layout and into tooltips/accessibility labels. The icons are less explicit at a glance, but recover reading space in narrow previews. Context-menu labels remain available; neutral selection outlines, hover/press feedback, configured focus rings, and minimum 32-point footer targets retain the interaction cues.

The caret, list-plus, and folder-open SVGs match the local Phosphor 2.1.1 Light sources. Their PDFs are each registered once in the application's Resources build phase; all four Artifacts Light assets, including New folder, are included in the harness. The existing MIT notice covers them. Resources source/provenance and regeneration commands are in `sources/Artifacts/Resources/README.md`.

Icon-only footer verification before structured preview: 57 store checks, 66 native-view checks, 5 Artifact source-boundary tests, 132 adjacent source-boundary tests (including those 5), and 26 isolated retained-record tests passed. The latest sources/harness compile with warnings-as-errors targeting macOS 12.4. Dark/light selection, folder navigation, preview/back hover, native scrollbar, and narrow/zoomed layouts were rendered offscreen and reviewed. This does not establish a rebuilt/installed application or live pointer/TUI acceptance.

The monochrome-polish review logs, source baselines, and offscreen renders are under `/tmp/2041-artifact-polish.wR007k`. The subsequent icon-only footer pass is under `/tmp/2041-artifact-action-icons.UJPbDr`, including the latest tests and dark/light/narrow renders. These are temporary local evidence, not durable publications. Neither pass has been installed/relaunched.

## Source checkpoint boundary

The Artifacts checkpoint is assembled independently from HEAD plus the task-owned deltas, and its focused tests are run against that proposed tree. The surrounding native-theme work remains uncommitted. The view retains its existing appearance-derived fallback and optional host-supplied surface color; the broader working-tree native-theme changes are not swept into this checkpoint. This checkpoint is not a fresh native application build or release qualification.

## Offline structured preview integration (after `a65816d`)

The prior Artifacts shelf/header/icon work was committed separately as `a65816d`. This checkpoint includes the subsequent Source/Preview integration; it is not an installed application revision.

`ArtifactRenderedPreview.swift` owns a non-persistent, lazily created WKWebView. It loads only the bundled `ArtifactPreview` entry with read access scoped to that resource directory, receives source through JSON encoding, has no native script-message handlers, and denies navigation away from the initial entry. CSP plus separately compiled content rules restrict resources; a content-rule compilation failure is fail-closed. The first runtime check caught WebKit's unsupported regex alternation; the rules now use separate supported scheme patterns.

The eye/code button beside Back toggles a managed Markdown or TeX-math file between native Source and readable Preview. Source is the initial mode. Returning to Source releases the reader; tests check exact displayed text and unchanged managed file bytes. Source and preview generation guards retain their existing ownership boundaries. Copying paths, adding paths to a prompt, and rendering remain separate operations; no clipboard copy-path feature is claimed by this integration.

Bundled versions: **Markdown-it 14.3.3** and **KaTeX 0.19.1**, with 20 WOFF2 fonts, original notices, SIL Open Font License body and font-specific copyright/RFN metadata. Package archive integrity and bundled asset hashes are retained. A temporary npm advisory scan reported zero current advisories for the pinned package lock; that is not a complete dependency/security audit. Asset behavior, limits and provenance are documented in `sources/Artifacts/Resources/ArtifactPreview/README.md`.

Raw document HTML/scripts never execute. Images become omitted labels, links are non-navigating text, and KaTeX trust-requiring constructs retain escaped source. Full `.tex` compilation, document editing, remote assets and implicit engine execution are deliberately excluded. The tradeoff is a bundled web rendering surface and restricted images/links in exchange for offline document structure and math without raising the macOS deployment floor.

Verification: 57 store checks, 70 AppKit checks, 7 JS renderer/asset tests, 10 actual WebKit checks, 139 adjacent source tests and 26 isolated record tests pass. Swift compilation targets macOS 12.4 with warnings-as-errors. Light/dark Markdown and TeX-math WK snapshots were reviewed under `/tmp/2041-preview-integration.7tDPq9/rendered-qa`. These are offscreen fixtures, not running-2041 acceptance, an oldest-OS runtime test or an independent security audit. Full application build/install/relaunch remains pending.

## Paper source sets (after structured preview)

Approved scope: explicit association of existing managed files with a TeX main document, not project-directory import, a new editor or automatic compilation. This checkpoint includes the source-set changes; they are not installed. The separate Copy path feature is not part of this change.

### Operator flow

1. Import the TeX file and its intended bibliography/companions. Import already accepts multiple files.
2. Open the TeX artifact and choose **Sources… → Choose companion files…** (also available from the TeX shelf context menu).
3. Select up to 64 existing files in the native, virtualized checklist and save. Folder-qualified labels and original stored filenames distinguish renamed entries; no version-based association is inferred. Cancel writes nothing. Clearing the selection removes the association.
4. Inspect **Bibliography check…**. The preview shows file count and a compact filename-check status. Literal `\addbibresource` and `\bibliography` arguments are inspected in the main document only, with BibTeX comma-list/implicit `.bib` handling. Comments, inline verbatim and common verbatim/code environments are skipped. Macro paths, subdirectory/absolute/URL paths, resource options, malformed declarations and inspection limits remain explicitly unresolved. Matching names does not establish valid `.bib` content, citation-key resolution, transitive dependencies or successful compilation.
5. **Add source-set paths to prompt** inserts the worker-prepared managed paths, main first, through the existing synchronous current-session callback. Ordinary individual-file referencing is unchanged. Missing/removed members disable whole-set reference rather than silently produce a partial set.

### Storage, concurrency and rollback

Optional companion UUIDs are stored on the main entry in the same atomic manifest transaction as other metadata. Associations are one-level, workspace-local and validated: no self/duplicate/folder/unknown identities, and at most 64 companions. Managed filenames, UUID directories and payload bytes do not change. Logical grouping does not preserve a relative directory layout for compilation. Removed companion identities remain recorded, allowing Undo to restore the set.

Source-set writes compare the chooser's original companion IDs with the current manifest and refuse stale overwrites. Workspace/request tokens suppress stale async results; old workspace menu items cannot paste or edit a newly selected workspace. Busy state invalidates prepared source-set paths; an error triggers a fresh check rather than leaving a stale cache. Cross-process concurrency remains unqualified, as with the shelf itself.

Existing shelves remain manifest **version 1** until associations are saved; those with associations become **version 2**. This intentionally makes older format-1 binaries refuse the index instead of reading it and silently discarding associations on their next write. The chooser warns about this compatibility boundary. Clearing all associations (including those on removed main entries, restored first) permits version 1 again. No destructive payload migration is involved.

### Verification and limits

61 source-set contract checks and 88 offscreen AppKit checks pass, including actual chooser-sheet Save/Cancel, native checkbox identity selection, joint versus individual callbacks, removal/Undo, stale-workspace actions and narrow/zoomed layout. The lexical reader is capped at 512 KB, with bounded declaration/name/diagnostic counts. It does not follow paths or execute TeX. Compatibility compilation uses Swift 5 mode, warnings-as-errors and an arm64 macOS 12.4 target. This is not an oldest-OS runtime test, independent security review or installed-app acceptance.

Task baselines, logs and light/narrow source-set snapshots are under `/tmp/2041-artifact-source-sets.lM5WO7` (temporary local evidence). The unrelated staged patch is preserved. Full application build/install/relaunch and real receiving-TUI/VoiceOver acceptance remain pending.

## Remaining runtime acceptance

1. Build the latest preview/source-set revision, then install/relaunch only under applicable authorization in a test workspace. Confirm the monochrome controls as well as Artifacts/Web/Design and absence of old Context/Operations entry points, including when an old Context preference is set.
2. Import supported/unsupported and large files through the panel and Finder drop; create/favorite/nest/rename/move/remove/undo; switch projects/windows and relaunch. Confirm original files and draft references survive.
3. Review PDF/image content, narrow layouts, zoom, light/dark host chrome, keyboard focus and VoiceOver in the actual app.
4. In a real idle local agent prompt, exercise Add paths and drag-out. Confirm no send, no cross-tab retargeting, and honest behavior for unsupported receivers, running agents, shells, and remote sessions. Ordinary terminal drops must remain unchanged.

Task-start copies of edited tracked files were retained outside the repository to separate this work from the substantial pre-existing dirty checkout. Do not reset the checkout or stage unrelated changes. Later commits must likewise name only reviewed task-owned paths explicitly.
