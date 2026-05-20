#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Memory Capsule"
APP_PATH="$ROOT/build/$APP_NAME.app"
DIST_DIR="$ROOT/dist"
DMG_ROOT="$DIST_DIR/dmg-root"
VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$ROOT/Resources/Info.plist")"
ZIP_PATH="$DIST_DIR/Memory-Capsule-$VERSION.zip"
DMG_PATH="$DIST_DIR/Memory-Capsule-$VERSION.dmg"
CHECKSUM_PATH="$DIST_DIR/SHASUMS256.txt"

"$ROOT/scripts/build.sh" >/dev/null

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR" "$DMG_ROOT"

ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

cp -R "$APP_PATH" "$DMG_ROOT/$APP_NAME.app"
ln -s /Applications "$DMG_ROOT/Applications"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

rm -rf "$DMG_ROOT"

(
  cd "$DIST_DIR"
  shasum -a 256 "$(basename "$ZIP_PATH")" "$(basename "$DMG_PATH")" > "$CHECKSUM_PATH"
)

printf '%s\n' "$DMG_PATH" "$ZIP_PATH" "$CHECKSUM_PATH"
