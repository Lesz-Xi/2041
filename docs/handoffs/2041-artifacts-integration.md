# 2041 Artifacts — integration and verification

## Native authoring and project-backed folders — local source checkpoint, 2026-11-02

The approved [authoring/collaboration brief](../plans/ARTIFACT_AUTHORING_AND_COLLABORATION.md) is implemented locally through its storage and native-workflow slices. **At the source checkpoint, no full app rebuild/install/relaunch or commit/push had been performed. Chief subsequently explicitly authorized commit/push followed by installation/relaunch, superseding the earlier no-relaunch restriction for this deployment.** The source tests and historical deployment records below do not establish the new installation; require its separate commit/remote/build/installed-process receipt. Actual agent activation is not part of the deployment.

- **Create:** two icon-only actions, New Markdown (`doc.richtext`) and New Text (`doc.text`), using system light-weight document symbols with full tooltips/accessibility names and minimum 32-point targets. Native filename/content sheets show the captured destination/final filename, preserve failed drafts and block duplicate/stale submissions. Content is exact UTF-8, empty allowed, capped at 512 KiB. Managed creation shares the canonical import transaction/lease, immutable payloads and live-generation publication; no schema field or separate managed writer was added.
- **Backing:** `ArtifactShelfLocation` keeps managed parent identity distinct from a real-project binding. The backing picker confirms project root and `Coms` before setup. `ArtifactProjectFolderBindings` stores only private version-1 workspace-keyed metadata under `~/Library/Application Support/2041/ArtifactProjectFolders/`; it does not index project contents in the managed manifest. Unlink is metadata-only.
- **Filesystem:** project/root and mailbox device/inode identities are rechecked through descriptor-relative no-follow opens. Native document publication stages verified bytes then uses no-replace rename. Existing project permissions are not changed; new files are owner-writable. Setup directory creation and metadata publication are separate operations, with an explicit retained-directory error if the latter fails. This is not a crash-durability or hostile-same-account-filesystem guarantee.
- **Presentation:** separate typed project-file table, name order, bounded one-level inventory (1024 visible files / 2048 inspected names), omission/truncation/unavailable states and safe read-only previews. Refresh occurs on entry, explicit Refresh and app reactivation, without a watcher. Keyboard Return opens the selected file. Managed-only actions stay disabled; no source-set/TeX conversion or destructive project-file removal is provided.
- **Handoff:** Copy collaboration reference is clipboard-only and carries project root, mailbox, backing and a verify-access/wait instruction. It uses workspace and clipboard change-count guards. No permission grant, peer read receipt, instruction-file mutation or agent execution is implied.

**Proof:** `bash tools/test_artifact_authoring.sh` passes 43 filesystem, 21 managed-authoring and 34 offscreen-native checks. The process fixture uses two independently launched native publishers plus the parent test reader, **not actual model seats or a protocol-compliant request/reply round**. Native fixtures cover both creation backings, collision/draft recovery, cancel, double submit, nested managed parents, accepted/unaccepted workspace switches, link confirmation/copy/unlink, external refresh, unavailable mailbox, keyboard opening and widths 240/320/528 at zoom 0.75/1/1.25/2. Final light/dark/narrow/zoomed frames and the draft were reviewed. Logs/frames are listed in the approved brief; temporary files are not a durable release receipt.

**Regression:** 114 importer checks pass. `bash tools/test_artifacts.sh` passes existing storage/source-set/live-folder/clipboard/AppKit/20 JS-source/real-WebKit/26 retained-record checks. `bash tools/test_artifact_tex.sh` passes 23 compiler, 46 generated-PDF and 35 native TeX-UI checks, compiling current view dependencies with warnings-as-errors for macOS 12.4. Shell syntax, project plist syntax and scoped whitespace checks pass. These standalone fixtures do not rebuild or launch 2041.

**Remaining gates:** actual two-agent activation, sandbox access and per-seat full-message/read-baseline acceptance; installed-app pointer/focus/VoiceOver acceptance; independent cold review and exact task-only publication. Deterministic disk-full/partial-setup fault injection and crash/power-loss qualification remain unproven. Keep unrelated dirty/staged paths intact. The newly authorized deployment requires its own rollback and identity checks; it does not close these remaining acceptance gates.

**2026-11-02 non-GUI import extension:** `bash tools/artifacts-import` is now a repository entrypoint linked to the canonical store, with an explicit workspace + copied-folder-reference contract, reject-batch collision policy and JSON receipts. It needs the local Swift toolchain, not an app restart. The copy-action help update is not installed-app evidence. See [Non-GUI folder import](#non-gui-folder-import--2026-11-02) for invocation, current tests and limitations. Earlier build/installation receipts below do not cover this extension.

**Artifacts refinement checkpoint:** Artifacts now shares the Web/Design drag ceiling (1600 points / 82% of window; mode-specific minima remain), Sources is an accessible Phosphor Light icon, metadata uses 10-point secondary text without the redundant Read only suffix, and BIB previews omit the metadata row. Image cards omit visible filenames while retaining hover/accessibility names. Markdown opens in rendered Preview; complete prose comments and standalone teaser metadata are hidden without rewriting source or hiding deliberate code examples. PDF chrome styling ignores unchanged colors, stops at the document scroll view instead of traversing page/tile descendants, and initializes a replacement thumb's range immediately. At the implementation handoff this refinement had not yet been committed, pushed, rebuilt into the full app, installed or launched. Publication and deployment require their own later receipt; this checkpoint is not installation evidence. The generated-PDF baseline was separately published/deployed as `c4e9e2e`; records below describing older checkpoints remain historical.

**Current focused proof:** 99 offscreen AppKit, 35 native TeX UI and 11 real-WebKit checks pass, plus 26 focused JS/source/asset checks (56 including adjacent host/source regressions). Swift fixtures compile with warnings-as-errors targeting arm64 macOS 12.4. An isolated native harness exercising the extracted host clamp passes 120 cases (using fixture 2× rounding), not live host drag acceptance. Light/dark/narrow/zoomed fixtures were reviewed. The PDF probe uses a synthetic 60-page document: ordinary clip scrolling did not reproduce the reported pause. Over 120 unchanged-color parent layouts, redundant styling visits dropped from 1320 to zero and thumb paint invalidations from 240 to zero. A separate 620-descendant fixture stress probe dropped from 75840 to 240 visits; those added fixture descendants are not a claim about PDFKit's private hierarchy or the user's PDF. No general latency improvement, installed-app reproduction, oldest-OS runtime qualification or full VoiceOver acceptance is established. See [the generated-PDF contract and proof boundary](../plans/ARTIFACT_GENERATED_PDF.md).

**Historical publication/installation record:** the Copy path/live-folder implementation was published as `6ef2070` in [PR #23](https://github.com/Lesz-Xi/2041/pull/23). A fresh arm64 Development **working-tree** build was verified, installed at `/Applications/2O41.app`, and relaunched; see the separate local receipt below. That build includes unrelated pre-existing native/sidebar work and local compatible frameworks, not just the exact PR tree. Running-process identity is verified, but Computer Use exposed no app UI roots, so installed menu/clipboard/VoiceOver acceptance remains unqualified. **New source extension:** explicit TeX/BibTeX → PDF compilation is implemented with focused compiler/offscreen-native fixtures. This source checkpoint is not an installation receipt: publication and native rebuild evidence are recorded separately, and the previously installed app above predates this compiler. See [the compiler contract and remaining gates](../plans/ARTIFACT_TEX_COMPILATION.md). The broader restricted-environment WebKit regression remains blocked. Earlier receipts below are historical; unrelated staging is preserved.

## Implemented boundary

The first Sidecar destination is now **Artifacts**, alongside the existing Web and Design destinations. The implementation follows the revised minimal Paper direction: [2041 Design / Artifact UI Design](https://app.paper.design/file/01M638NZDW7N3F98JKKTAFD7JN/p-6-0). This is a native AppKit implementation, not an embedded Paper prototype.

- `sources/Artifacts/ArtifactStore.swift`: workspace-scoped manifest and managed file copies; UUID identities; nested folders; favorite folders; rename/move; batch import; reversible recursive removal.
- `sources/Artifacts/iTermArtifactsView.swift`: asynchronous native collection shelf, search/sort, folder navigation, multi-selection, context menus, read-only previews, Finder reveal, import/drop-in, worker-prepared drag-out URLs and explicit Copy path.
- `sources/Artifacts/ArtifactMaterializer.swift`: bounded relative-tree validation and independent, digest-verified read-only copies.
- `sources/Artifacts/ArtifactLiveFolders.swift`: authoritative generation preparation, controlled current pointer and post-commit retention.
- `sources/TerminalView/iTermRootTerminalView.{h,m}`: Artifacts destination, chrome/theme/zoom integration, explicit reference callback.
- `sources/TerminalView/PseudoTerminal.m`: current local project/cwd binding and guarded path insertion into the current agent session.

Favorites affect ordering only. Import neither attaches nor uploads files. Preview never sends a prompt or executes content. The project Files Rail remains a separate working-tree surface.

## Storage and lifecycle

Storage is `~/Library/Application Support/2041/Artifacts/<SHA256(canonical workspace path)>/`. The manifest stores logical folder membership; each imported file has a separate UUID object directory and retains its original filename and extension. Shelf rename/move does not rename the managed payload, so draft references keep their paths.

Imports stream bytes and record SHA-256, detect source size/mtime changes, flush the copy, and make the managed file read-only. File copies are snapshots, not synchronized links. Unsupported formats may be stored without claiming preview support.

Manifest publication uses explicit same-directory staging and an atomic rename. Transactions reload under a recursive process mutex and a kernel advisory lease on the workspace storage directory; nested file-reference reads share the lease. Compatible new app instances honor that lease through preparation, publication, cleanup and notification. Kernel lease ownership/release is fixture-tested; arbitrary cross-process stress and non-cooperating older binaries are not qualified. Quit older app instances before enabling format 3. Opening an empty shelf still creates no storage.

Storage directories must be current-user-owned and private. Manifest/hierarchy/name validation rejects corrupt or hostile indexes, duplicate identities, cycles, unsafe names, and unexpected filesystem types. Import refuses file symlinks, directories, devices, FIFOs, and non-file URLs. Security-scoped source access is bracketed during copying. Invalid batches roll back newly created objects.

Remove marks a recoverable batch and retains payloads; Undo restores the batch unless it would conflict with another name or a removed parent. Removal does **not** reclaim disk space, securely erase content, or delete an original. The UI remembers the most recent removal for Undo during its current workspace lifetime; no trash browser or purge mechanism is claimed. Retained removed entries still count toward the 10,000-entry manifest limit.

## Preview boundary

- Supported images: bounded ImageIO thumbnails (maximum 1024 pixels), not a full-resolution image editor.
- Markdown defaults to read-only rendered Preview using bundled Markdown-it/KaTeX, with an explicit Source/Preview icon toggle. Other supported text defaults to read-only Source; source reading is capped at 512 KB. `.tex` uses explicit local full-document compilation, not the expression renderer. Successful output is saved beside its owning main artifact after format-4 consent; opening or returning to a saved PDF does not compile. Original source bytes remain unchanged; no document shell commands or cloud execution are permitted.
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

## Earlier checkpoint verification (historical)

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

The eye/code button beside Back toggles a managed Markdown or TeX-math file between native Source and readable Preview. Source was the initial mode in that checkpoint; the current refinement defaults Markdown to Preview. Returning to Source releases the reader; tests check exact displayed text and unchanged managed file bytes. Source and preview generation guards retain their existing ownership boundaries. Copying paths, adding paths to a prompt, and rendering remain separate operations; no clipboard copy-path feature is claimed by this integration.

Bundled versions: **Markdown-it 14.3.3** and **KaTeX 0.19.1**, with 20 WOFF2 fonts, original notices, SIL Open Font License body and font-specific copyright/RFN metadata. Package archive integrity and bundled asset hashes are retained. A temporary npm advisory scan reported zero current advisories for the pinned package lock; that is not a complete dependency/security audit. Asset behavior, limits and provenance are documented in `sources/Artifacts/Resources/ArtifactPreview/README.md`.

Raw document HTML/scripts never execute. Images become omitted labels, links are non-navigating text, and KaTeX trust-requiring constructs retain escaped source. Full `.tex` compilation, document editing, remote assets and implicit engine execution are deliberately excluded. The tradeoff is a bundled web rendering surface and restricted images/links in exchange for offline document structure and math without raising the macOS deployment floor.

Verification: 57 store checks, 70 AppKit checks, 7 JS renderer/asset tests, 10 actual WebKit checks, 139 adjacent source tests and 26 isolated record tests pass. Swift compilation targets macOS 12.4 with warnings-as-errors. Light/dark Markdown and TeX-math WK snapshots were reviewed under `/tmp/2041-preview-integration.7tDPq9/rendered-qa`. These are offscreen fixtures, not running-2041 acceptance, an oldest-OS runtime test or an independent security audit. Full application build/install/relaunch remains pending.

## Paper source sets (after structured preview)

Approved scope: explicit association of existing managed files with a TeX main document, not project-directory import, a new editor or automatic compilation. This checkpoint includes the source-set changes; they are not installed. The separate Copy path feature is not part of this change.

### Operator flow

1. Import the TeX file and its intended bibliography/companions. Import already accepts multiple files.
2. Open the TeX artifact and use the **Sources icon → Choose companion files…** (also available from the TeX shelf context menu).
3. Select up to 64 existing files in the native, virtualized checklist and save. Folder-qualified labels and original stored filenames distinguish renamed entries; no version-based association is inferred. Cancel writes nothing. Clearing the selection removes the association.
4. Inspect **Bibliography check…**. The preview shows file count and a compact filename-check status. Literal `\addbibresource` and `\bibliography` arguments are inspected in the main document only, with BibTeX comma-list/implicit `.bib` handling. Comments, inline verbatim and common verbatim/code environments are skipped. Macro paths, subdirectory/absolute/URL paths, resource options, malformed declarations and inspection limits remain explicitly unresolved. Matching names does not establish valid `.bib` content, citation-key resolution, transitive dependencies or successful compilation.
5. **Add source-set paths to prompt** inserts the worker-prepared managed paths, main first, through the existing synchronous current-session callback. Ordinary individual-file referencing is unchanged. Missing/removed members disable whole-set reference rather than silently produce a partial set.

### Storage, concurrency and rollback

Optional companion UUIDs are stored on the main entry in the same atomic manifest transaction as other metadata. Associations are one-level, workspace-local and validated: no self/duplicate/folder/unknown identities, and at most 64 companions. Managed filenames, UUID directories and payload bytes do not change. Logical grouping does not preserve a relative directory layout for compilation. Removed companion identities remain recorded, allowing Undo to restore the set.

Source-set writes compare the chooser's original companion IDs with the current manifest and refuse stale overwrites. Workspace/request tokens suppress stale async results; old workspace menu items cannot paste or edit a newly selected workspace. Busy state invalidates prepared source-set paths; an error triggers a fresh check rather than leaving a stale cache. Cross-process concurrency remains unqualified, as with the shelf itself.

Without live folder views, existing shelves remain manifest **version 1** until associations are saved; those with associations become **version 2**. This intentionally makes older format-1 binaries refuse the index instead of silently discarding associations. Clearing all associations permits version 1 again only when neither live tracking nor generated-PDF storage has enabled format 3/4. With live tracking, clearing companions does not downgrade the index or disable folder synchronization. No managed payload migration is involved.

### Verification and limits

61 source-set contract checks and 88 offscreen AppKit checks pass, including actual chooser-sheet Save/Cancel, native checkbox identity selection, joint versus individual callbacks, removal/Undo, stale-workspace actions and narrow/zoomed layout. The lexical reader is capped at 512 KB, with bounded declaration/name/diagnostic counts. It does not follow paths or execute TeX. Compatibility compilation uses Swift 5 mode, warnings-as-errors and an arm64 macOS 12.4 target. This is not an oldest-OS runtime test, independent security review or installed-app acceptance.

Task baselines, logs and light/narrow source-set snapshots are under `/tmp/2041-artifact-source-sets.lM5WO7` (temporary local evidence). The unrelated staged patch is preserved. Full application build/install/relaunch and real receiving-TUI/VoiceOver acceptance remain pending.

## Copy path and live folder views — current source extension

### Operator contract

- Right-click one file, including a file inside a folder, and choose **Copy path**. The clipboard receives the managed payload's absolute path, not its original source location. File paths and bytes retain their previous rename/move/removal semantics.
- Right-click one folder and choose **Copy path**. First use presents **Enable a live folder path?**, explains one-way read-only synchronization and format-3 compatibility, and permits Cancel without changing storage or the clipboard.
- The copied folder handle is `<workspace-store>/live-folders/current/folders/<folder-UUID>/`. It is a real filesystem directory view reached through an app-owned current-generation link. The clipboard deliberately keeps this un-resolved handle, never the frozen physical generation path.
- Imports, file/folder renames and moves, removal and Undo in Artifacts update the already-copied path. Renaming/moving the selected folder does not change its UUID handle. Removing it makes that live path unavailable; Undo restores it. Requested handles survive reopening the store.
- Contents use current shelf labels and logical hierarchy, including empty subfolders. Source-set associations do not automatically place files into this hierarchy or make it a compile-ready bundle.
- Synchronization is **Artifacts → folder view**, not two-way editing or original-file watching. View files are independent owner-read-only copies (0400), with read/search-only directories (0500), not hard links to canonical payloads. External edits are not imported and can be overwritten by an update or re-copy. Same-account filesystem tampering is not prevented by these conventional permissions.
- Copying never calls the prompt-reference callback, sends a newline, uploads, or starts an engine. Workspace-bound menu identities reject stale actions. Slow preparation does not overwrite a newer clipboard owner; progress and completion are reported in the location line.

### Publication, migration and retention

The real design object is a **stable live view coupled to authoritative metadata**, not a persistent export of a logical group. Format 3 publishes a complete immutable application generation containing both its index and all requested views, then atomically switches one `current` link. All fallible file preparation and SHA-256 verification precede publication. A failed preparation leaves the prior index/views intact; failed imports roll back only their newly created payloads. Initial migration publishes a prepared generation before atomically replacing the legacy root marker; no live handle is returned before that marker commits.

**Important storage authority:** in format 3, root `manifest.json` is a versioned marker; authoritative entries are in `live-folders/current/manifest.json`. The `live-folders` directory is **not disposable cache**. Back up the entire workspace store, including `objects`, `generated-pdfs` when present, generations and the current link, with app instances closed and symlinks preserved. Do not delete generations or copy only the root marker. Missing/corrupt markers, foreign current-link targets and invalid live identities fail closed rather than silently creating an empty index. There is no downgrade/migration-reversal tool.

Only app-owned generation pointers use symlinks; imported payload and other canonical storage-file rejection rules are not relaxed. Workspace-directory advisory locking serializes compatible transactions, including generation pruning. Current and prior generations are retained; original managed payloads remain retained for existing file references and Undo. This is not secure erasure or a general purge feature.

Limits: 64 requested folder identities per workspace (including removed identities retained for Undo), at most 1024 files and 1024 subdirectories per view, depth 32 and 2048 UTF-8 bytes per relative path, and 256 MiB of file data across requested views. Nested requested views count their duplicated bytes. There is not yet a deactivate-handle UI. Mutations that cannot prepare the requested views are rejected instead of silently leaving a stale mirror.

**Cut/tradeoff:** no frozen-folder Copy action, two-way Finder editor, rewritten canonical payload paths, folder drag export, automatic prompt admission or TeX compilation. Independent copies and synchronous preparation under the worker-side transaction lease cost disk space and I/O; UUID-based handles are less pretty than names, but survive folder rename/move and preserve existing file references.

### Current verification and claim ceiling

- **57 storage + 61 source-set + 61 live-folder + 16 native clipboard checks pass (195 native checks).** Live checks cover same-path import/rename/move, nested empty folders, remove/Undo, reopened stores, source integrity, failed-import rollback, stale/foreign pointers, format guards, bounds, cleanup and kernel transaction-lease ownership/release. Clipboard checks exercise actual native menu selectors and confirmation-sheet Cancel/accept with a private named pasteboard, never the user's clipboard or a real agent.
- **14 focused JS/source/asset checks and 141 adjacent source checks pass** (the 141 include the focused tests). Both new Swift helpers are registered once in the same production Sources phase as ArtifactStore; project plist and shell syntax checks pass. Current production sources and native acceptance fixtures compile with Swift 5, warnings-as-errors, arm64 macOS 12.4 targeting; this is not a macOS 12 runtime test.
- Controlled native fixtures use an allowlisted empty environment, scratch-only filesystem writes, denied networking and bounded execution. The storage profile is distinct from the AppKit clipboard profile. Resource evidence uses hard CPU/file-size/descriptor limits and monitored resident-memory/wall-time termination; the RSS watchdog is **not a hard allocation quota** and is not a production compiler containment claim.
- The broader existing offscreen view/renderer rerun is **not passing evidence**: WebKit rule-list compilation fails with `WKErrorDomain:6` under the restricted environment, including a task-owned rule-cache probe; a full view attempt was also terminated at its 30-second CPU budget. Renderer source/assets were not changed to bypass those constraints. Historical 88-view/10-WebKit results above are not promoted into current results. The separate local receipt below establishes application build/install and running-process identity only. Live clipboard/VoiceOver/TUI acceptance, concurrent-process stress, crash/power-loss testing and independent security review remain unqualified.
- **Historical live-path checkpoint:** full-document TeX compilation was then unimplemented. The subsequent working-tree compiler extension is documented separately above; no private paper was compiled, no engine installed and no packages fetched.

Reproduce the focused feature harness with `bash tools/test_artifacts.sh --live-folders-only`. Its successful native/JS components were run individually under the controlled fixture profiles; the full all-features script is not claimed passing. Current temporary evidence is `/tmp/2041-materialized-preview.EHuZK6` (location pointer `/tmp/2041-materialized-preview-location`), including source baselines, compile/test logs and sandbox probes. This is local temporary evidence, not a durable release receipt. Publication, application build, installation and relaunch require separate receipts; these focused fixture results do not establish those outcomes.

## Non-GUI folder import — 2026-11-02

### Cause and chosen adapter

The failing copy addressed a **read-only live view**, not writable folder storage. `iTermArtifactsView.importURLs` calls `ArtifactStore.importFiles(_:parent:)`; that canonical importer creates UUID-owned `objects/<artifact-id>/<stored-name>` payloads, records digests and parent IDs, then calls `save`. In format 3/4 with live tracking, the root `manifest.json` is only a marker. The authoritative index is `live-folders/current/manifest.json`; `ArtifactLiveFolders.prepare` stages the complete index and read-only views, and `Prepared.publish` switches `current` with atomic rename. Editing either JSON file or writing into a view would bypass this authority.

Inspection found no Artifacts import in `iTerm2.sdef`, `proto/api.proto`, the application URL dispatcher or the existing `it2cli` subcommands. `it2cli` is an API client; extending it would also require a new application API operation and deployment. The smaller adapter is `tools/ArtifactImportCommand.swift`, launched by `tools/artifacts-import`, compiling the same `ArtifactStore`, materializer, live-folder and dependent TeX types used by the app. There is **no second persistence implementation**, daemon, new service, document execution or application launch.

The new `ArtifactStore.importFiles(_:destinationReference:)` validates the expected store prefix and exact folder UUID, then validates the latest active folder and registered handle under the same workspace transaction lease as the import. It deliberately does not resolve `current` to a generation. Wrong-workspace, foreign-store, frozen-generation, malformed, never-copied, missing and removed identities fail explicitly. No root/name fallback or implicit handle creation is supported. Normal generation changes and folder rename/move preserve identity; removal blocks the handle until Undo.

### Supported invocation

From this repository (or use the launcher's absolute path):

```bash
workspace='/absolute/workspace-selected-in-2041'
source='/absolute/new-learning-kit'
destination='/Users/you/Library/Application Support/2041/Artifacts/WORKSPACE_HASH/live-folders/current/folders/FOLDER_UUID'

bash tools/artifacts-import \
  --workspace "$workspace" \
  --destination "$destination" -- \
  "$source/README.md" "$source/curriculum.md" "$source/workbook.md" \
  "$source/notebook.md" "$source/first-decision.md" "$source/reviews.md"
```

Replace `workspace` with the actual project root selected by Artifacts, or its local-cwd fallback, and `destination` with the unchanged copied folder path. The source location alone does not identify the destination workspace. The wrapper preserves caller cwd but requires absolute input paths. `--` separates source arguments from options. Pass each source as a separate argv item; no shell-string evaluation is used. `bash tools/artifacts-import --help` describes the interface. `--storage-base /absolute/base` is an explicit override for isolated fixtures; ordinary use omits it and selects the same `~/Library/Application Support/2041/Artifacts` base as the app. Do not infer a workspace from a hash or re-run the already completed personal migration as a demonstration.

### Receipt, collision and transaction contract

- Stdout is a JSON receipt (`schemaVersion: 1`) except for `--help`. `destination` records the requested reference, workspace, expected store and requested folder UUID when available. These request fields are not independent proof of a valid target on a failed request.
- Each successful `results` row is `imported`, with source path, canonical artifact ID, parent ID, exact shelf filename, byte count and SHA-256. A failed operation reports **every input** as `failed`, with the batch cause. There is no silent skipping or successful partial batch. Exit **0** means all imported, **1** means rejected/rolled back, **2** means invocation syntax failure.
- Collision policy is **reject-batch**, case/diacritic-insensitive using the canonical sibling rule. Existing file/folder names and duplicate names within the batch reject the whole batch. No overwrite, automatic suffix or content rewrite is allowed. Native Import still defaults to its historical non-overwriting suffix behavior.
- The flat source filenames stay co-located in the selected live view. Filenames requiring trimming/Unicode normalization are refused rather than silently changed. Directories are rejected, not recursively imported or flattened. Non-local URLs, relative/traversing/control-character paths, leaf symlinks, FIFOs and other non-regular files are rejected. Existing canonical security-scoped access, source stability checks, private storage validation and symlink rules remain in force.
- The same all-or-nothing canonical index/generation commit is retained; no per-file commit loop is added. Caught source, collision or preparation errors leave no new indexed imports. Cleanup of newly allocated payloads remains the existing best-effort rollback. This is not a new crash/power-loss durability guarantee. A killed process or missing receipt is **not** evidence that nothing committed; inspect the folder before retrying. A duplicate retry fails instead of creating renamed copies.
- The wrapper compiles current sources on every invocation into private temporary storage and removes its executable afterward. It installs or fetches nothing. Toolchain/launcher failures are stderr diagnostics with nonzero status and may have no JSON receipt. Imported contents are never executed or compiled; the linked TeX types only satisfy the existing store's type dependencies.

### Verification and remaining limits

`bash tools/test_artifact_import.sh` passes **114 checks**, using a private alternate storage base. The successful six-file test runs the actual public shell launcher from another cwd; all other operation tests run the real command process, not a mocked parser or writer. Covered: spaces, six equal source/snapshot/receipt digests, exact parent IDs and names, read-only view modes, valid generation metadata, reopened stores, original handles after generation changes/removal/Undo/rename, duplicate/case-folded names, invalid/foreign/removed/uncopied/frozen destinations, missing files, unsafe inputs, leaf symlinks, FIFO/directory refusal, late-file and snapshot-preparation rollback, literal shell metacharacters, unchanged unrelated artifacts and sources, and a two-command collision race with exactly one commit. All **36 fixture Markdown links/anchors** resolve on disk; that does not prove application navigation, which remains deliberately disabled in the renderer.

`bash tools/test_artifacts.sh --live-folders-only` also passes. A subsequent full `bash tools/test_artifacts.sh` run passes: **57 storage + 61 source-set + 61 live-folder + 16 native clipboard checks**, the offscreen AppKit view harness (zero failures), **20 JS/source/asset tests**, the real-WebKit rendering harness (zero failures), and **26 retained-record XCTest cases**. The native clipboard fixture checks the new import help while preserving plain copied-path text. Swift artifact targets compile with warnings-as-errors; the adjacent retained-record test has an existing unused-mutable-variable warning in `ModernTests/ContextWorkLiveIngestTests.swift:93`. This full run is current local fixture evidence, not a claim that historical restricted-environment failures above were repaired.

No real artifacts were imported, no personal learning material was committed, and 2041 was not rebuilt, installed, restarted or driven through native dialogs. The repository CLI works independently of installing the UI help update. An already-open shelf has only in-process change notifications and may need a workspace switch to refresh after external imports; every canonical transaction still reloads the latest state. The explicit workspace must be available locally. Use compatible store-locking app builds; arbitrary older/non-cooperating writers, process termination at every commit boundary and crash/power-loss recovery remain unqualified. This is a flat, local batch importer, not writable snapshots, a recursive filesystem, synchronization, rich model admission or Markdown navigation.

## Local publication and installation receipt — implementation `6ef2070`

- Implementation commit `6ef2070f8cf7a75d63066b2971f9e87206298ca8` contains 14 task-owned paths and was pushed to `feat/operator-engine-recovery-authority`; the existing open PR #23 was updated rather than duplicated. The exact exported commit tree passed 195 native checks, 14 focused JS checks and all 32 adjacent tests tracked in that tree. The working checkout's separate 141-test count includes co-development files not published in this commit.
- The authorized fresh build used explicit `-target iTerm2`, Development, macOS arm64, fresh `SYMROOT`/`OBJROOT`, signing disabled during compilation and automatic package resolution/updates disabled. Four local Swift prebuilt modules matched Xcode 27.0 / Swift 6.4. **BUILD SUCCEEDED**; the unsigned executable was 89,169,112 bytes, not a scheme stub.
- Linked live-folder/materializer/view symbol families, all preview assets and the Phosphor PDFs/license were verified. Before/after tracked-file fingerprints show no build-induced source changes. This was a current-working-checkout build with unrelated native/sidebar changes and local compatible prebuilt frameworks, **not a clean-checkout/CI qualification of the PR**.
- A staged copy was ad-hoc signed with unchanged entitlement capabilities, deep/strict signature verification passed, and `/Applications/2O41.app` was replaced only after a normal-quit check found no running instance. The prior bundle is retained at `/Applications/.2041-rollback.pg2c5vjp/2O41.app`. No force-kill, dependency installation, system security-setting change or Artifact format migration was performed by the installation workflow.
- The signed installed executable is 88,650,832 bytes, UUID `6F967450-ADE4-3B6C-A5A4-025C3EE98A46`, SHA-256 `7fb6c806758b1fd0be7db5bcad7e01388907a16b9db5965a792b90ddd432ecb1`. It matches the verified signed stage and differs from the prior UUID `07A8F6CD-570F-3994-BE9D-3D303CA50D2D`.
- NSWorkspace opened the exact canonical app; PID 14916 was observed running `/Applications/2O41.app/Contents/MacOS/2O41` with that UUID/hash. PID is a historical observation, not a durable identifier. Computer Use returned **no visible UI roots** for it. This is not live visual or clipboard acceptance, and the blocked WebKit regression remains open.
- Publication/build/install evidence is `/tmp/2041-live-paths-publish.QC7lJW` (pointer `/tmp/2041-live-paths-publish-location`); PR #23 carries a durable receipt summary. The original three collaborator-staged files remain byte-for-byte unchanged. A later documentation-only receipt commit does not change the native code/binary associated with implementation `6ef2070`.

## Remaining runtime acceptance

1. Complete installed-app visual acceptance in a disposable test workspace when Computer Use/window access is available. Confirm the monochrome controls as well as Artifacts/Web/Design and absence of old Context/Operations entry points, including when an old Context preference is set.
2. Import supported/unsupported and large files through the panel and Finder drop; create/favorite/nest/rename/move/remove/undo; switch projects/windows and relaunch. Confirm original files and draft references survive.
3. Review PDF/image content, narrow layouts, zoom, light/dark host chrome, keyboard focus and VoiceOver in the actual app.
4. In a real idle local agent prompt, exercise Add paths and drag-out. Confirm no send, no cross-tab retargeting, and honest behavior for unsupported receivers, running agents, shells, and remote sessions. Ordinary terminal drops must remain unchanged.

Task-start copies of edited tracked files were retained outside the repository to separate this work from the substantial pre-existing dirty checkout. Do not reset the checkout or stage unrelated changes. Later commits must likewise name only reviewed task-owned paths explicitly.
