#!/usr/bin/env bash
set -euo pipefail

EXECUTABLE_NAME="MemoryBar"
LABEL="io.github.hboyboy3277.memorycapsule"
OLD_LABEL="io.github.memorycapsule.app"
LEGACY_LABEL="com.local.memorybar"
APP_PATH="$HOME/Applications/Memory Capsule.app"
OLD_APP_PATH="$HOME/Applications/MemoryBar.app"
OLD_CN_APP_PATH="$HOME/Applications/内存状态.app"
OLD_MEMORY_CAPSULE_CN_APP_PATH="$HOME/Applications/内存胶囊.app"
OLD_DESKTOP_EN_APP_PATH="$HOME/Desktop/Memory Capsule.app"
OLD_DESKTOP_APP_PATH="$HOME/Desktop/内存胶囊.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
OLD_LAUNCH_AGENT="$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
LEGACY_LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LEGACY_LABEL.plist"
UID_VALUE="$(id -u)"

launchctl bootout "gui/$UID_VALUE/$LABEL" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/$OLD_LABEL" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/$LEGACY_LABEL" >/dev/null 2>&1 || true
pkill -x "$EXECUTABLE_NAME" >/dev/null 2>&1 || true
rm -rf "$APP_PATH" "$OLD_APP_PATH" "$OLD_CN_APP_PATH" "$OLD_MEMORY_CAPSULE_CN_APP_PATH" "$OLD_DESKTOP_EN_APP_PATH" "$OLD_DESKTOP_APP_PATH" "$LAUNCH_AGENT" "$OLD_LAUNCH_AGENT" "$LEGACY_LAUNCH_AGENT"

echo "Uninstalled Memory Capsule"
