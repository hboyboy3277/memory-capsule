#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_NAME="Memory Capsule"
EXECUTABLE_NAME="MemoryBar"
LABEL="io.github.hboyboy3277.memorycapsule"
OLD_LABEL="io.github.memorycapsule.app"
LEGACY_LABEL="com.local.memorybar"
INSTALL_DIR="$HOME/Applications"
APP_PATH="$INSTALL_DIR/$BUNDLE_NAME.app"
OLD_APP_PATH="$HOME/Applications/MemoryBar.app"
OLD_EN_APP_PATH="$HOME/Applications/Memory Capsule.app"
OLD_CN_APP_PATH="$HOME/Applications/内存状态.app"
OLD_MEMORY_CAPSULE_CN_APP_PATH="$HOME/Applications/内存胶囊.app"
OLD_DESKTOP_EN_APP_PATH="$HOME/Desktop/Memory Capsule.app"
OLD_DESKTOP_APP_PATH="$HOME/Desktop/内存胶囊.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
OLD_LAUNCH_AGENT="$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
LEGACY_LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LEGACY_LABEL.plist"
UID_VALUE="$(id -u)"

"$ROOT/scripts/build.sh" >/dev/null

mkdir -p "$INSTALL_DIR" "$HOME/Library/LaunchAgents"

launchctl bootout "gui/$UID_VALUE/$LABEL" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/$OLD_LABEL" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/$LEGACY_LABEL" >/dev/null 2>&1 || true
pkill -x "$EXECUTABLE_NAME" >/dev/null 2>&1 || true

rm -rf "$APP_PATH" "$OLD_APP_PATH" "$OLD_EN_APP_PATH" "$OLD_CN_APP_PATH" "$OLD_MEMORY_CAPSULE_CN_APP_PATH" "$OLD_DESKTOP_EN_APP_PATH" "$OLD_DESKTOP_APP_PATH"
cp -R "$ROOT/build/$BUNDLE_NAME.app" "$APP_PATH"

rm -f "$LAUNCH_AGENT" "$OLD_LAUNCH_AGENT" "$LEGACY_LAUNCH_AGENT"
plutil -create xml1 "$LAUNCH_AGENT"
plutil -insert Label -string "$LABEL" "$LAUNCH_AGENT"
plutil -insert ProgramArguments -array "$LAUNCH_AGENT"
plutil -insert ProgramArguments.0 -string "$APP_PATH/Contents/MacOS/$EXECUTABLE_NAME" "$LAUNCH_AGENT"
plutil -insert RunAtLoad -bool true "$LAUNCH_AGENT"
plutil -insert KeepAlive -bool false "$LAUNCH_AGENT"
plutil -insert ProcessType -string Interactive "$LAUNCH_AGENT"

if launchctl bootstrap "gui/$UID_VALUE" "$LAUNCH_AGENT" >/dev/null 2>&1; then
  launchctl kickstart -k "gui/$UID_VALUE/$LABEL" >/dev/null 2>&1 || true
else
  open "$APP_PATH"
fi

echo "Installed $APP_PATH"
