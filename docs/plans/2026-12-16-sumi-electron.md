# Spec and plan: Sumi on Electron

Date: 2026-12-16

Status: Chief decided the direction on 2026-12-16 (§5): no Electron yet. Sumi's interface becomes one web page per window behind one typed bridge, still hosted natively, with iTerm2 as the terminal; Electron waits behind three triggers. Phase 0 is measured (§6). It found that WebKit isn't where the weight is: idle agent sessions are, and the iTerm2 machinery each chat tab is built from. Nothing else is built.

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
- **Accepted when:** the numbers and how they were taken are in this document. **Done: §6.**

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

---

## 5. Decided by Chief (2026-12-16)

After the tradeoff brief, Chief agreed: the spec chose the right shape (one web app per window, with native code only where the Mac does it better), but the host came too soon.

- **One page per window** draws Sumi's interface: chat, sidebar, Document and Settings, mounted as modules (§2.2). It sits behind one typed bridge, `window.sumi.*`, with an adapter for each host: WebKit's message handlers today, Electron's bridge if it is ever chosen.
- **Product logic moves to TypeScript**, in the page or the agent host. Swift keeps only what the Mac must do: windows, the terminal, shells, files, the Dock and notifications.
- **The terminal stays iTerm2**, coloured from `tokens.css`.
- **Electron waits behind three triggers**, any one of which reopens it:
  1. one page per window still misses the targets;
  2. Chief decides the iTerm2 fork itself is the burden;
  3. Sumi needs to run somewhere other than a Mac.

  Phase 1, the spike, stays as written for that case.

## 6. Phase 0, measured (2026-12-16)

**In one line:** Sumi's interface is already lighter than Conductor's, and WebKit isn't where its weight is. The weight is the agent session every open chat starts, and the iTerm2 terminal session each chat tab is built as.

### How it was measured

- **The build:** a Development build of `main` plus the probe below. Every run was a separate instance on its own suite (`-suite sumi-check -NSAppSleepDisabled YES`), launched in the background, never activated, and removed afterwards.
- **The probe:** `iTermSumiTiming` (`sources/Browser/Chat/iTermSumiTiming.swift`). It is off unless a launch's own arguments carry `-SumiTimingLog <file>`. Then it writes wall-clock marks:
  - `app.launched`;
  - `chat.asked`, when `notifyutil -p sumi.timing.<pid>.newchat` asks for a chat through the menu's own action, as ⌘T does, without the keyboard;
  - `chat.page`, when the chat's page handler is made;
  - `chat.ready`, when the page's script has run;
  - `chat.booted`, when the boot call has been applied, at which point the chat can be typed in;
  - `chat.painted`, two frames later. If the window can't be seen, no frame comes, and the mark gives up after 2 s and says so.
- **The tool:** `tools/sumi-measure.swift` reads from outside and changes nothing.
  - `launch` opens the app and times its first window.
  - `family` lists every process an app answers for: what macOS holds it responsible for (WebKit's and Electron's helpers) and its descendants (the agent host and its agents). It reports each one's footprint (the memory Activity Monitor shows) and its CPU over a window of time.
- **Profiles** came from `sample`, attached before the chat was asked for.
- **The workload** is the acceptance test's, with no chat working: one window holding three chats in a plain folder, two terminals and one Document, plus the sidebar.

### New chat, from asking to a chat you can type in

| From the request to… | Median | Range (n = 10) |
|---|---|---|
| the page handler exists (native work) | **383 ms** | 326–759 |
| the page's script has run | 470 ms | 419–890 |
| **booted: the chat can be typed in** | **490 ms** | 435–907 |
| painted (the 7 samples whose window could be seen) | 525 ms | 465–571 |

- **Split by stage:**
  - native work before the page exists: 383 ms (78%);
  - WebKit loading and running the page: 88 ms;
  - applying the boot: 17 ms;
  - the first frame: 36 ms.
- **Where the native time goes.** One new chat was profiled. Sampling slows the app, so these are shares of 399 ms of main-thread work:
  - **~29%, turning call stacks into text for logging.** `-[PTYSession setIsDivorced:withDecree:]` and `ProfileModel` format `[NSThread callStackSymbols]` on every profile change, and `backtrace_symbols` → `dladdr` is the cost. iTerm2 does this unconditionally. A release build with fewer symbols may pay less; that wasn't measured.
  - **~47%, iTerm2's tab machinery around a chat.** A chat tab is a full terminal session whose content happens to be a browser. Opening one resizes split views and a terminal grid (`VT100Screen setSize:`), creates a Metal renderer, loads a find view from a nib, and runs `updateWorkspaceRail` three times.
  - **~11%, iTerm2's own browser scripts.** The find and copy-mode scripts are prepared from templates for every chat's web view.

### Memory, with the workload open and idle (20 s to settle; CPU over 10 s)

| Part | Processes | Footprint | Share | CPU |
|---|---|---|---|---|
| **3 agent sessions** (Twin-Sparrow `pi`, each with its own MCP servers: `rea`, `reducto` via `uv` and Python, `paper`) | 15 | 1,516 MB | 72% | ~0% |
| App (iTerm2 and Sumi's native code) | 1 | 405 MB | 19% | 8.3% |
| WebKit: 4 pages, plus GPU and network | 6 | 122 MB | 6% | 1.3% |
| Agent host | 1 | 35 MB | 2% | 0% |
| Others (shells, helpers) | 7 | 33 MB | 2% | 0% |
| **Total** | **30** | **2,111 MB** | | |

- **Every chat whose page opens starts its agent at once,** with every configured MCP server, even when no message is ever sent. That's the `startIfNeeded()` in the chat handler's `ready()`.
  - One session cost 505–725 MB across three readings; under memory pressure Node gives memory back between readings.
  - A closed chat's agent ended about 4 s later, every time (8 of 8).
- **Restored tabs load lazily.** After a restart the same window had all 6 tabs, but only the selected chat had loaded, with one agent. The instance held 1,373 MB:
  - the agent session, 725 MB (53%);
  - the app, 478 MB (35%);
  - WebKit, 95 MB (7%).
- **WebKit stays small.** Each chat page's content process held about 25–50 MB, and the shared GPU and network processes about 25 MB.
- **The app process's own CPU was 8.3% while idle with its window in view,** and 1.3% when it couldn't be seen. That is worth a look, and wasn't followed up here.

### Startup, restoring the workload (warm; n = 2)

| From the process starting to… | Run 1 | Run 2 |
|---|---|---|
| the app finished launching | 814 ms | 886 ms |
| its window exists | 996 ms | 1,057 ms |
| the restored chat's page exists | 2,538 ms | 2,741 ms |
| **that chat can be typed in** | **2,679 ms** | **2,911 ms** |

- **An unexplained gap.** About 1.6 s passes between the window appearing and the chat's page being made. It wasn't profiled.
- **No window on a fresh launch.** A fresh suite launched in the background opens no window at all.

### Conductor, for reference

Measured at the same hour with the same tool. It runs its own workload, this session included, and couldn't be relaunched, so it isn't a like-for-like comparison.

- **Total:** 3,818 MB in 34 processes.
- **Interface:** 1,322 MB:
  - Chromium's renderer, 1,067 MB (it held 1,402 MB an hour earlier, and 732 MB in the morning, §0);
  - GPU, 114 MB;
  - main, 115 MB.
- **Server and runtime:** 698 MB.
- **Agents and their tools:** 1,798 MB.

Sumi's interface for the workload (the app plus WebKit) is **527 MB**, against Conductor's **1,322 MB**.

### What it means for the decision

- **Fact:** WebKit is 6–7% of Sumi's memory and about a quarter of new-chat latency (the page loading, the boot and the first frame: 141 of 525 ms). Most of Sumi's weight is elsewhere:
  - idle agent sessions, 53–72% of its memory;
  - native work before a chat's page exists, 78% of new-chat latency.
- **Inference:** one page per window would save about 25–50 MB and under ~100 ms per chat. That is real, but it isn't where "heavy" comes from. An Electron Sumi would hold more for its interface, not less (Conductor's renderer alone is 0.7–1.4 GB). Any host would run the same agents.
- **Not measured:**
  - a chat working (no model was run);
  - key-to-glyph latency in a terminal (the terminal stays iTerm2);
  - a truly cold start (no cache purge);
  - a release build.

### Next, ranked by what it gains for what it costs

1. **Start a chat's agent when the chat needs it:** its first message, the model card, or a conversation already running. Not merely because its page opened. This saves about 0.5–0.7 GB per idle chat. *Chief to decide:* the agent's card then appears with the first message instead of on opening.
   - **Decided by Chief, and built (2026-12-16).** A chat with nothing behind it (no `resume`) starts its agent at its first message, when its model card opens, or on a restart. A conversation with something behind it still starts as its page opens, because the host can only send its history from a live session.
   - **Verified live:** three new chats booted with no agent host and no agent at all, at 824 MB for the instance (2,415 MB before). Opening the model card then started exactly one session, for that chat.
2. **Stop formatting call stacks on every profile change.** Keep the addresses, and turn them into text only when a decree is printed. A small diff in iTerm2's own code, saving about 30% of the native new-chat time in this build.
   - **Built (2026-12-16).** The three sites that ran on every profile change (a session's divorce decree, its divorce log, and `ProfileModel`'s bookmark log) now record return addresses with `+[NSThread it_callStackAddresses]`. A crash report's binary images and `atos` name the frames afterwards. The site that runs only once a divorce bug is detected keeps its symbols.
   - **Measured** the same way as above (n = 10). The build also has item 1, but that runs only after the page exists, so it can't shorten the native stage.
     - Native work before the page exists: **383 → 233 ms** (221–823).
     - Asking to typeable: **490 → 328 ms** (321–1,010).
     - A profile of one new chat no longer shows `backtrace_symbols` at all.
3. **A lighter chat tab:** no Metal renderer, no terminal grid resize and no find view for a Sumi page, and one rail update instead of three. Taken further, a chat tab that isn't a terminal session is the native form of what Electron would have bought.
   - **Built, 3a–3c (2026-12-16):**
     - 3a: a new tab updates the rail once, on the next turn, instead of three times. A tab chosen by itself still updates at once.
     - 3b: a browser profile is refused Metal from the start, not only once its session has become a browser.
     - 3c: a template's shared part (the common CSS and its includes) is expanded once per file; each session's keys are still filled on every call.
     - 3d (grid resize) and 3e (find view) were held, as planned.
   - **Measured** (n = 10, with items 1 and 2 in the build):
     - page script has run: 317 → **266 ms**;
     - typeable: 328 → **275 ms**.

     That makes it **490 → 275 ms** since Phase 0.
   - **The page didn't arrive sooner: 233 → 232 ms.** A profile of one new chat showed the main thread doing about half the work (no Metal renderer, no template expansion, and `becomeBrowser` down from ~190 to 30 samples). So this stage isn't bound by the main thread. The handler is made only when WebKit navigates the page, which needs a fresh content process. **A correction to the table above:** Phase 0's "native work before the page exists" was partly waiting for WebKit to launch that process, in parallel. That launch is now the floor of a new chat. Starting a content process ahead of time would hide it; one page per window would remove it.
   - **Checked:**
     - a chat tab is refused Metal and a terminal tab is still allowed it;
     - a chat selected at quit restores and boots;
     - chats open and close normally.
4. **Then measure again,** with the same probe and tool, and decide on one page per window by those numbers.

### Found while trying to warm a content process (2026-12-16)

- **Warming didn't help.**
  - Five new chats each were timed with and without WebKit's `_warmInitialProcess` (on the chats' process pool) a moment before: 228 against 238 ms to the page, and 278 against 282 ms to typeable, which is within the noise.
  - The call started no process at all, so this is no verdict on prewarming. Nothing was built on private API.
- **Closed chats leaked.** With 2 tabs open, a test instance held 14 web content processes (522 MB) that hadn't exited 90 s later. Its heap held 12 `PTYTab`s and 12 browser view controllers, managers and web views. There were two causes, both from the first Aurelian commit:
  1. **The workspace projection kept closing tabs.**
     - On closing, `willRemoveTabViewItem` updates the rail, and the rail's projection runs while the item is still in the tab view. It finds the tab in no workspace and moves its item to `_workspaceDetachedTabViewItems`, as if the tab belonged to a hidden workspace. Nothing ever took it out.
     - **Fixed:** the leaving item is removed from that list once the projection has run.
  2. **A browser tab's trigger handler held its view controller strongly.**
     - `iTermBrowserManager.delegate` is weak, but it copies itself into `iTermBrowserTriggerHandler.delegate`, which was strong. That made a cycle: controller → manager → trigger handler → controller.
     - **Fixed:** that delegate is weak too.
- **Measured.** One chat was opened, then six more opened and closed through the probe as ⌘W closes them. Closing from a debugger leaves autoreleased objects in a pool that never drains, which looks like a leak, so the probe now has a `closetab` notification too.

  | | `PTYTab`s alive (1 open) | Web content processes |
  |---|---|---|
  | neither fix | 12 | 14, 522 MB |
  | the projection fix only | **1** | 8, 489 MB |
  | the trigger handler fix only | 7 | **2, 70 MB** |
  | both | **1** | **2, 71 MB** |

  Each closed chat had kept roughly 25–110 MB of web content process, for as long as Sumi ran.

Not yet built: these are proposals.


## 7. One page per window: the spike, and the plan

### The spike (2026-12-16)

The probe's `reusechat` makes a new chat and loads it into the current chat tab's web view, whose content process is already running. That is a chat in a page that exists. The same instance alternated it with a new chat in a new tab, 8 of each:

| From asking to… | New tab (new process) | Same page (running process) |
|---|---|---|
| the page handler exists | 168 ms | **5 ms** |
| the chat can be typed in | 209 ms | **70 ms** |
| a frame is drawn | 237 ms | **101 ms** |

- **Fact:** about two-thirds of a new chat's wait is its tab's own page and process.
- **Inference:** mounting a chat into a loaded page would be faster than 70 ms, since this still reloads the whole page (markdown-it, the inline font, every script). But a new tab's own iTerm2 work comes on top. A realistic target for ⌘T to typeable is about 100 ms (275 ms today).
- **Memory:** one content process per window instead of one per chat, which saves about 25–50 MB for each chat after the first.

### The plan

One PR per stage, each measured with the probe, as above.

1. **The page, mountable.**
   - `sumiChatView()` becomes `mountChat(root, bridge)`. Its 13 ids become parts found inside `root`; the `body` and `html` classes it sets become classes on `root`; the CSS's 19 document-level rules are scoped to the chat's root.
   - The single-chat page mounts one chat and keeps `window.SumiChat` as it is, so nothing native changes.
   - **Acceptance:** captures of a chat, before and after, show no difference a person would point at, papers included. Every test passes.
   - **Built (2026-12-16).**
     - `mountChat(frame, bridge)` returns the chat's API. A `ChatFrame` gives the view what it took from the document: the root holding its parts (found by `data-part`), where its state classes and its look go, where outside clicks and keys are heard, the viewport's height, and its scrolling.
     - The `ChatBridge` carries what it posts.
     - Alone in its page, the chat gets `documentFrame()` and `webkitBridge()`, which behave exactly as before, and the host still calls `window.SumiChat`. Nothing native and no CSS changed.
     - **Verified:** a fresh chat, empty and then with its model card open (the card's list comes over the bridge), was captured at the same size in the builds before and after. The captures were identical, pixel for pixel (2200×1520, no channel differing). Node passes 414: one test pins the frame and bridge, and three pinned HTML patterns gained `data-part`.
2. **One typed bridge.**
   - A `SumiBridge` interface (`post(action)`, and the calls the page receives) with a WebKit adapter.
   - Every message names its chat and carries that chat's secret. The native side routes each message by chat to its handler.
   - Still one chat per page.
   - **Built (2026-12-16).**
     - The page's bridge carries its chat's id, and every message ends with `chat`, `action` and `sessionSecret`, after any payload, so no payload can claim another chat.
     - The host refuses a message unless both its id and its secret are this chat's, before any action.
     - The host calls the chat as `window.SumiChats[chatID]`, not a one-chat global.
     - Routing among several chats in a page is left to stage 3, which is the first stage with more than one. Until then each page's own message handler is its route.
     - **Verified:**
       - Captures of a chat, empty and with its model card open, matched those before the stages, pixel for pixel, in 4 of 6 captures over three runs. One run drew the composer without its placeholder: the page itself had it set, in grey, with the font loaded, and three later captures of that same window matched exactly, so it was a capture taken before the box repainted. One card capture differed faintly inside the model list (at most 17 of 255 per channel), as a pointer hovering there would.
       - Live, with the page's real secret: a message with another chat's id was refused, as was one with no id; with its own id it was taken.
       - Node 415 pass; ModernTests 2,625 run, 0 failures.
3. **One page per window.**
   - Each window owns one page in one web view, and the chats in its tabs mount into it.
   - Selecting a chat tab moves that web view into the tab and shows its chat. Hidden chats stay mounted, so they keep their scroll and drafts, up to a limit, past which the least recent is unmounted.
   - A chat tab stops making a web view of its own.
   - **Kill criterion:** ⌘T to typeable ≤ ~100 ms, and memory for each extra chat ≤ ~10 MB. If not, stage 3 is reverted. Stages 1–2 stay, because Electron or any other host needs them too.
   - **Stage 3.1, built and measured (2026-12-16): the window's page, before any tab uses it.**
     - **The page.** `iterm2-about:chats?window=<uuid>` serves `chats.html`: the chat's head, markup and scripts are shared includes now, so a chat alone and a window's chats are drawn by the same files. A shell, `window.SumiShell`, mounts each chat from a template, strips the copy's ids, and shows one chat at a time. The chat shown hears the keys and clicks, carries its state onto `body`, and keeps where each chat was scrolled.
     - **The router.** `iTermBrowserChatsPageHandler` mounts chats once the shell has said `shell.ready` with the page's own secret, passing each chat its own secret. It routes every other message to the chat it names, whose handler still checks that chat's id and secret. The template loader now expands an include's includes, a few levels deep; only the new files nest.
     - **Measured** (the probe's `shell` and `shellchat`; 5 chats mounted, one at a time, in a test instance):
       - asking for a chat to typeable: **18 ms** median (13–23), where a tab of its own takes 209–275 ms;
       - the window's page held 87.7 MB with one chat and 88.9 MB with five: **about 0.3 MB per extra chat**, where a tab of its own costs about 25–50 MB.

       Both are well inside the kill criterion.
     - **Not measured:** frames. The test window wasn't treated as on screen at the time (an ordinary chat tab in it said `hidden` too), so no frame was drawn. "Typeable" doesn't depend on that.
     - **Checked:** an ordinary chat tab is unchanged, pixel for pixel, empty and with its model card open. Node passes 416; ModernTests ran 2,625, 0 failures.
   - **Stage 3.2, next: tabs use the window's page.**
     - A window owns one host: its chats page in one browser controller. A chat tab's session no longer builds a controller of its own (`PTYSession.becomeBrowser`); the host's view is installed in the selected chat's `SessionView` without owning it, and that chat is shown.
     - The tab's identity comes from its profile's `KEY_INITIAL_URL` (`workspaceSumiPageURLStringForSession`), so the sidebar, status and reveal keep working.
     - Closing unmounts that one chat (`terminateBrowser`). Focus, the split move and the title each need their own path.
     - Restoration is unchanged, because tabs stay browser-profile sessions.
4. **The sidebar and Document tabs join the page.** Only once stage 3 holds.

### Risks, named before building

- **One crash blanks a window.** A page that crashes blanks every chat in its window, where today it blanks one. Recovery reloads the page and remounts the chats; their state is in the agent host and on disk.
- **One origin.** Chats in one page share an origin, so one chat's script could post as another. Every chat is Sumi's own code drawing agent output through the sanitising Markdown renderer. Per-chat secrets keep messages honest, though not against a script that already runs in the page. This is the trade for one process.
- **Moving the web view.** Moving a web view between tabs must keep focus, IME composition, find and the scroll position. Stage 3 checks each.
- **Restoration and the sidebar's tab rows** must not change. Tabs stay iTerm2 tabs, and only their content is shared.
