#!/usr/bin/env bash
# Builds the Release app and packs it into a disk image for the website's download button.
# Usage: Tools/package.sh            → build/FotoEditor.dmg
# Upload the result to a GitHub release (see website/README.md); the website links to
# releases/latest/download/FotoEditor.dmg, so the file name must stay "FotoEditor.dmg".
source "$(dirname "$0")/common.sh"

RELEASE_APP="$DERIVED_DATA/Build/Products/Release/FotoEditor.app"
OUTPUT_DIR="$ROOT/build"
DMG="$OUTPUT_DIR/FotoEditor.dmg"

xcodebuild -project "$PROJECT" -scheme FotoEditor -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$DERIVED_DATA" \
    SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build -quiet

# The app is ad-hoc signed (no Developer ID yet): check that the signature is intact.
codesign --verify --deep --strict "$RELEASE_APP"

# Disk image with the app and a link to /Applications, so users can drag it over.
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$RELEASE_APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

mkdir -p "$OUTPUT_DIR"
rm -f "$DMG"
hdiutil create -volname "FotoEditor" -srcfolder "$STAGING" -fs APFS -format UDZO "$DMG" -quiet

VERSION="$(defaults read "$RELEASE_APP/Contents/Info.plist" CFBundleShortVersionString)"
echo "Built $DMG (version $VERSION, $(du -h "$DMG" | cut -f1))"
