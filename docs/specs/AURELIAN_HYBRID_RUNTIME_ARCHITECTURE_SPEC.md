# Aurelian Hybrid Runtime Architecture Specification

> **Document Version:** 1.0.0  
> **Target Repository:** `/Users/lesz/Developer/Aurelian_v2` (App Product: `2O41.app`)  
> **Status:** **Approved Production Architecture Specification**  
> **Authors:** Senior Systems & macOS/Rust Architect, Chief  
> **Date:** 2026-09-11  

---

## 1. Executive Summary & Runtime Topology

This specification defines the production runtime architecture for **Aurelian** (`2O41.app`), transitioning the terminal engine from legacy Objective-C dual-parse/dual-grid execution to a **Single-Mutator Rust Core (`aurelian_core`) with an AppKit Native Host**.

```
┌─────────────────────────────────────────────────────────────────────────────────────────┐
│                                macOS AppKit Host (Swift / Obj-C)                        │
│                                                                                         │
│  ┌───────────────────────┐  ┌────────────────────────┐  ┌────────────────────────────┐  │
│  │ NSWindow / PTYTab     │  │ AppKit Event Routing   │  │ VoiceOver Accessibility    │  │
│  │ Multi-pane splits     │  │ Keybindings, Menus     │  │ NSAccessibilityNavigable   │  │
│  └───────────┬───────────┘  └───────────┬────────────┘  └─────────────┬──────────────┘  │
│              │                          │                             │                 │
│              │               ┌──────────┴─────────────────────────────┴──────────────┐  │
│              │               │            AurelianLegacyReadAdapter                 │  │
│              │               │     On-demand conversion for Accessibility/Search     │  │
│              │               └────────────────────────┬──────────────────────────────┘  │
│              │                                        │                                 │
│              ▼                                        ▼                                 │
│  ┌───────────────────────────────────────────────────────────────────────────────────┐  │
│  │                    AurelianEngine (Swift Host Coordinator)                        │  │
│  │        Owns Opaque Handle • Zero Main-Thread Ingest • Per-Session Lifecycle       │  │
│  └───────────────────────────────────┬───────────────────────────────────────────────┘  │
└──────────────────────────────────────┼──────────────────────────────────────────────────┘
                                       │ C-ABI / FFI Boundary (Zero Allocations)
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────────────────┐
│                          aurelian_core (Rust Dynamic Library)                           │
│                                                                                         │
│  ┌───────────────────────────────┐     ┌─────────────────────────────────────────────┐  │
│  │ Lock-Free SPSC Ingest Worker  │     │       Double-Buffered Visible Grid          │  │
│  │  • vte 0.15 SIMD ANSI Parser  │────▶│  • Front Buffer (Lock-free Read for Metal)  │  │
│  │  • OSC 133 Block Extraction   │     │  • Back Buffer (Active Ingest Target)       │  │
│  │  • OSC 1337 Image Passthrough │     │  • AtomicU64 Generation Counter             │  │
│  └───────────────────────────────┘     └──────────────────────┬──────────────────────┘  │
│                                                               │                         │
│                                        ┌──────────────────────┴──────────────────────┐  │
│                                        │         LZ4 Chunked Scrollback Buffer       │  │
│                                        │  • Hot Viewport Ring (Uncompressed)         │  │
│                                        │  • Cold Pages (64 KiB LZ4 Compressed Chunks)│  │
│                                        │  • SIMD Multithreaded Regex Search Engine   │  │
│                                        └─────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────────────────────┘
```

### Core Architecture Commitments
1. **Single Source of Truth:** `aurelian_grid` is the exclusive mutator of active terminal cells, cursor position, selection ranges, and scrollback history. `VT100ScreenMutableState` and `LineBuffer` mutators are disabled after cutover.
2. **Lock-Free Render Path:** Metal rendering reads the front buffer via atomic generation tracking without acquiring a mutex.
3. **Zero `screen_char_t` on Visible Rows:** `iTermMetalDriver` extracts glyph keys directly from contiguous 16-byte `AurelianCell` arrays.
4. **Asynchronous Ingest Isolation:** Ingestion runs entirely on a background SPSC worker thread. The macOS Main Thread only receives frame-dirty notifications and block updates.
5. **N ≥ 10 Session Concurrency:** Offscreen sessions ingest silently with zero draw calls; scrollback is compressed with LZ4, keeping 10 resident sessions under 350 MB total RSS.

---

## 2. Rust Core Engine Subsystems (`rust_core/`)

### 2.1 Crate Hierarchy
```
rust_core/
├── Cargo.toml
└── crates/
    ├── aurelian_core/          # FFI exports, double-buffer coordinator, lifecycle
    ├── aurelian_parser/        # vte 0.15 parser, OSC 133 block dispatcher, image sink
    ├── aurelian_grid/          # Cell layout, double-buffered grid, LZ4 scrollback, search
    └── aurelian_blocks/        # Semantic block lifecycle and status tracking
```

### 2.2 Memory Layout Contracts

#### Packed 16-Byte Cell (`aurelian_grid::Cell`)
```rust
#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Cell {
    pub codepoint: u32,       // UTF-32 codepoint (or lookup index for grapheme cluster)
    pub fg_color: u32,        // 0x00RRGGBB (or palette index + mode tag)
    pub bg_color: u32,        // 0x00RRGGBB (or palette index + mode tag)
    pub flags: u16,           // Bitflags: Bold(1), Faint(2), Italic(4), Underline(8), Strikethrough(16), Inverse(32), Blink(64)
    pub width: u8,            // 1 = normal, 2 = wide (CJK/Emoji), 0 = DWC continuation cell
    pub reserved: u8,         // Memory alignment padding
}

const _: () = assert!(std::mem::size_of::<Cell>() == 16);
```

#### Double-Buffered Visible Matrix (`aurelian_grid::DoubleBufferedGrid`)
```rust
pub struct DoubleBufferedGrid {
    buffers: [Vec<Cell>; 2],
    active_index: AtomicUsize,
    generation: AtomicU64,
    cols: usize,
    rows: usize,
}
```

#### Chunked LZ4 Scrollback Buffer (`aurelian_grid::Scrollback`)
- **Hot Ring:** Last 1,024 lines stored uncompressed in contiguous row vectors.
- **Cold Chunks:** Lines exceeding the hot window are packed into 64 KiB blocks and compressed with LZ4. Decompression occurs on-demand when scrolling or searching.

---

## 3. Host Integration & Metal Render Bridge

### 3.1 Direct `AurelianCell` Metal Extractor
`sources/MetalRenderer/Glue/iTermMetalPerFrameStateRow.m` and `iTermCharacterSource.m` are updated to bypass `AurelianCellConversion.m` and `screen_char_t`:

```objc
// Direct glyph key extraction from contiguous AurelianCell buffer
- (void)populateGlyphKeysForAurelianRow:(const AurelianCell *)cells
                                  count:(int)count
                               rowState:(iTermMetalPerFrameStateRow *)rowState {
    for (int col = 0; col < count; col++) {
        const AurelianCell *cell = &cells[col];
        if (cell->codepoint <= 0x7F && !(cell->flags & (kAurelianFlagBold | kAurelianFlagItalic))) {
            // Fast-path: ASCII texture lookup
            rowState->_asciiIndices[col] = (uint8_t)cell->codepoint;
        } else {
            // CoreText Atlas lookup via decomposed UTF-32 glyph key
            iTermMetalGlyphKey key = iTermMetalGlyphKeyFromAurelianCell(cell);
            rowState->_glyphKeys[col] = key;
        }
    }
}
```

### 3.2 Offscreen Session Throttling
Background sessions in inactive tabs retain their Rust engine instance and PTY worker, but disable their `MTKView` drawing loop (`isPaused = YES`), consuming **0 GPU cycles and 0 VRAM**.

---

## 4. C-ABI & Swift Bridge Headers

### 4.1 C-ABI Header (`rust_core/include/AurelianCoreBridge.h`)
```c
#ifndef AurelianCoreBridge_h
#define AurelianCoreBridge_h

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AurelianEngineOpaque AurelianEngineOpaque;

typedef struct {
    uint32_t codepoint;
    uint32_t fg_color;
    uint32_t bg_color;
    uint16_t flags;
    uint8_t width;
    uint8_t reserved;
} AurelianCell;

typedef struct {
    const AurelianCell *cells_ptr;
    size_t total_cells;
    uint32_t cols;
    uint32_t rows;
    uint32_t cursor_col;
    uint32_t cursor_row;
    bool cursor_visible;
    bool dirty;
    uint64_t generation;
} AurelianRenderBatch;

typedef struct {
    uint64_t block_id;
    uint64_t start_row;
    uint64_t end_row;
    const char *command_text;
    int32_t exit_code;
    uint8_t status;
} AurelianBlockEvent;

typedef void (*AurelianBlockCallback)(AurelianBlockEvent event, void *context);
typedef void (*AurelianImageCallback)(const uint8_t *data, size_t length, void *context);

// Lifecycle
AurelianEngineOpaque *aurelian_engine_create(uint32_t cols, uint32_t rows, size_t max_scrollback);
void aurelian_engine_destroy(AurelianEngineOpaque *engine);

// Asynchronous Ingest
void aurelian_engine_feed_bytes(AurelianEngineOpaque *engine, const uint8_t *bytes, size_t length);
void aurelian_engine_resize(AurelianEngineOpaque *engine, uint32_t new_cols, uint32_t new_rows);

// Lock-Free Render Synchronization
AurelianRenderBatch aurelian_engine_get_render_batch(AurelianEngineOpaque *engine);
void aurelian_engine_mark_clean(AurelianEngineOpaque *engine, uint64_t generation);

// Scrollback & Line Extraction
size_t aurelian_engine_copy_line(AurelianEngineOpaque *engine, int64_t line_number, AurelianCell *out_buffer, size_t max_cols);
int64_t aurelian_engine_get_scrollback_line_count(AurelianEngineOpaque *engine);

// Semantic Callbacks
void aurelian_engine_register_block_callback(AurelianEngineOpaque *engine, AurelianBlockCallback callback, void *context);
void aurelian_engine_register_image_callback(AurelianEngineOpaque *engine, AurelianImageCallback callback, void *context);

// SIMD Search
int64_t aurelian_engine_search_regex(AurelianEngineOpaque *engine, const char *pattern, bool case_sensitive);

#ifdef __cplusplus
}
#endif

#endif /* AurelianCoreBridge_h */
```

---

## 5. Phased Implementation Roadmap

```
┌─────────────────────────────────────────────────────────────────────────────┐
│             Phase 1: Lock-Free SPSC Ingestion & Double Buffering            │
│  • Implement SPSC queue in aurelian_core to isolate PTY byte ingestion      │
│  • Implement DoubleBufferedGrid with atomic generation swap                 │
│  • Eliminate Mutex contention on the hot render path                        │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │ Gate 1: PTY throughput > 250 MB/s
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                 Phase 2: Direct Metal AurelianCell Extraction               │
│  • Update iTermMetalPerFrameStateRow to read AurelianCell directly          │
│  • Bypass AurelianCellConversion.m (zero screen_char_t on visible rows)     │
│  • Validate 120 FPS Metal frame time (< 2.0 ms per frame)                   │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │ Gate 2: Zero visual/glyph regressions
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                Phase 3: LZ4 Compressed Scrollback & Search Engine           │
│  • Implement chunked page LZ4 compression in aurelian_grid                  │
│  • Implement multithreaded regex search in Rust                             │
│  • Validate memory budget (10 sessions × 100k lines < 350 MB total RSS)     │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │ Gate 3: Memory footprint < 350 MB
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│               Phase 4: Single Mutator Cutover & Read Adapters               │
│  • Disable legacy VT100Parser and LineBuffer mutation paths                 │
│  • Route VoiceOver / Accessibility through AurelianLegacyReadAdapter        │
│  • Route OSC 1337 image payloads via AurelianImageCallback                  │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │ Gate 4: 100% ANSI Parity Suite Pass
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                     Phase 5: Production Release Cutover                     │
│  • Flip compiled default of AurelianEngineType from 0 (Legacy) to 3 (Rust)  │
│  • Maintain runtime fallback toggle in Advanced Settings for safety         │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 6. Verification Gates & Acceptance Criteria

| Gate | Verification Area | Target Acceptance Threshold | Test Command / Harness |
| :--- | :--- | :--- | :--- |
| **GATE-1** | Single-Core Stream Throughput | **> 250 MB/sec** sustained stream parsing | `cargo bench -p aurelian_core` |
| **GATE-2** | Main Thread Responsiveness | **Main Thread CPU < 8%** during 100 MB/s flood | Xcode Instruments Time Profiler |
| **GATE-3** | N=10 Memory Footprint | **Total RSS < 350 MB** (10 sessions × 100k lines) | Xcode Instruments Allocations |
| **GATE-4** | Metal Render Frame Time | **< 2.0 ms per frame** at 120 FPS / ProMotion | Metal System Trace in Instruments |
| **GATE-5** | ANSI / Escape Sequence Parity | **100% Pass** on 10,000 terminal replay test fixtures | `ModernTests/RustCoreParityTests.swift` |

---

## 7. Hard System Invariants

1. **Zero Panic across C-ABI Boundary:** Every exported Rust function must wrap its internal execution in `std::panic::catch_unwind`.
2. **Explicit Handle Deallocation:** Rust grid memory must be freed exclusively through `aurelian_engine_destroy`.
3. **Strict Sidecar Separation:** Terminal OSC 133 command blocks map strictly to `ContextSessionActivityLog`; they must never mint `ContextWorkRecord` objects or mutate agent tasks.
4. **Preserved AppKit Host:** Windowing, tabs, splits, menus, preferences, and VoiceOver accessibility remain 100% AppKit-hosted.
