#!/bin/zsh
# 不改程序坞：原版剪映若无注入，则只重启一次并带上 DYLD
set -u

ROOT="/Users/uuidmbp/jianying-touchbar"
DYLIB="$ROOT/JYTouchBarInject.dylib"
APP="/Applications/VideoFusion-macOS.app"
LOG="$ROOT/watch.log"
FLAG="/tmp/jy-touchbar-relaunch.pid"
LOCK="/tmp/jy-touchbar-watch.lock"
COOLDOWN="/tmp/jy-touchbar-cooldown"

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

# 防重入
if ! mkdir "$LOCK" 2>/dev/null; then
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT

[[ -f "$DYLIB" && -d "$APP" ]] || exit 0

# 冷却：刚重启过就别再杀
if [[ -f "$COOLDOWN" ]]; then
  age=$(( $(date +%s) - $(stat -f %m "$COOLDOWN") ))
  if (( age < 20 )); then
    exit 0
  fi
fi

PID=$(pgrep -n -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS$' || true)
[[ -n "${PID:-}" ]] || exit 0

if vmmap "$PID" 2>/dev/null | grep -q JYTouchBarInject; then
  echo "$PID" > "$FLAG"
  exit 0
fi

log "uninjected pid=$PID → open --env relaunch"
defaults write com.apple.touchbar.agent PresentationModeGlobal -string appWithControlStrip 2>/dev/null || true
killall ControlStrip 2>/dev/null || true

# 记下冷却，避免下一轮把新进程杀掉
date +%s > "$COOLDOWN"

pkill -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS' 2>/dev/null || true
pkill -f 'VideoFusion-macOS Helper' 2>/dev/null || true
sleep 0.8

# 用 open --env，保证 GUI/程序坞体验一致
open --env "DYLD_INSERT_LIBRARIES=$DYLIB" -a "$APP"
sleep 3

NEWPID=$(pgrep -n -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS$' || true)
if [[ -n "${NEWPID:-}" ]] && vmmap "$NEWPID" 2>/dev/null | grep -q JYTouchBarInject; then
  echo "$NEWPID" > "$FLAG"
  log "ok injected pid=$NEWPID"
else
  log "warn relaunch pid=${NEWPID:-none} inject-check failed"
fi
exit 0
