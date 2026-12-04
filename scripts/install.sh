#!/bin/zsh
# Builds VANTA Spatial, installs it in /Applications and keeps it in the Dock.
#   ./scripts/install.sh            build, install, add to Dock, open
#   ./scripts/install.sh --no-dock  same, without touching the Dock
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="VANTA Spatial"
DEST="/Applications"
[ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
APP="$DEST/$NAME.app"

./scripts/build-app.sh

# Quit the running copy (whatever it was called) so the new one can replace it.
pkill -x SpatialWallpaper 2>/dev/null && sleep 1 || true

rm -rf "$APP"
ditto "build/$NAME.app" "$APP"
rm -rf "build/Spatial Wallpaper.app"   # leftover from before the rename
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true
echo "Installed: $APP"

if [[ "${1:-}" != "--no-dock" ]]; then
  if defaults read com.apple.dock persistent-apps 2>/dev/null | grep -q "${NAME// /%20}.app"; then
    echo "Already in the Dock."
  else
    defaults write com.apple.dock persistent-apps -array-add \
      "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>file://${APP// /%20}/</string><key>_CFURLStringType</key><integer>15</integer></dict></dict></dict>"
    killall Dock
    echo "Added to the Dock."
  fi
fi

open "$APP"
