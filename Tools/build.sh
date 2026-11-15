#!/usr/bin/env bash
# Builds the FotoKit package (warnings = errors) and the FotoEditor app.
# Usage: Tools/build.sh
source "$(dirname "$0")/common.sh"

echo "▸ Building FotoKit package"
(cd "$PACKAGE_DIR" && xcodebuild -scheme FotoKit-Package -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$DERIVED_DATA" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build -quiet)

echo "▸ Building FotoEditor app"
xcodebuild -project "$PROJECT" -scheme FotoEditor -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$DERIVED_DATA" build -quiet

echo "✔ Build succeeded: $APP_PATH"
