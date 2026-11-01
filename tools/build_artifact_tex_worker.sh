#!/bin/sh
# Local native helper only; no engine installation, package resolution or network.
set -eu
output="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/ArtifactTeXWorker"
mkdir -p "$(dirname "$output")"
set --
for arch in $ARCHS; do set -- "$@" -arch "$arch"; done
/usr/bin/xcrun clang "$@" -Wall -Wextra -Werror -Os -mmacosx-version-min="${MACOSX_DEPLOYMENT_TARGET:-12.4}" \
  "$SRCROOT/sources/Artifacts/ArtifactTeXWorker.c" -o "$output"
if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
  /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$output"
fi
