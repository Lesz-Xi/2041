# Audit: Hybrid Runtime Spec vs Research Report vs In-Tree Engine

**Date:** 2026-09-11  
**Spec:** `docs/specs/AURELIAN_HYBRID_RUNTIME_ARCHITECTURE_SPEC.md`  
**Research report:** `docs/specs/MATURE_HYBRID_ARCHITECTURE_RESEARCH_REPORT.md`  
**Research prompt (brief, not the report):** `docs/specs/MATURE_HYBRID_ARCHITECTURE_RESEARCH_PROMPT.md`  
**In-tree baseline:** `rust_core/` Phase 1–4 shadow/hybrid, compiled `AurelianEngineType` default **0**.

This audit is the keep/defer contract for the integration that follows. It is not a license to flip the compiled default.

---

## 1. Contradictions

| Topic | Spec | Research report | In-tree (observed) | Resolution for this integration |
|---|---|---|---|---|
| Compiled default | Phase 5 flips default to **3** | Default stays **0** until Instruments gates | `DEFINE_SETTABLE_INT(..., 0, ...)` | **Keep 0.** Type `3` is opt-in cutover only. |
| C-ABI surface | Sketch drops `copy_visible_cells`, `compact_line_dump`, `last_status`, `total_lines`, … | Extend, do not amputate | Full live header in `AurelianCoreBridge.h` | **Extend.** New flush/async/image optional; keep every live export. |
| Dual-feed | Disable VT100Parser after cutover | State 3: Rust-only ingest; States 1–2 still dual | `threadedReadTask:` always dual-feeds when type≥1, then always runs `VT100Parser` | Type **3** skips legacy mutator. Types 1–2 still dual. Type 0 untouched. |
| Mutex vs snapshot | Lock-free SPSC + atomic double-buffer; Metal never takes a mutex | Double-buffer / generation; Metal must not take **ingest** mutex | `Mutex<EngineInner>` held for `feed_bytes` **and** `copy_visible_cells` | SPSC worker owns ingest mutex. Visible snapshot is a **separate** published buffer. Metal copy does not take ingest lock. |
| `screen_char_t` on visible rows | Zero conversion; glyph keys from `AurelianCell` | Option 1: keep atlas/PIU; drop conversion on visible path | `iTermMetalPerFrameStateRow` → `AurelianScreenCharArrayFromCells` | Packed-cell Metal helper + glyph-key fill from `AurelianCell`. Atlas/`iTermTextPIU` stay. Conversion remains only as a **read adapter** (copy/VoiceOver). |
| Scrollback | LZ4 64 KiB cold pages, 1024-line hot ring | Same; uncompressed dual-engine is the N=10 OOM risk | `VecDeque<Vec<Cell>>` uncompressed; `LineBuffer` still SoT | LZ4 hot/cold in Rust. Type 3: Rust is SoT. Type 0: `LineBuffer` unchanged. |
| Throughput gates | GATE-1 250 MB/s, GATE-2 <8% main, GATE-3 <350 MB RSS, GATE-4 <2 ms, GATE-5 10k fixtures | Same numbers are **unmet targets**, not measurements; 122.7 MB/s is the only feed number | `BENCHMARKS.md` 122.7 MB/s; no Instruments run | **Evidence, not ship gates.** Do not flip default when they fail locally. |
| Images / sixel | OSC 1337 image callback in cutover | Defer custom sixel/Kitty in Rust; passthrough | Not implemented | **Defer** image callback body. Parser still must not panic on those sequences. |
| `LineBuffer` deletion | “deleted” in one research delta row | Forbidden big-bang deletion before Gate 5 | Live SoT | **Do not delete.** Disable mutation only when type==3. |
| Objective filename | — | Report vs prompt mix-up in the goal text | Both files exist | Report is the research artifact. Prompt is the brief. |

---

## 2. Implement now (behind flag, default 0)

1. SPSC ingest worker + generation/published visible snapshot (Metal copy does not hold ingest mutex).
2. LZ4 hot-ring (1024) + 64 KiB cold pages; `copy_line` / `search_regex` / compact dump still work.
3. Engine type **3** = Rust single mutator (skip `VT100Parser` / LineBuffer mutation). Types 1–2 still dual-feed. Type 0 legacy.
4. Visible Metal rows from packed `AurelianCell` (no `AurelianCellToScreenChar` on that path). Glyph keys → existing atlas/PIU.
5. Offscreen: skip Metal begin-frame when the text view is not in a window / not visible.
6. OSC 133 → `ContextSessionActivityLog` only (existing adapter). No `ContextWorkRecord`.
7. Every C-ABI export remains `catch_unwind`. `aurelian_engine_destroy` still owns teardown (join worker).

## 3. Defer

- Compiled default `AurelianEngineType=3` (spec Phase 5).
- Instruments vanity gates (250 MB/s, <8% main, <350 MB RSS, <2 ms, 10k ANSI fixtures).
- GPU cell-shader / PIU writer in Rust; CoreText atlas replacement.
- zstd (spec chose LZ4).
- OSC 1337/sixel/Kitty as a real image pipeline.
- Tmux DCS / LineBuffer reflow parity (`PARITY_EXCEPTIONS.md`).
- Chrome, sidecar CSS, work-record minting, VoiceOver rewrite.
- Deleting `VT100Parser` / `LineBuffer` from the type-0 path.
- `ModernTests` TEST_HOST `iTerm2.app` vs `2O41.app` rebrand.

## 4. Flag map (this integration)

| Value | Name | Parser | Grid SoT | Visible Metal | Compiled default |
|---|---|---|---|---|---|
| 0 | legacy | VT100Parser | LineBuffer | `screen_char_t` | **yes** |
| 1 | shadow | dual | LineBuffer | legacy | no |
| 2 | hybridRust | dual | LineBuffer + rust shadow | packed `AurelianCell` visible rows | no |
| 3 | cutover | **Rust only** | **aurelian_grid** | packed `AurelianCell` (all lines) | **no** |
