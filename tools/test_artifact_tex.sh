#!/bin/bash
# Offline synthetic inputs; no installs, package fetches, user's documents or app launch.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=$(command -v tectonic || true)
if [[ -z "$engine" ]]; then echo 'BLOCKED - local Tectonic is required for real compiler acceptance'; exit 77; fi
work=$(mktemp -d "${TMPDIR:-/tmp}/2041-tex-acceptance.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun clang -Wall -Wextra -Werror -mmacosx-version-min=12.4 sources/Artifacts/ArtifactTeXWorker.c -o "$work/ArtifactTeXWorker"
xcrun clang -Wall -Wextra -Werror -mmacosx-version-min=12.4 tests/aurelian_artifact_tex_probe.c -o "$work/containment-probe"
xcrun swiftc -swift-version 5 -warnings-as-errors -target "$(uname -m)-apple-macos12.4" -parse-as-library \
  sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift \
  sources/Artifacts/ArtifactTeXCompiler.swift tests/aurelian_artifact_tex_native.swift -o "$work/tex-tests"
"$work/tex-tests" "$work/ArtifactTeXWorker" "$PWD/sources/Artifacts/Resources/ArtifactTeX.sb" "$engine" "$work/containment-probe"
xcrun swiftc -swift-version 5 -warnings-as-errors -target "$(uname -m)-apple-macos12.4" -parse-as-library \
  sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift \
  sources/Artifacts/ArtifactTeXCompiler.swift tests/aurelian_artifact_generated_pdf_native.swift -o "$work/generated-pdf-tests"
"$work/generated-pdf-tests"
cp sources/Artifacts/Resources/ArtifactTeX.sb "$work/"
cp sources/Artifacts/Resources/Artifacts*Light.pdf "$work/"
xcrun swiftc -swift-version 5 -warnings-as-errors -target "$(uname -m)-apple-macos12.4" -parse-as-library \
  sources/Artifacts/ArtifactStore.swift sources/Artifacts/ArtifactTextDocument.swift sources/Artifacts/ArtifactMaterializer.swift sources/Artifacts/ArtifactLiveFolders.swift \
  sources/Artifacts/ArtifactTeXCompiler.swift sources/Artifacts/ArtifactProjectFolderAccess.swift sources/Artifacts/ArtifactProjectFolderBindings.swift sources/Artifacts/ArtifactShelfLocation.swift sources/Artifacts/ArtifactTextDraftSheet.swift sources/Artifacts/ArtifactProjectFileTable.swift sources/Artifacts/ArtifactRenderedPreview.swift sources/Artifacts/iTermArtifactsView.swift \
  tests/aurelian_artifact_tex_view_native.swift -o "$work/tex-view-tests"
"$work/tex-view-tests"
