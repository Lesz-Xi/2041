use regex::RegexBuilder;
use unicode_width::UnicodeWidthChar;

use crate::cell::{
    color_default, Cell, FLAG_BLINK, FLAG_BOLD, FLAG_FAINT, FLAG_INVISIBLE, FLAG_INVERSE,
    FLAG_ITALIC, FLAG_STRIKETHROUGH, FLAG_UNDERLINE,
};
use crate::scrollback::Scrollback;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Pen {
    pub fg: u32,
    pub bg: u32,
    pub flags: u16,
}

impl Pen {
    pub fn reset() -> Self {
        Self {
            fg: color_default(),
            bg: color_default(),
            flags: 0,
        }
    }
}

#[derive(Clone, Copy, Debug)]
struct SavedCursor {
    col: u32,
    row: u32,
    pen: Pen,
    wrap_next: bool,
}

pub struct Grid {
    cols: u32,
    rows: u32,
    max_scrollback: usize,
    cells: Vec<Cell>,
    scrollback: Scrollback,
    alt_cells: Option<Vec<Cell>>,
    showing_alt: bool,
    cursor_col: u32,
    cursor_row: u32,
    cursor_visible: bool,
    wrap_next: bool,
    auto_wrap: bool,
    origin_mode: bool,
    insert_mode: bool,
    scroll_top: u32,
    scroll_bottom: u32,
    pen: Pen,
    saved: SavedCursor,
    saved_alt: SavedCursor,
    last_printed: Option<char>,
    dirty: bool,
    generation: u64,
}

impl Grid {
    pub fn new(cols: u32, rows: u32, max_scrollback: usize) -> Self {
        let cols = cols.max(1);
        let rows = rows.max(1);
        let n = (cols as usize) * (rows as usize);
        Self {
            cols,
            rows,
            max_scrollback,
            cells: vec![Cell::empty(); n],
            scrollback: Scrollback::new(cols, max_scrollback),
            alt_cells: None,
            showing_alt: false,
            cursor_col: 0,
            cursor_row: 0,
            cursor_visible: true,
            wrap_next: false,
            auto_wrap: true,
            origin_mode: false,
            insert_mode: false,
            scroll_top: 0,
            scroll_bottom: rows - 1,
            pen: Pen::reset(),
            saved: SavedCursor {
                col: 0,
                row: 0,
                pen: Pen::reset(),
                wrap_next: false,
            },
            saved_alt: SavedCursor {
                col: 0,
                row: 0,
                pen: Pen::reset(),
                wrap_next: false,
            },
            last_printed: None,
            dirty: true,
            generation: 1,
        }
    }

    pub fn cols(&self) -> u32 {
        self.cols
    }

    pub fn rows(&self) -> u32 {
        self.rows
    }

    pub fn cursor(&self) -> (u32, u32, bool) {
        (self.cursor_col, self.cursor_row, self.cursor_visible)
    }

    pub fn set_cursor_visible(&mut self, visible: bool) {
        self.cursor_visible = visible;
        self.mark_dirty();
    }

    pub fn showing_alt_screen(&self) -> bool {
        self.showing_alt
    }

    pub fn scrollback_lines(&self) -> u64 {
        self.scrollback.len() as u64
    }

    pub fn dirty(&self) -> bool {
        self.dirty
    }

    pub fn generation(&self) -> u64 {
        self.generation
    }

    pub fn mark_clean(&mut self, generation: u64) {
        if self.generation == generation {
            self.dirty = false;
        }
    }

    pub fn cells(&self) -> &[Cell] {
        &self.cells
    }

    pub fn total_lines(&self) -> u64 {
        if self.showing_alt {
            self.rows as u64
        } else {
            self.scrollback.len() as u64 + self.rows as u64
        }
    }

    /// Copy one logical line into `out` (length must be >= cols).
    /// `abs` is 0 = oldest scrollback (primary) or top of alt screen.
    pub fn copy_line(&self, abs: u64, out: &mut [Cell]) -> bool {
        let cols = self.cols as usize;
        if out.len() < cols {
            return false;
        }
        if self.showing_alt {
            if abs >= self.rows as u64 {
                return false;
            }
            let start = (abs as usize) * cols;
            out[..cols].copy_from_slice(&self.cells[start..start + cols]);
            return true;
        }
        let sb = self.scrollback.len() as u64;
        if abs < sb {
            return self.scrollback.copy_line(abs as usize, out);
        }
        let vis = abs - sb;
        if vis >= self.rows as u64 {
            return false;
        }
        let start = (vis as usize) * cols;
        out[..cols].copy_from_slice(&self.cells[start..start + cols]);
        true
    }

    pub fn copy_visible(&self, out: &mut [Cell]) -> usize {
        let n = self.cells.len().min(out.len());
        out[..n].copy_from_slice(&self.cells[..n]);
        n
    }

    pub fn pen(&self) -> Pen {
        self.pen
    }

    pub fn set_pen(&mut self, pen: Pen) {
        self.pen = pen;
    }

    pub fn current_row(&self) -> u64 {
        if self.showing_alt {
            self.cursor_row as u64
        } else {
            self.scrollback.len() as u64 + self.cursor_row as u64
        }
    }

    fn index(&self, col: u32, row: u32) -> usize {
        (row as usize) * (self.cols as usize) + (col as usize)
    }

    fn mark_dirty(&mut self) {
        self.dirty = true;
        self.generation = self.generation.wrapping_add(1).max(1);
    }

    fn top_margin(&self) -> u32 {
        if self.origin_mode {
            self.scroll_top
        } else {
            0
        }
    }

    fn bottom_margin(&self) -> u32 {
        if self.origin_mode {
            self.scroll_bottom
        } else {
            self.rows - 1
        }
    }

    fn clamp_cursor(&mut self) {
        self.cursor_col = self.cursor_col.min(self.cols.saturating_sub(1));
        self.cursor_row = self.cursor_row.min(self.rows.saturating_sub(1));
    }

    pub fn print(&mut self, c: char) {
        let width = match c.width() {
            None | Some(0) => 1,
            Some(w) => w.min(2),
        } as u8;
        if self.wrap_next && self.auto_wrap {
            self.carriage_return();
            self.line_feed();
        }
        if width == 2 && self.cursor_col + 1 >= self.cols {
            if self.auto_wrap {
                self.carriage_return();
                self.line_feed();
            } else {
                self.cursor_col = self.cols.saturating_sub(1);
            }
        }
        if self.insert_mode {
            self.insert_cells(width as u32);
        }
        let col = self.cursor_col;
        let row = self.cursor_row;
        let idx = self.index(col, row);
        self.cells[idx] = Cell::glyph(
            c as u32,
            width,
            self.pen.fg,
            self.pen.bg,
            self.pen.flags,
        );
        if width == 2 && col + 1 < self.cols {
            self.cells[idx + 1] =
                Cell::continuation(self.pen.fg, self.pen.bg, self.pen.flags);
        }
        let advance = width as u32;
        if col + advance >= self.cols {
            self.cursor_col = self.cols.saturating_sub(1);
            self.wrap_next = self.auto_wrap;
        } else {
            self.cursor_col = col + advance;
            self.wrap_next = false;
        }
        self.last_printed = Some(c);
        self.mark_dirty();
    }

    pub fn repeat_last(&mut self, count: u32) {
        if let Some(c) = self.last_printed {
            for _ in 0..count {
                self.print(c);
            }
        }
    }

    pub fn carriage_return(&mut self) {
        self.cursor_col = 0;
        self.wrap_next = false;
        self.mark_dirty();
    }

    pub fn line_feed(&mut self) {
        self.wrap_next = false;
        if self.cursor_row == self.scroll_bottom {
            self.scroll_up(1);
        } else if self.cursor_row < self.rows - 1 {
            self.cursor_row += 1;
        }
        self.mark_dirty();
    }

    pub fn reverse_index(&mut self) {
        self.wrap_next = false;
        if self.cursor_row == self.scroll_top {
            self.scroll_down(1);
        } else if self.cursor_row > 0 {
            self.cursor_row -= 1;
        }
        self.mark_dirty();
    }

    pub fn next_line(&mut self) {
        self.carriage_return();
        self.line_feed();
    }

    pub fn backspace(&mut self) {
        self.wrap_next = false;
        if self.cursor_col > 0 {
            self.cursor_col -= 1;
            self.mark_dirty();
        }
    }

    pub fn tab(&mut self) {
        self.wrap_next = false;
        let next = ((self.cursor_col / 8) + 1) * 8;
        self.cursor_col = next.min(self.cols.saturating_sub(1));
        self.mark_dirty();
    }

    pub fn bell(&mut self) {}

    pub fn cursor_up(&mut self, n: u32) {
        self.wrap_next = false;
        let n = n.max(1);
        let min_row = self.scroll_top;
        self.cursor_row = self.cursor_row.saturating_sub(n).max(min_row);
        self.mark_dirty();
    }

    pub fn cursor_down(&mut self, n: u32) {
        self.wrap_next = false;
        let n = n.max(1);
        let max_row = self.scroll_bottom;
        self.cursor_row = (self.cursor_row + n).min(max_row);
        self.mark_dirty();
    }

    pub fn cursor_forward(&mut self, n: u32) {
        self.wrap_next = false;
        let n = n.max(1);
        self.cursor_col = (self.cursor_col + n).min(self.cols.saturating_sub(1));
        self.mark_dirty();
    }

    pub fn cursor_back(&mut self, n: u32) {
        self.wrap_next = false;
        let n = n.max(1);
        self.cursor_col = self.cursor_col.saturating_sub(n);
        self.mark_dirty();
    }

    pub fn cursor_next_line(&mut self, n: u32) {
        self.cursor_down(n);
        self.cursor_col = 0;
    }

    pub fn cursor_prev_line(&mut self, n: u32) {
        self.cursor_up(n);
        self.cursor_col = 0;
    }

    pub fn set_cursor_col(&mut self, col_one_based: u32) {
        self.wrap_next = false;
        let col = col_one_based.max(1).saturating_sub(1);
        self.cursor_col = col.min(self.cols.saturating_sub(1));
        self.mark_dirty();
    }

    pub fn set_cursor_row(&mut self, row_one_based: u32) {
        self.wrap_next = false;
        let row = row_one_based.max(1).saturating_sub(1);
        let origin = self.top_margin();
        self.cursor_row = (origin + row).min(self.bottom_margin());
        self.mark_dirty();
    }

    pub fn cup(&mut self, row_one_based: u32, col_one_based: u32) {
        self.wrap_next = false;
        let row = row_one_based.max(1).saturating_sub(1);
        let col = col_one_based.max(1).saturating_sub(1);
        let origin = self.top_margin();
        self.cursor_row = (origin + row).min(self.bottom_margin());
        self.cursor_col = col.min(self.cols.saturating_sub(1));
        self.mark_dirty();
    }

    pub fn erase_in_display(&mut self, mode: u16) {
        let cursor = self.index(self.cursor_col, self.cursor_row);
        let last = self.cells.len().saturating_sub(1);
        match mode {
            1 => {
                let end = cursor.min(last);
                for cell in &mut self.cells[..=end] {
                    *cell = Cell::empty();
                }
            }
            2 | 3 => {
                for cell in &mut self.cells {
                    *cell = Cell::empty();
                }
            }
            _ => {
                for cell in &mut self.cells[cursor..] {
                    *cell = Cell::empty();
                }
            }
        }
        self.wrap_next = false;
        self.mark_dirty();
    }

    pub fn erase_in_line(&mut self, mode: u16) {
        let start = self.index(0, self.cursor_row);
        let cursor = self.index(self.cursor_col, self.cursor_row);
        let end = self.index(0, self.cursor_row) + self.cols as usize;
        match mode {
            1 => {
                for cell in &mut self.cells[start..=cursor.min(end - 1)] {
                    *cell = Cell::empty();
                }
            }
            2 => {
                for cell in &mut self.cells[start..end] {
                    *cell = Cell::empty();
                }
            }
            _ => {
                for cell in &mut self.cells[cursor..end] {
                    *cell = Cell::empty();
                }
            }
        }
        self.wrap_next = false;
        self.mark_dirty();
    }

    pub fn insert_lines(&mut self, n: u32) {
        let n = n.max(1) as usize;
        let top = self.cursor_row.max(self.scroll_top);
        let bottom = self.scroll_bottom;
        if self.cursor_row < self.scroll_top || self.cursor_row > bottom {
            return;
        }
        self.shift_rows_down(top, bottom, n);
        self.mark_dirty();
    }

    pub fn delete_lines(&mut self, n: u32) {
        let n = n.max(1) as usize;
        let top = self.cursor_row.max(self.scroll_top);
        let bottom = self.scroll_bottom;
        if self.cursor_row < self.scroll_top || self.cursor_row > bottom {
            return;
        }
        self.shift_rows_up(top, bottom, n, false);
        self.mark_dirty();
    }

    pub fn insert_chars(&mut self, n: u32) {
        self.insert_cells(n.max(1));
        self.mark_dirty();
    }

    pub fn delete_chars(&mut self, n: u32) {
        let n = n.max(1) as usize;
        let start = self.index(self.cursor_col, self.cursor_row);
        let row_end = self.index(0, self.cursor_row) + self.cols as usize;
        let n = n.min(row_end - start);
        self.cells.copy_within(start + n..row_end, start);
        for cell in &mut self.cells[row_end - n..row_end] {
            *cell = Cell::empty();
        }
        self.mark_dirty();
    }

    fn insert_cells(&mut self, n: u32) {
        let n = n as usize;
        let start = self.index(self.cursor_col, self.cursor_row);
        let row_end = self.index(0, self.cursor_row) + self.cols as usize;
        let n = n.min(row_end - start);
        if n == 0 {
            return;
        }
        self.cells.copy_within(start..row_end - n, start + n);
        for cell in &mut self.cells[start..start + n] {
            *cell = Cell::empty();
        }
    }

    pub fn set_scroll_region(&mut self, top_one_based: u32, bottom_one_based: u32) {
        let top = top_one_based.max(1).saturating_sub(1);
        let bottom = if bottom_one_based == 0 {
            self.rows - 1
        } else {
            bottom_one_based.saturating_sub(1)
        };
        if top < bottom && bottom < self.rows {
            self.scroll_top = top;
            self.scroll_bottom = bottom;
        } else {
            self.scroll_top = 0;
            self.scroll_bottom = self.rows - 1;
        }
        self.cup(1, 1);
    }

    pub fn save_cursor(&mut self) {
        let saved = SavedCursor {
            col: self.cursor_col,
            row: self.cursor_row,
            pen: self.pen,
            wrap_next: self.wrap_next,
        };
        if self.showing_alt {
            self.saved_alt = saved;
        } else {
            self.saved = saved;
        }
    }

    pub fn restore_cursor(&mut self) {
        let saved = if self.showing_alt {
            self.saved_alt
        } else {
            self.saved
        };
        self.cursor_col = saved.col;
        self.cursor_row = saved.row;
        self.pen = saved.pen;
        self.wrap_next = saved.wrap_next;
        self.clamp_cursor();
        self.mark_dirty();
    }

    pub fn enter_alt_screen(&mut self, clear: bool) {
        if self.showing_alt {
            if clear {
                self.cells.fill(Cell::empty());
            }
            return;
        }
        let primary = std::mem::replace(
            &mut self.cells,
            self.alt_cells
                .take()
                .unwrap_or_else(|| vec![Cell::empty(); (self.cols * self.rows) as usize]),
        );
        self.alt_cells = Some(primary);
        self.showing_alt = true;
        if clear {
            self.cells.fill(Cell::empty());
        }
        self.cursor_col = 0;
        self.cursor_row = 0;
        self.wrap_next = false;
        self.scroll_top = 0;
        self.scroll_bottom = self.rows - 1;
        self.mark_dirty();
    }

    pub fn exit_alt_screen(&mut self) {
        if !self.showing_alt {
            return;
        }
        let alt = std::mem::replace(
            &mut self.cells,
            self.alt_cells
                .take()
                .unwrap_or_else(|| vec![Cell::empty(); (self.cols * self.rows) as usize]),
        );
        self.alt_cells = Some(alt);
        self.showing_alt = false;
        self.scroll_top = 0;
        self.scroll_bottom = self.rows - 1;
        self.clamp_cursor();
        self.mark_dirty();
    }

    pub fn set_auto_wrap(&mut self, enabled: bool) {
        self.auto_wrap = enabled;
    }

    pub fn set_origin_mode(&mut self, enabled: bool) {
        self.origin_mode = enabled;
        self.cup(1, 1);
    }

    pub fn set_insert_mode(&mut self, enabled: bool) {
        self.insert_mode = enabled;
    }

    pub fn reset(&mut self) {
        let cols = self.cols;
        let rows = self.rows;
        let max_scrollback = self.max_scrollback;
        *self = Self::new(cols, rows, max_scrollback);
    }

    pub fn scroll_up(&mut self, n: u32) {
        let n = n.max(1) as usize;
        self.shift_rows_up(self.scroll_top, self.scroll_bottom, n, !self.showing_alt);
    }

    pub fn scroll_down(&mut self, n: u32) {
        let n = n.max(1) as usize;
        self.shift_rows_down(self.scroll_top, self.scroll_bottom, n);
    }

    fn shift_rows_up(&mut self, top: u32, bottom: u32, n: usize, capture_scrollback: bool) {
        if n == 0 || top > bottom {
            return;
        }
        let cols = self.cols as usize;
        let region_rows = (bottom - top + 1) as usize;
        let n = n.min(region_rows);
        if capture_scrollback && top == 0 && !self.showing_alt {
            for i in 0..n {
                let start = (top as usize + i) * cols;
                let row = self.cells[start..start + cols].to_vec();
                self.push_scrollback(row);
            }
        }
        let start = (top as usize) * cols;
        let end = (bottom as usize + 1) * cols;
        let shift = n * cols;
        if start + shift < end {
            self.cells.copy_within(start + shift..end, start);
        }
        for cell in &mut self.cells[end - shift..end] {
            *cell = Cell::empty();
        }
    }

    fn shift_rows_down(&mut self, top: u32, bottom: u32, n: usize) {
        if n == 0 || top > bottom {
            return;
        }
        let cols = self.cols as usize;
        let region_rows = (bottom - top + 1) as usize;
        let n = n.min(region_rows);
        let start = (top as usize) * cols;
        let end = (bottom as usize + 1) * cols;
        let shift = n * cols;
        if start + shift < end {
            self.cells.copy_within(start..end - shift, start + shift);
        }
        for cell in &mut self.cells[start..start + shift] {
            *cell = Cell::empty();
        }
    }

    fn push_scrollback(&mut self, row: Vec<Cell>) {
        self.scrollback.push(row);
    }

    pub fn resize(&mut self, new_cols: u32, new_rows: u32) {
        let new_cols = new_cols.max(1);
        let new_rows = new_rows.max(1);
        if new_cols == self.cols && new_rows == self.rows {
            return;
        }
        let mut next = vec![Cell::empty(); (new_cols * new_rows) as usize];
        let copy_cols = self.cols.min(new_cols) as usize;
        let copy_rows = self.rows.min(new_rows) as usize;
        for r in 0..copy_rows {
            let src = r * self.cols as usize;
            let dst = r * new_cols as usize;
            next[dst..dst + copy_cols]
                .copy_from_slice(&self.cells[src..src + copy_cols]);
        }
        self.cells = next;
        if let Some(alt) = self.alt_cells.as_mut() {
            let mut next_alt = vec![Cell::empty(); (new_cols * new_rows) as usize];
            let old_cols = alt.len() / self.rows.max(1) as usize;
            let old_cols = if old_cols == 0 { self.cols as usize } else { old_cols };
            let copy_cols = old_cols.min(new_cols as usize);
            let copy_rows = (alt.len() / old_cols.max(1)).min(new_rows as usize);
            for r in 0..copy_rows {
                let src = r * old_cols;
                let dst = r * new_cols as usize;
                if src + copy_cols <= alt.len() {
                    next_alt[dst..dst + copy_cols].copy_from_slice(&alt[src..src + copy_cols]);
                }
            }
            *alt = next_alt;
        }
        self.scrollback.set_cols(new_cols);
        self.cols = new_cols;
        self.rows = new_rows;
        self.scroll_top = 0;
        self.scroll_bottom = new_rows - 1;
        self.clamp_cursor();
        self.wrap_next = false;
        self.mark_dirty();
    }

    pub fn sgr_reset(&mut self) {
        self.pen = Pen::reset();
    }

    pub fn sgr_set_flag(&mut self, flag: u16, on: bool) {
        if on {
            self.pen.flags |= flag;
        } else {
            self.pen.flags &= !flag;
        }
    }

    pub fn sgr_set_fg(&mut self, color: u32) {
        self.pen.fg = color;
    }

    pub fn sgr_set_bg(&mut self, color: u32) {
        self.pen.bg = color;
    }

    pub fn apply_sgr_simple(&mut self, p: u16) {
        match p {
            0 => self.sgr_reset(),
            1 => self.sgr_set_flag(FLAG_BOLD, true),
            2 => self.sgr_set_flag(FLAG_FAINT, true),
            3 => self.sgr_set_flag(FLAG_ITALIC, true),
            4 => self.sgr_set_flag(FLAG_UNDERLINE, true),
            5 | 6 => self.sgr_set_flag(FLAG_BLINK, true),
            7 => self.sgr_set_flag(FLAG_INVERSE, true),
            8 => self.sgr_set_flag(FLAG_INVISIBLE, true),
            9 => self.sgr_set_flag(FLAG_STRIKETHROUGH, true),
            21 | 22 => {
                self.sgr_set_flag(FLAG_BOLD, false);
                self.sgr_set_flag(FLAG_FAINT, false);
            }
            23 => self.sgr_set_flag(FLAG_ITALIC, false),
            24 => self.sgr_set_flag(FLAG_UNDERLINE, false),
            25 => self.sgr_set_flag(FLAG_BLINK, false),
            27 => self.sgr_set_flag(FLAG_INVERSE, false),
            28 => self.sgr_set_flag(FLAG_INVISIBLE, false),
            29 => self.sgr_set_flag(FLAG_STRIKETHROUGH, false),
            30..=37 => self.sgr_set_fg(crate::cell::color_indexed((p - 30) as u8)),
            39 => self.sgr_set_fg(color_default()),
            40..=47 => self.sgr_set_bg(crate::cell::color_indexed((p - 40) as u8)),
            49 => self.sgr_set_bg(color_default()),
            90..=97 => self.sgr_set_fg(crate::cell::color_indexed((p - 90 + 8) as u8)),
            100..=107 => self.sgr_set_bg(crate::cell::color_indexed((p - 100 + 8) as u8)),
            _ => {}
        }
    }

    /// Compact dump matching `VT100Grid.compactLineDump` for the ASCII subset:
    /// empty → `.`, ASCII as-is, non-ASCII → `?`, continuation → `-`.
    pub fn compact_line_dump(&self, include_scrollback: bool) -> String {
        let mut out = String::new();
        if include_scrollback && !self.showing_alt {
            let mut i = 0usize;
            self.scrollback.for_each_line(|row| {
                if i > 0 {
                    out.push('\n');
                }
                dump_row(&mut out, row, self.cols as usize);
                i += 1;
            });
            if i > 0 {
                out.push('\n');
            }
        }
        for r in 0..self.rows as usize {
            if r > 0 {
                out.push('\n');
            }
            let start = r * self.cols as usize;
            dump_row(&mut out, &self.cells[start..start + self.cols as usize], self.cols as usize);
        }
        out
    }

    pub fn search_regex(&self, pattern: &str, case_sensitive: bool) -> Option<i64> {
        let mut builder = RegexBuilder::new(pattern);
        builder.case_insensitive(!case_sensitive);
        let re = builder.build().ok()?;
        let mut haystack = String::new();
        let mut row_starts: Vec<(usize, i64)> = Vec::new();
        let mut abs: i64 = 0;
        if !self.showing_alt {
            self.scrollback.for_each_line(|row| {
                row_starts.push((haystack.len(), abs));
                push_row_text(&mut haystack, row);
                haystack.push('\n');
                abs += 1;
            });
        }
        for r in 0..self.rows as usize {
            row_starts.push((haystack.len(), abs));
            let start = r * self.cols as usize;
            push_row_text(&mut haystack, &self.cells[start..start + self.cols as usize]);
            haystack.push('\n');
            abs += 1;
        }
        let m = re.find(&haystack)?;
        let byte = m.start();
        row_starts
            .iter()
            .rev()
            .find(|(start, _)| *start <= byte)
            .map(|(_, row)| *row)
    }
}

fn dump_row(out: &mut String, row: &[Cell], cols: usize) {
    for x in 0..cols {
        let cell = row.get(x).copied().unwrap_or_else(Cell::empty);
        let ch = if cell.is_continuation() {
            '-'
        } else if cell.codepoint == 0 {
            '.'
        } else if cell.codepoint > 127 {
            '?'
        } else {
            char::from_u32(cell.codepoint).unwrap_or('.')
        };
        out.push(ch);
    }
}

fn push_row_text(out: &mut String, row: &[Cell]) {
    for cell in row {
        if cell.is_continuation() {
            continue;
        }
        if cell.codepoint == 0 {
            out.push(' ');
        } else if let Some(ch) = char::from_u32(cell.codepoint) {
            out.push(ch);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wraps_ascii_at_width_five() {
        let mut g = Grid::new(5, 4, 100);
        for c in "abcdefgh".chars() {
            g.print(c);
        }
        g.carriage_return();
        g.line_feed();
        for c in "ijkl".chars() {
            g.print(c);
        }
        g.carriage_return();
        g.line_feed();
        assert_eq!(
            g.compact_line_dump(false),
            "abcde\nfgh..\nijkl.\n....."
        );
    }

    #[test]
    fn cup_and_erase() {
        let mut g = Grid::new(4, 2, 10);
        for c in "abcd".chars() {
            g.print(c);
        }
        g.cup(1, 1);
        g.erase_in_line(0);
        assert_eq!(g.compact_line_dump(false), "....\n....");
    }

    #[test]
    fn scrollback_captures_primary() {
        let mut g = Grid::new(2, 2, 10);
        for c in "aabbcc".chars() {
            g.print(c);
        }
        assert_eq!(g.scrollback_lines(), 1);
        assert_eq!(g.compact_line_dump(true), "aa\nbb\ncc");
    }

    #[test]
    fn wide_char_continuation_dump() {
        let mut g = Grid::new(4, 1, 0);
        g.print('中');
        g.print('a');
        assert_eq!(g.compact_line_dump(false), "?-a.");
    }

    #[test]
    fn copy_line_visible_and_scrollback() {
        let mut g = Grid::new(2, 2, 10);
        for c in "aabbcc".chars() {
            g.print(c);
        }
        let mut buf = [Cell::empty(); 2];
        assert!(g.copy_line(0, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'a'));
        assert!(g.copy_line(2, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'c'));
        assert_eq!(g.total_lines(), 3);
    }

    #[test]
    fn lz4_scrollback_copy_line_and_search() {
        let mut g = Grid::new(8, 2, 8_000);
        for i in 0..2_400u32 {
            for _ in 0..8 {
                g.print(char::from(b'a' + (i % 26) as u8));
            }
        }
        assert!(g.scrollback_lines() > 1024);
        let mut buf = [Cell::empty(); 8];
        assert!(g.copy_line(0, &mut buf));
        assert_eq!(buf[0].codepoint, u32::from(b'a'));
        let needle = g.search_regex("zzzzzzzz", true);
        assert!(needle.is_some());
        let dump = g.compact_line_dump(true);
        assert!(dump.contains('a'));
        assert!(dump.contains('z'));
    }
}
