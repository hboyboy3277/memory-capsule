#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_NAME="Memory Capsule"
EXECUTABLE_NAME="MemoryBar"
BUNDLE="$ROOT/build/$BUNDLE_NAME.app"
EXECUTABLE="$BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

rm -rf "$BUNDLE" "$ROOT/build/内存胶囊.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

xcrun swift "$ROOT/scripts/make_icon.swift" "$ROOT"

cp "$ROOT/Resources/Info.plist" "$BUNDLE/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"

xcrun swiftc \
  -Osize \
  -whole-module-optimization \
  -target "$(uname -m)-apple-macosx13.0" \
  "$ROOT/Sources/MemoryBar/main.swift" \
  -framework AppKit \
  -o "$EXECUTABLE"

chmod +x "$EXECUTABLE"

if command -v codesign >/dev/null 2>&1; then
  codesign --force --sign - "$BUNDLE" >/dev/null 2>&1 || true
fi

echo "$BUNDLE"
