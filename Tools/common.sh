#!/usr/bin/env bash
# Shared paths for the Tools scripts.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_DIR="$ROOT/Packages/FotoKit"
PROJECT="$ROOT/App/FotoEditor.xcodeproj"
# Outside the repo: the Desktop is iCloud-synced, and iCloud adds extended attributes that break codesign.
DERIVED_DATA="$HOME/Library/Developer/Xcode/DerivedData/FotoEditor-Tools"
APP_PATH="$DERIVED_DATA/Build/Products/Debug/FotoEditor.app"
