//! ANSI/VTE stream parser. `vte` owns the state machine; this crate maps
//! actions onto `aurelian_grid` and `aurelian_blocks`.

mod osc;
mod vte_handler;

use aurelian_blocks::{BlockTracker, CommandBlock};
use aurelian_grid::Grid;
use vte::Parser as VteParser;

pub use vte_handler::Performer;

pub struct Parser {
    inner: VteParser,
}

impl Default for Parser {
    fn default() -> Self {
        Self::new()
    }
}

impl Parser {
    pub fn new() -> Self {
        Self {
            inner: VteParser::new(),
        }
    }

    pub fn feed(
        &mut self,
        grid: &mut Grid,
        blocks: &mut BlockTracker,
        title: &mut Option<String>,
        cwd: &mut Option<String>,
        bytes: &[u8],
    ) -> Vec<CommandBlock> {
        {
            let mut performer = Performer::new(grid, blocks, title, cwd);
            self.inner.advance(&mut performer, bytes);
        }
        blocks.take_events()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use aurelian_grid::Grid;

    fn dump(bytes: &[u8], cols: u32, rows: u32) -> String {
        let mut grid = Grid::new(cols, rows, 100);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, bytes);
        grid.compact_line_dump(false)
    }

    #[test]
    fn ascii_wrap() {
        assert_eq!(
            dump(b"abcdefgh\r\nijkl\r\n", 5, 4),
            "abcde\nfgh..\nijkl.\n....."
        );
    }

    #[test]
    fn cup_and_sgr() {
        let text = dump(b"\x1b[31mX\x1b[0m", 3, 1);
        assert_eq!(text, "X..");
    }

    #[test]
    fn split_csi_across_feeds() {
        let mut grid = Grid::new(4, 1, 10);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, b"\x1b[");
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, b"2CHi");
        assert_eq!(grid.compact_line_dump(false), "..Hi");
    }

    #[test]
    fn osc_133_block() {
        let mut grid = Grid::new(20, 4, 10);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        let seq = b"\x1b]133;A\x07\x1b]133;B\x07ls\x1b]133;C\x07out\x1b]133;D;0\x07";
        let events = parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, seq);
        assert!(events.iter().any(|e| e.command_line == "ls"));
        assert!(events
            .iter()
            .any(|e| e.exit_code == Some(0)));
    }

    #[test]
    fn decstbm_scrolls_region() {
        let mut grid = Grid::new(4, 4, 10);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        parser.feed(
            &mut grid,
            &mut blocks,
            &mut title,
            &mut cwd,
            b"AAAA\r\nBBBB\r\nCCCC\r\nDDDD",
        );
        parser.feed(
            &mut grid,
            &mut blocks,
            &mut title,
            &mut cwd,
            b"\x1b[2;3r\x1b[3;1H\n",
        );
        let dump = grid.compact_line_dump(false);
        assert_eq!(dump.lines().next().unwrap(), "AAAA");
        assert_eq!(dump.lines().nth(3).unwrap(), "DDDD");
    }

    #[test]
    fn erase_display() {
        assert_eq!(dump(b"abcd\x1b[2J", 4, 1), "....");
    }

    #[test]
    fn save_restore_cursor() {
        let mut grid = Grid::new(4, 1, 10);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, b"ab\x1b7xy\x1b8Z");
        assert_eq!(grid.compact_line_dump(false), "abZy");
    }

    #[test]
    fn alt_screen_1049() {
        let mut grid = Grid::new(4, 2, 10);
        let mut blocks = BlockTracker::new();
        let mut parser = Parser::new();
        let mut title = None;
        let mut cwd = None;
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, b"abcd");
        parser.feed(
            &mut grid,
            &mut blocks,
            &mut title,
            &mut cwd,
            b"\x1b[?1049hXYZ",
        );
        assert!(grid.showing_alt_screen());
        assert_eq!(grid.compact_line_dump(false), "XYZ.\n....");
        parser.feed(&mut grid, &mut blocks, &mut title, &mut cwd, b"\x1b[?1049l");
        assert!(!grid.showing_alt_screen());
        assert_eq!(grid.compact_line_dump(false), "abcd\n....");
    }
}
