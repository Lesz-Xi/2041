#!/bin/bash
# Actual native pair tests; isolated stores, not a live app/restore surface.
set -euo pipefail
cd "$(dirname "$0")/.."
developer="${DEVELOPER_DIR:-$(xcode-select -p)}"
platform="$developer/Platforms/MacOSX.platform"
sdk="$platform/Developer/SDKs/MacOSX.sdk"
frameworks="$platform/Developer/Library/Frameworks"
if [[ ! -d "$sdk" || ! -d "$frameworks/XCTest.framework" ]]; then
  echo "Full Xcode with macOS SDK/XCTest required." >&2; exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/checkpoint-backup-tests.XXXXXX")
trap 'rm -rf "$work"' EXIT
PYTHONDONTWRITEBYTECODE=1 python3 - "$work/main.swift" <<'PY'
from pathlib import Path
import re,sys
text=Path('ModernTests/ContextCheckpointBackupTests.swift').read_text()
names=re.findall(r'^    func (test\w+)\(',text,re.M)
assert names and len(names)==len(set(names))
Path(sys.argv[1]).write_text('import Foundation\nimport XCTest\n'
    'let suite = ContextCheckpointBackupTests.defaultTestSuite\n'
    f'guard suite.testCaseCount == {len(names)} else {{ exit(2) }}\n'
    'suite.run()\n'
    f'guard let result = suite.testRun, result.executionCount == {len(names)} else {{ exit(2) }}\n'
    'exit(result.hasSucceeded ? 0 : 1)\n')
PY
sources=(
 sources/ContextWorkflow/ContextWorkIDs.swift
 sources/ContextWorkflow/ContextWorkModels.swift
 sources/ContextWorkflow/ContextWorkValidation.swift
 sources/ContextWorkflow/ContextWorkflowEvent.swift
 sources/ContextWorkflow/ContextAuthoredWork.swift
 sources/ContextWorkflow/ContextCheckpointReadMetrics.swift
 sources/ContextWorkflow/ContextValidatedCheckpointRead.swift
 sources/ContextWorkflow/ContextObservationAdmission.swift
 sources/ContextWorkflow/ContextDurableObservationAdmission.swift
 sources/ContextWorkflow/ContextAuthoredWorkStore.swift
 sources/ContextWorkflow/ContextAuthoredWindowSelection.swift
 sources/ContextWorkflow/ContextSelectedWorkReadScheduler.swift
 sources/ContextWorkflow/ContextAuthoredWorkHost.swift
)
# Initial API-red run deliberately compiles the real tests before the new source exists.
if [[ -f sources/ContextWorkflow/ContextCheckpointBackup.swift ]]; then
 sources+=(sources/ContextWorkflow/ContextCheckpointBackup.swift)
fi
"$developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc" -swift-version 5 -warnings-as-errors \
 -sdk "$sdk" -F "$frameworks" -I "$platform/Developer/usr/lib" \
 -L "$platform/Developer/usr/lib" -lXCTestSwiftSupport \
 -Xlinker -rpath -Xlinker "$frameworks" \
 -Xlinker -rpath -Xlinker "$platform/Developer/usr/lib" \
 -Xlinker -rpath -Xlinker "$platform/Developer/Library/PrivateFrameworks" \
 -D AUTHORED_FOUNDATION_STANDALONE \
 "${sources[@]}" ModernTests/ContextCheckpointBackupTests.swift "$work/main.swift" -o "$work/tests"
"$work/tests"
