use aurelian_blocks::BlockTracker;
use aurelian_grid::{color_indexed, color_rgb, Grid};
use vte::{Params, Perform};

use crate::osc;

pub struct Performer<'a> {
    pub grid: &'a mut Grid,
    pub blocks: &'a mut BlockTracker,
    pub title: &'a mut Option<String>,
    pub cwd: &'a mut Option<String>,
}

impl<'a> Performer<'a> {
    pub fn new(
        grid: &'a mut Grid,
        blocks: &'a mut BlockTracker,
        title: &'a mut Option<String>,
        cwd: &'a mut Option<String>,
    ) -> Self {
        Self {
            grid,
            blocks,
            title,
            cwd,
        }
    }
}

impl Perform for Performer<'_> {
    fn print(&mut self, c: char) {
        self.blocks.capture_print(c);
        self.grid.print(c);
    }

    fn execute(&mut self, byte: u8) {
        match byte {
            0x07 => self.grid.bell(),
            0x08 => self.grid.backspace(),
            0x09 => self.grid.tab(),
            0x0A | 0x0B | 0x0C => self.grid.line_feed(),
            0x0D => self.grid.carriage_return(),
            0x0E | 0x0F => {}
            _ => {}
        }
    }

    fn osc_dispatch(&mut self, params: &[&[u8]], _bell_terminated: bool) {
        let _ = osc::dispatch(self.grid, self.blocks, self.title, self.cwd, params);
    }

    fn csi_dispatch(&mut self, params: &Params, intermediates: &[u8], ignore: bool, action: char) {
        if ignore {
            return;
        }
        match intermediates {
            [] => self.csi_final(params, action),
            [b'?'] => self.csi_private(params, action),
            _ => {}
        }
    }

    fn esc_dispatch(&mut self, intermediates: &[u8], ignore: bool, byte: u8) {
        if ignore || !intermediates.is_empty() {
            match (intermediates, byte) {
                ([], b'7') => self.grid.save_cursor(),
                ([], b'8') => self.grid.restore_cursor(),
                ([], b'D') => self.grid.line_feed(),
                ([], b'E') => self.grid.next_line(),
                ([], b'M') => self.grid.reverse_index(),
                ([], b'c') => self.grid.reset(),
                _ => {}
            }
            return;
        }
        match byte {
            b'7' => self.grid.save_cursor(),
            b'8' => self.grid.restore_cursor(),
            b'D' => self.grid.line_feed(),
            b'E' => self.grid.next_line(),
            b'M' => self.grid.reverse_index(),
            b'c' => self.grid.reset(),
            _ => {}
        }
    }
}

impl Performer<'_> {
    fn csi_final(&mut self, params: &Params, action: char) {
        match action {
            'A' => self.grid.cursor_up(param(params, 0, 1) as u32),
            'B' => self.grid.cursor_down(param(params, 0, 1) as u32),
            'C' => self.grid.cursor_forward(param(params, 0, 1) as u32),
            'D' => self.grid.cursor_back(param(params, 0, 1) as u32),
            'E' => self.grid.cursor_next_line(param(params, 0, 1) as u32),
            'F' => self.grid.cursor_prev_line(param(params, 0, 1) as u32),
            'G' => self.grid.set_cursor_col(param(params, 0, 1) as u32),
            'H' | 'f' => {
                let row = param(params, 0, 1) as u32;
                let col = param(params, 1, 1) as u32;
                self.grid.cup(row, col);
            }
            'J' => self.grid.erase_in_display(param_or_zero(params, 0)),
            'K' => self.grid.erase_in_line(param_or_zero(params, 0)),
            'L' => self.grid.insert_lines(param(params, 0, 1) as u32),
            'M' => self.grid.delete_lines(param(params, 0, 1) as u32),
            'P' => self.grid.delete_chars(param(params, 0, 1) as u32),
            '@' => self.grid.insert_chars(param(params, 0, 1) as u32),
            'S' => self.grid.scroll_up(param(params, 0, 1) as u32),
            'T' => self.grid.scroll_down(param(params, 0, 1) as u32),
            'd' => self.grid.set_cursor_row(param(params, 0, 1) as u32),
            'b' => self.grid.repeat_last(param(params, 0, 1) as u32),
            'r' => {
                let top = param(params, 0, 1) as u32;
                let bottom = param_or_zero(params, 1) as u32;
                self.grid.set_scroll_region(top, bottom);
            }
            'm' => apply_sgr(self.grid, params),
            'h' => apply_mode(self.grid, params, true),
            'l' => apply_mode(self.grid, params, false),
            _ => {}
        }
    }

    fn csi_private(&mut self, params: &Params, action: char) {
        match action {
            'h' => apply_private_mode(self.grid, params, true),
            'l' => apply_private_mode(self.grid, params, false),
            _ => {}
        }
    }
}

fn param(params: &Params, index: usize, default: u16) -> u16 {
    match nth(params, index) {
        None | Some(0) => default,
        Some(n) => n,
    }
}

fn param_or_zero(params: &Params, index: usize) -> u16 {
    nth(params, index).unwrap_or(0)
}

fn nth(params: &Params, index: usize) -> Option<u16> {
    params.iter().nth(index).and_then(|p| p.first().copied())
}

fn apply_mode(grid: &mut Grid, params: &Params, enable: bool) {
    for param in params.iter() {
        if let Some(&4) = param.first() {
            grid.set_insert_mode(enable);
        }
    }
}

fn apply_private_mode(grid: &mut Grid, params: &Params, enable: bool) {
    for param in params.iter() {
        match param.first().copied() {
            Some(7) => grid.set_auto_wrap(enable),
            Some(25) => grid.set_cursor_visible(enable),
            Some(6) => grid.set_origin_mode(enable),
            Some(47) | Some(1047) => {
                if enable {
                    grid.enter_alt_screen(false);
                } else {
                    grid.exit_alt_screen();
                }
            }
            Some(1049) => {
                if enable {
                    grid.save_cursor();
                    grid.enter_alt_screen(true);
                } else {
                    grid.exit_alt_screen();
                    grid.restore_cursor();
                }
            }
            _ => {}
        }
    }
}

fn apply_sgr(grid: &mut Grid, params: &Params) {
    if params.is_empty() {
        grid.sgr_reset();
        return;
    }
    let mut iter = params.iter();
    while let Some(param) = iter.next() {
        let p = param.first().copied().unwrap_or(0);
        match p {
            38 | 48 => {
                let is_fg = p == 38;
                if param.len() > 1 {
                    apply_extended_color(grid, is_fg, &param[1..]);
                } else if let Some(kind) = iter.next().and_then(|x| x.first().copied()) {
                    match kind {
                        5 => {
                            let idx = iter.next().and_then(|x| x.first().copied()).unwrap_or(0);
                            let color = color_indexed(idx as u8);
                            if is_fg {
                                grid.sgr_set_fg(color);
                            } else {
                                grid.sgr_set_bg(color);
                            }
                        }
                        2 => {
                            let r = iter.next().and_then(|x| x.first().copied()).unwrap_or(0);
                            let g = iter.next().and_then(|x| x.first().copied()).unwrap_or(0);
                            let b = iter.next().and_then(|x| x.first().copied()).unwrap_or(0);
                            let color = color_rgb(r as u8, g as u8, b as u8);
                            if is_fg {
                                grid.sgr_set_fg(color);
                            } else {
                                grid.sgr_set_bg(color);
                            }
                        }
                        _ => {}
                    }
                }
            }
            _ => grid.apply_sgr_simple(p),
        }
    }
}

fn apply_extended_color(grid: &mut Grid, is_fg: bool, rest: &[u16]) {
    match rest.first().copied() {
        Some(5) => {
            let idx = rest.get(1).copied().unwrap_or(0) as u8;
            let color = color_indexed(idx);
            if is_fg {
                grid.sgr_set_fg(color);
            } else {
                grid.sgr_set_bg(color);
            }
        }
        Some(2) => {
            let r = rest.get(1).copied().unwrap_or(0) as u8;
            let g = rest.get(2).copied().unwrap_or(0) as u8;
            let b = rest.get(3).copied().unwrap_or(0) as u8;
            let color = color_rgb(r, g, b);
            if is_fg {
                grid.sgr_set_fg(color);
            } else {
                grid.sgr_set_bg(color);
            }
        }
        _ => {}
    }
}
