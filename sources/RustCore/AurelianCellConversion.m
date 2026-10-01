#import "AurelianCellConversion.h"
#import "iTermBoxDrawingBezierCurveFactory.h"
#import "iTermMalloc.h"
#import "iTermMetadata.h"
#import "ScreenCharArray.h"
#include <string.h>

static const uint16_t kAurelianFlagBold = 1 << 0;
static const uint16_t kAurelianFlagFaint = 1 << 1;
static const uint16_t kAurelianFlagItalic = 1 << 2;
static const uint16_t kAurelianFlagUnderline = 1 << 3;
static const uint16_t kAurelianFlagStrikethrough = 1 << 4;
static const uint16_t kAurelianFlagInverse = 1 << 5;
static const uint16_t kAurelianFlagBlink = 1 << 6;
static const uint16_t kAurelianFlagInvisible = 1 << 7;

static void ApplyColor(uint32_t packed, BOOL foreground, screen_char_t *out) {
    const uint32_t mode = packed >> 24;
    const uint32_t payload = packed & 0x00FFFFFFu;
    if (foreground) {
        switch (mode) {
            case 1: {
                const unsigned idx = payload & 0xFFu;
                out->foregroundColorMode = ColorModeNormal;
                out->foregroundColor = idx;
                out->fgGreen = 0;
                out->fgBlue = 0;
                break;
            }
            case 3: {
                out->foregroundColorMode = ColorMode24bit;
                out->foregroundColor = (payload >> 16) & 0xFFu;
                out->fgGreen = (payload >> 8) & 0xFFu;
                out->fgBlue = payload & 0xFFu;
                break;
            }
            default:
                out->foregroundColorMode = ColorModeAlternate;
                out->foregroundColor = ALTSEM_DEFAULT;
                out->fgGreen = 0;
                out->fgBlue = 0;
                break;
        }
    } else {
        switch (mode) {
            case 1: {
                const unsigned idx = payload & 0xFFu;
                out->backgroundColorMode = ColorModeNormal;
                out->backgroundColor = idx;
                out->bgGreen = 0;
                out->bgBlue = 0;
                break;
            }
            case 3: {
                out->backgroundColorMode = ColorMode24bit;
                out->backgroundColor = (payload >> 16) & 0xFFu;
                out->bgGreen = (payload >> 8) & 0xFFu;
                out->bgBlue = payload & 0xFFu;
                break;
            }
            default:
                out->backgroundColorMode = ColorModeAlternate;
                out->backgroundColor = ALTSEM_DEFAULT;
                out->bgGreen = 0;
                out->bgBlue = 0;
                break;
        }
    }
}

void AurelianCellToScreenChar(const AurelianCell *cell, screen_char_t *out) {
    memset(out, 0, sizeof(*out));
    if (!cell) {
        return;
    }
    if (cell->width == 0) {
        ScreenCharSetDWC_RIGHT(out);
        ApplyColor(cell->fg_color, YES, out);
        ApplyColor(cell->bg_color, NO, out);
        return;
    }
    if (cell->codepoint == 0) {
        ApplyColor(cell->fg_color, YES, out);
        ApplyColor(cell->bg_color, NO, out);
        return;
    }
    if (cell->codepoint <= 0xFFFF) {
        out->code = (unichar)cell->codepoint;
        out->complexChar = NO;
    } else {
        out->code = 0xFFFD;
        out->complexChar = NO;
    }
    ApplyColor(cell->fg_color, YES, out);
    ApplyColor(cell->bg_color, NO, out);
    out->bold = (cell->flags & kAurelianFlagBold) ? 1 : 0;
    out->faint = (cell->flags & kAurelianFlagFaint) ? 1 : 0;
    out->italic = (cell->flags & kAurelianFlagItalic) ? 1 : 0;
    out->underline = (cell->flags & kAurelianFlagUnderline) ? 1 : 0;
    out->strikethrough = (cell->flags & kAurelianFlagStrikethrough) ? 1 : 0;
    out->inverse = (cell->flags & kAurelianFlagInverse) ? 1 : 0;
    out->blink = (cell->flags & kAurelianFlagBlink) ? 1 : 0;
    out->invisible = (cell->flags & kAurelianFlagInvisible) ? 1 : 0;
}

int AurelianFillGlyphKeysFromCells(const AurelianCell *cells,
                                   int count,
                                   iTermMetalGlyphKey *outKeys,
                                   int outCapacity) {
    return AurelianFillGlyphKeysFromCellsWithNativePowerline(cells, count, outKeys, outCapacity, NO);
}

int AurelianFillGlyphKeysFromCellsWithNativePowerline(const AurelianCell *cells,
                                                      int count,
                                                      iTermMetalGlyphKey *outKeys,
                                                      int outCapacity,
                                                      BOOL useNativePowerlineGlyphs) {
    if (!cells || !outKeys || count <= 0 || outCapacity <= 0) {
        return 0;
    }
    NSCharacterSet *boxCharacters = [iTermBoxDrawingBezierCurveFactory
        boxDrawingCharactersWithBezierPathsIncludingPowerline:useNativePowerlineGlyphs];
    const int n = count < outCapacity ? count : outCapacity;
    for (int i = 0; i < n; i++) {
        const AurelianCell cell = cells[i];
        memset(&outKeys[i], 0, sizeof(outKeys[i]));
        outKeys[i].type = iTermMetalGlyphTypeRegular;
        outKeys[i].visualColumn = i;
        outKeys[i].logicalIndex = i;
        if (cell.width == 0 || cell.codepoint == 0) {
            outKeys[i].payload.regular.code = ' ';
            outKeys[i].payload.regular.drawable = (cell.codepoint != 0 && cell.width != 0);
        } else if (cell.codepoint <= 0xFFFF) {
            outKeys[i].payload.regular.code = (unichar)cell.codepoint;
            outKeys[i].payload.regular.drawable = YES;
        } else {
            outKeys[i].payload.regular.code = 0xFFFD;
            outKeys[i].payload.regular.drawable = YES;
        }
        outKeys[i].payload.regular.isComplex = NO;
        // Only classify retained BMP glyphs. Continuations/empty cells and the
        // supplementary-plane replacement must not acquire custom geometry.
        outKeys[i].payload.regular.boxDrawing = outKeys[i].payload.regular.drawable &&
            cell.codepoint > 127 && cell.codepoint <= 0xFFFF &&
            [boxCharacters characterIsMember:(unichar)cell.codepoint];
        outKeys[i].payload.regular.combiningSuccessor = 0;
        int typeface = 0;
        if (cell.flags & kAurelianFlagBold) {
            typeface |= iTermMetalGlyphKeyTypefaceBold;
        }
        if (cell.flags & kAurelianFlagItalic) {
            typeface |= iTermMetalGlyphKeyTypefaceItalic;
        }
        outKeys[i].typeface = (iTermMetalGlyphKeyTypeface)typeface;
    }
    return n;
}

int AurelianBuildMetalBackgroundRLEs(const AurelianCell *cells,
                                     int count,
                                     const iTermMetalGlyphAttributes *attributes,
                                     iTermMetalBackgroundColorRLE *outRuns,
                                     int outCapacity) {
    if (!cells || !attributes || !outRuns || count <= 0 || outCapacity <= 0 ||
        count > (int)UINT16_MAX + 1) {
        return 0;
    }
    int runs = 0;
    for (int i = 0; i < count; i++) {
        const uint32_t mode = cells[i].bg_color >> 24;
        const BOOL inverse = (cells[i].flags & kAurelianFlagInverse) != 0;
        // Match the packed path's existing post-inversion alpha semantics.
        const BOOL isDefault = !inverse && mode != 1 && mode != 3;
        const vector_float4 color = attributes[i].backgroundColor;
        if (runs > 0 && outRuns[runs - 1].isDefault == isDefault &&
            simd_all(outRuns[runs - 1].color == color) &&
            outRuns[runs - 1].count < UINT16_MAX) {
            outRuns[runs - 1].count++;
        } else {
            if (runs == outCapacity) {
                return 0;
            }
            outRuns[runs++] = (iTermMetalBackgroundColorRLE){
                .color = color,
                .origin = (unsigned short)i,
                .logicalOrigin = (unsigned short)i,
                .count = 1,
                .isDefault = isDefault
            };
        }
    }
    return runs;
}

void AurelianInitializeMetalGlyphAttributes(const AurelianCell *cells,
                                            int count,
                                            iTermMetalGlyphAttributes *outAttributes,
                                            int outCapacity) {
    if (!outAttributes || outCapacity <= 0) {
        return;
    }
    memset(outAttributes, 0, sizeof(*outAttributes) * outCapacity);
    if (!cells || count <= 0) {
        return;
    }
    const int n = count < outCapacity ? count : outCapacity;
    for (int i = 0; i < n; i++) {
        iTermMetalGlyphAttributesUnderline style = iTermMetalGlyphAttributesUnderlineNone;
        if (cells[i].flags & kAurelianFlagUnderline) {
            style = iTermMetalGlyphAttributesUnderlineSingle;
        }
        if (cells[i].flags & kAurelianFlagStrikethrough) {
            style |= iTermMetalGlyphAttributesUnderlineStrikethroughFlag;
        }
        outAttributes[i].underlineStyle = style;
    }
}

ScreenCharArray *AurelianScreenCharArrayFromCells(const AurelianCell *cells, int count) {
    if (!cells || count <= 0) {
        return nil;
    }
    screen_char_t *line = iTermCalloc(count + 1, sizeof(screen_char_t));
    for (int i = 0; i < count; i++) {
        AurelianCellToScreenChar(&cells[i], &line[i]);
    }
    screen_char_t continuation = { 0 };
    continuation.code = EOL_SOFT;
    ScreenCharArray *array = [[ScreenCharArray alloc] initWithLine:line
                                                            length:count
                                                          metadata:iTermImmutableMetadataDefault()
                                                      continuation:continuation
                                                     freeOnRelease:YES];
    return array;
}
