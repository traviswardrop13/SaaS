#!/bin/bash
# This binary compiles URLSession out. All server responses are local fixtures.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp SonaNativePreview/Content/Studio* "$tmp/"
swiftc -D DEBUG -D STUDIO_LIFECYCLE_FIXTURES -swift-version 5 -module-cache-path "$tmp/modules" \
    SonaNativePreview/Sources/{StudioModels,StudioLibrary,StudioOriginalEditorModel}.swift \
    tests/StudioOriginalParentChecks.swift -o "$tmp/check"
"$tmp/check"
