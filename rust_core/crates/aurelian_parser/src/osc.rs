use aurelian_blocks::{BlockTracker, CommandBlock};
use aurelian_grid::Grid;

/// Dispatch OSC params. Returns a command-block event when OSC 133 fires.
pub fn dispatch(
    grid: &Grid,
    blocks: &mut BlockTracker,
    title: &mut Option<String>,
    cwd: &mut Option<String>,
    params: &[&[u8]],
) -> Option<CommandBlock> {
    if params.is_empty() {
        return None;
    }
    let code = std::str::from_utf8(params[0]).unwrap_or("");
    match code {
        "0" | "1" | "2" => {
            if let Some(text) = params.get(1).and_then(|p| std::str::from_utf8(p).ok()) {
                *title = Some(text.to_string());
            }
            None
        }
        "7" => {
            if let Some(text) = params.get(1).and_then(|p| std::str::from_utf8(p).ok()) {
                *cwd = Some(text.to_string());
            }
            None
        }
        "8" => None,
        "133" => osc_133(grid, blocks, params),
        _ => None,
    }
}

fn osc_133(
    grid: &Grid,
    blocks: &mut BlockTracker,
    params: &[&[u8]],
) -> Option<CommandBlock> {
    let kind_arg = params.get(1).and_then(|p| std::str::from_utf8(p).ok())?;
    if kind_arg.is_empty() {
        return None;
    }
    let kind = kind_arg.as_bytes()[0] as char;
    let extra = if kind_arg.len() > 1 {
        Some(kind_arg[1..].trim_start_matches(';'))
    } else {
        params
            .get(2)
            .and_then(|p| std::str::from_utf8(p).ok())
    };
    let extra = extra.filter(|s| !s.is_empty());
    blocks.osc_133(kind, extra, grid.current_row())
}

#[cfg(test)]
mod tests {
    use super::*;
    use aurelian_grid::Grid;

    #[test]
    fn osc_133_a() {
        let grid = Grid::new(80, 24, 100);
        let mut blocks = BlockTracker::new();
        let mut title = None;
        let mut cwd = None;
        let event = dispatch(
            &grid,
            &mut blocks,
            &mut title,
            &mut cwd,
            &[b"133", b"A"],
        );
        assert!(event.is_some());
        assert_eq!(event.unwrap().status as u8, 0);
    }
}
