#!/bin/zsh
# 一键安装：编译注入库，装到用户目录，注册登录项。不改剪映.app。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SUPPORT="$HOME/Library/Application Support/JianyingTouchBar"
PLIST_DST="$HOME/Library/LaunchAgents/com.jianying.touchbar.watch.plist"
LABEL="com.jianying.touchbar.watch"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "仅支持 macOS"
  exit 1
fi

if [[ ! -d /Applications/VideoFusion-macOS.app ]]; then
  echo "未找到 /Applications/VideoFusion-macOS.app"
  echo "请先从 https://www.capcut.cn 安装剪映专业版（官网版）。"
  exit 1
fi

echo "→ 编译"
zsh "$ROOT/build.sh"

echo "→ 安装到 $SUPPORT"
mkdir -p "$SUPPORT" "$HOME/Library/LaunchAgents"
cp -f "$ROOT/JYTouchBarInject.dylib" "$SUPPORT/JYTouchBarInject.dylib"
cp -f "$ROOT/scripts/watch.sh" "$SUPPORT/watch.sh"
chmod 755 "$SUPPORT/watch.sh" "$SUPPORT/JYTouchBarInject.dylib"

cat > "$PLIST_DST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/zsh</string>
    <string>${SUPPORT}/watch.sh</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>JY_TOUCHBAR_HOME</key>
    <string>${SUPPORT}</string>
  </dict>
  <key>StartInterval</key>
  <integer>2</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${SUPPORT}/watch-stdout.log</string>
  <key>StandardErrorPath</key>
  <string>${SUPPORT}/watch-stderr.log</string>
</dict>
</plist>
EOF

# 卸掉本机旧 label，避免两套监听打架
launchctl bootout "gui/$(id -u)/com.uuidmbp.jy.touchbar.watch" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.uuidmbp.jy.touchbar.watch.plist"

launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_DST"
launchctl enable "gui/$(id -u)/${LABEL}" 2>/dev/null || true
launchctl kickstart -k "gui/$(id -u)/${LABEL}" 2>/dev/null || true

echo
echo "✅ 安装完成。请完全退出剪映后，从程序坞打开原版「剪映专业版」。"
echo "   首次打开可能会闪一下：监听发现未注入后会带 Touch Bar 再拉起。"
echo "   卸载： $ROOT/uninstall.sh"
echo
echo "说明：本工具不修改剪映签名。若改包重签，可能导致无法联网。"
