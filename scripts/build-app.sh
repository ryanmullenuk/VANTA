#!/bin/zsh
# Builds "VANTA Spatial.app" into ./build
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/VANTA Spatial.app"
swift build -c release -Xswiftc -DDIRECT_BUILD   # direct builds skip App Store purchases
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/SpatialWallpaper "$APP/Contents/MacOS/SpatialWallpaper"

# Depth model (Depth Anything V2 Small, Apple Core ML conversion, Apache-2.0)
MODEL=Models/DepthAnythingV2SmallF16
if [ ! -d "$MODEL.mlmodelc" ]; then
  [ -d "$MODEL.mlpackage" ] || { echo "Missing $MODEL.mlpackage - run scripts/fetch-model.sh"; exit 1; }
  xcrun coremlcompiler compile "$MODEL.mlpackage" Models/ >/dev/null
fi
cp -R "$MODEL.mlmodelc" "$APP/Contents/Resources/"

# Splash animation
cp Resources/Splash.mp4 "$APP/Contents/Resources/Splash.mp4"

# Icon
TMP=$(mktemp -d); swift scripts/make-icon.swift "$TMP/icon.png" Resources/AppIcon-source.png
cp "$TMP/icon.png" "$APP/Contents/Resources/AppIcon.png"
ICONSET="$TMP/AppIcon.iconset"; mkdir "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>VANTA Spatial</string>
  <key>CFBundleDisplayName</key><string>VANTA Spatial</string>
  <key>CFBundleIdentifier</key><string>app.spatialwallpaper.mac</string>
  <key>CFBundleExecutable</key><string>SpatialWallpaper</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.2.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeName</key><string>Image</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string><key>LSItemContentTypes</key><array><string>public.image</string></array></dict></array>
  <key>NSCameraUsageDescription</key><string>VANTA Spatial uses the camera to follow your head so the 3D wallpaper shifts as you move. Video never leaves your Mac.</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built: $APP"
