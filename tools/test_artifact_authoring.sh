#!/bin/bash
# Synthetic project/store acceptance. No live app, real collaboration seats, external requests or installs.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/2041-authoring.XXXXXX")
cleanup() { find -P "$work" -type d -exec chmod u+rwx {} +; rm -rf "$work"; }
trap cleanup EXIT
export ARTIFACT_TEST_TEMP_ROOT="$work"
store_sources=(sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift sources/Artifacts/ArtifactTeXCompiler.swift)
project_sources=(sources/Artifacts/ArtifactProjectFolderAccess.swift sources/Artifacts/ArtifactProjectFolderBindings.swift)
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" "${project_sources[@]}" tests/aurelian_artifact_project_folder_native.swift -o "$work/project-tests"
"$work/project-tests"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tests/aurelian_artifact_text_native.swift -o "$work/text-tests"
"$work/text-tests"
view_sources=(sources/Artifacts/ArtifactShelfLocation.swift sources/Artifacts/ArtifactTextDraftSheet.swift sources/Artifacts/ArtifactProjectFileTable.swift sources/Artifacts/ArtifactRenderedPreview.swift sources/Artifacts/iTermArtifactsView.swift)
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" "${project_sources[@]}" "${view_sources[@]}" tests/aurelian_artifact_authoring_view_native.swift -o "$work/view-tests"
cp sources/Artifacts/Resources/Artifacts*Light.pdf "$work/"
cp -R sources/Artifacts/Resources/ArtifactPreview "$work/"
if [[ -n "${ARTIFACT_AUTHORING_CAPTURE_DIR:-}" ]]; then
  "$work/view-tests" "$ARTIFACT_AUTHORING_CAPTURE_DIR"
else
  "$work/view-tests"
fi
