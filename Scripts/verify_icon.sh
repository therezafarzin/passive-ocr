#!/usr/bin/env bash
# Verifies the AppIcon asset catalog and, on macOS with a built .app path, that the icon was actually compiled into the bundle.
# Runs as the last Run Script build phase of the app target (see project.pbxproj) and fails the build on problems.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SET="$ROOT/PassiveOCR/Assets.xcassets/AppIcon.appiconset"
fail() { echo "error: AppIcon: $*" >&2; exit 1; }

[ -f "$SET/Contents.json" ] || fail "Contents.json missing in $SET"

# 1. Every mac slot is listed, present, and has the right pixel size.
python3 - "$SET" <<'PY' || exit 1
import json, os, subprocess, sys
d = sys.argv[1]
images = json.load(open(os.path.join(d, "Contents.json")))["images"]
need = {(p, s) for p in (16, 32, 128, 256, 512) for s in (1, 2)}
have = set()

def pixels(path):
    if sys.platform == "darwin":
        out = subprocess.check_output(["sips", "-g", "pixelWidth", "-g", "pixelHeight", path]).decode().split()
        return int(out[out.index("pixelWidth:") + 1]), int(out[out.index("pixelHeight:") + 1])
    from PIL import Image
    return Image.open(path).size

for i in images:
    pt, sc = int(i["size"].split("x")[0]), int(i["scale"][0])
    f = os.path.join(d, i.get("filename", ""))
    if not os.path.isfile(f): sys.exit(f"error: AppIcon: missing file {i.get('filename')}")
    if pixels(f) != (pt * sc, pt * sc): sys.exit(f"error: AppIcon: {i['filename']} is {pixels(f)}, expected {pt*sc}px")
    have.add((pt, sc))
if have != need: sys.exit(f"error: AppIcon: missing slots {sorted(need - have)}")
print("AppIcon: asset catalog OK (10/10 slots, correct pixel sizes)")
PY

# 2. The built bundle references and contains the icon (macOS only).
if [ "$(uname)" = "Darwin" ] && [ $# -ge 1 ] && [ -d "$1" ]; then
  APP="$1"; PLIST="$APP/Contents/Info.plist"
  NAME=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIconName" "$PLIST" 2>/dev/null || true)
  [ "$NAME" = "AppIcon" ] || fail "CFBundleIconName is '${NAME}' (set ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon)"
  [ -f "$APP/Contents/Resources/Assets.car" ] || fail "Assets.car missing: asset catalog not compiled into the app"
  xcrun assetutil --info "$APP/Contents/Resources/Assets.car" | grep -q '"Name" : "AppIcon"' || fail "AppIcon not found inside Assets.car"
  echo "AppIcon: built app OK (CFBundleIconName=AppIcon, icon compiled into Assets.car)"
else
  echo "AppIcon: bundle checks skipped (not a macOS build)"
fi
