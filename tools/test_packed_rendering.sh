#!/bin/bash
# Headless native renderer-contract tests. Does not build or launch 2041.
# Compiles the complete production cell-conversion translation unit. The drawing
# factory's exact character-set methods are projected into a headless fixture;
# only advanced-settings reads are stubbed. This is not a GPU/app-host test.
set -euo pipefail
cd "$(dirname "$0")/.."
developer="${DEVELOPER_DIR:-$(xcode-select -p)}"
platform="$developer/Platforms/MacOSX.platform"
sdk="$platform/Developer/SDKs/MacOSX.sdk"
frameworks="$platform/Developer/Library/Frameworks"
if [[ ! -d "$sdk" || ! -d "$frameworks/XCTest.framework" ]]; then
    echo "Full Xcode with its matching macOS SDK and XCTest is required." >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/packed-rendering.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 - "$work" <<'PY'
from pathlib import Path
import re, sys
work = Path(sys.argv[1])
source = Path('sources/Drawing/iTermBoxDrawingBezierCurveFactory.m').read_text()
def method(signature):
    assert source.count(signature) == 1, signature
    start = source.index(signature)
    opening = source.index('{', start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]
enum_start = source.index('typedef NS_OPTIONS(NSUInteger, iTermPowerlineDrawingOptions)')
enum_end = source.index('};', enum_start) + 2
methods = [
    '+ (NSCharacterSet *)boxDrawingCharactersWithBezierPathsIncludingPowerline:(BOOL)includingPowerline',
    '+ (NSDictionary<NSNumber *, NSArray *> *)powerlineExtendedSymbols',
    '+ (NSCharacterSet *)boxDrawingCharactersWithBezierPathsIncludingPowerline {',
    '+ (NSCharacterSet *)boxDrawingCharactersWithBezierPathsExcludingPowerline {',
]
projection = '''#import <Cocoa/Cocoa.h>
#import "iTermBoxDrawingBezierCurveFactory.h"
@interface iTermAdvancedSettingsModel : NSObject
+ (BOOL)disableCustomBoxDrawing;
+ (BOOL)supportPowerlineExtendedSymbols;
@end
@implementation iTermAdvancedSettingsModel
+ (BOOL)disableCustomBoxDrawing { return getenv("PACKED_TEST_DISABLE_BOX") != NULL; }
+ (BOOL)supportPowerlineExtendedSymbols { return YES; }
@end
@interface iTermBoxDrawingBezierCurveFactory (HeadlessCharacterSets)
+ (NSCharacterSet *)boxDrawingCharactersWithBezierPathsIncludingPowerline;
+ (NSCharacterSet *)boxDrawingCharactersWithBezierPathsExcludingPowerline;
+ (NSDictionary<NSNumber *, NSArray *> *)powerlineExtendedSymbols;
@end
'''
projection += source[enum_start:enum_end] + '\n@implementation iTermBoxDrawingBezierCurveFactory\n'
projection += '\n\n'.join(method(signature) for signature in methods) + '\n@end\n'
(work / 'factory.m').write_text(projection)
tests = Path('ModernTests/AurelianPackedRenderingTests.m').read_text()
names = re.findall(r'^- \(void\)(test\w+)', tests, re.M)
assert names and len(names) == len(set(names))
# Preserve the two existing packed-helper test bodies verbatim; the rest of
# RustCoreParityTests requires an app-host VT100Screen/FakeSession fixture.
parity_source = Path('ModernTests/RustCoreParityTests.swift').read_text()
parity_names = ['testGlyphKeysFromPackedCellsSkipScreenChar',
                'testPackedCellAttributesClearStaleUnderlineAndAnnotationState']
parity_methods = []
for name in parity_names:
    signature = '    func ' + name + '()'
    assert parity_source.count(signature) == 1
    start = parity_source.index(signature)
    opening = parity_source.index('{', start)
    depth, end = 1, opening + 1
    while depth:
        depth += (parity_source[end] == '{') - (parity_source[end] == '}')
        end += 1
    parity_methods.append(parity_source[start:end])
(work / 'parity.swift').write_text('import Foundation\nimport XCTest\nimport simd\n'
    'final class RustCorePackedHelperParityTests: XCTestCase {\n'
    + '\n'.join(parity_methods) + '\n}\n')
(work / 'main.swift').write_text('import XCTest\n'
    'let suite = RustCorePackedHelperParityTests.defaultTestSuite\n'
    'guard suite.testCaseCount == 2 else { exit(2) }\n'
    'suite.run()\n'
    'guard let run = suite.testRun, run.executionCount == 2 else { exit(2) }\n'
    'exit(run.hasSucceeded ? 0 : 1)\n')
(work / 'main.m').write_text('''#import <XCTest/XCTest.h>
int main(void) {
    @autoreleasepool {
        Class testClass = NSClassFromString(@"AurelianPackedRenderingTests");
        XCTestSuite *suite = [testClass defaultTestSuite];
        if (suite.testCaseCount != ''' + str(len(names)) + ''') { return 2; }
        [suite runTest];
        return suite.testRun.executionCount == ''' + str(len(names)) + ''' && suite.testRun.hasSucceeded ? 0 : 1;
    }
}
''')
PY
includes=(-I sources -I ThirdParty)
while IFS= read -r dir; do includes+=(-I "$dir"); done < <(find sources -type d)
native_flags=(-fobjc-arc -target "$(uname -m)-apple-macosx14.0" -isysroot "$sdk"
    -Werror -Wno-nullability-completeness -Wno-incomplete-implementation)
xcrun clang "${native_flags[@]}" "${includes[@]}" \
    -c sources/RustCore/AurelianCellConversion.m -o "$work/conversion.o"
xcrun clang "${native_flags[@]}" "${includes[@]}" \
    -c "$work/factory.m" -o "$work/factory.o"
xcrun clang "${native_flags[@]}" -F "$frameworks" -framework Cocoa -framework XCTest \
    -Wl,-rpath,"$frameworks" -Wl,-dead_strip "${includes[@]}" \
    "$work/conversion.o" "$work/factory.o" \
    ModernTests/AurelianPackedRenderingTests.m "$work/main.m" -o "$work/packed-tests"
env -u PACKED_TEST_DISABLE_BOX "$work/packed-tests"
# The factory caches settings with dispatch_once. Use a fresh process, not a
# preference mutation, to verify the disabled-custom-drawing contract.
PACKED_TEST_DISABLE_BOX=1 "$work/packed-tests"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -sdk "$sdk" \
    "${includes[@]}" -import-objc-header sources/RustCore/AurelianCellConversion.h \
    -F "$frameworks" -I "$platform/Developer/usr/lib" \
    -L "$platform/Developer/usr/lib" -lXCTestSwiftSupport \
    -Xlinker -rpath -Xlinker "$frameworks" \
    -Xlinker -rpath -Xlinker "$platform/Developer/usr/lib" \
    -Xlinker -rpath -Xlinker "$platform/Developer/Library/PrivateFrameworks" \
    -Xlinker -dead_strip -framework Cocoa \
    "$work/parity.swift" "$work/main.swift" \
    "$work/conversion.o" "$work/factory.o" -o "$work/parity-tests"
"$work/parity-tests"
