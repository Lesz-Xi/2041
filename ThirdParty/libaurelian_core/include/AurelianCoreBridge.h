#ifndef AurelianCoreBridge_h
#define AurelianCoreBridge_h

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AurelianEngineOpaque AurelianEngineOpaque;

enum {
    AURELIAN_OK = 0,
    AURELIAN_ERR_NULL = 1,
    AURELIAN_ERR_PANIC = 2,
    AURELIAN_ERR_UTF8 = 3,
    AURELIAN_ERR_REGEX = 4
};

typedef struct {
    uint32_t codepoint;
    uint32_t fg_color;
    uint32_t bg_color;
    uint16_t flags;
    uint8_t width;
    uint8_t reserved;
} AurelianCell;

typedef struct {
    const AurelianCell *cells_ptr;
    size_t total_cells;
    uint32_t cols;
    uint32_t rows;
    uint32_t cursor_col;
    uint32_t cursor_row;
    bool cursor_visible;
    bool dirty;
    uint64_t generation;
} AurelianRenderBatch;

typedef struct {
    uint64_t block_id;
    uint64_t start_row;
    uint64_t end_row;
    const char *command_text;
    int32_t exit_code;
    uint8_t status;
} AurelianBlockEvent;

typedef void (*AurelianBlockCallback)(AurelianBlockEvent event, void *context);
typedef void (*AurelianImageCallback)(const uint8_t *data, size_t length, void *context);

AurelianEngineOpaque *aurelian_engine_create(uint32_t cols, uint32_t rows, size_t max_scrollback);
void aurelian_engine_destroy(AurelianEngineOpaque *engine);

void aurelian_engine_feed_bytes(AurelianEngineOpaque *engine, const uint8_t *bytes, size_t length);
void aurelian_engine_feed_bytes_async(AurelianEngineOpaque *engine, const uint8_t *bytes, size_t length);
void aurelian_engine_flush(AurelianEngineOpaque *engine);
void aurelian_engine_resize(AurelianEngineOpaque *engine, uint32_t new_cols, uint32_t new_rows);

AurelianRenderBatch aurelian_engine_get_render_batch(AurelianEngineOpaque *engine);
void aurelian_engine_mark_clean(AurelianEngineOpaque *engine, uint64_t generation);

void aurelian_engine_register_block_callback(AurelianEngineOpaque *engine,
                                             AurelianBlockCallback callback,
                                             void *context);
void aurelian_engine_register_image_callback(AurelianEngineOpaque *engine,
                                             AurelianImageCallback callback,
                                             void *context);

int64_t aurelian_engine_search_regex(AurelianEngineOpaque *engine,
                                     const char *pattern,
                                     bool case_sensitive);

int32_t aurelian_engine_last_status(const AurelianEngineOpaque *engine);
const char *aurelian_engine_last_error(const AurelianEngineOpaque *engine);

char *aurelian_engine_compact_line_dump(AurelianEngineOpaque *engine, bool include_scrollback);
void aurelian_engine_cursor(AurelianEngineOpaque *engine,
                            uint32_t *col,
                            uint32_t *row,
                            bool *visible);
bool aurelian_engine_showing_alt_screen(AurelianEngineOpaque *engine);
uint64_t aurelian_engine_scrollback_lines(AurelianEngineOpaque *engine);
uint64_t aurelian_engine_total_lines(AurelianEngineOpaque *engine);

bool aurelian_engine_copy_line(AurelianEngineOpaque *engine,
                               uint64_t abs_line,
                               AurelianCell *out,
                               size_t cap);
size_t aurelian_engine_copy_visible_cells(AurelianEngineOpaque *engine,
                                          AurelianCell *out,
                                          size_t cap);
bool aurelian_engine_snapshot_used_ingest_lock(const AurelianEngineOpaque *engine);

void aurelian_string_free(char *s);

#ifdef __cplusplus
}
#endif

#endif /* AurelianCoreBridge_h */
