//! Hot uncompressed ring + LZ4-compressed cold pages.
//!
//! Oldest lines live in cold pages (64 KiB uncompressed packing, LZ4).
//! The newest `HOT_LINES` rows stay uncompressed for the viewport and
//! recent search hits.

use std::collections::VecDeque;

use crate::cell::Cell;

pub const HOT_LINES: usize = 1024;
pub const COLD_UNCOMPRESSED_TARGET: usize = 64 * 1024;

pub struct ColdPage {
    compressed: Vec<u8>,
    line_count: usize,
    cols: u32,
}

pub struct Scrollback {
    hot: VecDeque<Vec<Cell>>,
    cold: Vec<ColdPage>,
    max_lines: usize,
    cols: u32,
    hot_limit: usize,
    cold_lines: usize,
}

impl Scrollback {
    pub fn new(cols: u32, max_lines: usize) -> Self {
        Self::with_hot_limit(cols, max_lines, HOT_LINES)
    }

    pub fn with_hot_limit(cols: u32, max_lines: usize, hot_limit: usize) -> Self {
        Self {
            hot: VecDeque::new(),
            cold: Vec::new(),
            max_lines,
            cols: cols.max(1),
            hot_limit: hot_limit.max(1),
            cold_lines: 0,
        }
    }

    pub fn len(&self) -> usize {
        self.cold_lines + self.hot.len()
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }

    pub fn push(&mut self, row: Vec<Cell>) {
        if self.max_lines == 0 {
            return;
        }
        self.hot.push_back(row);
        self.spill_hot();
        self.evict_to_max();
    }

    pub fn set_cols(&mut self, cols: u32) {
        let cols = cols.max(1);
        self.cols = cols;
        for row in &mut self.hot {
            row.resize(cols as usize, Cell::empty());
        }
    }

    pub fn copy_line(&self, abs: usize, out: &mut [Cell]) -> bool {
        let cols = self.cols as usize;
        if out.len() < cols || abs >= self.len() {
            return false;
        }
        if abs < self.cold_lines {
            return self.copy_cold_line(abs, out);
        }
        let hot_i = abs - self.cold_lines;
        let row = &self.hot[hot_i];
        write_row(row, out, cols);
        true
    }

    pub fn for_each_line<F: FnMut(&[Cell])>(&self, mut f: F) {
        for page in &self.cold {
            if let Ok(rows) = decompress_page(page) {
                for row in rows {
                    f(&row);
                }
            }
        }
        for row in &self.hot {
            f(row);
        }
    }

    fn spill_hot(&mut self) {
        while self.hot.len() > self.hot_limit {
            self.flush_cold_page();
        }
    }

    fn flush_cold_page(&mut self) {
        if self.hot.is_empty() {
            return;
        }
        let cols = self.cols as usize;
        let bytes_per_line = cols * std::mem::size_of::<Cell>();
        let target_lines = (COLD_UNCOMPRESSED_TARGET / bytes_per_line.max(1)).max(1);
        let take = target_lines.min(self.hot.len().saturating_sub(self.hot_limit).max(1));
        let take = take.min(self.hot.len());
        if take == 0 {
            return;
        }
        let mut packed = Vec::with_capacity(take * bytes_per_line);
        for _ in 0..take {
            let row = self.hot.pop_front().expect("take > 0");
            pack_row(&row, cols, &mut packed);
        }
        let compressed = lz4_flex::compress_prepend_size(&packed);
        self.cold.push(ColdPage {
            compressed,
            line_count: take,
            cols: self.cols,
        });
        self.cold_lines += take;
    }

    fn evict_to_max(&mut self) {
        while self.len() > self.max_lines {
            if let Some(page) = self.cold.first() {
                if self.len() - page.line_count >= self.max_lines || self.hot.is_empty() {
                    let page = self.cold.remove(0);
                    self.cold_lines = self.cold_lines.saturating_sub(page.line_count);
                    continue;
                }
            }
            if !self.hot.is_empty() && self.cold.is_empty() {
                self.hot.pop_front();
                continue;
            }
            break;
        }
    }

    fn copy_cold_line(&self, abs: usize, out: &mut [Cell]) -> bool {
        let mut base = 0usize;
        for page in &self.cold {
            if abs < base + page.line_count {
                let rows = match decompress_page(page) {
                    Ok(r) => r,
                    Err(_) => return false,
                };
                let i = abs - base;
                write_row(&rows[i], out, self.cols as usize);
                return true;
            }
            base += page.line_count;
        }
        false
    }
}

fn pack_row(row: &[Cell], cols: usize, packed: &mut Vec<u8>) {
    for i in 0..cols {
        let cell = row.get(i).copied().unwrap_or_else(Cell::empty);
        packed.extend_from_slice(&cell_bytes(cell));
    }
}

fn cell_bytes(cell: Cell) -> [u8; 16] {
    let mut out = [0u8; 16];
    out[0..4].copy_from_slice(&cell.codepoint.to_le_bytes());
    out[4..8].copy_from_slice(&cell.fg_color.to_le_bytes());
    out[8..12].copy_from_slice(&cell.bg_color.to_le_bytes());
    out[12..14].copy_from_slice(&cell.flags.to_le_bytes());
    out[14] = cell.width;
    out[15] = cell.reserved;
    out
}

fn cell_from_bytes(bytes: &[u8]) -> Cell {
    Cell {
        codepoint: u32::from_le_bytes(bytes[0..4].try_into().unwrap()),
        fg_color: u32::from_le_bytes(bytes[4..8].try_into().unwrap()),
        bg_color: u32::from_le_bytes(bytes[8..12].try_into().unwrap()),
        flags: u16::from_le_bytes(bytes[12..14].try_into().unwrap()),
        width: bytes[14],
        reserved: bytes[15],
    }
}

fn decompress_page(page: &ColdPage) -> Result<Vec<Vec<Cell>>, lz4_flex::block::DecompressError> {
    let raw = lz4_flex::decompress_size_prepended(&page.compressed)?;
    let cols = page.cols as usize;
    let stride = cols * 16;
    let mut rows = Vec::with_capacity(page.line_count);
    for chunk in raw.chunks(stride).take(page.line_count) {
        let mut row = Vec::with_capacity(cols);
        for cell_bytes in chunk.chunks(16).take(cols) {
            if cell_bytes.len() < 16 {
                row.push(Cell::empty());
            } else {
                row.push(cell_from_bytes(cell_bytes));
            }
        }
        while row.len() < cols {
            row.push(Cell::empty());
        }
        rows.push(row);
    }
    Ok(rows)
}

fn write_row(row: &[Cell], out: &mut [Cell], cols: usize) {
    let n = row.len().min(cols).min(out.len());
    out[..n].copy_from_slice(&row[..n]);
    let end = cols.min(out.len());
    if n < end {
        out[n..end].fill(Cell::empty());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn glyph(ch: u8) -> Cell {
        Cell::glyph(u32::from(ch), 1, 0, 0, 0)
    }

    #[test]
    fn lz4_roundtrip_cold_pages() {
        let mut sb = Scrollback::with_hot_limit(4, 10_000, 8);
        for i in 0..64u32 {
            let ch = b'A' + (i % 26) as u8;
            sb.push(vec![glyph(ch); 4]);
        }
        assert!(sb.cold_lines > 0, "expected spill into LZ4 cold pages");
        assert_eq!(sb.len(), 64);

        let mut buf = [Cell::empty(); 4];
        assert!(sb.copy_line(0, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'A'));
        assert!(sb.copy_line(25, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'Z'));
        assert!(sb.copy_line(26, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'A'));
        assert!(sb.copy_line(63, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'L'));
    }

    #[test]
    fn evicts_oldest_when_over_max() {
        let mut sb = Scrollback::with_hot_limit(2, 10, 4);
        for i in 0..20u32 {
            sb.push(vec![glyph(b'0' + (i % 10) as u8); 2]);
        }
        assert!(sb.len() <= 10);
        let mut buf = [Cell::empty(); 2];
        assert!(sb.copy_line(sb.len() - 1, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'9'));
    }
}
