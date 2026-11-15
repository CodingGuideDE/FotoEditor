#!/usr/bin/env bash
# Runs all package tests (warnings = errors).
# Usage: Tools/test.sh                     # all tests
#        Tools/test.sh RenderEngineTests   # one test target (or Target/Suite)
source "$(dirname "$0")/common.sh"

ONLY=()
if [[ $# -gt 0 ]]; then ONLY=("-only-testing:$1"); fi

cd "$PACKAGE_DIR"
xcodebuild -scheme FotoKit-Package -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$DERIVED_DATA" SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
    test ${ONLY[@]+"${ONLY[@]}"} 2>&1 | grep -E "error:|warning:|✘|✔ Test run|Test run with|recorded an issue|TEST (SUCCEEDED|FAILED)" | grep -v appintents
exit "${PIPESTATUS[0]}"
