#!/bin/bash
# The standalone fixture executable never compiles a URLSession path.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp SonaNativePreview/Content/Studio* "$tmp/"
swiftc -D DEBUG -D STUDIO_LIFECYCLE_FIXTURES -D SONA_STUDIO_JOBS -swift-version 5 \
    -module-cache-path "$tmp/modules" \
    SonaNativePreview/Sources/{StudioModels,StudioLibrary,StudioOriginalEditorModel}.swift \
    tests/StudioJobsChecks.swift -o "$tmp/check"
"$tmp/check"
