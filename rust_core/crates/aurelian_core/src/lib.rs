//! Aurelian hybrid terminal engine coordinator and C-ABI exports.

mod engine;
pub mod ffi;

pub use engine::Engine;
pub use ffi::*;
