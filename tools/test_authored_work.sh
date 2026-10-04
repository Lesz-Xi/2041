#!/bin/bash
# Standalone native foundation tests; not an app-host, UI, or live-session test.
set -euo pipefail
cd "$(dirname "$0")/.."
developer="${DEVELOPER_DIR:-$(xcode-select -p)}"
platform="$developer/Platforms/MacOSX.platform"
sdk="$platform/Developer/SDKs/MacOSX.sdk"
frameworks="$platform/Developer/Library/Frameworks"
if [[ ! -d "$sdk" || ! -d "$frameworks/XCTest.framework" ]]; then
  echo "Full Xcode with macOS SDK and XCTest is required." >&2
  exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/authored-foundation.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 - "$work/main.swift" <<'PY'
from pathlib import Path
import re, sys
source = Path('ModernTests/ContextAuthoredWorkTests.swift').read_text()
names = re.findall(r'^    func (test\w+)\(', source, re.M)
assert names and len(names) == len(set(names))
Path(sys.argv[1]).write_text('import Foundation\nimport XCTest\n'
    'let suite = ContextAuthoredWorkTests.defaultTestSuite\n'
    'guard suite.testCaseCount == '+str(len(names))+' else {\n'
    '    print("XCTest discovery count mismatch: \\(suite.testCaseCount)"); exit(1)\n}\n'
    'suite.run()\n'
    'guard let run = suite.testRun, run.executionCount == '+str(len(names))+' else { exit(1) }\n'
    'exit(run.hasSucceeded ? 0 : 1)\n')
PY
swiftc -swift-version 5 -warnings-as-errors \
  -target "$(uname -m)-apple-macosx14.0" -sdk "$sdk" \
  -F "$frameworks" -I "$platform/Developer/usr/lib" \
  -L "$platform/Developer/usr/lib" -lXCTestSwiftSupport \
  -Xlinker -rpath -Xlinker "$frameworks" \
  -Xlinker -rpath -Xlinker "$platform/Developer/usr/lib" \
  -Xlinker -rpath -Xlinker "$platform/Developer/Library/PrivateFrameworks" \
  -D AUTHORED_FOUNDATION_STANDALONE \
  sources/ContextWorkflow/ContextWorkIDs.swift \
  sources/ContextWorkflow/ContextWorkModels.swift \
  sources/ContextWorkflow/ContextWorkflowEvent.swift \
  sources/ContextWorkflow/ContextAuthoredWork.swift \
  sources/ContextWorkflow/ContextCheckpointReadMetrics.swift \
  sources/ContextWorkflow/ContextValidatedCheckpointRead.swift \
  sources/ContextWorkflow/ContextObservationAdmission.swift \
  sources/ContextWorkflow/ContextDurableObservationAdmission.swift \
  sources/ContextWorkflow/ContextAuthoredWorkStore.swift \
  sources/ContextWorkflow/ContextAuthoredWindowSelection.swift \
  sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift \
  sources/ContextWorkflow/ContextAuthoredWorkHost.swift \
  ModernTests/ContextAuthoredWorkTests.swift "$work/main.swift" \
  -o "$work/authored-tests"
"$work/authored-tests"
cat > "$work/projects-main.m" <<'OBJC'
#import <Foundation/Foundation.h>
#import <XCTest/XCTest.h>
int main(void) {
    @autoreleasepool {
        Class testClass = NSClassFromString(@"iTermAurelianProjectIdentityTests");
        XCTestSuite *suite = [testClass defaultTestSuite];
        if (suite.testCaseCount != 3) { return 1; }
        [suite runTest];
        return suite.testRun.executionCount == 3 && suite.testRun.hasSucceeded ? 0 : 1;
    }
}
OBJC
clang -fobjc-arc -target "$(uname -m)-apple-macosx14.0" -isysroot "$sdk" \
  -F "$frameworks" -framework Foundation -framework XCTest \
  -Wl,-rpath,"$frameworks" -Wl,-rpath,"$platform/Developer/Library/PrivateFrameworks" \
  sources/Aurelian/iTermAurelianProjectsModel.m \
  ModernTests/iTermAurelianProjectIdentityTests.m "$work/projects-main.m" \
  -o "$work/project-tests"
"$work/project-tests"
