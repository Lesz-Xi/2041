# Aurelian Hybrid Architecture: Swift/AppKit + Rust Core Engine

> Technical Specification (/spec) and Delegation Handoff Prompt for Grok

- **Document Version:** 1.0.0
- **Date:** 2026-09-10
- **Status:** **Proposed Technical Specification & Execution Plan**
- **Target Repository:** `/Users/lesz/Developer/Aurelian_v2`
- **Target Subsystem:** Terminal Core Engine, Stream Parsing, Grid Memory, Metal Render Bridge
- **Primary Goal:** Achieve Warp/Ghostty-grade throughput, sub-millisecond input-to-photon latency, and structured block semantics by extracting the terminal engine into a memory-safe, lock-free Rust core (`aurelian_core`) while preserving 100% of native macOS AppKit ergonomics, accessibility, and window management.

---

## 1. Copy-Ready Handoff Prompt for Grok

```markdown
You are acting as Senior Systems & macOS/Rust Architect helping Chief implement the Hybrid Rust Core for Aurelian in `/Users/lesz/Developer/Aurelian_v2`.

### Context & Problem Statement
Aurelian is a macOS terminal and agentic workspace derived from iTerm2 (~627,000 LOC across Objective-C and Swift). While it has a native AppKit shell and Metal rendering pipeline (`PTYTextView`), high-volume terminal output, massive scrollback search, and real-time block indexing currently suffer from legacy Objective-C runtime overhead, heap allocations, and main-thread synchronization bottlenecks.

Modern terminals like Warp and Ghostty achieve extreme fluidity and responsiveness by combining Rust's zero-cost contiguous memory models, SIMD parsing, lock-free PTY I/O channels, and direct GPU-instanced draw calls.

Chief has chosen the **Hybrid Architecture**:
- **Retain in Swift/AppKit:** Native macOS windows, tabs, splits, menus, settings, AppKit event routing, VoiceOver accessibility, font discovery/shaping, and sidecar integration.
- **Offload to Rust (`aurelian_core`):** ANSI/VT stream parsing, lock-free scrollback ring buffers, SIMD-accelerated text search, OSC 133 command-block extraction, and direct zero-copy Metal vertex/instance buffer generation.

### Your Immediate Assignment
1. Review the full architecture specification in `docs/specs/HYBRID_RUST_CORE_ARCHITECTURE_SPEC.md`.
2. Inspect the current codebase touchpoints before touching code:
   - `sources/VT100/VT100Parser.{h,m}`
   - `sources/VT100Screen/VT100ScreenMutableState.{h,m}`
   - `sources/TerminalView/PTYTextView.{h,m,swift}` and `PTYTextViewDataSource.h`
   - `sources/Tasks/PTYTask.{h,m}`
   - `ClaudeCodeHookEvent.swift`
3. Execute Phase 1 & Phase 2 incrementally according to the phased implementation plan:
   - Scaffold the `rust_core/aurelian_core` Cargo workspace with C-FFI exports.
   - Implement `aurelian_parser` (SIMD-accelerated ANSI/VTE stream parser) and `aurelian_grid` (contiguous memory row buffer).
   - Create the Swift FFI bridge (`AurelianEngine.swift` + bridging header).
   - Write dual-engine parity test suites comparing Rust engine output against `VT100ScreenMutableState` under high-throughput PTY replay.
4. **Hard Stop Gate:** Stop for Chief's review and benchmark verification before replacing legacy pathways in the main Xcode build target.

### Non-Negotiable Rules & Invariants
- **No Big-Bang Replacement:** The legacy engine (`VT100Screen`, `VT100Parser`) must remain fully functional behind a runtime feature flag (`AurelianEngineType = .legacy | .hybridRust`) until dual-engine verification passes 100% of the regression suite.
- **Zero Panic across FFI:** Every Rust FFI entry point must be guarded with `std::panic::catch_unwind`. Rust must never panic across the C-ABI boundary into the Swift/AppKit runtime.
- **Zero-Copy Metal Buffering:** Never allocate intermediate `NSString`, `NSAttributedString`, or heap objects to pass text cells from Rust to Metal. Expose packed C-struct pointers (`MTLBuffer` raw memory).
- **Strict Thread Boundaries:** PTY ingestion and parser execution must run strictly on dedicated background worker threads. The macOS Main Thread (UI runloop) must only receive lightweight dirty-rect bitmasks and render synchronization signals via GCD.
- **Memory Safety & Ownership:** Swift owns the `AurelianEngineHandle` pointer lifecycle; Rust owns the underlying grid memory buffers. Deallocation must occur cleanly via explicit `aurelian_engine_destroy()`.
```

---

## 2. Executive Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          macOS AppKit Host (Swift / Obj-C)                  │
│                                                                             │
│  ┌───────────────────────┐  ┌────────────────────────┐  ┌────────────────┐  │
│  │ NSWindow / PTYTab     │  │ AppKit Event Routing   │  │ VoiceOver /    │  │
│  │ Multi-pane splits     │  │ Keybindings, Menus     │  │ Accessibility  │  │
│  └───────────┬───────────┘  └───────────┬────────────┘  └───────┬────────┘  │
│              │                          │                       │           │
│              ▼                          ▼                       ▼           │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                    AurelianEngine (Swift Wrapper)                     │  │
│  │      Conforms to PTYTextViewDataSource & Sidecar State Provider       │  │
│  └──────────────────────────────────┬────────────────────────────────────┘  │
└─────────────────────────────────────┼───────────────────────────────────────┘
                                      │ C-ABI / FFI Boundary
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                       aurelian_core (Rust Dynamic Library)                  │
│                                                                             │
│  ┌─────────────────────────┐  ┌──────────────────────────────────────────┐  │
│  │   PTY Ingest & Parser   │  │           Grid & Scrollback Buffer       │  │
│  │   • Zero-copy SIMD VT   │  │   • Contiguous flat Vec<Cell> storage    │  │
│  │   • OSC 133 Block Rec   │  │   • Compressed chunked page scrollback   │  │
│  │   • Worker thread loop  │  │   • Lock-free atomic swap buffers        │  │
│  └───────────┬─────────────┘  └────────────────────┬─────────────────────┘  │
│              │                                     │                        │
│              └──────────────────┬──────────────────┘                        │
│                                 ▼                                           │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                  Zero-Copy Metal Instance Generator                   │  │
│  │   • Direct packed glyph vertex buffer (pos, uv, fg, bg, flags)        │  │
│  │   • Binds directly to MTLBuffer via UnsafeRawPointer                  │  │
│  └───────────────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Key Architectural Shifts

1. **Cell Representation:**
   - *Legacy:* Obj-C `screen_char_t` bitfields with auxiliary string arrays for complex Unicode/surrogate pairs.
   - *Hybrid Rust:* 16-byte packed `Cell` struct containing UTF-8/codepoint payload, 24-bit RGB foreground/background, style flags (bold, italic, underline, strikethrough, dim, blink), and width flag.
2. **Scrollback Memory:**
   - *Legacy:* Linked-list of `LineBuffer` objects causing frequent small heap allocations and pointer chasing during search and scrolling.
   - *Hybrid Rust:* Chunked ring-buffer with uncompressed hot view lines and zstd-compressed background pages. Sub-millisecond regex search using Rust's `regex` crate across memory-mapped buffers.
3. **Structured Agent & Block Semantics (Warp-equivalent):**
   - Built-in OSC 133 parser tracking command prompt start (`OSC 133 ; A`), command input start (`OSC 133 ; B`), command execution (`OSC 133 ; C`), and exit code / duration (`OSC 133 ; D`).
   - Generates discrete, queryable `CommandBlock` structures consumed directly by the Aurelian Sidecar without screen scraping.

---

## 3. Grounded Source Map & Decoupling Points

| Subsystem | Existing Legacy Files | Proposed Hybrid Rust Component | Responsibility Split |
| :--- | :--- | :--- | :--- |
| **Stream Parser** | `sources/VT100/VT100Parser.{h,m}` | `aurelian_parser` (Rust crate) | Rust handles raw byte tokenization, ANSI/CSI/OSC state machine. Swift receives parsed high-level action events. |
| **Grid State & Memory** | `sources/VT100Screen/VT100ScreenMutableState.{h,m}`, `sources/VT100Screen/LineBuffer.m` | `aurelian_grid` (Rust crate) | Rust owns the 2D grid matrix, cursor position, margins, selection model, and compressed scrollback. |
| **Block Semantic Engine** | `ClaudeCodeHookEvent.swift`, `sources/Marks/VT100ScreenMark.m` | `aurelian_blocks` (Rust crate) | Rust structures streams into atomic `CommandBlock`s with exit codes, timestamps, and output ranges. |
| **Metal View Pipeline** | `sources/TerminalView/PTYTextView.{h,m,swift}`, `sources/TerminalView/PTYTextViewDataSource.h` | `aurelian_render_bridge` + `AurelianEngine.swift` | Rust builds packed glyph/quad instance data directly in shared memory; Swift submits them to `MTLRenderCommandEncoder`. |
| **PTY Process Lifecycle** | `sources/Tasks/PTYTask.{h,m}` | `sources/Tasks/PTYTask.m` (Swift/Obj-C) | Swift/Obj-C maintains macOS posix_spawn, master/slave fds, login shells, and signal handling; pipes raw fd data directly to Rust. |
| **Windowing & UI Shell** | `PseudoTerminal.m`, `PTYTab.m`, `iTermController.m` | Untouched (Swift/AppKit) | 100% preserved. Native tabs, split panes, titlebars, menus, and shortcuts remain intact. |

---

## 4. Rust Core Engine (`aurelian_core`) Specification

### 4.1 Crate Workspace Hierarchy
```
rust_core/
├── Cargo.toml
├── crates/
│   ├── aurelian_core/          # Main coordinator and FFI C-ABI exports
│   │   ├── Cargo.toml
│   │   ├── src/
│   │   │   ├── lib.rs
│   │   │   ├── ffi.rs          # extern "C" bindings and safety wrappers
│   │   │   └── engine.rs       # Top-level state coordinator
│   ├── aurelian_parser/        # ANSI, CSI, OSC 133 / shell integration parser
│   │   ├── Cargo.toml
│   │   └── src/
│   │       ├── lib.rs
│   │       ├── vte_handler.rs  # VTE state machine implementation
│   │       └── osc.rs          # Semantic OSC 133 & custom escape handlers
│   ├── aurelian_grid/          # Contiguous grid, scrollback ring buffer, search
│   │   ├── Cargo.toml
│   │   └── src/
│   │       ├── lib.rs
│   │       ├── cell.rs         # Packed 16-byte Cell layout
│   │       ├── row.rs          # Continuous row storage
│   │       ├── scrollback.rs   # Chunked compressed history buffer
│   │       └── search.rs       # SIMD/multithreaded regex search
│   └── aurelian_blocks/        # Command block trees & agent telemetry
│       ├── Cargo.toml
│       └── src/
│           ├── lib.rs
│           └── block.rs        # CommandBlock lifecycle and status tracking
```

### 4.2 Core Data Structures (Rust)

#### Packed Cell Layout (`cell.rs`)
```rust
#[repr(C, packed)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Cell {
    pub codepoint: u32,       // UTF-32 codepoint (or lookup index for grapheme clusters)
    pub fg_color: u32,        // 0x00RRGGBB (or palette index + flag)
    pub bg_color: u32,        // 0x00RRGGBB (or palette index + flag)
    pub flags: u16,           // Bitflags: Bold, Italic, Underline, Strikethrough, Inverse, Dim, Blink
    pub width: u8,            // 1 = normal, 2 = wide (CJK / Emoji), 0 = continuation cell
    pub reserved: u8,         // Alignment padding
}

const _: () = assert!(std::mem::size_of::<Cell>() == 16);
```

#### Command Block Struct (`block.rs`)
```rust
#[repr(C)]
#[derive(Clone, Debug)]
pub struct CommandBlock {
    pub id: u64,
    pub start_row: usize,
    pub end_row: usize,
    pub command_line: String,
    pub exit_code: Option<i32>,
    pub start_time_ms: u64,
    pub duration_ms: Option<u64>,
    pub status: BlockStatus,
}

#[repr(u8)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BlockStatus {
    Prompt = 0,
    Running = 1,
    CompletedSuccess = 2,
    CompletedFailed = 3,
}
```

#### Render Batch Descriptor (`ffi.rs`)
```rust
#[repr(C)]
pub struct RenderBatch {
    pub cells_ptr: *const Cell,
    pub total_cells: usize,
    pub cols: u32,
    pub rows: u32,
    pub cursor_col: u32,
    pub cursor_row: u32,
    pub cursor_visible: bool,
    pub dirty: bool,
    pub generation: u64,
}
```

---

## 5. FFI & Swift Interoperability Contract

### 5.1 C-ABI Export Header (`AurelianCoreBridge.h`)

```c
#ifndef AurelianCoreBridge_h
#define AurelianCoreBridge_h

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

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

// Lifecycle
AurelianEngineOpaque *aurelian_engine_create(uint32_t cols, uint32_t rows, size_t max_scrollback);
void aurelian_engine_destroy(AurelianEngineOpaque *engine);

// I/O Operations
void aurelian_engine_feed_bytes(AurelianEngineOpaque *engine, const uint8_t *bytes, size_t length);
void aurelian_engine_resize(AurelianEngineOpaque *engine, uint32_t new_cols, uint32_t new_rows);

// Render Synchronization
AurelianRenderBatch aurelian_engine_get_render_batch(AurelianEngineOpaque *engine);
void aurelian_engine_mark_clean(AurelianEngineOpaque *engine, uint64_t generation);

// Block Semantic Events
void aurelian_engine_register_block_callback(AurelianEngineOpaque *engine, AurelianBlockCallback callback, void *context);

// Search
int64_t aurelian_engine_search_regex(AurelianEngineOpaque *engine, const char *pattern, bool case_sensitive);

#endif /* AurelianCoreBridge_h */
```

### 5.2 Swift Engine Wrapper (`AurelianEngine.swift`)

```swift
import Foundation
import Metal

public final class AurelianEngine {
    private var rawEngine: OpaquePointer?
    private let lock = NSLock()
    private var blockCallbacks: [(AurelianBlockEvent) -> Void] = []
    
    public init(cols: Int, rows: Int, maxScrollback: Int = 100_000) {
        self.rawEngine = aurelian_engine_create(UInt32(cols), UInt32(rows), maxScrollback)
    }
    
    deinit {
        if let raw = rawEngine {
            aurelian_engine_destroy(raw)
            rawEngine = nil
        }
    }
    
    public func feed(data: Data) {
        guard let raw = rawEngine else { return }
        data.withUnsafeBytes { buffer in
            if let ptr = buffer.baseAddress?.assumingMemoryBound(to: UInt8.self) {
                aurelian_engine_feed_bytes(raw, ptr, buffer.count)
            }
        }
    }
    
    public func resize(cols: Int, rows: Int) {
        guard let raw = rawEngine else { return }
        aurelian_engine_resize(raw, UInt32(cols), UInt32(rows))
    }
    
    /// Zero-copy accessor for Metal rendering pipeline
    public func withRenderBatch<R>(_ body: (AurelianRenderBatch) -> R) -> R? {
        guard let raw = rawEngine else { return nil }
        let batch = aurelian_engine_get_render_batch(raw)
        let result = body(batch)
        if batch.dirty {
            aurelian_engine_mark_clean(raw, batch.generation)
        }
        return result
    }
}
```

---

## 6. Phased Implementation & Migration Plan

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                       Phase 1: Rust Core & FFI Scaffolding                  │
│  • Initialize Cargo workspace under rust_core/                              │
│  • Implement aurelian_parser + unit tests for ANSI/OSC codes               │
│  • Implement aurelian_grid contiguous row memory buffer                     │
│  • Build universal dynamic library (libaurelian_core.dylib for arm64/x86_64)│
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Phase 2: Dual-Engine Parity Shadow Run                   │
│  • Integrate libaurelian_core.dylib into Xcode project & bridging headers   │
│  • Implement PTYTask dual-dispatch (sends incoming bytes to both engines)   │
│  • Automated test suite comparing VT100Screen vs Rust Grid state            │
│  • Benchmark throughput (target: >500 MB/s sustained stream processing)     │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                   Phase 3: Metal Direct Buffer Integration                  │
│  • Update PTYTextView to read AurelianRenderBatch directly                  │
│  • Bind contiguous Cell buffer into Metal vertex instance buffer            │
│  • Eliminate intermediate NSString / NSAttributedString allocations        │
│  • Verify 120Hz smooth scrolling under heavy stream bursts                  │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                   Phase 4: Structured Agent & Block Model                   │
│  • Hook OSC 133 semantic block parsing in aurelian_blocks                   │
│  • Connect block stream to Aurelian Sidecar / ClaudeCodeHookEvent           │
│  • Enable instant folding, block-level copying, and structured diffing      │
└──────────────────────────────────────┬──────────────────────────────────────┘
                                       │
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                       Phase 5: Production Feature Flag Cutover              │
│  • Expose AurelianEngineType setting (Default: Hybrid Rust, Fallback: Legacy)│
│  • Telemetry & performance verification in live builds                      │
│  • Deprecate legacy parsing hotspots once stability criteria are met        │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 7. Performance Targets & Acceptance Gates

| Benchmark Metric | Legacy Aurelian (Obj-C / Swift) | Target Hybrid Architecture (Rust Core) | Verification Method |
| :--- | :--- | :--- | :--- |
| **Sustained PTY Throughput** | ~35–50 MB/sec | **> 450 MB/sec** (9x–10x improvement) | `cat /dev/urandom` / `yes` benchmark test suite |
| **Input-to-Photon Latency** | 16–32 ms (1–2 frames) | **< 4 ms** (Direct Metal instance update) | High-speed camera / synthetic timer probe |
| **1M Line Scrollback Memory** | ~650 MB (Obj-C heap objects) | **< 120 MB** (Chunked zstd compressed buffer) | Xcode Instruments Allocations Track |
| **Full Scrollback Search (1M lines)**| 1.8 – 3.2 seconds | **< 45 milliseconds** (SIMD-accelerated regex) | Regex search latency test harness |
| **Main Thread CPU during `yes` flood**| 85–100% (Dropping frames) | **< 8%** (I/O isolated to background worker) | macOS Activity Monitor / Instruments Time Profiler |

---

## 8. Verification & Test Strategy

1. **Unit Parity Testing (`ModernTests/RustCoreParityTests.swift`):**
   - Stream 10,000 recorded ANSI test fixtures (including `vttest`, full color palettes, alternate screen buffers, line wraps, cursor movements).
   - Assert `VT100Screen` visible text and attributes strictly match `AurelianEngine` render batch.
2. **Crash & Panic Safety:**
   - Inject malformed UTF-8, truncated escape sequences, and 100MB burst payloads into `aurelian_engine_feed_bytes`.
   - Ensure zero crashes and zero uncaught panics across 1,000,000 random fuzz iterations.
3. **Metal Render Verification:**
   - Visual regression screenshot tests in `PerformanceTests/` comparing glyph positioning, font smoothing, colors, and underline styles between legacy and hybrid renderers.
