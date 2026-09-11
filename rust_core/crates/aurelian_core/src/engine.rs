use aurelian_blocks::{BlockTracker, CommandBlock};
use aurelian_grid::{Cell, Grid};
use aurelian_parser::Parser;

pub struct Engine {
    parser: Parser,
    grid: Grid,
    blocks: BlockTracker,
    title: Option<String>,
    cwd: Option<String>,
    last_block_events: Vec<CommandBlock>,
}

impl Engine {
    pub fn new(cols: u32, rows: u32, max_scrollback: usize) -> Self {
        Self {
            parser: Parser::new(),
            grid: Grid::new(cols, rows, max_scrollback),
            blocks: BlockTracker::new(),
            title: None,
            cwd: None,
            last_block_events: Vec::new(),
        }
    }

    pub fn feed_bytes(&mut self, bytes: &[u8]) {
        let events = self.parser.feed(
            &mut self.grid,
            &mut self.blocks,
            &mut self.title,
            &mut self.cwd,
            bytes,
        );
        self.last_block_events.extend(events);
    }

    pub fn resize(&mut self, cols: u32, rows: u32) {
        self.grid.resize(cols, rows);
    }

    pub fn take_block_events(&mut self) -> Vec<CommandBlock> {
        std::mem::take(&mut self.last_block_events)
    }

    pub fn compact_line_dump(&self, include_scrollback: bool) -> String {
        self.grid.compact_line_dump(include_scrollback)
    }

    pub fn cursor(&self) -> (u32, u32, bool) {
        self.grid.cursor()
    }

    pub fn showing_alt_screen(&self) -> bool {
        self.grid.showing_alt_screen()
    }

    pub fn scrollback_lines(&self) -> u64 {
        self.grid.scrollback_lines()
    }

    pub fn search_regex(&self, pattern: &str, case_sensitive: bool) -> Option<i64> {
        self.grid.search_regex(pattern, case_sensitive)
    }

    pub fn total_lines(&self) -> u64 {
        self.grid.total_lines()
    }

    pub fn cols(&self) -> u32 {
        self.grid.cols()
    }

    pub fn rows(&self) -> u32 {
        self.grid.rows()
    }

    pub fn copy_line(&self, abs: u64, out: &mut [Cell]) -> bool {
        self.grid.copy_line(abs, out)
    }

    pub fn copy_visible(&self, out: &mut [Cell]) -> usize {
        self.grid.copy_visible(out)
    }

    pub fn cells(&self) -> &[Cell] {
        self.grid.cells()
    }

    pub fn dirty(&self) -> bool {
        self.grid.dirty()
    }

    pub fn generation(&self) -> u64 {
        self.grid.generation()
    }

    pub fn mark_clean(&mut self, generation: u64) {
        self.grid.mark_clean(generation);
    }

    pub fn title(&self) -> Option<&str> {
        self.title.as_deref()
    }

    pub fn cwd(&self) -> Option<&str> {
        self.cwd.as_deref()
    }
}
