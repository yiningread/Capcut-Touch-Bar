#!/bin/zsh
# 安装后台监听：继续用程序坞里的原版剪映图标，自动补注入
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
"$ROOT/build.sh"

PLIST_SRC="$ROOT/com.uuidmbp.jy.touchbar.watch.plist"
PLIST_DST="$HOME/Library/LaunchAgents/com.uuidmbp.jy.touchbar.watch.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cp -f "$PLIST_SRC" "$PLIST_DST"

launchctl bootout "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_DST"
launchctl enable "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true
launchctl kickstart -k "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true

echo "✅ 已安装后台注入。请只用程序坞里原来的「剪映」图标打开。"
echo "   卸载: $ROOT/uninstall-watch.sh"
