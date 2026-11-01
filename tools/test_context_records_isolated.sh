#!/bin/bash
# Retained record-model regressions after retiring the Context/Operations UI.
# This is NOT the application-hosted ModernTests suite. It builds only the record
# sources and the two affected XCTest files; it never launches 2041.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/2041-record-tests.XXXXXX")
trap 'rm -rf "$work"' EXIT
developer=$(xcode-select -p)
platform="$developer/Platforms/MacOSX.platform/Developer"
mkdir -p "$work/RecordTests.xctest/Contents/MacOS" "$work/home" "$work/tmp"
cat > "$work/HostPathShim.swift" <<'SWIFT'
// Host-only FileManager category shim. These tests inject rootURL, never the
// default app store; nil selects its temporary fallback if accessed accidentally.
import Foundation
extension FileManager { func applicationSupportDirectory() -> String? { nil } }
SWIFT
xcrun swiftc -swift-version 5 -enable-testing -emit-library -emit-module \
  -module-name iTerm2SharedARC -emit-module-path "$work/iTerm2SharedARC.swiftmodule" \
  -o "$work/libiTerm2SharedARC.dylib" "$work/HostPathShim.swift" \
  sources/ContextWorkflow/{ContextWorkIDs,ContextWorkflowEvent,ContextWorkModels,ContextWorkValidation,ContextWorkStore,ContextWorkBundle,ContextWorkReducer,ContextSnapshot,ContextWorkLiveIngest}.swift \
  sources/ContextWorkflow/Adapters/{CanonicalBundleAdapter,SourceObservationAdapter,HOEGSTrialReportAdapter}.swift
xcrun swiftc -swift-version 5 -parse-as-library -emit-library -module-name RecordTests \
  -I "$work" -L "$work" -liTerm2SharedARC -Xlinker -rpath -Xlinker "$work" \
  -I "$platform/usr/lib" -L "$platform/usr/lib" -lXCTestSwiftSupport \
  -Xlinker -rpath -Xlinker "$platform/usr/lib" \
  -F "$platform/Library/Frameworks" -Xlinker -rpath -Xlinker "$platform/Library/Frameworks" \
  "$PWD/ModernTests/ContextWorkStoreTests.swift" "$PWD/ModernTests/ContextWorkLiveIngestTests.swift" \
  -o "$work/RecordTests.xctest/Contents/MacOS/RecordTests"
/usr/libexec/PlistBuddy -c 'Add :CFBundleExecutable string RecordTests' \
  -c 'Add :CFBundleIdentifier string local.2041.RecordTests' \
  "$work/RecordTests.xctest/Contents/Info.plist" >/dev/null
# XCTest prints its environment on some invocation/load errors. Never inherit
# provider credentials; isolate preferences and temporary files as well.
status=0
env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$work/home" CFFIXED_USER_HOME="$work/home" \
  TMPDIR="$work/tmp/" "$developer/usr/bin/xctest" "$work/RecordTests.xctest" \
  > "$work/result.log" 2>&1 || status=$?
cat "$work/result.log"
if [[ "$status" != 0 ]]; then exit "$status"; fi
grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$work/result.log"
