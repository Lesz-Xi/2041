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

- **Workspace Rail** (`⌘B`) — a native left-hand sidebar that groups sessions by *kind* (Shell, Agent, Browser, Canvas) rather than by window. Each branch tracks live state (idle / running / needs-attention / ended) and a single `+` menu spawns any kind directly into a workspace.
- **Sidecar** — a right-hand contextual panel with four modes: **Context** (the source driving the current session), **Files** (a live directory tree with modern browsing, right-click actions, and kind-aware glyphs), **Web** (the sole browsing surface — see below), and **Palette**. It docks alongside the terminal or expands to a full-width overlay for markdown/canvas previews.

Browsing is consolidated entirely into the Sidecar's Web mode. There is no main-view browser tab: bookmarks, history, and settings are backed by a shared `BrowserDatabase` and surfaced through the Sidecar's own menu, so the terminal's tab strip stays reserved for shells, agents, and canvases.

Aurelian keeps iTerm2's Python scripting API, trigger system, and profile model intact — the workspace layer is additive, not a replacement for the underlying terminal engine.

### Key Features

**Workspace architecture**
- **Workspace Rail** — left-hand navigation grouped by session kind, with live status indicators and a unified "new branch" menu (Shell / Agent / Browser / Canvas).
- **Sidecar** — Context / Files / Web / Palette in one dockable or overlay panel, GPU-composited for smooth resize and scroll.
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
