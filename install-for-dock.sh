#!/bin/zsh
# 官网版剪映：把 launcher + dylib 打进 app（程序坞直开即注入）
# /Applications 有 macl 保护，采用「拷到 /tmp 修改 → 整包替换」
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="${JY_APP:-/Applications/VideoFusion-macOS.app}"
WORK="/tmp/VideoFusion-macOS-jy.app"

if [[ ! -d "$APP" ]]; then
  echo "找不到剪映: $APP"
  exit 1
fi

"$ROOT/build.sh"

echo "复制到 /tmp 修改…"
rm -rf "$WORK"
if touch "$APP/Contents/MacOS/.jy-w" 2>/dev/null; then
  rm -f "$APP/Contents/MacOS/.jy-w"
  WORK="$APP"   # 可直接写
  DIRECT=1
else
  DIRECT=0
  ditto "$APP" "$WORK" 2>/dev/null || sudo ditto "$APP" "$WORK"
  sudo chown -R "$(whoami):staff" "$WORK" 2>/dev/null || chown -R "$(whoami):staff" "$WORK"
  xattr -cr "$WORK" 2>/dev/null || true
fi

MACOS="$WORK/Contents/MacOS"
if [[ ! -f "$MACOS/VideoFusion-macOS.bin" ]]; then
  cp -p "$MACOS/VideoFusion-macOS" "$MACOS/VideoFusion-macOS.bin"
  cp -p "$MACOS/VideoFusion-macOS" "$MACOS/VideoFusion-macOS.jy-original"
fi
cp -f "$ROOT/JYTouchBarInject.dylib" "$MACOS/JYTouchBarInject.dylib"
cp -f "$ROOT/jy_dock_launcher" "$MACOS/VideoFusion-macOS"
chmod 755 "$MACOS/VideoFusion-macOS" "$MACOS/JYTouchBarInject.dylib" "$MACOS/VideoFusion-macOS.bin"

ENT="$ROOT/.jy-entitlements.plist"
codesign -d --entitlements "$ENT" "$MACOS/VideoFusion-macOS.bin" 2>/dev/null || true
python3 - <<PY
p="$ENT"
import os
if not os.path.exists(p): raise SystemExit
d=open(p,"rb").read(); i=d.find(b"<?xml");
if i<0: i=d.find(b"<plist")
if i>=0: open(p,"wb").write(d[i:])
PY

SIGN=(--force --sign - --timestamp=none)
if [[ -f "$ENT" ]] && plutil -lint "$ENT" >/dev/null 2>&1; then
  SIGN+=(--entitlements "$ENT" --options runtime)
fi
codesign "${SIGN[@]}" "$MACOS/JYTouchBarInject.dylib"
codesign "${SIGN[@]}" "$MACOS/VideoFusion-macOS"
codesign "${SIGN[@]}" "$MACOS/VideoFusion-macOS.bin"
codesign "${SIGN[@]}" --deep "$WORK"

if [[ "$DIRECT" -eq 0 ]]; then
  echo "替换 /Applications（需要密码）…"
  pkill -f 'VideoFusion-macOS' 2>/dev/null || true
  sleep 1
  sudo bash -c "rm -rf '$APP' && ditto '$WORK' '$APP' && chown -R $(whoami):staff '$APP'"
fi

echo "✅ 已注入。完全退出后从程序坞打开剪映即可。"
echo "   卸载: $ROOT/uninstall-for-dock.sh"
