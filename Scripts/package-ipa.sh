#!/usr/bin/env bash
set -euo pipefail

# Package an unsigned iOS .app bundle into an installable .ipa (Payload/<App>.app)
# and validate its Info.plist metadata and binary architectures.
#
# Usage:
#   Scripts/package-ipa.sh <path-to-.app> <output-.ipa>

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <path-to-.app> <output-.ipa>" >&2
  exit 1
fi

APP_PATH="$1"
OUTPUT_IPA="$2"

if [ ! -d "$APP_PATH" ]; then
  echo "Error: .app bundle not found at: $APP_PATH" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_PATH")"
INFO_PLIST="$APP_PATH/Info.plist"

if [ ! -f "$INFO_PLIST" ]; then
  echo "Error: Info.plist not found inside $APP_PATH" >&2
  exit 1
fi

read_plist() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$INFO_PLIST" 2>/dev/null || true
}

BUNDLE_ID="$(read_plist CFBundleIdentifier)"
SHORT_VERSION="$(read_plist CFBundleShortVersionString)"
BUILD_VERSION="$(read_plist CFBundleVersion)"
EXECUTABLE_NAME="$(read_plist CFBundleExecutable)"
MIN_OS="$(read_plist MinimumOSVersion)"

if [ -z "$BUNDLE_ID" ] || [ -z "$EXECUTABLE_NAME" ]; then
  echo "Error: Invalid Info.plist (missing CFBundleIdentifier or CFBundleExecutable)" >&2
  exit 1
fi

BINARY_PATH="$APP_PATH/$EXECUTABLE_NAME"
if [ ! -f "$BINARY_PATH" ]; then
  echo "Error: Executable not found at: $BINARY_PATH" >&2
  exit 1
fi

ARCHS="$(lipo -archs "$BINARY_PATH" 2>/dev/null || file "$BINARY_PATH")"
if [[ "$ARCHS" != *"arm64"* ]]; then
  echo "Error: Expected arm64 architecture in $BINARY_PATH, got: $ARCHS" >&2
  exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/zcode-ipa.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$WORK_DIR/Payload"
cp -R "$APP_PATH" "$WORK_DIR/Payload/$APP_NAME"

# Ensure clean unsigned payload without macOS metadata or partial signatures
find "$WORK_DIR/Payload" \( -name ".DS_Store" -o -name "._*" \) -delete
rm -rf "$WORK_DIR/Payload/$APP_NAME/_CodeSignature"

OUTPUT_DIR="$(dirname "$OUTPUT_IPA")"
mkdir -p "$OUTPUT_DIR"
ABS_OUTPUT="$(cd "$OUTPUT_DIR" && pwd)/$(basename "$OUTPUT_IPA")"
rm -f "$ABS_OUTPUT"

(
  cd "$WORK_DIR"
  zip -qry "$ABS_OUTPUT" Payload
)

SIZE_HUMAN="$(du -h "$ABS_OUTPUT" | awk '{print $1}')"
SHA256="$(shasum -a 256 "$ABS_OUTPUT" | awk '{print $1}')"

echo "Packaged IPA successfully:"
echo "  File:       $ABS_OUTPUT ($SIZE_HUMAN)"
echo "  Bundle ID:  $BUNDLE_ID"
echo "  Version:    ${SHORT_VERSION:-unknown} (${BUILD_VERSION:-unknown})"
echo "  Min iOS:    ${MIN_OS:-unknown}"
echo "  Archs:      $ARCHS"
echo "  SHA-256:    $SHA256"
