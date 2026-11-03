#!/bin/bash
# Focused native tests: private temporary stores and an offscreen AppKit harness.
# Does not build/launch 2041, install dependencies, or use a real agent/session.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/2041-artifacts.XXXXXX")
# Live generations are intentionally 0500. Restore traversal/write only in our mktemp tree;
# find -P never follows current/foreign symlinks to another tree.
cleanup() { find -P "$work" -type d -exec chmod u+rwx {} +; rm -rf "$work"; }
trap cleanup EXIT
export ARTIFACT_TEST_TEMP_ROOT="$work"
store_sources=(sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift sources/Artifacts/ArtifactTeXCompiler.swift)
view_sources=(sources/Artifacts/ArtifactProjectFolderAccess.swift sources/Artifacts/ArtifactProjectFolderBindings.swift sources/Artifacts/ArtifactShelfLocation.swift sources/Artifacts/ArtifactTextDraftSheet.swift sources/Artifacts/ArtifactProjectFileTable.swift sources/Artifacts/ArtifactRenderedPreview.swift sources/Artifacts/iTermArtifactsView.swift)
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tests/aurelian_artifact_store_native.swift \
  -o "$work/store-tests"
"$work/store-tests"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tests/aurelian_artifact_source_sets_native.swift \
  -o "$work/source-set-tests"
"$work/source-set-tests"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tests/aurelian_artifact_live_folders_native.swift -o "$work/live-folder-tests"
"$work/live-folder-tests"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" "${view_sources[@]}" \
  tests/aurelian_artifact_view_native.swift -o "$work/view-tests"
cp sources/Artifacts/Resources/Artifacts*Light.pdf "$work/"
cp -R sources/Artifacts/Resources/ArtifactPreview "$work/"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" "${view_sources[@]}" \
  tests/aurelian_artifact_clipboard_native.swift -o "$work/clipboard-tests"
"$work/clipboard-tests"
if [[ "${1:-}" == "--live-folders-only" ]]; then
  node --test tests/aurelian_artifacts_test.mjs tests/aurelian_artifact_preview_test.mjs
  exit 0
fi
status=0
"$work/view-tests" > "$work/view.log" 2>&1 || status=$?
cat "$work/view.log"
if [[ "$status" != 0 ]]; then exit "$status"; fi
if grep -Eq 'UICollectionViewFlowLayoutBreakForInvalidSizes|Unrecognized colorspace|Bad colorspace name' "$work/view.log"; then
  echo 'FAIL - native view emitted a layout or color diagnostic' >&2
  exit 1
fi
node --test tests/aurelian_artifacts_test.mjs tests/aurelian_artifact_preview_test.mjs
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  sources/Artifacts/ArtifactRenderedPreview.swift tests/aurelian_artifact_preview_native.swift -o "$work/render-tests"
"$work/render-tests"
bash tools/test_context_records_isolated.sh
