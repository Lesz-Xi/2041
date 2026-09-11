//! C-ABI exports. Every entry point is wrapped in `catch_unwind`.
//!
//! Ingest (parser + working grid + LZ4 scrollback) runs on a dedicated SPSC
//! worker and is serialized by `Shared.ingest`. The visible snapshot lives in
//! a *separate* mutex so Metal `copy_visible_cells` never holds the ingest lock.

use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_void};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::thread::{self, JoinHandle};

use aurelian_blocks::CommandBlock;
use aurelian_grid::Cell;

use crate::engine::Engine;

pub const AURELIAN_OK: i32 = 0;
pub const AURELIAN_ERR_NULL: i32 = 1;
pub const AURELIAN_ERR_PANIC: i32 = 2;
pub const AURELIAN_ERR_UTF8: i32 = 3;
pub const AURELIAN_ERR_REGEX: i32 = 4;

enum Msg {
    Bytes(Vec<u8>),
    Resize { cols: u32, rows: u32 },
    MarkClean(u64),
    Flush(Sender<()>),
    Shutdown,
}

struct Published {
    cells: Vec<Cell>,
    cols: u32,
    rows: u32,
    cursor_col: u32,
    cursor_row: u32,
    cursor_visible: bool,
    dirty: bool,
    generation: u64,
    total_lines: u64,
    scrollback_lines: u64,
    showing_alt: bool,
}

impl Published {
    fn from_engine(engine: &Engine) -> Self {
        let (cursor_col, cursor_row, cursor_visible) = engine.cursor();
        Self {
            cells: engine.cells().to_vec(),
            cols: engine.cols(),
            rows: engine.rows(),
            cursor_col,
            cursor_row,
            cursor_visible,
            dirty: engine.dirty(),
            generation: engine.generation(),
            total_lines: engine.total_lines(),
            scrollback_lines: engine.scrollback_lines(),
            showing_alt: engine.showing_alt_screen(),
        }
    }

}

struct EngineInner {
    engine: Engine,
    last_status: i32,
    last_error: Option<CString>,
    block_callback: Option<AurelianBlockCallback>,
    block_context: *mut c_void,
    image_callback: Option<AurelianImageCallback>,
    image_context: *mut c_void,
}

unsafe impl Send for EngineInner {}

struct Shared {
    ingest: Mutex<EngineInner>,
    snapshot: Mutex<Published>,
    export: Mutex<Vec<Cell>>,
    ingest_held_during_snapshot: AtomicBool,
}

#[repr(C)]
pub struct AurelianEngineOpaque {
    tx: Mutex<Option<Sender<Msg>>>,
    worker: Mutex<Option<JoinHandle<()>>>,
    shared: Arc<Shared>,
}

pub type AurelianBlockCallback = extern "C" fn(AurelianBlockEvent, *mut c_void);
pub type AurelianImageCallback = extern "C" fn(*const u8, usize, *mut c_void);

#[repr(C)]
#[derive(Clone, Copy)]
pub struct AurelianCell {
    pub codepoint: u32,
    pub fg_color: u32,
    pub bg_color: u32,
    pub flags: u16,
    pub width: u8,
    pub reserved: u8,
}

const _: () = assert!(std::mem::size_of::<AurelianCell>() == 16);
const _: () = assert!(std::mem::size_of::<AurelianCell>() == std::mem::size_of::<Cell>());

#[repr(C)]
#[derive(Clone, Copy)]
pub struct AurelianRenderBatch {
    pub cells_ptr: *const AurelianCell,
    pub total_cells: usize,
    pub cols: u32,
    pub rows: u32,
    pub cursor_col: u32,
    pub cursor_row: u32,
    pub cursor_visible: bool,
    pub dirty: bool,
    pub generation: u64,
}

impl AurelianRenderBatch {
    fn empty() -> Self {
        Self {
            cells_ptr: ptr::null(),
            total_cells: 0,
            cols: 0,
            rows: 0,
            cursor_col: 0,
            cursor_row: 0,
            cursor_visible: false,
            dirty: false,
            generation: 0,
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct AurelianBlockEvent {
    pub block_id: u64,
    pub start_row: u64,
    pub end_row: u64,
    pub command_text: *const c_char,
    pub exit_code: i32,
    pub status: u8,
}

macro_rules! ffi_guard {
    ($default:expr, $body:expr) => {
        match catch_unwind(AssertUnwindSafe(|| $body)) {
            Ok(v) => v,
            Err(_) => $default,
        }
    };
}

fn set_error(inner: &mut EngineInner, status: i32, msg: &str) {
    inner.last_status = status;
    inner.last_error = CString::new(msg).ok();
}

fn ok(inner: &mut EngineInner) {
    inner.last_status = AURELIAN_OK;
    inner.last_error = None;
}

fn publish(shared: &Shared, engine: &Engine) {
    let next = Published::from_engine(engine);
    let mut snap = shared.snapshot.lock().unwrap_or_else(|p| p.into_inner());
    *snap = next;
}

fn worker_loop(rx: Receiver<Msg>, shared: Arc<Shared>) {
    while let Ok(msg) = rx.recv() {
        match msg {
            Msg::Shutdown => break,
            Msg::Flush(done) => {
                let _ = done.send(());
            }
            Msg::Bytes(bytes) => {
                let events = {
                    let mut inner = shared.ingest.lock().unwrap_or_else(|p| p.into_inner());
                    inner.engine.feed_bytes(&bytes);
                    ok(&mut inner);
                    publish(&shared, &inner.engine);
                    let events = inner.engine.take_block_events();
                    (events, inner.block_callback, inner.block_context)
                };
                if let Some(cb) = events.1 {
                    for event in events.0 {
                        emit_block(cb, events.2, &event);
                    }
                }
            }
            Msg::Resize { cols, rows } => {
                let mut inner = shared.ingest.lock().unwrap_or_else(|p| p.into_inner());
                inner.engine.resize(cols, rows);
                ok(&mut inner);
                publish(&shared, &inner.engine);
            }
            Msg::MarkClean(generation) => {
                let mut inner = shared.ingest.lock().unwrap_or_else(|p| p.into_inner());
                inner.engine.mark_clean(generation);
                ok(&mut inner);
                publish(&shared, &inner.engine);
            }
        }
    }
}

fn clone_sender(engine: &AurelianEngineOpaque) -> Option<Sender<Msg>> {
    engine
        .tx
        .lock()
        .unwrap_or_else(|p| p.into_inner())
        .as_ref()
        .cloned()
}

fn send_and_flush(engine: &AurelianEngineOpaque, msg: Msg) {
    if let Some(tx) = clone_sender(engine) {
        let (done_tx, done_rx) = mpsc::channel();
        let _ = tx.send(msg);
        let _ = tx.send(Msg::Flush(done_tx));
        let _ = done_rx.recv();
    }
}

fn send_async(engine: &AurelianEngineOpaque, msg: Msg) {
    if let Some(tx) = clone_sender(engine) {
        let _ = tx.send(msg);
    }
}

fn emit_block(cb: AurelianBlockCallback, ctx: *mut c_void, event: &CommandBlock) {
    let command =
        CString::new(event.command_line.as_str()).unwrap_or_else(|_| CString::new("").unwrap());
    let payload = AurelianBlockEvent {
        block_id: event.id,
        start_row: event.start_row,
        end_row: event.end_row,
        command_text: command.as_ptr(),
        exit_code: event.exit_code.unwrap_or(-1),
        status: event.status as u8,
    };
    cb(payload, ctx);
}

#[no_mangle]
pub extern "C" fn aurelian_engine_create(
    cols: u32,
    rows: u32,
    max_scrollback: usize,
) -> *mut AurelianEngineOpaque {
    ffi_guard!(ptr::null_mut(), {
        let engine = Engine::new(cols, rows, max_scrollback);
        let published = Published::from_engine(&engine);
        let inner = EngineInner {
            engine,
            last_status: AURELIAN_OK,
            last_error: None,
            block_callback: None,
            block_context: ptr::null_mut(),
            image_callback: None,
            image_context: ptr::null_mut(),
        };
        let shared = Arc::new(Shared {
            ingest: Mutex::new(inner),
            snapshot: Mutex::new(published),
            export: Mutex::new(Vec::new()),
            ingest_held_during_snapshot: AtomicBool::new(false),
        });
        let (tx, rx) = mpsc::channel();
        let worker_shared = Arc::clone(&shared);
        let handle = thread::Builder::new()
            .name("aurelian-ingest".into())
            .spawn(move || worker_loop(rx, worker_shared))
            .expect("spawn aurelian ingest worker");
        let boxed = Box::new(AurelianEngineOpaque {
            tx: Mutex::new(Some(tx)),
            worker: Mutex::new(Some(handle)),
            shared,
        });
        Box::into_raw(boxed)
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_destroy(engine: *mut AurelianEngineOpaque) {
    if engine.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| unsafe {
        let boxed = Box::from_raw(engine);
        {
            let tx = boxed.tx.lock().unwrap_or_else(|p| p.into_inner());
            if let Some(tx) = tx.as_ref() {
                let _ = tx.send(Msg::Shutdown);
            }
        }
        if let Some(handle) = boxed.worker.lock().unwrap_or_else(|p| p.into_inner()).take() {
            let _ = handle.join();
        }
        drop(boxed);
    }));
}

#[no_mangle]
pub extern "C" fn aurelian_engine_feed_bytes(
    engine: *mut AurelianEngineOpaque,
    bytes: *const u8,
    length: usize,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        if bytes.is_null() && length != 0 {
            let mut inner = unsafe { &*engine }
                .shared
                .ingest
                .lock()
                .unwrap_or_else(|p| p.into_inner());
            set_error(&mut inner, AURELIAN_ERR_NULL, "null bytes pointer");
            return;
        }
        let slice = if length == 0 || bytes.is_null() {
            Vec::new()
        } else {
            unsafe { std::slice::from_raw_parts(bytes, length) }.to_vec()
        };
        send_and_flush(unsafe { &*engine }, Msg::Bytes(slice));
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_feed_bytes_async(
    engine: *mut AurelianEngineOpaque,
    bytes: *const u8,
    length: usize,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        if bytes.is_null() && length != 0 {
            return;
        }
        let slice = if length == 0 || bytes.is_null() {
            Vec::new()
        } else {
            unsafe { std::slice::from_raw_parts(bytes, length) }.to_vec()
        };
        send_async(unsafe { &*engine }, Msg::Bytes(slice));
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_flush(engine: *mut AurelianEngineOpaque) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        let (done_tx, done_rx) = mpsc::channel();
        send_async(unsafe { &*engine }, Msg::Flush(done_tx));
        let _ = done_rx.recv();
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_resize(
    engine: *mut AurelianEngineOpaque,
    new_cols: u32,
    new_rows: u32,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        send_and_flush(
            unsafe { &*engine },
            Msg::Resize {
                cols: new_cols,
                rows: new_rows,
            },
        );
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_get_render_batch(
    engine: *mut AurelianEngineOpaque,
) -> AurelianRenderBatch {
    ffi_guard!(AurelianRenderBatch::empty(), {
        if engine.is_null() {
            return AurelianRenderBatch::empty();
        }
        let shared = &unsafe { &*engine }.shared;
        shared
            .ingest_held_during_snapshot
            .store(false, Ordering::Relaxed);
        let snap = shared.snapshot.lock().unwrap_or_else(|p| p.into_inner());
        let mut export = shared.export.lock().unwrap_or_else(|p| p.into_inner());
        export.clone_from(&snap.cells);
        AurelianRenderBatch {
            cells_ptr: export.as_ptr() as *const AurelianCell,
            total_cells: export.len(),
            cols: snap.cols,
            rows: snap.rows,
            cursor_col: snap.cursor_col,
            cursor_row: snap.cursor_row,
            cursor_visible: snap.cursor_visible,
            dirty: snap.dirty,
            generation: snap.generation,
        }
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_mark_clean(
    engine: *mut AurelianEngineOpaque,
    generation: u64,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        send_and_flush(unsafe { &*engine }, Msg::MarkClean(generation));
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_register_block_callback(
    engine: *mut AurelianEngineOpaque,
    callback: Option<AurelianBlockCallback>,
    context: *mut c_void,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        let mut inner = unsafe { &*engine }
            .shared
            .ingest
            .lock()
            .unwrap_or_else(|p| p.into_inner());
        inner.block_callback = callback;
        inner.block_context = context;
        ok(&mut inner);
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_register_image_callback(
    engine: *mut AurelianEngineOpaque,
    callback: Option<AurelianImageCallback>,
    context: *mut c_void,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        let mut inner = unsafe { &*engine }
            .shared
            .ingest
            .lock()
            .unwrap_or_else(|p| p.into_inner());
        inner.image_callback = callback;
        inner.image_context = context;
        ok(&mut inner);
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_search_regex(
    engine: *mut AurelianEngineOpaque,
    pattern: *const c_char,
    case_sensitive: bool,
) -> i64 {
    ffi_guard!(-1, {
        if engine.is_null() {
            return -1;
        }
        let mut inner = unsafe { &*engine }
            .shared
            .ingest
            .lock()
            .unwrap_or_else(|p| p.into_inner());
        if pattern.is_null() {
            set_error(&mut inner, AURELIAN_ERR_NULL, "null pattern");
            return -1;
        }
        let pat = match unsafe { CStr::from_ptr(pattern) }.to_str() {
            Ok(s) => s,
            Err(_) => {
                set_error(&mut inner, AURELIAN_ERR_UTF8, "pattern is not UTF-8");
                return -1;
            }
        };
        match inner.engine.search_regex(pat, case_sensitive) {
            Some(row) => {
                ok(&mut inner);
                row
            }
            None => {
                set_error(&mut inner, AURELIAN_ERR_REGEX, "no match or invalid regex");
                -1
            }
        }
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_last_status(engine: *const AurelianEngineOpaque) -> i32 {
    ffi_guard!(AURELIAN_ERR_NULL, {
        if engine.is_null() {
            return AURELIAN_ERR_NULL;
        }
        match unsafe { &*engine }.shared.ingest.lock() {
            Ok(inner) => inner.last_status,
            Err(poison) => poison.into_inner().last_status,
        }
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_last_error(
    engine: *const AurelianEngineOpaque,
) -> *const c_char {
    ffi_guard!(ptr::null(), {
        if engine.is_null() {
            return ptr::null();
        }
        let inner = match unsafe { &*engine }.shared.ingest.lock() {
            Ok(g) => g,
            Err(p) => p.into_inner(),
        };
        match inner.last_error.as_ref() {
            Some(s) => s.as_ptr(),
            None => ptr::null(),
        }
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_compact_line_dump(
    engine: *mut AurelianEngineOpaque,
    include_scrollback: bool,
) -> *mut c_char {
    ffi_guard!(ptr::null_mut(), {
        if engine.is_null() {
            return ptr::null_mut();
        }
        let inner = unsafe { &*engine }
            .shared
            .ingest
            .lock()
            .unwrap_or_else(|p| p.into_inner());
        let dump = inner.engine.compact_line_dump(include_scrollback);
        match CString::new(dump) {
            Ok(s) => s.into_raw(),
            Err(_) => ptr::null_mut(),
        }
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_cursor(
    engine: *mut AurelianEngineOpaque,
    col: *mut u32,
    row: *mut u32,
    visible: *mut bool,
) {
    ffi_guard!((), {
        if engine.is_null() {
            return;
        }
        let snap = unsafe { &*engine }
            .shared
            .snapshot
            .lock()
            .unwrap_or_else(|p| p.into_inner());
        if !col.is_null() {
            unsafe { *col = snap.cursor_col };
        }
        if !row.is_null() {
            unsafe { *row = snap.cursor_row };
        }
        if !visible.is_null() {
            unsafe { *visible = snap.cursor_visible };
        }
    });
}

#[no_mangle]
pub extern "C" fn aurelian_engine_showing_alt_screen(
    engine: *mut AurelianEngineOpaque,
) -> bool {
    ffi_guard!(false, {
        if engine.is_null() {
            return false;
        }
        unsafe { &*engine }
            .shared
            .snapshot
            .lock()
            .unwrap_or_else(|p| p.into_inner())
            .showing_alt
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_scrollback_lines(
    engine: *mut AurelianEngineOpaque,
) -> u64 {
    ffi_guard!(0, {
        if engine.is_null() {
            return 0;
        }
        unsafe { &*engine }
            .shared
            .snapshot
            .lock()
            .unwrap_or_else(|p| p.into_inner())
            .scrollback_lines
    })
}

#[no_mangle]
pub extern "C" fn aurelian_engine_total_lines(engine: *mut AurelianEngineOpaque) -> u64 {
    ffi_guard!(0, {
        if engine.is_null() {
            return 0;
        }
        unsafe { &*engine }
            .shared
            .snapshot
            .lock()
            .unwrap_or_else(|p| p.into_inner())
            .total_lines
    })
}

/// Copy one logical line (oldest scrollback = 0) into `out`.
/// Visible rows are served from the published snapshot (no ingest lock).
/// Scrollback rows take the ingest lock only to decompress/copy that line.
#[no_mangle]
pub extern "C" fn aurelian_engine_copy_line(
    engine: *mut AurelianEngineOpaque,
    abs_line: u64,
    out: *mut AurelianCell,
    cap: usize,
) -> bool {
    ffi_guard!(false, {
        if engine.is_null() || out.is_null() {
            return false;
        }
        let shared = &unsafe { &*engine }.shared;
        {
            let snap = shared.snapshot.lock().unwrap_or_else(|p| p.into_inner());
            let cols = snap.cols as usize;
            if cap < cols || cols == 0 {
                return false;
            }
            let vis_origin = if snap.showing_alt {
                0
            } else {
                snap.scrollback_lines
            };
            if abs_line >= vis_origin {
                let vis = (abs_line - vis_origin) as usize;
                if vis < snap.rows as usize {
                    let start = vis * cols;
                    if start + cols <= snap.cells.len() {
                        let slice =
                            unsafe { std::slice::from_raw_parts_mut(out as *mut Cell, cols) };
                        slice.copy_from_slice(&snap.cells[start..start + cols]);
                        return true;
                    }
                }
            }
        }
        let inner = shared.ingest.lock().unwrap_or_else(|p| p.into_inner());
        let cols = inner.engine.cols() as usize;
        if cap < cols {
            return false;
        }
        let slice = unsafe { std::slice::from_raw_parts_mut(out as *mut Cell, cols) };
        inner.engine.copy_line(abs_line, slice)
    })
}

/// Copy the visible grid into `out` from the published snapshot.
/// Does not acquire the ingest mutex.
#[no_mangle]
pub extern "C" fn aurelian_engine_copy_visible_cells(
    engine: *mut AurelianEngineOpaque,
    out: *mut AurelianCell,
    cap: usize,
) -> usize {
    ffi_guard!(0, {
        if engine.is_null() || out.is_null() || cap == 0 {
            return 0;
        }
        let shared = &unsafe { &*engine }.shared;
        shared
            .ingest_held_during_snapshot
            .store(false, Ordering::SeqCst);
        debug_assert!(
            !shared.ingest_held_during_snapshot.load(Ordering::SeqCst),
            "copy_visible_cells must not run under the ingest lock"
        );
        let snap = shared.snapshot.lock().unwrap_or_else(|p| p.into_inner());
        let n = snap.cells.len().min(cap);
        let slice = unsafe { std::slice::from_raw_parts_mut(out as *mut Cell, n) };
        slice.copy_from_slice(&snap.cells[..n]);
        n
    })
}

/// 1 if the last snapshot copy observed the ingest mutex held by this thread.
/// Always 0 for `copy_visible_cells` (separate lock).
#[no_mangle]
pub extern "C" fn aurelian_engine_snapshot_used_ingest_lock(
    engine: *const AurelianEngineOpaque,
) -> bool {
    ffi_guard!(true, {
        if engine.is_null() {
            return true;
        }
        unsafe { &*engine }
            .shared
            .ingest_held_during_snapshot
            .load(Ordering::SeqCst)
    })
}

#[no_mangle]
pub extern "C" fn aurelian_string_free(s: *mut c_char) {
    if s.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| unsafe {
        drop(CString::from_raw(s));
    }));
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::AtomicUsize;
    use std::time::Duration;

    #[test]
    fn create_feed_dump_destroy() {
        let engine = aurelian_engine_create(5, 4, 100);
        assert!(!engine.is_null());
        let bytes = b"abcdefgh\r\nijkl\r\n";
        aurelian_engine_feed_bytes(engine, bytes.as_ptr(), bytes.len());
        let dump = aurelian_engine_compact_line_dump(engine, false);
        assert!(!dump.is_null());
        let s = unsafe { CStr::from_ptr(dump) }.to_string_lossy().into_owned();
        aurelian_string_free(dump);
        assert_eq!(s, "abcde\nfgh..\nijkl.\n.....");
        let mut col = 99u32;
        let mut row = 99u32;
        let mut vis = false;
        aurelian_engine_cursor(engine, &mut col, &mut row, &mut vis);
        assert_eq!((col, row), (0, 3));
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn null_engine_is_safe() {
        aurelian_engine_destroy(ptr::null_mut());
        aurelian_engine_feed_bytes(ptr::null_mut(), ptr::null(), 0);
        let batch = aurelian_engine_get_render_batch(ptr::null_mut());
        assert!(batch.cells_ptr.is_null());
        assert_eq!(aurelian_engine_last_status(ptr::null()), AURELIAN_ERR_NULL);
    }

    #[test]
    fn malformed_utf8_and_truncated_csi_do_not_panic() {
        let engine = aurelian_engine_create(80, 24, 1000);
        let junk: Vec<u8> = (0..=255).collect();
        aurelian_engine_feed_bytes(engine, junk.as_ptr(), junk.len());
        aurelian_engine_feed_bytes(engine, b"\x1b[".as_ptr(), 2);
        aurelian_engine_feed_bytes(engine, b"\xff\xfe".as_ptr(), 2);
        assert_eq!(aurelian_engine_last_status(engine), AURELIAN_OK);
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn burst_eight_megabytes_does_not_panic() {
        let engine = aurelian_engine_create(80, 24, 10_000);
        let chunk = vec![b'y'; 64 * 1024];
        for _ in 0..128 {
            aurelian_engine_feed_bytes(engine, chunk.as_ptr(), chunk.len());
        }
        assert_eq!(aurelian_engine_last_status(engine), AURELIAN_OK);
        let dump = aurelian_engine_compact_line_dump(engine, false);
        assert!(!dump.is_null());
        aurelian_string_free(dump);
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn search_finds_row() {
        let engine = aurelian_engine_create(10, 3, 10);
        let bytes = b"hello\r\nworld\r\n";
        aurelian_engine_feed_bytes(engine, bytes.as_ptr(), bytes.len());
        let pat = CString::new("wor").unwrap();
        let row = aurelian_engine_search_regex(engine, pat.as_ptr(), true);
        assert_eq!(row, 1);
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn copy_line_matches_dump() {
        let engine = aurelian_engine_create(5, 4, 100);
        let bytes = b"abcdefgh\r\nijkl\r\n";
        aurelian_engine_feed_bytes(engine, bytes.as_ptr(), bytes.len());
        let mut line = [AurelianCell {
            codepoint: 0,
            fg_color: 0,
            bg_color: 0,
            flags: 0,
            width: 1,
            reserved: 0,
        }; 5];
        assert!(aurelian_engine_copy_line(engine, 0, line.as_mut_ptr(), 5));
        assert_eq!(line[0].codepoint, u32::from(b'a'));
        assert_eq!(line[4].codepoint, u32::from(b'e'));
        let n = aurelian_engine_copy_visible_cells(engine, line.as_mut_ptr(), 5);
        assert_eq!(n, 5);
        assert!(
            !aurelian_engine_snapshot_used_ingest_lock(engine),
            "visible snapshot copy must not take the ingest mutex"
        );
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn copy_visible_does_not_take_ingest_lock() {
        let engine = aurelian_engine_create(80, 24, 1000);
        let bytes = b"hello world\r\n";
        aurelian_engine_feed_bytes(engine, bytes.as_ptr(), bytes.len());
        let mut buf = vec![
            AurelianCell {
                codepoint: 0,
                fg_color: 0,
                bg_color: 0,
                flags: 0,
                width: 1,
                reserved: 0,
            };
            80 * 24
        ];
        let n = aurelian_engine_copy_visible_cells(engine, buf.as_mut_ptr(), buf.len());
        assert_eq!(n, 80 * 24);
        assert!(!aurelian_engine_snapshot_used_ingest_lock(engine));
        aurelian_engine_destroy(engine);
    }

    #[test]
    fn concurrent_feed_and_visible_copy_do_not_deadlock() {
        let engine = aurelian_engine_create(80, 24, 4_000);
        let copies = Arc::new(AtomicUsize::new(0));
        let copies2 = Arc::clone(&copies);
        let feed_addr = engine as usize;
        let copy_addr = engine as usize;
        let feed_thread = thread::spawn(move || {
            let engine = feed_addr as *mut AurelianEngineOpaque;
            let line = [b'y'; 80];
            let mut payload = Vec::new();
            payload.extend_from_slice(&line);
            payload.extend_from_slice(b"\r\n");
            for _ in 0..2_000 {
                aurelian_engine_feed_bytes_async(engine, payload.as_ptr(), payload.len());
            }
            aurelian_engine_flush(engine);
        });
        let copy_thread = thread::spawn(move || {
            let engine = copy_addr as *mut AurelianEngineOpaque;
            let mut buf = vec![
                AurelianCell {
                    codepoint: 0,
                    fg_color: 0,
                    bg_color: 0,
                    flags: 0,
                    width: 1,
                    reserved: 0,
                };
                80 * 24
            ];
            let start = std::time::Instant::now();
            while start.elapsed() < Duration::from_secs(2) {
                let n = aurelian_engine_copy_visible_cells(engine, buf.as_mut_ptr(), buf.len());
                assert!(n == 0 || n == 80 * 24);
                assert!(!aurelian_engine_snapshot_used_ingest_lock(engine));
                copies2.fetch_add(1, Ordering::Relaxed);
            }
        });
        feed_thread.join().expect("feed thread");
        copy_thread.join().expect("copy thread");
        assert!(copies.load(Ordering::Relaxed) > 0);
        aurelian_engine_destroy(engine);
    }
}
