// Packed AurelianCell helpers. Visible Metal uses glyph-key fill, not screen_char_t.

#import <Foundation/Foundation.h>
#import "ScreenChar.h"
#import "iTermMetalGlyphKey.h"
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

NS_ASSUME_NONNULL_END
