<div align="center">

# Aurelian

### A workspace-native terminal for macOS, forked from iTerm2

![Version](https://img.shields.io/badge/version-3.7-blue.svg)
![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)
![License](https://img.shields.io/badge/license-GPLv2%2B-blue.svg)

**[Repository](https://github.com/Lesz-Xi/Aurelian)** • **[Issues](https://github.com/Lesz-Xi/Aurelian/issues)** • **[Based on iTerm2](https://iterm2.com)**

</div>

---

## About

Aurelian is a macOS terminal built on iTerm2's mature core — VT100 emulation, GPU-accelerated rendering, tmux integration, shell integration, session restoration — and reorganizes it around a **workspace** model instead of a flat window/tab hierarchy.

Two structural additions define Aurelian:

- **Files Rail** (`⌘B`) — a native left-hand explorer for the working tree: open editors, project folders, and git changes, with a `+` menu that spawns Shell, Agent, Browser, or Canvas into the workspace.
- **Sidecar** — a right-hand panel with three modes: **Artifacts** (workspace-local imported files), **Web** (the sole browsing surface — see below), and **Design**. It docks alongside the terminal or expands to a full-width overlay for markdown/canvas previews.

Browsing is consolidated entirely into the Sidecar's Web mode. There is no main-view browser tab: bookmarks, history, and settings are backed by a shared `BrowserDatabase` and surfaced through the Sidecar's own menu, so the terminal's tab strip stays reserved for shells, agents, and canvases.

Aurelian keeps iTerm2's Python scripting API, trigger system, and profile model intact — the workspace layer is additive, not a replacement for the underlying terminal engine.

### Key Features

**Workspace architecture**
- **Files Rail** — left-hand project explorer (open editors, tree, changes) with a unified "new" menu (Shell / Agent / Browser / Canvas).
- **Sidecar** — Artifacts / Web / Design in one dockable or overlay panel.
- **Artifacts** — import local copies, organize nested folders, favorite folders, search, preview supported files read-only, and explicitly add file paths to an idle local agent prompt. Import does not upload, execute, attach, or send. Context and its Operations/Setup/Run controls are retired; historical records and existing workspace scripts are not deleted.
- **Unified browsing** — one browser surface (Sidecar Web mode) instead of a separate main-view browser session; bookmarks and history share a single database.
- **Agent-oriented sessions** — the rail's Agent kind launches a configurable CLI (preference-driven, not hardcoded) for AI-assisted terminal workflows.

**Inherited from iTerm2**
- **tmux Integration** — Native windows/tabs replace tmux's text-based interface. Run `tmux -CC` and tmux windows become real macOS windows. Sessions persist through crashes, SSH disconnects, and app upgrades.
- **Shell Integration** — Deep shell awareness that tracks commands, directories, hostnames, and usernames. Enables click-to-download files via SCP, drag-and-drop uploads, command history per host, recent directories by "frecency," and marks at each prompt.
- **AI Chat** — Built-in LLM chat window that can interact with terminal contents, run commands, or explain output with annotations.
- **Inline Images** — Display images (including animated GIFs) directly in the terminal via `imgcat`.
- **Automatic Profile Switching** — Terminal appearance changes based on hostname, username, directory, or running command.
- **Dedicated Hotkey Windows** — System-wide hotkey summons a terminal that slides down from any screen edge, even over fullscreen apps.
- **Session Restoration** — Sessions run in long-lived server processes; shells survive app crashes and upgrades.
- **Configurable Status Bar** — Per-session status bar showing git branch, CPU/memory graphs, current directory, hostname, or custom Python API components.
- **Triggers** — Regex patterns that fire actions on match: highlight text, run commands, send notifications, set marks, or invoke Python scripts.
- **Smart Selection** — Quad-click selects semantic objects (URLs, file paths, emails, quoted strings); Cmd-click to open.
- **Copy Mode** — Vim-like keyboard selection that works with marks to jump between command prompts.
- **Instant Replay** — Scrub backward through terminal history with timestamps.
- **Python Scripting API** — Full automation via Python: custom status bar components, triggers, menu items, or new features.
- **Open Quickly** — `⌘⇧O` searches across all sessions by tab title, command, hostname, directory, or badge.

---

### Artifacts boundaries

Artifacts follows the current local session's longest matching project root, or its local working directory when no project matches. Managed copies live in `~/Library/Application Support/2041/Artifacts/<workspace-hash>/`, separate from the project Files Rail. Renaming or moving a shelf file preserves its managed payload path. Remove is reversible and retains payloads for existing references; it is not secure deletion or disk reclamation. Copies do not synchronize with originals.

**Native text creation and shared folders (local source checkpoint, not installed):** the icon-only **New Markdown** and **New Text** controls open native filename/content/destination sheets. They create up to 512 KiB of UTF-8 text, including empty files, without overwriting or silently suffixing existing names; a failed Create retains the draft. Managed documents publish through `ArtifactStore`; existing managed editing is not included. Tooltips and accessibility labels retain the full action names.

The backing picker offers **Set up shared folder…** for the current project's real `ROOT/Coms/`, confirmed with both paths before writing. This explicitly links real project files; it does not convert any managed folder named Coms or make generated snapshots writable. **Copy collaboration reference** includes project root, mailbox and backing type; each agent must verify its own access and use project root for `--root`. Setup/copy do not activate agents, edit instruction files or send prompts. **Remove link** removes metadata only and leaves real files intact. Project files refresh on entry, Refresh and app reactivation; the one-level listing reports omissions/truncation and unavailable directories. Managed import/rename/move/removal/TeX actions are not extended into this backing. There is no daemon, watcher, bidirectional synchronization or managed Undo for external files. Run `bash tools/test_artifact_authoring.sh` for isolated filesystem/store/native acceptance. Actual two-agent and installed-app acceptance remain open. See [the approved brief and current proof boundary](docs/plans/ARTIFACT_AUTHORING_AND_COLLABORATION.md). Chief subsequently authorized commit/push and installation/relaunch, superseding the earlier no-relaunch restriction for that deployment. The source checkpoint is not an installation receipt; verify the separately recorded built/installed identity.

**Preview chrome:** Artifacts can be dragged to the same 1600-point / 82%-of-window ceiling as Web/Design, while retaining its compact minimum. File type/size captions use 10-point secondary text; BIB previews omit that caption entirely. Image cards show their image and format/size, with filenames retained in hover/accessibility instead of on the card. Source-set actions use a labeled/accessible Phosphor Light icon.

**Copy path:** a file context menu copies its managed absolute path, including files inside folders. A folder context menu copies a stable **live folder view**, not a frozen export or the workspace storage root. Imports, renames, moves, removal and Undo in Artifacts update the same folder path; the requested view persists across reopening. Synchronization is **Artifacts → read-only folder view**: Finder edits and changes to original imported files do not synchronize back. Copying a path never inserts or sends a prompt. First folder use asks permission to enable manifest format 3; quit older app instances first, because older builds cannot open that workspace's Artifacts afterward. No downgrade is provided. Limits and canonical-state backup details are in the integration handoff below.

**Non-GUI folder import:** from this checkout, run `bash tools/artifacts-import --workspace "/absolute/workspace-selected-in-2041" --destination "$copied_folder_path" -- "/absolute/source/file.md" ...`. The workspace is the project root selected by Artifacts (or its fallback local working directory), not necessarily the source directory. The command validates the copied path against that workspace’s store and current folder UUID, then calls the same canonical importer as native Import. Never write into `live-folders/current` or a generation. It returns a JSON receipt on stdout: exit **0** means every file imported; **1** means operation rejection/rollback; **2** means invalid invocation. All files get an imported or failed result; there is no silent skipping. Any name collision rejects the **entire batch**, without overwrite or automatic rename, so relative filenames stay intact. Native Import retains its existing suffix-on-collision behavior. Directories, leaf symlinks, non-regular files, non-local/relative/traversing paths and filenames requiring normalization are rejected. `--storage-base` explicitly selects an alternate base for isolated fixtures; it does not infer a workspace from a hash. The launcher needs the local Xcode Swift toolchain and compiles current shared sources on each call, with no dependency downloads or app launch. An already-open shelf may need a workspace switch to refresh after an external import. The command is usable without an app rebuild; the updated copy-action help is source-only until a new app build is installed. Run `bash tools/test_artifact_import.sh` for real command-process acceptance; see the integration handoff for examples, receipt semantics and limits.

Markdown opens in read-only **Preview**, with an eye/code **Source / Preview** toggle. The locally bundled Markdown-it/KaTeX reader omits metadata comments from prose while preserving code examples and the unchanged source bytes. Other supported text starts in Source. **TeX PDF compilation (source checkpoint; installed-app qualification is separate):** import a main `.tex` and its `.bib`/other companions, select them through the **Sources icon**, then press **Preview PDF**. A private snapshot preserves original filenames; an offline, contained Tectonic job runs TeX/BibTeX passes and displays the resulting PDF through PDFKit. **Recompile**, **Cancel**, **Source** and **Compilation log…** keep execution explicit. After first-use consent to storage format 4, successful compilation publishes one generated PDF beside its main source in the logical Artifacts folder. Reopening reads the saved result without compiling; failed recompiles keep the previous PDF, with changed-source/failed-attempt warnings retained. The icon-only **Download PDF** action exports the displayed saved revision through the native Save dialog without recompiling. Immutable revision paths are retained within a 256 MiB / 1024-revision workspace budget; reaching the budget blocks publication rather than silently deleting exposed paths. Older builds cannot open format 4; no downgrade or automatic purge is supplied. See [the generated-PDF contract](docs/plans/ARTIFACT_GENERATED_PDF.md). This replaces the user-facing TeX-expression preview. The bundled worker, local Tectonic and already-cached packages/styles are required; nothing is installed or fetched automatically. Missing resources and BibTeX errors are reported rather than mislabeled as success. Initial support is flat source sets and Tectonic-compatible documents, not full Overleaf/LuaLaTeX/Biber compatibility. See [the compilation contract](docs/plans/ARTIFACT_TEX_COMPILATION.md). The Markdown reader disables document-provided HTML/scripts, remote images and link navigation. Text previews are limited to 512 KB; image previews are bounded thumbnails; PDFs use PDFKit. Unknown formats remain stored and referenceable without claiming preview support. Favorites change navigation ordering only.

**Paper source sets:** import the TeX and bibliography files, open the TeX artifact, then use the **Sources icon → Choose companion files…**. Save an explicit association to existing workspace files. **Add source-set paths to prompt** references the main file and its selected companions together; the ordinary add-paths icon still references one file. **Bibliography check…** checks literal `\addbibresource{…}` / `\bibliography{…}` filenames against selected stored names, reports missing/ambiguous names, and leaves macros, directory layouts and options unresolved. It checks the main document only, not citation keys or compilation. Files retain separate managed directories. Explicit PDF compilation copies only the chosen files into an ephemeral sibling-file input snapshot; it never moves the managed originals. Associations survive rename/move and removal/Undo. Shelves with associations use manifest format 2 unless live folder views have enabled format 3; older builds refuse unsupported formats rather than discard their relationships.

**Add paths to prompt** inserts escaped local paths through the current agent session's paste API, without a newline. This is not rich attachment admission or proof that the receiving model read a file. Ordinary terminal file drops keep their existing behavior. No separate Twin-Sparrow code was changed for this fallback.

Run the full storage/offscreen AppKit/WebKit/renderer/source-boundary harness with `bash tools/test_artifacts.sh`. For live-folder and clipboard acceptance without opening rendered documents, use `bash tools/test_artifacts.sh --live-folders-only`; it includes storage, source-set, live-folder, native clipboard and JS source/asset checks. Neither command launches 2041 or establishes installed-app or real-TUI end-to-end behavior. See [Artifacts integration and verification](docs/handoffs/2041-artifacts-integration.md) for the implementation boundary and remaining runtime checks.

## Installation

### Build from Source

Aurelian is not distributed as a signed binary — build it from source.

> **Note:** Development builds may be less stable than a tagged release.

#### Prerequisites

No manual prerequisites. `make setup` installs [Homebrew](https://brew.sh/), Xcode, Rust, and all other dependencies, prompting for confirmation before each privileged step.

#### Clone

```bash
git clone https://github.com/Lesz-Xi/Aurelian.git
cd Aurelian
```

#### Setup (first time)

```bash
make setup
```

`make setup` is interactive and prompts for confirmation before any privileged or security-sensitive operation. It performs the following steps:

- **Homebrew** — Installs [Homebrew](https://brew.sh/) via its official install script if not already present. Prompts before running the installer (which requires sudo).
- **Xcode** — If no Xcode is selected via `xcode-select`, installs [xcodes](https://github.com/XcodesOrg/xcodes) (via Homebrew) and [aria2](https://aria2.github.io/) (for faster downloads), then either selects an existing `/Applications/Xcode*.app` or downloads the latest Xcode automatically. Prompts before running `sudo xcode-select` and before accepting the Xcode license.
- **Rust** — Installs [rustup](https://rustup.rs) via the official `curl | sh` installer if not already present. Prompts before executing the script.
- **Homebrew packages** — Installs cmake, pkg-config, automake, perl, and python3 if missing.
- **SF Symbols** — Installs the SF Symbols cask (a `.pkg` installer requiring sudo). Prompts before attempting the install; continues without it if declined.
- **Python/Rust packages** — Installs pyobjc (via pip) and cbindgen (via cargo) if not already present.
- **Submodules and toolchains** — Initializes git submodules, adds the x86_64 Rust target, and downloads the Metal toolchain.

To skip all confirmation prompts, use `make dangerous-setup` instead.

After setup, compile native dependencies and build:

```bash
make paranoid-deps   # compile OpenSSL, libsixel, libgit2, Sparkle, etc. (sandboxed)
make                 # build Aurelian
```

Re-run `make paranoid-deps` whenever your active Xcode version changes — the file `last-xcode-version` tracks which version was last used.

If your Xcode version differs from the one committed in `last-xcode-version`, suppress the noise without committing your local version:

```bash
git update-index --skip-worktree last-xcode-version
```

To undo: `git update-index --no-skip-worktree last-xcode-version`

#### Build

```bash
make Development
```

#### Run

```bash
make run
```

#### Architecture

Builds target your native architecture by default. To produce a universal (arm64 + x86_64) binary:

```bash
UNIVERSAL=1 make Development
```

#### Code signing

Code signing is disabled by default to keep contributor builds simple. To enable it with your own signing identity:

```bash
SIGNED=1 make Development
```

#### Building in Xcode

1. Complete the **Clone** and **Setup** steps above.
2. Configure code signing with your team ID:

   ```bash
   tools/set_team_id.sh YOUR_TEAM_ID
   ```

   This script updates `DEVELOPMENT_TEAM` in all Xcode project files (Aurelian and its dependencies like Sparkle, SwiftyMarkdown, etc.) so code signing works with your identity.

   **To find your team ID:** Open Keychain Access, find your "Apple Development" or "Developer ID" certificate, and look for the 10-character string in parentheses (e.g., "H7V7XYVQ7D").

   **No Developer account?** Skip this step and select "Sign to Run Locally" in Xcode's Signing & Capabilities tab.

3. Open `iTerm2.xcodeproj` in Xcode.
4. Edit Scheme (`⌘<`) and set Build Configuration to **Development**.
5. Press `⌘R` to build and run.

---

## Architecture Notes

The Xcode project, target names, and several internal file/class names (`iTerm2.xcodeproj`, `iTermRootTerminalView`, etc.) are unchanged from upstream to keep the diff against iTerm2 reviewable and the Swift/ObjC module boundary stable. The product itself — `Aurelian.app`, bundle id `com.aurelian.terminal`, executable `Aurelian` — is fully rebranded and independently identified by macOS (distinct from any iTerm2 install, with its own preferences domain and no auto-update path back to upstream).

---

## Bug Reports & Issues

File issues against this fork at **[github.com/Lesz-Xi/Aurelian/issues](https://github.com/Lesz-Xi/Aurelian/issues)**.

For issues in the underlying terminal engine unrelated to the workspace layer, check whether they reproduce in upstream iTerm2 first — see [iterm2.com/bugs](https://iterm2.com/bugs) and the [iTerm2 issue tracker](https://gitlab.com/gnachman/iterm2/issues).

---

## License

Aurelian is a derivative work of [iTerm2](https://iterm2.com) and is distributed under the same license: **GPLv2 or later** (see [LICENSE](LICENSE) and [COPYING](COPYING)). Because iTerm2 depends on Apache 2.0-licensed components, the license is effectively GPLv3 in practice.

This is inherited, not optional — GPL is copyleft, and a fork cannot relicense code it doesn't hold copyright over. Original copyright notices in individual source files are preserved as required by the license.

---

## Attribution

Aurelian is a fork maintained by **[Rhine Lesther Tague](https://github.com/Lesz-Xi)**, built on the terminal engine of **iTerm2** by [George Nachman](https://github.com/gnachman) and [contributors](https://github.com/gnachman/iTerm2/graphs/contributors).

<div align="center">

**Aurelian** — a workspace, not just a terminal

</div>
