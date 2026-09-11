use std::time::{SystemTime, UNIX_EPOCH};

#[repr(u8)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BlockStatus {
    Prompt = 0,
    Running = 1,
    CompletedSuccess = 2,
    CompletedFailed = 3,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CommandBlock {
    pub id: u64,
    pub start_row: u64,
    pub end_row: u64,
    pub command_line: String,
    pub exit_code: Option<i32>,
    pub start_time_ms: u64,
    pub duration_ms: Option<u64>,
    pub status: BlockStatus,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Phase {
    Idle,
    Prompt,
    Command,
    Running,
}

pub struct BlockTracker {
    next_id: u64,
    phase: Phase,
    current: Option<CommandBlock>,
    capturing: String,
    events: Vec<CommandBlock>,
}

impl Default for BlockTracker {
    fn default() -> Self {
        Self::new()
    }
}

impl BlockTracker {
    pub fn new() -> Self {
        Self {
            next_id: 1,
            phase: Phase::Idle,
            current: None,
            capturing: String::new(),
            events: Vec::new(),
        }
    }

    pub fn take_events(&mut self) -> Vec<CommandBlock> {
        std::mem::take(&mut self.events)
    }

    pub fn current(&self) -> Option<&CommandBlock> {
        self.current.as_ref()
    }

    pub fn capture_print(&mut self, c: char) {
        if self.phase == Phase::Command && !c.is_control() {
            self.capturing.push(c);
        }
    }

    /// OSC 133 A/B/C/D. Returns the block that changed, if any.
    pub fn osc_133(&mut self, kind: char, arg: Option<&str>, row: u64) -> Option<CommandBlock> {
        match kind {
            'A' => {
                self.phase = Phase::Prompt;
                let id = self.next_id;
                self.next_id += 1;
                let block = CommandBlock {
                    id,
                    start_row: row,
                    end_row: row,
                    command_line: String::new(),
                    exit_code: None,
                    start_time_ms: now_ms(),
                    duration_ms: None,
                    status: BlockStatus::Prompt,
                };
                self.current = Some(block.clone());
                self.capturing.clear();
                self.events.push(block.clone());
                Some(block)
            }
            'B' => {
                self.phase = Phase::Command;
                self.capturing.clear();
                if let Some(block) = self.current.as_mut() {
                    block.status = BlockStatus::Prompt;
                    let out = block.clone();
                    self.events.push(out.clone());
                    Some(out)
                } else {
                    None
                }
            }
            'C' => {
                self.phase = Phase::Running;
                if let Some(block) = self.current.as_mut() {
                    if !self.capturing.is_empty() {
                        block.command_line = self.capturing.trim_end().to_string();
                    }
                    block.status = BlockStatus::Running;
                    block.start_time_ms = now_ms();
                    let out = block.clone();
                    self.events.push(out.clone());
                    Some(out)
                } else {
                    None
                }
            }
            'D' => {
                self.phase = Phase::Idle;
                if let Some(mut block) = self.current.take() {
                    let code = arg.and_then(|s| s.parse::<i32>().ok());
                    block.exit_code = code;
                    block.end_row = row;
                    let now = now_ms();
                    block.duration_ms = Some(now.saturating_sub(block.start_time_ms));
                    block.status = match code {
                        Some(0) | None => BlockStatus::CompletedSuccess,
                        Some(_) => BlockStatus::CompletedFailed,
                    };
                    self.events.push(block.clone());
                    Some(block)
                } else {
                    None
                }
            }
            _ => None,
        }
    }
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prompt_command_exit() {
        let mut t = BlockTracker::new();
        t.osc_133('A', None, 0);
        t.osc_133('B', None, 0);
        t.capture_print('l');
        t.capture_print('s');
        t.osc_133('C', None, 1);
        let done = t.osc_133('D', Some("0"), 4).unwrap();
        assert_eq!(done.command_line, "ls");
        assert_eq!(done.exit_code, Some(0));
        assert_eq!(done.status, BlockStatus::CompletedSuccess);
    }

    #[test]
    fn failed_exit() {
        let mut t = BlockTracker::new();
        t.osc_133('A', None, 0);
        t.osc_133('B', None, 0);
        t.osc_133('C', None, 0);
        let done = t.osc_133('D', Some("127"), 1).unwrap();
        assert_eq!(done.status, BlockStatus::CompletedFailed);
        assert_eq!(done.exit_code, Some(127));
    }
}
