#!/bin/zsh
set -euo pipefail

APP="${JY_APP:-/Applications/VideoFusion-macOS.app}"
MACOS="$APP/Contents/MacOS"
BIN="$MACOS/VideoFusion-macOS"
REAL="$MACOS/VideoFusion-macOS.bin"
ORIG="$MACOS/VideoFusion-macOS.jy-original"
DYLIB_DST="$MACOS/JYTouchBarInject.dylib"
MARKER="$MACOS/.jy-touchbar-installed"
ROOT="$(cd "$(dirname "$0")" && pwd)"
ENTITLEMENTS="$ROOT/.jy-entitlements.plist"

if [[ ! -d "$APP" ]]; then
  echo "找不到剪映: $APP"
  exit 1
fi

ADMIN_SCRIPT=$(mktemp /tmp/jy-dock-uninstall.XXXXXX.sh)
trap 'rm -f "$ADMIN_SCRIPT"' EXIT

cat > "$ADMIN_SCRIPT" <<EOF
#!/bin/zsh
set -euo pipefail
RESTORE=""
if [[ -f "$ORIG" ]]; then RESTORE="$ORIG"
elif [[ -f "$REAL" ]]; then RESTORE="$REAL"
else echo "无原主程序备份"; exit 1
fi
cp -f "\$RESTORE" "$BIN"
chmod 755 "$BIN"
rm -f "$DYLIB_DST" "$REAL" "$MARKER"
SIGN=(--force --sign - --timestamp=none --deep)
if [[ -f "$ENTITLEMENTS" ]] && plutil -lint "$ENTITLEMENTS" >/dev/null 2>&1; then
  SIGN+=(--entitlements "$ENTITLEMENTS" --options runtime)
fi
codesign "\${SIGN[@]}" "$APP" 2>/dev/null || codesign --force --sign - --deep "$APP"
echo OK
EOF
chmod 700 "$ADMIN_SCRIPT"

echo "需要管理员权限还原剪映，请在弹窗输入密码…"
osascript -e "do shell script \"/bin/zsh $(printf %q "$ADMIN_SCRIPT")\" with administrator privileges"
echo "✅ 已卸载 Touch Bar 注入。"
