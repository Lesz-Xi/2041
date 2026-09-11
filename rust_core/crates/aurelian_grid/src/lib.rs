//! Contiguous terminal grid and LZ4-chunked scrollback.

mod cell;
mod grid;
mod scrollback;

pub use cell::{
    color_default, color_indexed, color_mode, color_payload, color_rgb, Cell, FLAG_BLINK,
    FLAG_BOLD, FLAG_FAINT, FLAG_INVISIBLE, FLAG_INVERSE, FLAG_ITALIC, FLAG_STRIKETHROUGH,
    FLAG_UNDERLINE,
};
pub use grid::{Grid, Pen};
pub use scrollback::{Scrollback, COLD_UNCOMPRESSED_TARGET, HOT_LINES};
