#!/usr/bin/env bash
# Formats all Swift sources with swift-format (config: .swift-format).
# Usage: Tools/format.sh          # format in place
#        Tools/format.sh --lint   # check only
source "$(dirname "$0")/common.sh"

if [[ "${1:-}" == "--lint" ]]; then
    swift format lint --strict --recursive --configuration "$ROOT/.swift-format" "$ROOT/Packages" "$ROOT/App"
else
    swift format --in-place --recursive --configuration "$ROOT/.swift-format" "$ROOT/Packages" "$ROOT/App"
fi
