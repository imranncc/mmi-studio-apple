#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
swift build --product MMIStudio -c release
app="$HOME/Library/Caches/MMIStudioBuild/MMI Studio.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/MMIStudio "$app/Contents/MacOS/MMIStudio"
python3 - "$app" <<'PY'
import plistlib,sys
from pathlib import Path
d=plistlib.loads(Path('Resources/macOS-Info.plist').read_bytes())
d.update(CFBundleIdentifier='com.example.mmistudio.mac',CFBundleExecutable='MMIStudio',CFBundleShortVersionString='1.0.0',CFBundleVersion='1')
Path(sys.argv[1]+'/Contents/Info.plist').write_bytes(plistlib.dumps(d))
PY
iconset="$PWD/build/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  cp "Resources/Assets.xcassets/AppIcon.appiconset/icon-$size.png" "$iconset/icon_${size}x${size}.png"
  double=$((size * 2))
  cp "Resources/Assets.xcassets/AppIcon.appiconset/icon-$double.png" "$iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
# Finder/iCloud can attach packaging metadata to a Desktop build. Remove only
# signature-incompatible resource metadata, never quarantine/security attributes.
xattr -dr com.apple.FinderInfo "$app" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$app" 2>/dev/null || true
# A stable development identity avoids Keychain prompts on every code rebuild.
# This is not an App Store or notarized distribution build.
codesign --force --sign "${MMI_SIGN_IDENTITY:-Apple Development: Imran Chowdhury (W5K2Y7QNT3)}" "$app"
codesign --verify --deep --strict "$app"
print "Built: $app"
