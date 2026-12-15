#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cp SonaNativePreview/Content/Studio* "$d/"
swiftc -DDEBUG -swift-version 5 -module-cache-path "$d/cache" SonaNativePreview/Sources/StudioModels.swift tests/StudioOriginalChecks.swift -o "$d/original"
"$d/original"
