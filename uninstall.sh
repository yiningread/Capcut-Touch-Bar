#!/bin/zsh
set -euo pipefail

SUPPORT="$HOME/Library/Application Support/JianyingTouchBar"
LABEL="com.jianying.touchbar.watch"

launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/${LABEL}.plist"
rm -f "$HOME/Library/LaunchAgents/com.uuidmbp.jy.touchbar.watch.plist"
rm -rf "$SUPPORT"
rm -f /tmp/jy-touchbar-relaunch.pid /tmp/jy-touchbar-cooldown
rmdir /tmp/jy-touchbar-watch.lock 2>/dev/null || true

echo "✅ 已卸载 Touch Bar 注入。剪映.app 未被改动。"
