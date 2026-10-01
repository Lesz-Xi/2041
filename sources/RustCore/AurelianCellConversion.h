// Packed AurelianCell helpers. Visible Metal uses glyph-key fill, not screen_char_t.

#import <Foundation/Foundation.h>
#import "ScreenChar.h"
#import "iTermMetalGlyphKey.h"
#import "iTermTextRendererCommon.h"
#import "libaurelian_core/include/AurelianCoreBridge.h"

@class ScreenCharArray;

NS_ASSUME_NONNULL_BEGIN

void AurelianCellToScreenChar(const AurelianCell *cell, screen_char_t *out);

/// Read adapter only (copy / VoiceOver). Not the visible Metal path.
ScreenCharArray * _Nullable AurelianScreenCharArrayFromCells(const AurelianCell *cells, int count);

/// Fill `iTermMetalGlyphKey` from packed cells. Does not allocate or write `screen_char_t`.
/// Returns the number of keys written (min(count, outCapacity)).
int AurelianFillGlyphKeysFromCells(const AurelianCell *cells,
                                   int count,
                                   iTermMetalGlyphKey *outKeys,
                                   int outCapacity);

/// Same glyph fill, using the legacy renderer's custom-drawing character set and
/// native-powerline option. The four-argument entry point excludes powerline.
int AurelianFillGlyphKeysFromCellsWithNativePowerline(const AurelianCell *cells,
                                                      int count,
                                                      iTermMetalGlyphKey *outKeys,
                                                      int outCapacity,
                                                      BOOL useNativePowerlineGlyphs);

/// Build contiguous runs from resolved background RGBA plus packed-cell default
/// semantics (including inverse). Covers exactly count cells, not an unfilled row
/// tail. No allocation. Returns 0 for invalid input or insufficient run capacity;
/// in the latter case, partial output must not be consumed. Origins/counts must
/// fit the renderer's 16-bit fields (at most UINT16_MAX + 1 cells).
int AurelianBuildMetalBackgroundRLEs(const AurelianCell *cells,
                                     int count,
                                     const iTermMetalGlyphAttributes *attributes,
                                     iTermMetalBackgroundColorRLE *outRuns,
                                     int outCapacity);

/// Initialize every destination attribute before the hybrid Metal path adds resolved colors,
/// semantic-hover state, or annotation state. The destination tail is also cleared so a row
/// with one real underline cannot turn uninitialized cells into random underline spans.
void AurelianInitializeMetalGlyphAttributes(const AurelianCell *cells,
                                            int count,
                                            iTermMetalGlyphAttributes *outAttributes,
                                            int outCapacity);

NS_ASSUME_NONNULL_END
