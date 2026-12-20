#!/bin/zsh
# 把「带注入的剪映专业版」替身钉到程序坞，并尽量去掉原版 VideoFusion 图标
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
"$ROOT/make-dock-wrapper.sh"

WRAP="$HOME/Applications/剪映专业版.app"
WRAP_URL="$(python3 - <<'PY'
import pathlib
print(pathlib.Path.home().joinpath("Applications/剪映专业版.app").resolve().as_uri() + "/")
PY
)"

python3 - <<PY
import plistlib, pathlib, subprocess
home = pathlib.Path.home()
wrap_url = """$WRAP_URL"""
raw = subprocess.check_output(["defaults", "export", "com.apple.dock", "-"])
# defaults export may be xml
try:
    data = plistlib.loads(raw)
except Exception:
    p = pathlib.Path("/tmp/dock-in.plist")
    p.write_bytes(raw)
    subprocess.check_call(["plutil", "-convert", "binary1", str(p)])
    data = plistlib.loads(p.read_bytes())

apps = data.get("persistent-apps", [])
new = []
for t in apps:
    td = t.get("tile-data") or {}
    fd = td.get("file-data") or {}
    u = fd.get("_CFURLString") or ""
    bid = td.get("bundle-identifier") or ""
    lab = td.get("file-label") or ""
    if "VideoFusion-macOS" in u or bid == "com.lemon.lvpro":
        continue
    if "jy.touchbar.dockwrapper" in bid or "剪映专业版.app" in u:
        continue
    new.append(t)

new.append({
    "tile-type": "file-tile",
    "tile-data": {
        "file-data": {"_CFURLString": wrap_url, "_CFURLStringType": 15},
        "file-label": "剪映专业版",
        "bundle-identifier": "com.uuidmbp.jy.touchbar.dockwrapper",
    },
})
data["persistent-apps"] = new
out = pathlib.Path("/tmp/dock-jy2.plist")
out.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_BINARY))
subprocess.check_call(["defaults", "import", "com.apple.dock", str(out)])
print("dock tiles:", len(new))
PY

killall Dock
echo "✅ 程序坞已换成带 Touch Bar 注入的「剪映专业版」。请用这个图标打开，不要点 App Store 原版。"
