//! Packed 16-byte cell. `repr(C)` not packed — layout is already 16 bytes.

pub const FLAG_BOLD: u16 = 1 << 0;
pub const FLAG_FAINT: u16 = 1 << 1;
pub const FLAG_ITALIC: u16 = 1 << 2;
pub const FLAG_UNDERLINE: u16 = 1 << 3;
pub const FLAG_STRIKETHROUGH: u16 = 1 << 4;
pub const FLAG_INVERSE: u16 = 1 << 5;
pub const FLAG_BLINK: u16 = 1 << 6;
pub const FLAG_INVISIBLE: u16 = 1 << 7;

pub const COLOR_MODE_INDEXED: u32 = 1;
pub const COLOR_MODE_RGB: u32 = 3;
const COLOR_MODE_SHIFT: u32 = 24;
const COLOR_PAYLOAD_MASK: u32 = 0x00FF_FFFF;

#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Cell {
    pub codepoint: u32,
    pub fg_color: u32,
    pub bg_color: u32,
    pub flags: u16,
    pub width: u8,
    pub reserved: u8,
}

const _: () = assert!(std::mem::size_of::<Cell>() == 16);
const _: () = assert!(std::mem::align_of::<Cell>() == 4);

impl Default for Cell {
    fn default() -> Self {
        Self::empty()
    }
}

impl Cell {
    pub const fn empty() -> Self {
        Self {
            codepoint: 0,
            fg_color: 0,
            bg_color: 0,
            flags: 0,
            width: 1,
            reserved: 0,
        }
    }

    pub fn glyph(codepoint: u32, width: u8, fg: u32, bg: u32, flags: u16) -> Self {
        Self {
            codepoint,
            fg_color: fg,
            bg_color: bg,
            flags,
            width,
            reserved: 0,
        }
    }

    pub fn continuation(fg: u32, bg: u32, flags: u16) -> Self {
        Self {
            codepoint: 0,
            fg_color: fg,
            bg_color: bg,
            flags,
            width: 0,
            reserved: 0,
        }
    }

    pub fn is_empty(self) -> bool {
        self.codepoint == 0 && self.width != 0
    }

    pub fn is_continuation(self) -> bool {
        self.width == 0
    }
}

pub const fn color_default() -> u32 {
    0
}

pub const fn color_indexed(index: u8) -> u32 {
    (COLOR_MODE_INDEXED << COLOR_MODE_SHIFT) | (index as u32)
}

pub const fn color_rgb(r: u8, g: u8, b: u8) -> u32 {
    (COLOR_MODE_RGB << COLOR_MODE_SHIFT)
        | ((r as u32) << 16)
        | ((g as u32) << 8)
        | (b as u32)
}

pub const fn color_mode(color: u32) -> u32 {
    color >> COLOR_MODE_SHIFT
}

pub const fn color_payload(color: u32) -> u32 {
    color & COLOR_PAYLOAD_MASK
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cell_is_sixteen_bytes() {
        assert_eq!(std::mem::size_of::<Cell>(), 16);
    }
}
