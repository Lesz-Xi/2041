#import <XCTest/XCTest.h>
#import "AurelianCellConversion.h"
#import "iTermBoxDrawingBezierCurveFactory.h"
#import "iTermAdvancedSettingsModel.h"

@interface AurelianPackedRenderingTests : XCTestCase
@end

@implementation AurelianPackedRenderingTests

- (void)testBorderGlyphsUseLegacyCustomDrawing {
    const uint32_t codes[] = { 0x2500, 0x2502, 0x256D, 0x256E, 0x256F, 0x2570 };
    AurelianCell cells[6] = { 0 };
    iTermMetalGlyphKey keys[6];
    NSCharacterSet *legacy = [iTermBoxDrawingBezierCurveFactory boxDrawingCharactersWithBezierPathsIncludingPowerline:NO];
    for (int i = 0; i < 6; i++) {
        cells[i].codepoint = codes[i];
        cells[i].width = 1;
    }
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 6, keys, 6), 6);
    for (int i = 0; i < 6; i++) {
        XCTAssertEqual(keys[i].payload.regular.code, codes[i]);
        XCTAssertTrue(keys[i].payload.regular.drawable);
        XCTAssertEqual(keys[i].payload.regular.boxDrawing, [legacy characterIsMember:codes[i]]);
        XCTAssertEqual(keys[i].payload.regular.boxDrawing, ![iTermAdvancedSettingsModel disableCustomBoxDrawing]);
        XCTAssertEqual(keys[i].visualColumn, i);
        XCTAssertEqual(keys[i].logicalIndex, i);
    }
}

- (void)testOrdinaryEmptyContinuationAndSupplementaryCells {
    AurelianCell cells[5] = { 0 };
    const uint32_t codes[] = { 'Q', 0x2504, 0, 0x2500, 0x1F600 };
    iTermMetalGlyphKey keys[5];
    for (int i = 0; i < 5; i++) {
        cells[i].codepoint = codes[i];
        cells[i].width = i == 3 ? 0 : 1;
        cells[i].flags = (1 << 0) | (1 << 2);
    }
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 5, keys, 5), 5);
    for (int i = 0; i < 5; i++) {
        XCTAssertFalse(keys[i].payload.regular.boxDrawing);
        XCTAssertFalse(keys[i].payload.regular.isComplex);
        // The existing two-bit field is signed; test its flags, not sign extension.
        XCTAssertEqual(keys[i].typeface & iTermMetalGlyphKeyTypefaceBoldItalic,
                       iTermMetalGlyphKeyTypefaceBoldItalic);
    }
    XCTAssertFalse(keys[2].payload.regular.drawable);
    XCTAssertFalse(keys[3].payload.regular.drawable);
    XCTAssertEqual(keys[2].payload.regular.code, ' ');
    XCTAssertEqual(keys[3].payload.regular.code, ' ');
    XCTAssertEqual(keys[4].payload.regular.code, 0xFFFD);
}

- (void)testPowerlineOptionMatchesLegacyClassifier {
    AurelianCell cell = { .codepoint = 0xE0B0, .width = 1 };
    iTermMetalGlyphKey key;
    for (int option = 0; option < 2; option++) {
        NSCharacterSet *legacy = [iTermBoxDrawingBezierCurveFactory boxDrawingCharactersWithBezierPathsIncludingPowerline:option];
        XCTAssertEqual(AurelianFillGlyphKeysFromCellsWithNativePowerline(&cell, 1, &key, 1, option), 1);
        XCTAssertEqual(key.payload.regular.boxDrawing, [legacy characterIsMember:cell.codepoint]);
        XCTAssertEqual(key.payload.regular.boxDrawing, option && ![iTermAdvancedSettingsModel disableCustomBoxDrawing]);
    }
}

- (void)testBMPClassificationMatchesLegacySet {
    AurelianCell cells[256];
    iTermMetalGlyphKey keys[256];
    for (int option = 0; option < 2; option++) {
        NSCharacterSet *legacy = [iTermBoxDrawingBezierCurveFactory boxDrawingCharactersWithBezierPathsIncludingPowerline:option];
        for (int page = 0; page < 256; page++) {
            for (int i = 0; i < 256; i++) {
                cells[i] = (AurelianCell){ .codepoint = page * 256 + i, .width = 1 };
            }
            XCTAssertEqual(AurelianFillGlyphKeysFromCellsWithNativePowerline(cells, 256, keys, 256, option), 256);
            for (int i = 0; i < 256; i++) {
                const uint32_t code = cells[i].codepoint;
                XCTAssertEqual(keys[i].payload.regular.boxDrawing, code > 127 && [legacy characterIsMember:code]);
            }
        }
    }
}

- (void)testGlyphBoundsAndEmptyInputs {
    AurelianCell cells[3] = { { .codepoint = 0x2500, .width = 1 }, { .codepoint = 'Q', .width = 1 }, { .codepoint = 0x2502, .width = 1 } };
    iTermMetalGlyphKey keys[3];
    memset(keys, 0xA5, sizeof(keys));
    iTermMetalGlyphKey guard = keys[2];
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 3, keys, 2), 2);
    XCTAssertEqual(memcmp(&keys[2], &guard, sizeof(guard)), 0);
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 0, keys, 3), 0);
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, -1, keys, 3), 0);
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 3, keys, 0), 0);
    const AurelianCell *missingCells = NULL;
    iTermMetalGlyphKey *missingKeys = NULL;
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(missingCells, 1, keys, 3), 0);
    XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, 3, missingKeys, 3), 0);
}

- (void)testCenteredExplicitFillProducesThreeRuns {
    AurelianCell cells[20] = { 0 };
    iTermMetalGlyphAttributes attributes[20] = { 0 };
    iTermMetalBackgroundColorRLE runs[20];
    for (int i = 0; i < 20; i++) {
        cells[i].width = 1;
        cells[i].bg_color = i >= 4 && i < 16 ? 0x03DEDED8 : 0;
        attributes[i].backgroundColor = i >= 4 && i < 16
            ? simd_make_float4(222.f / 255, 222.f / 255, 216.f / 255, 1)
            : simd_make_float4(237.f / 255, 236.f / 255, 234.f / 255, 0);
    }
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 20, attributes, runs, 20), 3);
    XCTAssertEqual(runs[0].origin, 0);
    XCTAssertEqual(runs[0].count, 4);
    XCTAssertTrue(runs[0].isDefault);
    XCTAssertEqual(runs[1].origin, 4);
    XCTAssertEqual(runs[1].count, 12);
    XCTAssertFalse(runs[1].isDefault);
    XCTAssertEqual(runs[1].color.w, 1);
    XCTAssertTrue(simd_all(runs[1].color == attributes[4].backgroundColor));
    XCTAssertEqual(runs[2].origin, 16);
    XCTAssertEqual(runs[2].count, 4);
    XCTAssertTrue(runs[2].isDefault);
}

- (void)testUniformBackgroundNeedsOnlyOneOutputSlot {
    AurelianCell cells[8] = { 0 };
    iTermMetalGlyphAttributes attributes[8] = { 0 };
    iTermMetalBackgroundColorRLE run;
    for (int i = 0; i < 8; i++) {
        cells[i].bg_color = 0x01000003;
        attributes[i].backgroundColor = simd_make_float4(0.1, 0.2, 0.3, 0.7);
    }
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 8, attributes, &run, 1), 1);
    XCTAssertEqual(run.count, 8);
    XCTAssertEqual(run.logicalOrigin, 0);
    XCTAssertFalse(run.isDefault);
    XCTAssertTrue(simd_all(run.color == attributes[0].backgroundColor));
}

- (void)testAlternatingResolvedBackgroundsRemainSeparate {
    AurelianCell cells[8] = { 0 };
    iTermMetalGlyphAttributes attributes[8] = { 0 };
    iTermMetalBackgroundColorRLE runs[8];
    for (int i = 0; i < 8; i++) {
        cells[i].bg_color = 0x03000000 | i % 2;
        attributes[i].backgroundColor = simd_make_float4(i % 2, 0, 0, 1);
    }
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 8, attributes, runs, 8), 8);
    for (int i = 0; i < 8; i++) {
        XCTAssertEqual(runs[i].origin, i);
        XCTAssertEqual(runs[i].logicalOrigin, i);
        XCTAssertEqual(runs[i].count, 1);
        XCTAssertFalse(runs[i].isDefault);
        XCTAssertTrue(simd_all(runs[i].color == attributes[i].backgroundColor));
    }
}

- (void)testAlphaIsPartOfRunIdentity {
    AurelianCell cells[3] = { { .bg_color = 0x03000000 }, { .bg_color = 0x03000000 }, { .bg_color = 0x03000000 } };
    iTermMetalGlyphAttributes attributes[3] = { 0 };
    iTermMetalBackgroundColorRLE runs[3];
    attributes[0].backgroundColor = simd_make_float4(0.1, 0.2, 0.3, 1);
    attributes[1].backgroundColor = attributes[2].backgroundColor = simd_make_float4(0.1, 0.2, 0.3, 0.4);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 3, attributes, runs, 3), 2);
    XCTAssertEqual(runs[0].count, 1);
    XCTAssertEqual(runs[1].count, 2);
    XCTAssertEqual(runs[1].color.w, attributes[1].backgroundColor.w);
}

- (void)testDefaultSemanticsSeparateEqualRGBA {
    AurelianCell cells[3] = { { .bg_color = 0 }, { .bg_color = 0x01000000 }, { .bg_color = 0x03000000 } };
    iTermMetalGlyphAttributes attributes[3] = { 0 };
    iTermMetalBackgroundColorRLE runs[3];
    for (int i = 0; i < 3; i++) attributes[i].backgroundColor = simd_make_float4(0, 0, 0, 1);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 3, attributes, runs, 3), 2);
    XCTAssertTrue(runs[0].isDefault);
    XCTAssertEqual(runs[0].count, 1);
    XCTAssertFalse(runs[1].isDefault);
    XCTAssertEqual(runs[1].count, 2);
}

- (void)testInverseDefaultIsNotADefaultBackgroundRun {
    AurelianCell cells[2] = { { .flags = 1 << 5 }, { 0 } };
    iTermMetalGlyphAttributes attributes[2] = { 0 };
    iTermMetalBackgroundColorRLE runs[2];
    // Inputs are already resolved/inverted by the production frame loop.
    attributes[0].backgroundColor = simd_make_float4(0.9, 0.8, 0.7, 1);
    attributes[1].backgroundColor = simd_make_float4(0.1, 0.2, 0.3, 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 2, attributes, runs, 2), 2);
    XCTAssertFalse(runs[0].isDefault);
    XCTAssertTrue(runs[1].isDefault);
    XCTAssertTrue(simd_all(runs[0].color == attributes[0].backgroundColor));
}

- (void)testPartialWidthLeavesOutputTailUntouched {
    AurelianCell cells[5] = { { .bg_color = 0x03000000 }, { .bg_color = 0x03000000 } };
    iTermMetalGlyphAttributes attributes[5] = { 0 };
    iTermMetalBackgroundColorRLE runs[5];
    memset(runs, 0xA5, sizeof(runs));
    iTermMetalBackgroundColorRLE guard = runs[1];
    attributes[0].backgroundColor = attributes[1].backgroundColor = simd_make_float4(0.2, 0.3, 0.4, 1);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 2, attributes, runs, 5), 1);
    XCTAssertEqual(runs[0].count, 2);
    XCTAssertEqual(memcmp(&runs[1], &guard, sizeof(guard)), 0);
}

- (void)testInsufficientRunCapacityNeverOverflows {
    AurelianCell cells[3] = { 0 };
    iTermMetalGlyphAttributes attributes[3] = { 0 };
    iTermMetalBackgroundColorRLE runs[3];
    memset(runs, 0xA5, sizeof(runs));
    iTermMetalBackgroundColorRLE guard = runs[2];
    for (int i = 0; i < 3; i++) attributes[i].backgroundColor = simd_make_float4(i, 0, 0, 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, 3, attributes, runs, 2), 0);
    XCTAssertEqual(memcmp(&runs[2], &guard, sizeof(guard)), 0);
}

- (void)testEmptyInvalidAndOversizedRunInputs {
    AurelianCell cell = { 0 };
    iTermMetalGlyphAttributes attribute = { 0 };
    iTermMetalBackgroundColorRLE run;
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, 0, &attribute, &run, 1), 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, -1, &attribute, &run, 1), 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, 1, &attribute, &run, 0), 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, (int)UINT16_MAX + 2, &attribute, &run, 1), 0);
    const AurelianCell *missingCells = NULL;
    const iTermMetalGlyphAttributes *missingAttributes = NULL;
    iTermMetalBackgroundColorRLE *missingRuns = NULL;
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(missingCells, 1, &attribute, &run, 1), 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, 1, missingAttributes, &run, 1), 0);
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(&cell, 1, &attribute, missingRuns, 1), 0);
}

- (void)testUniformRunSplitsAtSixteenBitCountLimit {
    const int count = (int)UINT16_MAX + 1;
    AurelianCell *cells = calloc(count, sizeof(*cells));
    iTermMetalGlyphAttributes *attributes = calloc(count, sizeof(*attributes));
    XCTAssertTrue(cells != NULL && attributes != NULL);
    if (!cells || !attributes) { free(cells); free(attributes); return; }
    iTermMetalBackgroundColorRLE runs[2];
    XCTAssertEqual(AurelianBuildMetalBackgroundRLEs(cells, count, attributes, runs, 2), 2);
    XCTAssertEqual(runs[0].count, UINT16_MAX);
    XCTAssertEqual(runs[1].origin, UINT16_MAX);
    XCTAssertEqual(runs[1].count, 1);
    free(cells);
    free(attributes);
}

- (void)testCenteredBoxAcrossNarrowWidthsAndRepeatedRepaints {
    const int widths[] = { 1, 2, 3, 4, 8, 20, 80, 160 };
    for (int w = 0; w < 8; w++) {
        const int width = widths[w];
        AurelianCell cells[160];
        iTermMetalGlyphKey keys[160];
        iTermMetalGlyphAttributes attributes[160];
        iTermMetalBackgroundColorRLE runs[160];
        const int left = width > 4 ? width / 4 : 0;
        const int right = width > 4 ? width - width / 4 : width;
        for (int repaint = 0; repaint < 30; repaint++) {
            for (int row = 0; row < 3; row++) {
                for (int i = 0; i < width; i++) {
                    cells[i] = (AurelianCell){ .codepoint = ' ', .width = 1 };
                    if (i >= left && i < right) {
                        cells[i].codepoint = row == 1 ? ' ' : 0x2500;
                        if (i == left) cells[i].codepoint = row == 0 ? 0x256D : row == 1 ? 0x2502 : 0x2570;
                        if (i == right - 1) cells[i].codepoint = row == 0 ? 0x256E : row == 1 ? 0x2502 : 0x256F;
                    }
                    const BOOL fill = row == 1 && i > left && i < right - 1;
                    if (fill) cells[i].bg_color = 0x03DEDED8;
                    attributes[i] = (iTermMetalGlyphAttributes){ 0 };
                    attributes[i].backgroundColor = fill
                        ? simd_make_float4(0.87, 0.87, 0.85, 1)
                        : simd_make_float4(0.93, 0.93, 0.92, 0);
                }
                XCTAssertEqual(AurelianFillGlyphKeysFromCells(cells, width, keys, width), width);
                const int count = AurelianBuildMetalBackgroundRLEs(cells, width, attributes, runs, width);
                XCTAssertEqual(count, row == 1 && right - left > 2 ? 3 : 1);
                int cursor = 0;
                for (int r = 0; r < count; r++) {
                    XCTAssertEqual(runs[r].origin, cursor);
                    XCTAssertEqual(runs[r].logicalOrigin, cursor);
                    for (int i = cursor; i < cursor + runs[r].count; i++) {
                        XCTAssertTrue(simd_all(runs[r].color == attributes[i].backgroundColor));
                        XCTAssertEqual(runs[r].isDefault, cells[i].bg_color == 0);
                    }
                    cursor += runs[r].count;
                }
                XCTAssertEqual(cursor, width);
                XCTAssertEqual(keys[left].payload.regular.boxDrawing, ![iTermAdvancedSettingsModel disableCustomBoxDrawing]);
                XCTAssertEqual(keys[right - 1].payload.regular.boxDrawing, ![iTermAdvancedSettingsModel disableCustomBoxDrawing]);
            }
        }
    }
}

@end
