#!/usr/bin/env sh
# Downloads the IDA SDK snapshot the plugin is built against. The SDK is not
# committed to this repository; CI runs this script before building soff_ida.
set -eu

# github.com/HexRaysSA/ida-sdk, tag v9.5.0-release (IDA_SDK_VERSION 950)
SDK_COMMIT="04c0a982c80fd08388e7a3c26ff711fc1c38344d"
# Directory the build expects: xmake option `ida_sdk` and the build script
# defaults all point at ida-sdk-95-main/src.
SDK_DIR="ida-sdk-95-main"

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
TARGET="$REPO_ROOT/$SDK_DIR"

if [ -f "$TARGET/src/include/pro.h" ] && [ -d "$TARGET/src/lib" ]; then
  echo "IDA SDK already present: $SDK_DIR"
  exit 0
fi

# Stage next to the target: TMPDIR may be too small for the ~340 MB download
# plus extraction, and the final move stays a rename on the same filesystem.
WORK_DIR="$REPO_ROOT/.ida-sdk-download"
trap 'rm -rf "$WORK_DIR"' EXIT INT TERM
rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR"

echo "Downloading IDA SDK $SDK_COMMIT ..."
curl -fsSL --retry 3 -o "$WORK_DIR/sdk.zip" \
  "https://github.com/HexRaysSA/ida-sdk/archive/$SDK_COMMIT.zip"

# Prefer unzip; fall back to a zip-aware tar (macOS, Windows) or Python where
# it is missing. Python's zipfile drops the executable bit, which the build
# does not rely on.
if command -v unzip >/dev/null 2>&1; then
  unzip -q "$WORK_DIR/sdk.zip" -d "$WORK_DIR/unpacked"
elif tar -tf "$WORK_DIR/sdk.zip" >/dev/null 2>&1; then
  mkdir -p "$WORK_DIR/unpacked"
  tar -xf "$WORK_DIR/sdk.zip" -C "$WORK_DIR/unpacked"
else
  mkdir -p "$WORK_DIR/unpacked"
  PYTHON=$(command -v python3 || command -v python)
  "$PYTHON" -I -m zipfile -e "$WORK_DIR/sdk.zip" "$WORK_DIR/unpacked"
fi

# GitHub packs the archive under ida-sdk-<ref>/.
rm -rf "$TARGET"
mv "$WORK_DIR"/unpacked/ida-sdk-* "$TARGET"
echo "IDA SDK extracted to $TARGET"
