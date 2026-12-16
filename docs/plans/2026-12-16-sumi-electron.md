# Spec and plan: Sumi on Electron

Date: 2026-12-16

Status: a proposal for Chief to decide. Nothing is built. Phase 0 measures, and Phase 1 is a spike with a kill criterion; everything after it waits on that result.

Asked by Chief: "turn our Sumi application into an Electron architecture (same from Conductor, which is less heavy, responsive and such) without losing the quality and aesthetic theme of our Sumi."

---

## 0. Evidence

**Facts** (read on this Mac, 2026-12-16):

- **Conductor 0.104.3 is Electron.**
  - The bundle has `Electron Framework.framework`, `app.asar` and the Renderer, GPU and Plugin helpers.
  - Beside it there's a separate 31 MB Mach-O, `conductor-native-server`, and a runtime with a control plane.
  - The app is 589 MB on disk.
- **What Conductor says it gained** (Chief's screenshot of its announcement): it "rebuilt the frontend in Electron and kept the Rust local server". Opening a workspace is 71% faster, startup to render is 4.6× faster, it uses 35% less RAM, and the download is 500 MB instead of ~200 MB.
  - Those gains are measured against **its own earlier frontend**, which ran in the system's web view, not against a native app.
- **Conductor's memory, now:** its Electron processes hold about **930 MB** resident: the renderer 732 MB, main 121, GPU 45, utility 30. With its runtime and one Claude agent, the app holds about 1.9 GB.
- **Sumi today** is an iTerm2 fork:
  - About **650,000 lines** of Objective-C and Swift: terminal emulation, the Metal renderer, windows, tabs, splits, profiles, tmux, triggers and scripting.
  - Sumi's own surfaces are **already web pages in WKWebView**: the chat, the sidebar, the Document tab and Settings' pages. Under `sources/Browser` there are about 21,500 lines of TypeScript, CSS and HTML, some of them iTerm2's own browser features.
  - Sumi's native glue (the rail, the chat and Document handlers, Rooms, attention) is about 17,000 lines.
  - **The agent host is already Node** (TypeScript, 3,200 lines) in its own process.

**Inference:**
- Sumi's weight has never been measured. It could come from three places:
  1. iTerm2's own cost per window and per session;
  2. one WebKit content process for each web page (every chat and Document tab, plus the sidebar);
  3. the bridge between native code and the pages.
- Conductor's gain came from replacing **WebKit** with **Chromium** for its UI, and Sumi's pages run in WebKit too. But Sumi's terminals aren't web at all: they are iTerm2.

**Hypothesis**, which Phase 0 and Phase 1 test:
- one Chromium renderer drawing the whole window is lighter and quicker than a native window holding several WKWebViews;
- `xterm.js` with its WebGL renderer is good enough for Sumi's terminals.

---

## 1. The decision

- **Inherited representation.**
  - The request reads it as "a framework swap: Electron instead of AppKit, as Conductor did".
  - But Conductor swapped one web engine for another and kept its native server.
  - For Sumi, almost all the native code is the terminal. Going to Electron means **replacing iTerm2's terminal**, not repackaging Sumi.
- **What changes for Chief.**
  - The window is there the moment Sumi opens.
  - Three agents working and two terminals open don't make typing or scrolling lag.
  - The window looks exactly as it does today: ink, Newsreader, the hairlines, the grain.
- **The real object.** The window's responsiveness under real work, drawn by **one renderer in one design language**. Electron is a means; the object is a single surface where the chat, the terminal and the document are the same kind of thing.
- **The representation.** Sumi becomes **one web app with native organs**:
  - one Chromium renderer per window draws everything: the rail, the sidebar, the tabs, the chat, Documents, Settings and the terminals (`xterm.js`);
  - Node does the work: the agent host as it is today, and the shells (`node-pty`);
  - native code stays only where the web can't reach.

  iTerm2's engine doesn't come along.
- **Product soul.** *One window, one renderer: chats, terminals and documents drawn the same way, light enough to open at once.*
- **Cuts.** iTerm2 features Sumi wouldn't carry, which is Chief's list to confirm (§4):
  - tmux integration (`-CC`);
  - the Python API and AppleScript;
  - triggers;
  - the hotkey window;
  - Instant Replay;
  - most of the profile editor;
  - the general web browser (Sumi pages only);
  - the Metal renderer;
  - inline images (sixel, Kitty), until there is a need.
- **Kept:**
  - true colour;
  - shell integration's folder (OSC 7) and prompt marks (OSC 133);
  - OSC 21337, which is how an agent in a terminal reports its state to the sidebar;
  - copy and paste, find, links, font and ligatures;
  - restoring a window's tabs and folders. Processes can't be restored.
- **Integrations.**
  - The agent host stops being a child the app spawns. It becomes Electron's utility process, with the same code and the same commands.
  - `chat.ts`, `sidebar.ts` and the Document page move over with their DOM and CSS. Only their bridge changes: `window.webkit.messageHandlers` becomes a typed `contextBridge`.
  - `tokens.css` stays the one source of the design.
- **Tradeoff.**
  - **Terminal fidelity:** `xterm.js` is good, but iTerm2 has twenty years of edge cases.
  - **Chromium's floor:** Conductor's renderer alone holds 732 MB, so a lighter result isn't guaranteed. It must be measured (Phase 1).
  - **The bundle:** it grows by about 300 MB.
  - **Upstream:** Sumi leaves the iTerm2 fork and its updates.
  - **The rewrite:** about 17,000 lines of Sumi's native glue, and the parts of `PseudoTerminal` Sumi relies on, are rewritten as web and Node.
- **Acceptance test.** Measured on this Mac, with the same workload for both the native and the Electron Sumi: one window, three chats (one working), two terminals and one Document tab.
  1. Cold start to first paint, and to the first keystroke echoed in a terminal, is **faster** than today.
  2. Resident memory, across all of Sumi's processes, WebKit's included, is **lower** than today.
  3. Key-to-glyph latency in a terminal, under `yes` in another tab, is **no worse** than today's by more than 5 ms (p95).
  4. The chat, the sidebar and a Document tab, captured at the same size, show no difference a person would point at. Newsreader, the hairlines and the grain look the same.
  5. Every acceptance test in `2026-12-15-chat-mode.md` §1 passes.
- **Next move.** Phase 0: measure today's Sumi, so the decision rests on numbers rather than on Conductor's.

---

## 2. Spec

### 2.1 Processes

| Process | Holds | Today |
|---|---|---|
| **Main** (Electron) | windows, menus, keys, the Dock badge, notifications, the IPC router, settings and chat records on disk, restoring | AppKit, `PseudoTerminal`, `iTermController` |
| **Renderer**, one per window | the whole UI: the rail, the sidebar, tabs and splits, chat, Document, Settings and terminals | native chrome, plus one WKWebView per page |
| **Agent host** (a utility process) | `agent-host/src` unchanged: Twin-Sparrow, Claude and Codex | a Node child the app spawns |
| **PTY host** (a utility process) | `node-pty` shells, one per terminal tab; a crash here doesn't take the agents down | iTerm2's server |

### 2.2 The renderer

- **One document per window.** Pages become modules: `mountChat(el, bridge)`, `mountSidebar(el, bridge)`, `mountDocument(el, bridge)`. Each keeps its DOM and CSS, so its look survives unchanged. A tab is a mounted module, not a separate web view. That saves a process per tab, which is the part of Conductor's gain that applies here.
- **No framework is required.** Today's pages are plain TypeScript with `tsc`, and they stay so unless Phase 2 shows a need (§4).
- **Terminals:** `xterm.js` with the WebGL, fit, unicode11, web-links, search and serialize add-ons. OSC 7, 133 and 21337 are read through xterm's parser hooks.
- **The bridge:** a preload exposes a typed API (`window.sumi.chat.send`, …) through `contextBridge`. Every message is validated as `parseCommand` validates the host's.

### 2.3 Security

- `contextIsolation: true`, `sandbox: true` and `nodeIntegration: false` for every renderer.
- A strict CSP, no remote content, and navigation refused.
- Agents keep their own sign-in, as today: Sumi reads none of `~/.claude`, `~/.codex` or Twin-Sparrow's auth.

### 2.4 The design, carried over

- `tokens.css` holds every colour, size and space. The Sumi theme (Light, Graphite and Carbon stay) and the Backgrounds come across as they are.
- Fonts are bundled (Geist, Newsreader).
- **To check in the spike:** WebKit and Chromium both draw text with Core Text on macOS, but antialiasing and the grain's SVG noise must be compared side by side.
- Transparency maps to `BrowserWindow`'s `vibrancy`. The title bar is `hiddenInset` with the traffic lights placed as today.

### 2.5 Data

- Chat records stay where they are (`Application Support/<suite>/Chats/<id>.json`), so existing chats open in the Electron Sumi.
- Settings move to one JSON file, read once from today's defaults to migrate them.

---

## 3. Plan

One PR each. Phase 1 decides whether Phases 2 to 5 happen.

### Phase 0: today's Sumi, measured

- **Workload:** the acceptance test's window (three chats, one working; two terminals; one Document tab).
- **Measured:**
  - cold start to first paint;
  - resident memory per process, WebKit content processes included;
  - process count;
  - key-to-glyph latency in a terminal;
  - CPU while idle and while an agent streams.
- Conductor is measured the same way, for reference.
- **Accepted when:** the numbers and how they were taken are in this document.

### Phase 1: the spike (time-boxed; may be thrown away)

- An Electron shell, in a new `electron/` folder, with:
  - one window;
  - the existing chat page, mounted through a bridge shim;
  - the agent host as a utility process;
  - one `xterm.js` terminal in a second tab.
- Measured exactly as in Phase 0.
- **Kill criterion:** if memory and startup aren't clearly better, or terminal latency is worse, Sumi stays native. The next step is then **native, consolidated**: one WKWebView per window hosting every Sumi page, loaded only when shown, measured again.

### Phase 2: the window

- The rail and the sidebar (`sidebar.ts`).
- Tabs of three kinds: chat, terminal and Document.
- Settings' pages, ⌘T, ⇧⌘T, ⇧⌘O and the menus.

### Phase 3: terminals for real

- Shell integration (folder, prompt marks, OSC 21337 into the sidebar's attention).
- Copy, paste, find and links.
- Font and ligatures.
- A small profile set.
- Open in terminal (the command typed, not run).

### Phase 4: the app

- Restoring windows, tabs and folders.
- The Dock badge and notifications.
- Rooms.
- Packaging, signing and updates.

### Phase 5: parity, then the switch

- Every acceptance test, in both plans, passes.
- A design diff of each surface against today's.
- Chief uses the Electron Sumi for a week before the native one is retired.

---

## 4. Chief's to decide

1. **Whether to run Phase 0 and the spike at all.** Without them this is a rewrite on Conductor's numbers.
2. **The cut list** in §1: which iTerm2 features you would miss.
3. **Where it lives:** a folder in this repo during the spike, then either this repo or a new one.
4. **The renderer:** plain TypeScript as today, or React if the window grows past what modules carry.
