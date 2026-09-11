# Phase 2 parity exceptions

Tracked disagreements between `aurelian_core` and `VT100Screen` that are **out of the Phase 2 gate**.

| Area | Why it is excluded |
|---|---|
| Combining marks / `complexChar` intern table | Rust stores the first scalar; iTerm intern table is a separate heap |
| Unicode width of ambiguous characters | iTerm uses a profile Unicode version + ambiguous-double-width flag |
| DEC private modes beyond 6/7/25/47/1047/1049/2004 | Hundreds of iTerm-specific modes |
| Sixel, ReGIS, Kitty graphics, inline images | Parser scope cut |
| Tmux DCS, SSH conductor nested parsers | Nested `VT100Parser` instances |
| Interval-tree marks, annotations, DVR, portholes | AppKit-side objects, not grid cells |
| LineBuffer reflow on resize | Phase 1 resize clips/pads |
| Default-vs-indexed empty-cell color identity | Compact dump ignores color |
| `VT100_MIXED_ASCII_CR_LF` gang tokens | Legacy fast path, not a byte-stream difference |
