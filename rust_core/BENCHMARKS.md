# Phase 2 measured numbers

Machine: macOS arm64, `rustc 1.94.1`, `cargo build --release --target aarch64-apple-darwin`.
Date: 2026-09-11.

| Metric | Result | Notes |
|---|---|---|
| `cargo test --workspace` | 21 passed | grid, parser, blocks, FFI |
| 8 MB burst `feed_bytes` | no panic | 128 × 64 KiB `y` |
| Sustained `feed_bytes` of `y`×80 + CRLF | **122.7 MB/s** | ctypes against `libaurelian_core.dylib`, 80×24 grid, 100k scrollback |
| Spec target | 450 MB/s | **not met**; Phase 2 does not gate on this |
| Default `AurelianEngineType` | legacy | no production-path change |

Do not treat 122.7 MB/s as the ceiling. The engine still uses a `Mutex`, uncompressed scrollback, and a vte byte loop. Phase 3 lock-free snapshot + SIMD printable skip is the next throughput lever.

## Phase 4 (terminal blocks → sidecar)

- OSC 133 maps to `ContextSessionActivityLog` as `Bash: <command>` (running → done).
- Does **not** mint `ContextWorkRecord`s. Terminal commands are session activity, not agent runs.
- Engine carries `sessionID` from `config.sessionGuid`.

## Phase 3+ (Metal cells + blocks)

- Visible Metal rows in hybrid mode (`AurelianEngineType=2`) convert packed `AurelianCell` → `screen_char_t` with no `NSString`. Glyph atlas / CoreText stay in AppKit.
- Scrollback still comes from `LineBuffer`.
- `aurelian_engine_copy_line` / `copy_visible_cells` copy under the engine mutex (no UAF of `cells_ptr` across frames).
- OSC 133 posts `AurelianCommandBlockDidUpdate`.
- Advanced setting: Terminal → “Aurelian terminal engine” (default 0 / legacy).

## Host integration

- `make Development` **BUILD SUCCEEDED**. `AurelianEngine.swift` compiled into `iTerm2SharedARC`. The app links `-laurelian_core` and copies `libaurelian_core.dylib` into `2O41.app/Contents/Frameworks`.
- `swiftc -typecheck` of `AurelianEngine.swift` against the C header succeeded.
- `ModernTests` XCTest host could not be launched: the scheme still looks for `iTerm2.app/.../iTerm2` and an ASan variant path. That is a pre-existing 2O41 rebrand issue, not introduced here. Dual-engine dump parity is covered by `cargo test` (`ascii_wrap`, CUP/SGR, alt screen, OSC 133, split CSI). Swift XCTest files are in tree for when the host path is fixed.
