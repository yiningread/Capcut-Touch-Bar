#!/bin/zsh
set -euo pipefail
launchctl bootout "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.uuidmbp.jy.touchbar.watch.plist"
rm -f /tmp/jy-touchbar-relaunch.pid
echo "✅ 已停止后台注入监听"
