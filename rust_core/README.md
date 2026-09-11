# aurelian_core

Hybrid Rust terminal engine for Aurelian. Opt-in via `AurelianEngineType` (compiled default **0 / legacy**). Type 3 is Rust-only ingest + LZ4 scrollback + published visible snapshot; Metal reads packed cells without `screen_char_t`.

## Build

```
export MACOSX_DEPLOYMENT_TARGET=12.0
cd rust_core
cargo test --workspace
cargo build --release --target aarch64-apple-darwin
```

From the repo root:

```
make aurelian_core
```

This copies `libaurelian_core.dylib` to `ThirdParty/libaurelian_core/lib/` with install name `@rpath/libaurelian_core.dylib`.

## FFI ownership

- Swift owns the `AurelianEngineOpaque *` and must call `aurelian_engine_destroy`.
- Rust owns grid memory.
- `AurelianRenderBatch.cells_ptr` is valid until the next mutating call (`feed_bytes`, `resize`, `destroy`) on that handle.
- Block callback `command_text` is valid only for the duration of the callback.
- Every export is wrapped in `catch_unwind`. Rust must not panic into AppKit.

## Threading

`feed_bytes` must not run on the macOS main thread. Ingest runs on a per-engine SPSC worker. Visible `copy_visible_cells` reads a published snapshot mutex and does **not** take the ingest lock. Scrollback past the 1024-line hot ring is LZ4-compressed.
