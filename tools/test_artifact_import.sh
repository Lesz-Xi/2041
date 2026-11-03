#!/bin/bash
# End-to-end non-GUI import acceptance. Does not launch 2041 or touch the real Artifacts store.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/2041-import-tests.XXXXXX")
# Same teardown as test_artifacts.sh, restricted to this newly-created scratch root.
# Never follow current/source symlinks and never change permissions in real Artifacts storage.
cleanup() { find -P "$work" -type d -exec chmod u+rwx {} +; rm -rf "$work"; }
trap cleanup EXIT
export ARTIFACT_TEST_TEMP_ROOT="$work"
store_sources=(sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift sources/Artifacts/ArtifactTeXCompiler.swift)
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tools/ArtifactImportCommand.swift -o "$work/artifacts-import"
xcrun swiftc -swift-version 5 -warnings-as-errors -parse-as-library \
  "${store_sources[@]}" tests/aurelian_artifact_import_native.swift -o "$work/import-tests"
"$work/import-tests" "$work/artifacts-import" "$PWD"
