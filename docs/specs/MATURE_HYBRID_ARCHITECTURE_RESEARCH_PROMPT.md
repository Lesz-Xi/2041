# Mature Hybrid Architecture — Gemini Research Prompt

> Copy-ready research brief for **Gemini 3.8 Flash** (or equivalent).
> **This file is a prompt, not a specification.** Do not treat it as approved architecture.
> **Do not implement.** Do not write the production spec in this pass.
> Target repo: `/Users/lesz/Developer/Aurelian_v2`
> Date of briefing: 2026-09-11
> Requested by: Chief
> Purpose: produce a **source-grounded research architecture framework** for making Aurelian a multi-session native workspace whose engine, GPU path, memory, and thread domains are mature enough to carry **N ≥ 10 resident sessions** without hitching. Parser/GPU cutover is a necessary *cut inside that framework*, not the whole object of design.

---

## How to use

1. Paste **§1 Copy-ready prompt** into Gemini 3.8 Flash as the system/user assignment.
2. Attach or open this file so Gemini also has **§2 Inventory** (facts already measured in-tree).
3. If Gemini can read the repo, it **must** verify every inventory claim against files before using it as load-bearing.
4. Expected return: one research-architecture document in the format of **§1.8**.
5. After Chief reviews that document, a later pass (not this one) may write `docs/specs/` production spec.

---

## 1. Copy-ready prompt

```markdown
You are a Senior Systems & macOS/Rust Architect doing **research architecture**, not implementation and not a production spec.

Product: **Aurelian** — a native macOS terminal + agentic workspace derived from iTerm2, repo `/Users/lesz/Developer/Aurelian_v2`. App product name is `2O41.app`. Hybrid engine lives in `rust_core/` as `libaurelian_core.dylib`, linked `@rpath`.

Your job is to produce an **architecturally matured framework**: the set of sources of truth, ownership seams, cutover states, failure domains, N-session operating model, and verification gates that a later spec can be written from **without re-litigating product soul**.

Parser/GPU cutover is **one necessary cut** inside that framework. It is not the assignment. A prompt that only answers “how do we skip `screen_char_t` and flip `AurelianEngineType`” has failed.

### 1.1 What “matured framework” means here

A framework, not a feature list. For every layer you must name:

1. **Object** — what the user-visible or runtime object actually is
2. **Source of truth** — which process/crate/class may mutate it
3. **Read models** — who may read it, on which thread, with which snapshot rule
4. **Seam** — the FFI / queue / generation / flag that crosses the boundary
5. **Failure domain** — what dies, degrades, or rolls back if this layer is wrong
6. **N=10 implication** — cost with ten resident sessions, one visible, one flooding
7. **Gate** — the measurement that would allow a later spec to freeze this layer

If you cannot fill those seven for a layer, mark it UNKNOWN. Do not fill with vibe.

### 1.2 Product operating model (do not replace this)

Chief’s bar is Warp-class **workspace sessions**, not a faster `yes` benchmark:

- Many PTYs stay **resident** (target **N ≥ 10**), grouped by project, switchable instantly.
- **One** terminal is typically visible and composited. The rest are alive.
- History can **restore** without replaying the shell (“Session Contents Restored” already exists in iTerm/Aurelian).
- Chrome (workspace rail, sidecar, titlebar, overlay scroller) must stay independent of PTY flood. Chrome polish for live-resize / light titlebar / overlay scroller was **already signed off** and is **out of scope**.
- Smoothness at N=10 is dominated by: background-session CPU, scrollback RAM, main-thread isolation, instant switch, no process-wide lock. Parser throughput is necessary for the **one hot session**, insufficient for the workspace.

Do not propose a new app shell, a web terminal, Electron, or replacing AppKit windowing.

### 1.3 Current hybrid state (Chief-supplied; verify in tree)

Treat these as hypotheses until you cite the file. They were true on 2026-09-11:

**Shipped (Phase 1–4, opt-in):**
- Cargo workspace: `rust_core/crates/{aurelian_core,aurelian_parser,aurelian_grid,aurelian_blocks}`
- Parser is **vte 0.15**, not a from-scratch VTE
- Cell is `#[repr(C)]` 16-byte `AurelianCell` (not packed; size assert in FFI)
- FFI: every export `catch_unwind`; Swift owns handle; Rust owns grid; `aurelian_engine_destroy`
- Concurrency: **`Mutex<EngineInner>`**, not lock-free. `feed_bytes` clones the visible grid into `Engine.snapshot`
- Per-session engine: `VT100ScreenMutableState.aurelianEngine`
- Dual-feed in `threadedReadTask:` is **synchronous** on the TaskNotifier/PTY thread despite a comment claiming it must not block: `NSData` copy + `[engine feed:]` **then** legacy `VT100Parser`
- Flag: `AurelianEngineType` 0=legacy, 1=shadow dual-parse, 2=hybrid Metal visible cells. Compiled default **0**. Live inspection used `defaults write Aurelian_v2 AurelianEngineType -int 2`
- Hybrid Metal visible rows: `AurelianMetalBridge.screenCharArray(forLine:)` copies Rust cells → `screen_char_t` via `AurelianCellConversion.m` (no `NSString`). Hooked from `iTermMetalPerFrameStateRow.m`
- `fillMetalBuffer` exists and is **not** the live row path
- Scrollback source of truth is still `LineBuffer`. Rust scrollback is uncompressed `VecDeque<Vec<Cell>>`
- OSC 133 maps to `ContextSessionActivityLog` (`Bash: <command>`) via `AurelianTerminalBlockAdapter`. Must **not** mint `ContextWorkRecord`s
- Measured: `cargo test` 21–23 passed; sustained `feed_bytes` **122.7 MB/s** vs spec target **450 MB/s** (explicitly not a Phase 2 gate)
- `ModernTests` TEST_HOST still looks for `iTerm2.app` (2O41 rebrand); dual-engine XCTest host is a known blocker
- rustc is at `$HOME/.cargo/bin`; `make aurelian_core` copies dylib to `ThirdParty/libaurelian_core/` with `@rpath`

**Explicitly deferred (do not sneak into “just do it”):**
- Phase 5 default cutover (`AurelianEngineType` compiled default remains 0)
- GPU shader path that skips CoreText atlas / `screen_char_t`
- zstd (or other) compressed scrollback
- Lock-free snapshot
- `ClaudeCodeHookEvent` as OSC 133 type
- Sidecar work-record minting from terminal commands

**Non-negotiables:**
- No big-bang replacement of VT100/LineBuffer/PTYTextView
- Zero panic across FFI
- Zero `NSString` / `NSAttributedString` on the cell hot path
- PTY ingest off main; main thread gets dirty/present only
- VoiceOver, fonts/shaping discovery, windowing, menus, splits stay AppKit
- Unrelated dirty work (sidebar CSS/JS, workspace rail experiments, `PTYSession.m` / `PseudoTerminal.m` unrelated diffs) must not be mixed into engine work
- Do not flip compiled default off 0 in this research, and do not recommend flipping it without a measurement gate

### 1.4 Research object

Design the **runtime architecture** that lets Aurelian:

- Keep AppKit as the host
- Make **one** engine the source of truth for grid + scrollback **after** a proven cutover
- Present cells on Metal without a per-frame `AurelianCell → screen_char_t → glyph key → PIU` tax on the visible path
- Hold N ≥ 10 sessions in RAM without 2× engine tax and without uncompressed 100k-line blowup
- Keep background sessions ingesting without compositing
- Restore contents using a defined snapshot, not by hoping dual-parse stays consistent
- Roll back to legacy in one flag without corrupting sessions

Name the framework. Do not call it “Phase 5.” Phases are a migration tactic. The framework is the stable shape after migration.

### 1.5 Mandatory inspection (do this before any recommendation)

If you can read the repo, open and cite. If you cannot, say so and work only from §2 of the briefing file, marking every extra claim UNVERIFIED.

**Engine / FFI**
- `docs/specs/HYBRID_RUST_CORE_ARCHITECTURE_SPEC.md` (intent; treat targets as **unmet** unless measured)
- `rust_core/README.md`, `BENCHMARKS.md`, `PARITY_EXCEPTIONS.md`
- `rust_core/crates/aurelian_core/src/{lib.rs,engine.rs,ffi.rs}`
- `rust_core/crates/aurelian_parser/src/{lib.rs,vte_handler.rs,osc.rs}`
- `rust_core/crates/aurelian_grid/src/{lib.rs,cell.rs,grid.rs}`
- `rust_core/crates/aurelian_blocks/src/{lib.rs,block.rs}`
- `rust_core/include/AurelianCoreBridge.h`

**Host integration**
- `sources/RustCore/AurelianEngine.swift`
- `sources/RustCore/AurelianMetalBridge.swift`
- `sources/RustCore/AurelianCellConversion.{h,m}`
- `sources/RustCore/AurelianTerminalBlockAdapter.swift`
- `sources/VT100Screen/VT100ScreenMutableState.{h,m}` (`threadedReadTask:`, `aurelianEngine`)
- `sources/VT100Screen/VT100ScreenMutableState+Resizing.m`
- `sources/Settings/iTermAdvancedSettingsModel.{h,m}` (`aurelianEngineType`)
- `sources/iTerm2SharedARC-Bridging-Header.h`

**Legacy SoT you must not hand-wave**
- `sources/VT100/VT100Parser.{h,m}` (or current parser path)
- `sources/VT100Screen/LineBuffer.*` (find actual files)
- `sources/VT100Screen/VT100Grid.*` / `screen_char_t` / `ScreenChar.h`
- Marks, selection, DVR, annotations, interval tree — list what still requires `screen_char_t` or Obj-C objects

**Metal (the real GPU, not a slogan)**
- `sources/MetalRenderer/iTermMetalDriver.{h,m}`
- `sources/MetalRenderer/Glue/iTermMetalPerFrameState.{h,m}`
- `sources/MetalRenderer/Glue/iTermMetalPerFrameStateRow.m`
- `sources/MetalRenderer/Glue/iTermCharacterSource.m` and ASCII/glyph sources
- `sources/MetalRenderer/Support/iTermMetalGlyphKey.h`
- `sources/MetalRenderer/Shaders/iTermShaderTypes.h` (`iTermTextPIU`)
- `sources/MetalRenderer/Shaders/iTermText.metal`
- `sources/MetalRenderer/Infrastructure/iTermASCIITexture.*`
- `sources/MetalRenderer/Renderers/iTermTextRenderer.mm`
- Who calls `metalDriverWillBeginDrawingFrame`; whether offscreen sessions still submit frames

**Session / restore / N-body**
- `PTYSession` / `PTYTab` / `PseudoTerminal` session lifetime (read, do not edit)
- `sources/BuriedSessions/` and `showSessionRestoredBanner` / “Session Contents Restored”
- TaskNotifier / `PTYTask.threadedReadTask` threading
- Whether background tabs disable Metal (`iTermMetalDisabling.h` and call sites)

**Tests / gates**
- `ModernTests/RustCoreParityTests.swift`
- `ModernTests/AurelianTerminalBlockAdapterTests.swift`
- `PerformanceTests/RustCoreThroughputTests.swift`

Do not inspect or propose edits to Browser Sidebar CSS/JS, workspace-rail chrome, or unrelated `PTYSession.m` diffs unless a **load-bearing** engine seam lives there. If you find one, quote it; do not expand scope.

### 1.6 Competitive architecture (source-grounded, not mythology)

Research how mature GPU terminals actually split **parse / grid / GPU / UI**. Use primary sources. If you cannot open a source, mark it closed-box and do not invent internals.

Required comparisons (architecture, not feature checklists):

| System | Why it matters | What to extract |
|---|---|---|
| **This repo’s iTerm Metal** | The host you must live in | PIU, glyph atlas, per-frame state, ASCII texture fast path |
| **Ghostty** | Closest “GPU terminal in a native host” | Grid representation, GPU cell shader vs atlas, thread model, damage |
| **Alacritty** | Minimal GPU terminal | Damage tracking, vertex/instance layout, what it refuses to do |
| **WezTerm** | Multiplex + GPU + multiplexing | Pane/session vs renderer isolation |
| **kitty** | GPU + images + threading | What stays on CPU |
| **Warp** | **UX bar only** (closed) | Session restore, project grouping, one-visible-many-resident. Do not claim Warp’s engine |

For each open-source system, cite repo/path or paper/post. Extract **only**: cell layout, who owns scrollback, how GPU instances are built, how background surfaces are skipped, how resize/reflow works, how they avoid dual SoT.

Do **not** recommend “be Ghostty.” Aurelian keeps AppKit, VoiceOver, iTerm marks, images, sixel (legacy), tmux integration. The framework must say which Ghostty/Alacritty moves are **incompatible** with that host.

### 1.7 Research questions (answer all; do not collapse)

Answer in the framework’s language (SoT / seam / gate). Number them in the output.

**A. Sources of truth**
A1. After cutover, what is the single mutator of visible cells? Of scrollback? Of cursor? Of alt screen?
A2. Which iTerm features **cannot** move off `VT100Screen` / `LineBuffer` / marks in the first cutover (selection, find-on-page, URL detection, copy, semantic history, DVR, tmux, images, VoiceOver)?
A3. Is a long-term dual-read model (Rust grid + Obj-C marks) acceptable, or does it recreate today’s dual-tax? State the cheaper faithful alternative.

**B. Cutover state machine**
B1. Define states (at least: legacy-only, dual-parse shadow, hybrid-visible-via-conversion, rust-SoT-with-legacy-readers, rust-SoT-with-native-GPU). For each: who parses, who stores scrollback, who feeds Metal, how rollback works, what tests gate promotion.
B2. Is `AurelianEngineType=2` a valid production state? Today it dual-parses **and** converts cells. Argue keep / rename / replace.
B3. Compiled default stays 0 until which **measured** gates? List them. No “when it feels smooth.”

**C. Parser & ingest**
C1. Map the live byte path: fd → TaskNotifier → `threadedReadTask:` → (Rust? VT100Parser? both?) → token executor → grid.
C2. The dual-feed is synchronous. What is the mature ingest design (single parse, bounded queue, backpressure, per-session worker vs shared notifier)?
C3. `PARITY_EXCEPTIONS.md` lists real iTerm gaps (complexChar, Unicode width, DEC modes, sixel, tmux DCS, marks). Which exceptions block SoT cutover, which stay host-side forever, which get a compatibility shim?
C4. 122.7 MB/s vs 450 MB/s: is 450 still the right gate for N=10 idle + 1 flood on Apple Silicon, or is the real gate main-thread % and RSS? Re-derive the gate from the operating model, not from the old spec’s vanity number.

**D. GPU presentation**
D1. Trace one visible glyph from cell to photon in **current hybrid=2**: `AurelianCell` → `screen_char_t` → `iTermMetalGlyphKey` → atlas → `iTermTextPIU` → `iTermText.metal`. Name allocations and locks.
D2. What is the **smallest** change that removes `screen_char_t` from the **visible** path without rewriting shaders? (e.g. build glyph keys from `AurelianCell`; keep atlas.)
D3. What would a true zero-copy / GPU-instance path require (cell buffer as `MTLBuffer`, CPU atlas vs glyph SDF vs existing ASCII texture)? Which of those **breaks** underline, box drawing, images, marks, badges, block chrome, subpixel, thin strokes?
D4. Font shaping and CoreText: what must remain on CPU forever on macOS (complex scripts, emoji, variation selectors) vs ASCII fast path (`iTermASCIITexture`)?
D5. Offscreen sessions: evidence whether they currently submit Metal frames. Framework rule for “ingest yes, composite no.”

**E. Memory & N=10**
E1. Bytes per cell (Rust 16). Uncompressed 100k × 120 cols × 16 ≈ 192 MB/session. Dual engine ≈ 2× plus `LineBuffer` object overhead. Compute a **budget** for 10 sessions × default scrollback on a 16 GB and a 36 GB Mac.
E2. Propose the scrollback architecture (hot uncompressed ring + cold compressed pages is the old spec; verify it is still right). zstd vs lz4 vs iTerm `CompressibleCharacterBuffer`. CPU on the ingest thread vs a freeze-the-page worker.
E3. Restore: can a compressed snapshot be the restore format, or must restore stay iTerm’s existing encoder? Do not invent a new session store if `iTermRestorableSession` already works.

**F. Concurrency**
F1. `Mutex` + full visible snapshot every feed: acceptable for N=10? If not, specify the snapshot scheme (generation, double buffer, RCU-style, lock-free SPSC) **in terms of existing FFI** (`AurelianRenderBatch.generation`, `mark_clean`).
F2. Thread domains: PTY/TaskNotifier, mutation/token executor, Metal per-frame, main/AppKit, sidecar WKWebView. Draw which data may cross which domain.
F3. No process-global engine lock. Confirm or refute from code.

**G. Host features that must keep working**
G1. VoiceOver / accessibility: what API does `PTYTextView` expose today, and what read model does it need if Rust owns the grid?
G2. Search, copy, selection, find cursor, semantic history, trigger marks, OSC 7 cwd, OSC 133 blocks.
G3. Images / sixel / Kitty graphics: stay on legacy parser forever? If yes, that **forces** a dual-parser story for those sequences — design it, don’t ignore it.

**H. Product / workspace (architecture only)**
H1. Instant session switch: what must already be in RAM vs reconstructed?
H2. Project grouping / recents: out of engine scope unless a session GUID / engine handle table is missing. If missing, name the table; do not design a new sidebar.
H3. Sidecar activity vs Context work records: keep the existing cut (terminal commands ≠ agent runs).

### 1.8 Required output format

Return **one** markdown research-architecture document with these sections, in order. No preamble, no “happy to help.”

1. **Frame** — one paragraph: what the system is after maturity; the principal cut; the tradeoff you are willing to pay.
2. **Layer map** — table: layer → object → SoT mutator → readers → seam → thread → N=10 cost → failure domain. Include at least: PTY bytes, parser, visible grid, scrollback, marks/selection, glyph atlas, Metal PIUs, session restore, sidecar blocks, AppKit chrome.
3. **Cutover state machine** — states, promotions, rollback, who is SoT in each. ASCII diagram allowed.
4. **Current vs mature** — only deltas, with `path:symbol` evidence. Separate OBSERVED / INFERRED / UNKNOWN.
5. **Competitive extract** — ≤12 bullets, each cited. Then 3 “do not copy” incompatibilities with Aurelian’s AppKit host.
6. **Decision register** — MUST-decide-before-spec vs CAN-defer. Each decision: options (≥2), recommendation, cost of being wrong, gate that would reverse it.
7. **N=10 operating model** — idle, one-flood, ten-restored-histories, session-switch. CPU/RSS/main-thread hypotheses and how to falsify them on Instruments.
8. **GPU path options** — at least two: (i) keep atlas, drop `screen_char_t` on visible rows; (ii) deeper instance/cell-buffer path. Pros/cons vs `iTermTextPIU` / ASCII texture / complex glyphs. Pick one for the first spec slice and say why the other waits.
9. **Parser/SoT path options** — at least two: rust-only ingest with legacy readers; continued dual-parse with cheaper conversion. Pick one. State how sixel/tmux/images survive.
10. **Invariants** — numbered, testable. Include FFI panic, ownership, flag default 0, no work-record minting from OSC 133, no chrome rewrite.
11. **Measurement plan** — the smallest Instruments + microbench set that would allow Chief to authorize a spec. Name metrics, pass/fail, rollback.
12. **Out of scope / non-goals** — explicit.
13. **Open questions** — only ones that block the spec. Each: why it blocks, what evidence settles it, cheapest experiment.
14. **Handoff to spec author** — ½ page: what the later spec is allowed to assume, what it must not reopen, suggested spec title/path. **Do not write that spec.**

### 1.9 Method rules (Flash-specific; non-optional)

Gemini 3.8 Flash will try to be fluent. That is the failure mode. Counter it:

1. **Inspect before synthesis.** If the repo is available, quote `path` and symbol. If not, say “repo not mounted” and use only the briefing inventory.
2. **Label every claim** OBSERVED (file cited) / INFERRED (from cited files) / UNKNOWN / COMPETITIVE (URL or repo path).
3. **Do not invent APIs.** If `aurelian_engine_*` does not exist, do not propose calling it. Propose a seam and mark it as new.
4. **Do not meet unmet spec numbers by restating them.** 450 MB/s, <4 ms input-to-photon, <8% main thread, <120 MB / 1M lines are **targets in a proposed spec**, not measurements. Re-derive or retire them.
5. **Do not recommend rewriting iTerm Metal in Rust.** The host renderer stays. Rust may pack cells; AppKit/Metal still presents, unless you prove a compatible PIU producer.
6. **Do not flip defaults.** Research may describe the end state. Promotion remains a gated flag.
7. **No implementation.** No diffs, no Cargo.toml edits, no Xcode project surgery, no “I would now implement.”
8. **No new product surfaces.** No new sidebar, no new settings app, no agent runtime, no work-record redesign.
9. **Numeric claims** only if computed from cited layouts (e.g. 16-byte cell × dimensions) or measured in `BENCHMARKS.md`.
10. **If two layers share a SoT, that is a bug in the framework** unless you explicitly justify a dual-read with a single mutator.
11. Prefer the **smallest mature shape** over the most impressive one. Maturity = one SoT, bounded seams, rollback, measured gates — not more crates.
12. If a question is blocked on running Instruments, say so. Do not simulate traces.

### 1.10 Stop conditions

Stop after the document in §1.8. Do not write the production spec. Do not produce a Gantt chart of 12 phases. Three to five promotion states is enough.

If the repo and the briefing contradict, **the repo wins**, and you record the contradiction.

Begin by listing the files you actually opened (or stating that you could not). Then write the document.
```

---

## 2. Inventory for the researcher (verify; do not parrot)

This section exists so Gemini can still be grounded if the full tree is not attached. Every item is **Chief-supplied as of 2026-09-11**. Researcher must re-check.

### 2.1 Flag and live path

| Item | Value |
|---|---|
| Advanced setting | `aurelianEngineType` default **0** (`iTermAdvancedSettingsModel.m`) |
| Enum | `AurelianEngineType`: 0 legacy, 1 shadow, 2 hybridRust (`AurelianEngine.swift`) |
| Prefs suite used in live check | `defaults write Aurelian_v2 AurelianEngineType -int 2` |
| Compiled production default | **legacy** — do not change in research |
| Dual-feed site | `VT100ScreenMutableState.threadedReadTask:` — sync `feed:` then `putStreamData:` |
| Metal visible hook | `iTermMetalPerFrameStateRow` → `AurelianMetalBridge.screenCharArray(forLine:)` |
| Conversion | `AurelianCellToScreenChar` / `AurelianScreenCharArrayFromCells` — no NSString |
| Unused live helper | `AurelianMetalBridge.fillMetalBuffer` |

### 2.2 Rust engine facts

| Item | Value |
|---|---|
| Cell | 16 bytes, `repr(C)`, codepoint/fg/bg/flags/width/reserved |
| Grid store | `Vec<Cell>` visible + `VecDeque<Vec<Cell>>` scrollback, uncompressed |
| Snapshot | `Engine.sync_snapshot` copies `grid.cells()` on every feed/resize |
| Lock | `Mutex<EngineInner>` in `ffi.rs`; poison recovered via `into_inner` |
| Panic | `catch_unwind` on exports |
| Resize no-op | `Grid::resize` returns if cols/rows unchanged (but Swift still calls resize every read) |
| Blocks | OSC 133 → callback → `AurelianTerminalBlockAdapter` → activity log, **not** work records |
| Throughput | 122.7 MB/s `y`+CRLF, 80×24, 100k scrollback (`rust_core/BENCHMARKS.md`) |
| Spec throughput | 450 MB/s — **unmet, not gated** |

### 2.3 Metal host facts (starting points)

- Glyph instance format is `iTermTextPIU`: pixel `offset`, atlas `textureOffset`, `textColor`, underline style/color (`iTermShaderTypes.h`).
- Glyph identity is `iTermMetalGlyphKey` (regular unichar vs decomposed fontID/glyphNumber; typeface bits; thin strokes; visual column).
- ASCII has a dedicated texture path (`iTermASCIITexture`).
- Per-frame row state still wants `ScreenCharArray` (`iTermMetalPerFrameStateRow.m`).
- This is a **CPU atlas + PIU instance** renderer, not a cell-shader-only renderer. Any GPU cutover that ignores PIU/atlas is researching a different application.

### 2.4 N=10 inference (hypothesis, not measurement)

Warp screenshot used as UX bar: project-grouped session counts summing to ~9, one restored idle PTY. Inference: smoothness is workspace-resident sessions, not parser peak.

Working hypotheses to **falsify**, not assume:

- 10 idle PTYs are cheap; hybrid dual-parse makes them more expensive than legacy.
- 10 × max scrollback uncompressed is the first OOM/jetsam risk.
- One flooding background session plus chrome interaction is the hitch case.
- Instant switch is a RAM-residency problem, not a GPU problem, if only one view composites.

### 2.5 Explicit non-goals for this research

- Workspace chrome / titlebar / overlay scroller (done, signed off)
- Default engine flip
- Minting `ContextWorkRecord` from `ls` / OSC 133
- Replacing VoiceOver, font picker, or windowing
- Mixing unrelated dirty trees into the engine set
- Implementing anything

### 2.6 Suggested later spec path (do not write it now)

After Chief accepts the research document:

`docs/specs/AURELIAN_HYBRID_RUNTIME_ARCHITECTURE_SPEC.md`

That later spec should consume the decision register and gates. It should not restart competitive mythology or chrome work.

---

## 3. Operator notes (not for Gemini)

- Paste §1 as the prompt. Attach this whole file if the model cannot see the repo.
- If Gemini returns a parser-only or “just skip the atlas” plan, reject it: the assignment was a **framework**.
- Do not let the model “helpfully” implement or edit Xcode.
- Chief reviews the research document, then authorizes spec writing as a separate turn.
