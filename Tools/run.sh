#!/usr/bin/env bash
# Builds and launches the app, optionally opening a photo.
# Usage: Tools/run.sh [path/to/photo]
source "$(dirname "$0")/common.sh"

xcodebuild -project "$PROJECT" -scheme FotoEditor -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$DERIVED_DATA" build -quiet

pkill -x FotoEditor 2>/dev/null || true
# Xcode keeps the bundle's modification date, so Launch Services would keep showing a
# cached (stale) icon. Touching the bundle and re-registering it refreshes the icon.
touch "$APP_PATH"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_PATH"
if [[ $# -gt 0 ]]; then
    open -a "$APP_PATH" "$1"
else
    open "$APP_PATH"
fi
