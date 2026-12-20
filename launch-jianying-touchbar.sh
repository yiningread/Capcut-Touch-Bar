#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DYLIB="$ROOT/JYTouchBarInject.dylib"
APP="/Applications/VideoFusion-macOS.app"

if [[ ! -f "$DYLIB" ]]; then
  echo "缺少 $DYLIB，先运行: $ROOT/build.sh"
  exit 1
fi
if [[ ! -d "$APP" ]]; then
  echo "找不到剪映: $APP"
  exit 1
fi

# 避免重复实例抢前台；按需先退出已有剪映
if pgrep -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS$' >/dev/null; then
  echo "检测到剪映已在运行。请先完全退出剪映，再执行本脚本（否则无法重新注入）。"
  echo "或手动：killall VideoFusion-macOS"
  exit 2
fi

echo "注入: $DYLIB"
# 首页要系统 Control Strip；剪映沙盒内改不了，这里先设好
defaults write com.apple.touchbar.agent PresentationModeGlobal -string appWithControlStrip
killall ControlStrip 2>/dev/null || true

echo "启动剪映专业版（直接带 DYLD_INSERT_LIBRARIES）…"
pkill -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS' 2>/dev/null || true
sleep 0.5
export DYLD_INSERT_LIBRARIES="$DYLIB"
"/Applications/VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS" >/tmp/jy-tb-stdout.log 2>/tmp/jy-tb-stderr.log &
echo "已请求启动。看 Touch Bar 是否出现：播放/暂停、分割、撤销、◀帧、帧▶、上一段、下一段、删除"
echo "若没有：进入编辑器窗口再试；日志可用："
echo "  log show --last 5m --predicate 'eventMessage CONTAINS \"JYTouchBar\"' --style compact"
