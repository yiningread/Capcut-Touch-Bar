#!/bin/zsh
# 若原版剪映在跑但未注入，则带 DYLD 重启一次。不修改剪映.app，保留官方签名。
set -u

SUPPORT="${JY_TOUCHBAR_HOME:-$HOME/Library/Application Support/JianyingTouchBar}"
DYLIB="$SUPPORT/JYTouchBarInject.dylib"
APP="/Applications/VideoFusion-macOS.app"
LOG="$SUPPORT/watch.log"
LOCK="/tmp/jy-touchbar-watch.lock"
COOLDOWN="/tmp/jy-touchbar-cooldown"

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

if ! mkdir "$LOCK" 2>/dev/null; then
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT

[[ -f "$DYLIB" && -d "$APP" ]] || exit 0

if [[ -f "$COOLDOWN" ]]; then
  age=$(( $(date +%s) - $(stat -f %m "$COOLDOWN") ))
  if (( age < 20 )); then
    exit 0
  fi
fi

PID=$(pgrep -n -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS$' || true)
[[ -n "${PID:-}" ]] || exit 0

if vmmap "$PID" 2>/dev/null | grep -q JYTouchBarInject; then
  exit 0
fi

log "uninjected pid=$PID → relaunch with DYLD"
date +%s > "$COOLDOWN"

pkill -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS' 2>/dev/null || true
pkill -f 'VideoFusion-macOS Helper' 2>/dev/null || true
sleep 0.8

open --env "DYLD_INSERT_LIBRARIES=$DYLIB" -a "$APP"
sleep 3

NEWPID=$(pgrep -n -f 'VideoFusion-macOS.app/Contents/MacOS/VideoFusion-macOS$' || true)
if [[ -n "${NEWPID:-}" ]] && vmmap "$NEWPID" 2>/dev/null | grep -q JYTouchBarInject; then
  log "ok injected pid=$NEWPID"
else
  log "warn relaunch pid=${NEWPID:-none} inject-check failed"
fi
exit 0
