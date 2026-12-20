#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
"$ROOT/build.sh"

WRAP="$HOME/Applications/剪映专业版.app"
MACOS="$WRAP/Contents/MacOS"
RES="$WRAP/Contents/Resources"
SRC="/Applications/VideoFusion-macOS.app"
mkdir -p "$MACOS" "$RES"
cp -f "$SRC/Contents/Resources/AppIcon.icns" "$RES/AppIcon.icns"
cp -f "$ROOT/JYTouchBarInject.dylib" "$MACOS/JYTouchBarInject.dylib"
clang -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -o "$MACOS/launcher" "$ROOT/jy_wrapper_main.c"
cat > "$WRAP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>launcher</string>
  <key>CFBundleIdentifier</key><string>com.uuidmbp.jy.touchbar.dockwrapper</string>
  <key>CFBundleName</key><string>剪映专业版</string>
  <key>CFBundleDisplayName</key><string>剪映专业版</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
chmod 755 "$MACOS/launcher"
codesign --force -s - "$MACOS/JYTouchBarInject.dylib" 2>/dev/null || true
codesign --force -s - "$MACOS/launcher" 2>/dev/null || true
codesign --force -s - "$WRAP" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$WRAP" 2>/dev/null || true
echo "✅ $WRAP"
open -R "$WRAP"
