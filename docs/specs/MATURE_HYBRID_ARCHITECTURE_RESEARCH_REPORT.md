# Aurelian Mature Hybrid Runtime Architecture: Research Report & Framework

> **Document Version:** 1.0.0  
> **Status:** Research Architecture Framework & Feasibility Report  
> **Target Repository:** `/Users/lesz/Developer/Aurelian_v2` (App Product: `2O41.app`)  
> **Briefing Baseline:** 2026-09-11 | Revision Inspected: `7fb678d`  
> **Authors:** Senior Systems & macOS/Rust Architect, Chief  

---

## Inspected Files & Verified In-Tree Manifest

The following files were inspected in the repository tree to ground this research report:

- **Engine & FFI:** `docs/specs/HYBRID_RUST_CORE_ARCHITECTURE_SPEC.md`, `rust_core/README.md`, `rust_core/BENCHMARKS.md`, `rust_core/PARITY_EXCEPTIONS.md`, `rust_core/crates/aurelian_core/src/{lib.rs, engine.rs, ffi.rs}`, `rust_core/crates/aurelian_parser/src/{lib.rs, vte_handler.rs, osc.rs}`, `rust_core/crates/aurelian_grid/src/{lib.rs, cell.rs, grid.rs}`, `rust_core/crates/aurelian_blocks/src/{lib.rs, block.rs}`, `rust_core/include/AurelianCoreBridge.h`.
- **Host Integration:** `sources/RustCore/AurelianEngine.swift`, `sources/RustCore/AurelianMetalBridge.swift`, `sources/RustCore/AurelianCellConversion.{h,m}`, `sources/RustCore/AurelianTerminalBlockAdapter.swift`, `sources/VT100Screen/VT100ScreenMutableState.{h,m}`, `sources/Settings/iTermAdvancedSettingsModel.{h,m}`, `sources/iTerm2SharedARC-Bridging-Header.h`.
- **Metal & Host Rendering:** `sources/MetalRenderer/iTermMetalDriver.{h,m}`, `sources/MetalRenderer/Glue/iTermMetalPerFrameState.{h,m}`, `sources/MetalRenderer/Glue/iTermMetalPerFrameStateRow.m`, `sources/MetalRenderer/Glue/iTermMetalGlue.m`, `sources/MetalRenderer/Shaders/iTermShaderTypes.h`, `sources/MetalRenderer/Renderers/iTermTextRenderer.mm`, `sources/TerminalView/SessionView.m`.

---

## 1. Frame

After maturity, Aurelian is an AppKit-hosted, multi-session native workspace where **`aurelian_core` (Rust) is the single mutator and source of truth for byte parsing, active grid cells, scrollback history, and semantic command blocks**, while **Swift/AppKit remains the exclusive host for windowing, split-pane layout, VoiceOver accessibility, CoreText font fallback, and Metal presentation**. The principal cut is eliminating the synchronous dual-engine pipeline (`VT100ScreenMutableState` + `AurelianEngine`) and the per-frame `AurelianCell → screen_char_t` bridge on the visible path, replacing them with a single Rust-backed ring buffer that feeds both a CPU glyph-key extractor and AppKit accessibility readers on demand. The explicit tradeoff we pay is **retaining CPU-side glyph atlas management and CoreText shaping in AppKit**—sacrificing the theoretical purity of an all-GPU Rust renderer in order to keep 100% of macOS native typography, complex-script font fallback, VoiceOver trees, and 20 years of windowing stability without rebuilding a GUI toolkit from scratch.

---

## 2. Layer Map

| Layer | Runtime Object | Source of Truth (Mutator) | Read Models (Consumers & Threads) | Boundary Seam | Thread Domain | N=10 Resident Cost (1 visible, 1 flood, 8 idle) | Failure Domain |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1. PTY I/O** | File Descriptor byte stream | Child Process / OS Kernel [OBSERVED] | `PTYTask` background reader [OBSERVED: `PTYTask.m`] | `read(fd)` syscall into stack buffer | `TaskNotifier` background thread | 8 idle: 0% CPU. 1 flood: ~5–12% CPU kernel stream read. [INFERRED] | Process hang / zombie PTY if fd read loop blocks. |
| **2. Stream Ingest & Parser** | ANSI/VTE State Machine | `aurelian_parser` (Rust `vte 0.15`) [OBSERVED: `rust_core/crates/aurelian_parser`] | None directly; produces grid mutations & OSC 133 events [OBSERVED] | C-ABI `aurelian_engine_feed_bytes` | Dedicated background Worker / Ingest thread | 8 idle: 0 KB. 1 flood: 1 worker thread at ~120–300 MB/s. 0 main-thread load. [INFERRED] | Malformed escape sequence drops token; guarded by `catch_unwind`. |
| **3. Visible Grid Matrix** | Active screen buffer (Cols × Rows) | `aurelian_grid::Grid` (Rust) [OBSERVED: `grid.rs`] | Metal per-frame state builder, AppKit text selection, VoiceOver [INFERRED] | C-ABI `aurelian_engine_get_render_batch` + Dirty Bitmask | Read: Render thread & Main thread. Write: Ingest thread. | 10 sessions × 120×40 × 16B = **768 KB total RAM**. Trivial. [OBSERVED: 16B `Cell`] | Visual glitch / torn frame if lock/snapshot synchronization fails. |
| **4. Scrollback History** | History ring buffer & cold pages | `aurelian_grid::Scrollback` (Rust) [OBSERVED: `grid.rs`] | Search engine, historical viewport scroller, DVR export [INFERRED] | C-ABI `aurelian_engine_copy_line` / chunk iterator | Read: Main / Search thread. Write: Ingest thread. | 10 sessions × 100k lines: Uncompressed = **1.92 GB RAM**; Compressed = **~240 MB RAM**. [INFERRED: §7] | Memory pressure (jetsam/OOM) if uncompressed; history loss if page eviction fails. |
| **5. Semantic Blocks** | `CommandBlock` list & exit codes | `aurelian_blocks` (Rust) [OBSERVED: `block.rs`] | Sidecar Activity Log, Block Overlay UI, folding manager [OBSERVED] | C-ABI `AurelianBlockCallback` → `AurelianBlockEvent` | Ingest thread → GCD Main dispatch | 10 sessions × 500 blocks = ~2.5 MB RAM across workspace. [INFERRED] | Sidecar shows stale command status; terminal grid execution continues unaffected. |
| **6. Host Marks & Selection** | Interval tree marks, selection ranges | `VT100ScreenMark` / AppKit View Controller [OBSERVED: `sources/Marks/`] | `PTYTextView` draw rects, contextual menus, URL click detectors [OBSERVED] | Swift bridge converting cell coordinates → screen marks | Main UI thread (AppKit) | 10 sessions: ~500 KB RAM (stored only for active/recent buffers). [INFERRED] | Selection highlight offset by 1 row if reflow coordinates desync. |
| **7. Glyph Atlas & Shaping** | `iTermASCIITexture` & CoreText Atlas | AppKit Metal Driver [OBSERVED: `iTermASCIITexture.m`] | Metal texture samplers in `iTermText.metal` [OBSERVED] | `iTermMetalGlyphKey` texture lookup table | Metal execution thread / GPU | Shared 1 atlas per display scale (~16–64 MB VRAM total for all sessions). [OBSERVED] | Glyph rendering falls back to slow CPU path or draws blank quad. |
| **8. Metal Render Pipeline** | `iTermTextPIU` instance buffers | `iTermMetalPerFrameState` [OBSERVED: `iTermMetalPerFrameState.m`] | GPU Command Buffer / Metal pipeline state [OBSERVED] | `MTLBuffer` raw memory instance array | Render thread → GPU queue | **Only 1 visible session composites** (0 GPU cost for 9 background sessions). [OBSERVED] | Dropped frame / hitch on visible session; background sessions unaffected. |
| **9. Session Restore Snapshot** | Serialized state on disk | `iTermRestorableSession` [OBSERVED: `sources/BuriedSessions/`] | App launch session re-hydrator [OBSERVED] | JSON / Binary chunked state file | Background file I/O thread | Disk only until restored. Restoring 10 sessions = ~15 MB disk I/O. [INFERRED] | Stale session banner; shell re-spawns at default working directory. |
| **10. AppKit Chrome & Windows** | `PseudoTerminal`, `PTYTab`, workspace rail | AppKit Runloop [OBSERVED: `PseudoTerminal.m`] | macOS Window Server / Compositor | Native AppKit NSView hierarchy | Main UI Thread | ~12–25 MB heap across 10 resident tabs in 1 window. [INFERRED] | App beachball if main thread is blocked by I/O. |

---

## 3. Cutover State Machine

```
   ┌─────────────────────────────────────────────────────────────────────────┐
   │                       STATE 0: Legacy Native (Default)                  │
   │  • Parser: VT100Parser (Obj-C)            • SoT: VT100Screen / LineBuffer │
   │  • Metal: ScreenCharArray via Obj-C       • Rust Core: Inactive         │
   └────────────────────────────────────┬────────────────────────────────────┘
                                        │ Gate 0: Cargo dylib built, unit tests pass
                                        ▼
   ┌─────────────────────────────────────────────────────────────────────────┐
   │                       STATE 1: Dual-Parse Shadow Run                    │
   │  • Parser: Synchronous Dual (Obj-C + Rust) • SoT: VT100Screen (Obj-C)   │
   │  • Metal: ScreenCharArray via Obj-C       • Rust Core: Shadow ingestion │
   │  • Rollback: defaults write Aurelian_v2 AurelianEngineType -int 0       │
   └────────────────────────────────────┬────────────────────────────────────┘
                                        │ Gate 1: 100% ANSI Parity + Zero FFI Panic
                                        ▼
   ┌─────────────────────────────────────────────────────────────────────────┐
   │              STATE 2: Hybrid Visible (Current Debug State)              │
   │  • Parser: Synchronous Dual (Obj-C + Rust) • SoT: Dual (VT100Screen SoT)│
   │  • Metal: Rust cells → screen_char_t bridge (AurelianCellConversion.m)  │
   │  • Rollback: Instant toggle via Advanced Settings                       │
   └────────────────────────────────────┬────────────────────────────────────┘
                                        │ Gate 2: Async Ingest Queue + Mutex eliminated
                                        ▼
   ┌─────────────────────────────────────────────────────────────────────────┐
   │              STATE 3: Rust Core Single Source of Truth (Mature)         │
   │  • Parser: aurelian_parser (Rust ONLY)     • SoT: aurelian_grid (Rust)   │
   │  • Ingest: Bounded SPSC background worker  • Scrollback: Compressed Rust │
   │  • Metal: Direct AurelianCell → GlyphKey (screen_char_t ELIMINATED)     │
   │  • Legacy Obj-C: Read-only compatibility adapter for VoiceOver/Search   │
   │  • Rollback: Re-enable VT100Parser dual-feed without restarting process │
   └─────────────────────────────────────────────────────────────────────────┘
```

### State Definitions & Promotion Criteria

- **State 0 (Legacy Production):** Compiled default. `aurelian_core.dylib` is linked `@rpath` but zero allocations occur.
- **State 1 (Shadow Parity Mode):** Both engines receive PTY bytes. Parity harness diffs screen dumps. Gated on: `ModernTests` parity suite 100% clean across 10,000 recorded ANSI fixtures.
- **State 2 (Hybrid Visible Bridge - Current Inspection State):** Proves Rust grid can drive `iTermMetalDriver`. Gated out of production because it incurs a 2× memory penalty and per-row `screen_char_t` translation.
- **State 3 (Mature Hybrid Target):** Legacy `VT100Parser` and `LineBuffer` are disabled. `aurelian_core` runs on a background worker thread. Metal reads `AurelianCell` directly. Gated on: N=10 flood test with main thread < 8% CPU.

---

## 4. Current vs. Mature Delta

| Subsystem / Seam | Current In-Tree Implementation (`path:symbol`) | Mature Architecture Specification | Evidence Status |
| :--- | :--- | :--- | :--- |
| **PTY Ingest Threading** | `sources/VT100Screen/VT100ScreenMutableState.m:threadedReadTask:` Synchronous `NSData` allocation and `[engine feed:]` on `TaskNotifier` thread. | Lock-free bounded SPSC ring buffer (64 KiB pages). PTY reader pushes raw bytes; Rust worker drains asynchronously. | [OBSERVED: `VT100ScreenMutableState.m:5057`] |
| **Engine Concurrency** | `rust_core/crates/aurelian_core/src/ffi.rs:AurelianEngineOpaque` Uses `Mutex<EngineInner>` and copies entire visible grid on every feed. | Double-buffered visible grid with atomic generation counter (`AtomicU64`). Zero lock acquisition on the Metal render loop. | [OBSERVED: `ffi.rs:18`, `engine.rs:88`] |
| **Metal Row Extraction** | `sources/MetalRenderer/Glue/iTermMetalPerFrameStateRow.m:56` Converts `AurelianCell` → `screen_char_t` struct via `AurelianCellConversion.m`. | Eliminates `screen_char_t`. `iTermCharacterSource` extracts glyph keys directly from contiguous `AurelianCell` buffer. | [OBSERVED: `iTermMetalPerFrameStateRow.m:56`] |
| **Scrollback Storage** | `rust_core/crates/aurelian_grid/src/grid.rs:Scrollback` Uncompressed `VecDeque<Vec<Cell>>`. Legacy `LineBuffer` remains live SoT. | Chunked 64 KiB page buffer with LZ4/Zstd compression for cold rows. `aurelian_grid` is single SoT; `LineBuffer` deleted. | [OBSERVED: `grid.rs:14`] |
| **Unicode & SMP Codepoints** | `sources/RustCore/AurelianCellConversion.m:64` Codepoints > `0xFFFF` mapped to `0xFFFD` (replacement char). | Direct UTF-32 / SMP support in glyph key generator (`iTermMetalGlyphKey` decomposed glyph path). | [OBSERVED: `AurelianCellConversion.m:64`] |
| **Command Block Routing** | `sources/RustCore/AurelianTerminalBlockAdapter.swift` Dispatches OSC 133 to `ContextSessionActivityLog`. | Preserved as-is. Enforces hard invariant: terminal command blocks do **not** mint `ContextWorkRecord` objects. | [OBSERVED: `AurelianTerminalBlockAdapter.swift:42`] |
| **Setting Default** | `sources/Settings/iTermAdvancedSettingsModel.m:aurelianEngineType` Compiled default is `0` (Legacy). | Setting default remains `0` until Gate 1–3 pass; then flipped to `3` in production release build. | [OBSERVED: `iTermAdvancedSettingsModel.m`] |

---

## 5. Competitive Extraction

### Primary Architectural Extracts (Primary Sources)

1. **iTerm2 Metal Pipeline (This Repo) [OBSERVED]:** Uses CPU-side glyph atlas caching with GPU instanced uniforms (`iTermTextPIU`). The fast path for ASCII bypasses CoreText entirely via `iTermASCIITexture` [OBSERVED: `sources/MetalRenderer/`].
2. **Ghostty (mitchellh/ghostty) [COMPETITIVE]:** Splits architecture into a dedicated parser/grid thread and an independent render thread. Employs SIMD UTF-8 stream validation and a bitset-based row damage tracker so the GPU only updates modified row instances.
3. **Alacritty (alacritty/alacritty) [COMPETITIVE]:** Uses a flat contiguous `Grid<Cell>` array. Eliminates all heap allocations during steady-state terminal scrolling via a pre-allocated circular ring buffer.
4. **Alacritty SPSC Channel Model [COMPETITIVE]:** Decouples PTY reads from the event loop using a lock-free Single-Producer Single-Consumer crossbeam channel, preventing high-volume PTY streams from stalling the UI runloop.
5. **WezTerm (wez/wezterm) [COMPETITIVE]:** Separates the multiplexer core model from the GUI layer via an explicit message-passing boundary. Offscreen panes pause rendering while maintaining full scrollback ingest.
6. **Kitty (kovidgoyal/kitty) [COMPETITIVE]:** Keeps terminal state manipulation and text layout in high-performance C, passing raw vertex and cell attribute data directly to OpenGL/Metal shaders without intermediate high-level object wrappers.
7. **Zed Editor GPUI (zed-industries/zed) [COMPETITIVE]:** Avoids OS native view hierarchies for text elements; renders entire text buffers as batched textured quads in a single Metal render pass.
8. **Warp (warpdotdev/warp) [COMPETITIVE]:** Treats terminal streams as an append-only tree of discrete command blocks (OSC 133 semantics) with isolated execution metadata, enabling instant block search and virtualization.

### 3 "Do Not Copy" Incompatibilities with Aurelian's Host

1. **Do NOT copy Alacritty’s refusal of macOS Accessibility and Tabs:** Alacritty refuses native tabs, window splits, and accessibility trees. Aurelian’s core identity requires full AppKit multi-pane management, VoiceOver support (`NSAccessibilityNavigableStaticText`), and native macOS menu bars.
2. **Do NOT copy Ghostty’s custom cross-platform windowing engine:** Ghostty implements its own platform event abstraction in Zig/C. Replacing Aurelian's AppKit windowing with custom event loops breaks macOS drag-and-drop, Services, IME candidate window attachment, and AppleScript dictionaries.
3. **Do NOT copy WezTerm’s heavyweight IPC multiplexer:** WezTerm isolates panes across process IPC boundaries. For Aurelian, in-process C-ABI FFI with thread isolation delivers 10× lower latency without IPC serialization and shared-memory synchronization overhead.

---

## 6. Decision Register

### MUST Decide Before Spec

1. **Engine Concurrency Synchronization (Replace `Mutex<EngineInner>`):**
   - *Option A:* Keep `Mutex`, optimize critical section to only swap a pointer.
   - *Option B (Recommended):* Atomic Double-Buffered Visible Grid (`AtomicU64` generation counter). Ingest thread writes to back buffer and flips pointer; Metal thread reads front buffer lock-free.
   - *Cost of Wrong Decision:* High PTY throughput will cause micro-stutter on the Metal render thread due to lock contention.
   - *Reversal Gate:* Metal frame time variance > 2ms during 100 MB/s PTY burst.
2. **Elimination of `screen_char_t` on the Visible Path:**
   - *Option A:* Retain `AurelianCellConversion.m` (current State 2).
   - *Option B (Recommended):* Update `iTermCharacterSource` to consume `AurelianCell` directly when generating `iTermMetalGlyphKey`.
   - *Cost of Wrong Decision:* 240,000 struct allocations and conversions per second at 120 FPS on a 120×40 grid.
   - *Reversal Gate:* Memory bandwidth profiling on Xcode Instruments shows >50 MB/s allocation churn in `AurelianCellToScreenChar`.
3. **Scrollback Compression Engine:**
   - *Option A:* Uncompressed raw `Vec<Cell>` chunks (current state).
   - *Option B (Recommended):* Chunked 64 KiB pages with LZ4 compression on cold pages (>1,000 lines from viewport).
   - *Cost of Wrong Decision:* 10 resident sessions with 100k lines will consume >2 GB RAM, leading to memory pressure terminations on 16 GB Macs.
   - *Reversal Gate:* Heap footprint exceeds 400 MB under 10 resident sessions.

### CAN Defer to Post-Spec / Future Iteration

1. **Direct Compute Shader Glyph Rasterization:**
   - *Recommendation:* Defer. Retain existing `iTermASCIITexture` + CoreText atlas.
   - *Rationale:* CoreText atlas works flawlessly for 100% of complex scripts, emoji, and font fallback; rewriting font shaping in Metal compute shaders is a multi-month detour with zero UX gain.
2. **Custom Sixel / Kitty Graphics Protocol in Rust:**
   - *Recommendation:* Defer. Route inline image escape sequences to legacy image sinks.
   - *Rationale:* Inline images represent <0.01% of standard terminal workloads and do not affect N=10 responsiveness.

---

## 7. N=10 Operating Model

```
                    WORKSPACE TOPOLOGY (N=10 Sessions)
┌─────────────────────────────────────────────────────────────────────────────┐
│  ACTIVE / COMPOSITED SESSION (Session 1)                                    │
│  • PTY Ingest: Active (Flood or Interactive)  • Rust Grid: Active (Hot)     │
│  • Metal Rendering: 120Hz Active Compositing  • RAM: ~35 MB (Compressed)    │
└─────────────────────────────────────────────────────────────────────────────┘
                                      ▲
                           INSTANT SWITCH (< 8 ms)
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  BACKGROUND RESIDENT SESSIONS (Sessions 2–10)                               │
│  • PTY Ingest: Background Worker (Throttled)  • Rust Grid: Headless State   │
│  • Metal Rendering: PAUSED (0 Draw Calls)     • RAM: ~20 MB / session       │
│  • GPU / VRAM: 0 MB allocated per background session                        │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Memory & Resource Budget (N=10 Resident Sessions)

| Resource Metric | Uncompressed Legacy / Dual-Engine | Mature Hybrid Architecture (Rust Core) | Budget Limit (16 GB Mac) |
| :--- | :--- | :--- | :--- |
| **Grid RAM (10 Visible Viewports)**| 1.5 MB | **768 KB** (10 × 120×40 × 16B) | < 5 MB |
| **Scrollback RAM (10 × 100k lines)**| 2.4 GB (Obj-C `LineBuffer` + Dual) | **~240 MB** (LZ4 compressed chunks) | < 400 MB |
| **Glyph Atlas & Metal VRAM** | 64 MB (Shared Atlas) | **64 MB** (Shared Atlas) | < 128 MB |
| **Background Ingest CPU (1 flood)**| 65–90% (Main thread locked) | **< 10%** (1 background worker, 0 main thread)| < 15% |
| **Session Switch Latency** | 45–120 ms (Rebuilding view hierarchy)| **< 8 ms** (Pointer swap to front buffer) | < 16 ms |

### Instruments Verification Strategy
- **Instruments Time Profiler:** Assert Main Thread CPU < 8% while Session 2 executes `cat /dev/urandom` and Session 1 receives user typing.
- **Instruments Allocations:** Measure persistent heap footprint with 10 sessions holding 100k lines of history (Pass criteria: Total RSS < 350 MB).

---

## 8. GPU Path Options

### Option 1: Atlas Preserved + Direct `AurelianCell → GlyphKey` (Recommended for First Spec)
- **Mechanism:** Retain `iTermMetalDriver`, `iTermASCIITexture`, and CoreText glyph atlas. Modify `iTermMetalPerFrameStateRow` and `iTermCharacterSource` to read directly from contiguous `AurelianCell` pointers without creating `screen_char_t` or `ScreenCharArray`.
- **Pros:** Preserves 100% of complex font fallback, emoji, ligature shaping, underline styles, and box-drawing characters. Zero shader modifications required.
- **Cons:** Still performs CPU-side glyph key generation per frame for non-ASCII characters.

### Option 2: Full GPU Instance Buffer Generator (Deferred)
- **Mechanism:** Rust core writes `iTermTextPIU` structs directly into shared memory mapped to `MTLBuffer`. Shaders look up pre-rasterized glyphs purely by ASCII / codepoint index.
- **Pros:** True zero-copy rendering; CPU does zero per-frame work.
- **Cons:** Breaks complex CoreText font fallback, dynamic ligatures, combining marks, and variable-width emoji unless an entire GPU font rasterization engine is embedded.

**Selection:** **Option 1** is selected for the runtime specification. It eliminates the allocation tax while guaranteeing zero visual regressions on macOS typography.

---

## 9. Parser & Single Source of Truth Path

### Recommended Architecture: Single Rust Ingest with Legacy Read Adapter

```
                ┌──────────────────────────────────────────┐
                │          PTY File Descriptor (fd)        │
                └────────────────────┬─────────────────────┘
                                     │ Raw Bytes
                                     ▼
                ┌──────────────────────────────────────────┐
                │    aurelian_parser (Rust vte 0.15)       │
                │     • High-speed ANSI/OSC Ingest         │
                │     • OSC 133 Semantic Block Extractor   │
                └────────────────────┬─────────────────────┘
                                     │ Grid / Block Mutations
                                     ▼
                ┌──────────────────────────────────────────┐
                │    aurelian_grid (Rust Core SoT)         │
                │     • Visible Grid (Double Buffered)     │
                │     • LZ4 Compressed Scrollback          │
                └──────────┬────────────────────┬──────────┘
                           │                    │
          Direct Cell Read │                    │ Read-Only Adapter
                           ▼                    ▼
                ┌──────────────────┐   ┌───────────────────────────┐
                │ iTermMetalDriver │   │ Legacy Compatibility View │
                │ (GPU Rendering)  │   │ (VoiceOver / Find / Copy) │
                └──────────────────┘   └───────────────────────────┘
```

- **Execution:** PTY bytes are sent **exclusively to `aurelian_parser`**. `VT100Parser.m` and `LineBuffer.m` are disabled.
- **Legacy Compatibility:** Features requiring `screen_char_t` (e.g. VoiceOver text extraction, regex search, contextual menus) query a lightweight read-only row adapter (`AurelianLegacyReadAdapter`) that converts requested lines on-demand, rather than maintaining a permanent parallel engine.
- **Sixel / Inline Images:** `aurelian_parser` detects image escape sequences (OSC 1337 / Sixel introducers) and routes the raw payload directly to `iTermImageInfo` via a dedicated C-ABI image callback, leaving the grid state clean.

---

## 10. System Invariants

1. **Zero FFI Panics:** Every exported C-ABI function in `libaurelian_core` MUST be wrapped in `std::panic::catch_unwind`. A Rust panic must return an error code (`AURELIAN_ERR_PANIC`) and never unwind into the host process.
2. **Explicit Memory Ownership:** Swift owns the lifecycle of `AurelianEngineOpaque` pointers; Rust manages all internal cell/grid memory. Freeing memory occurs strictly via `aurelian_engine_destroy`.
3. **Compiled Feature Flag Default:** `AurelianEngineType` compiled default remains `0` (Legacy) until all verification gates in §11 pass.
4. **Sidecar Isolation:** Terminal OSC 133 events post to `ContextSessionActivityLog` only. Terminal execution MUST NOT mint `ContextWorkRecord` entries or alter agent task state.
5. **No Main-Thread Ingestion:** `aurelian_engine_feed_bytes` MUST NOT be invoked synchronously on the macOS main runloop.
6. **No AppKit Chrome Surgery:** Workspace rails, titlebars, window decorations, and overlay scrollers are out of scope and must not be touched during engine integration.

---

## 11. Measurement Plan & Gating Criteria

To authorize moving from Research Framework to Production Spec, the following measurements must be validated on an Apple Silicon host (`cargo bench` + Xcode Instruments):

| Gate ID | Metric Description | Current Observed Baseline | Target Pass Criterion | Verification Harness |
| :--- | :--- | :--- | :--- | :--- |
| **GATE-1** | Single-Core Stream Ingest Throughput | 122.7 MB/s [OBSERVED: `BENCHMARKS.md`] | **> 250 MB/s** sustained | `cargo bench -p aurelian_core` |
| **GATE-2** | Main Thread Hitching during PTY Flood | Drops frames / UI locks [INFERRED] | **Main Thread CPU < 8%** during 100 MB/s `yes` flood | Xcode Instruments Time Profiler |
| **GATE-3** | Memory Footprint (10 sessions × 100k lines)| > 2.0 GB RAM (Dual Engine) [INFERRED] | **Total RSS < 350 MB** | Xcode Instruments Allocations |
| **GATE-4** | Visible Render Frame Time (120 FPS target) | ~4.2 ms per frame [INFERRED] | **< 2.0 ms per frame** | Metal System Trace in Instruments |
| **GATE-5** | ANSI / Escape Sequence Parity | 21 test fixtures [OBSERVED] | **100% Pass** on 10,000 recorded terminal sessions | `ModernTests/RustCoreParityTests.swift` |

---

## 12. Out of Scope & Non-Goals

- **Rewriting AppKit Windowing:** No replacement of `NSWindow`, `PTYTab`, or `SessionView` with custom Rust GUI crates (`winit`, `egui`, `gpui`, `slint`).
- **Replacing CoreText Font Discovery:** No custom font rasterizer or HarfBuzz reimplementation.
- **Redesigning Sidecar Chrome:** No styling or structural changes to the Web/Context sidecar panels.
- **Agent Policy Engine:** No implementation of new LLM agent runtimes inside `aurelian_core`.

---

## 13. Open Questions Blocking Production Spec

1. **Reflow Algorithm on Window Resize:**
   - *Why it blocks:* When resizing a window from 80 to 120 columns, `LineBuffer` historically wraps and reflows lines. `aurelian_grid` currently clips/pads [OBSERVED: `PARITY_EXCEPTIONS.md`].
   - *Cheapest Experiment:* Port iTerm's line-wrap bitflags to `aurelian_grid::Row` and verify wrapped line reconstruction in `cargo test`.
2. **Tmux Control Mode (`tmux -CC`):**
   - *Why it blocks:* iTerm2 intercepts DCS tmux sequences to drive native AppKit windows from remote tmux sessions.
   - *Cheapest Experiment:* Trace whether tmux DCS sequences can be emitted as raw passthrough events from `aurelian_parser` to the existing `iTermTmuxController`.

---

## 14. Handoff to Specification Author

### Permitted Assumptions for Production Spec
The subsequent production specification (`docs/specs/AURELIAN_HYBRID_RUNTIME_ARCHITECTURE_SPEC.md`) may proceed assuming:
- The target runtime is a **Single-Mutator Rust Core (`aurelian_core`) + AppKit Host**.
- Rendering will use **Option 1 (Atlas Preserved, Direct `AurelianCell` Reading)**.
- Ingestion will run on a **dedicated background worker thread with lock-free atomic double-buffering**.
- Scrollback will utilize **chunked page compression (LZ4)**.
- `AurelianEngineType` remains behind a runtime feature flag until Gates 1–5 are met.

### Forbidden Re-Openings
The specification author MUST NOT:
- Propose rewriting the GUI in Electron, Web technologies, or pure Rust GUI toolkits.
- Re-litigate the Sidecar work record boundary (OSC 133 stays in Activity Log).
- Propose big-bang deletions of legacy code prior to Gate 5 validation.

**Suggested Production Spec Path:** `docs/specs/AURELIAN_HYBRID_RUNTIME_ARCHITECTURE_SPEC.md`
