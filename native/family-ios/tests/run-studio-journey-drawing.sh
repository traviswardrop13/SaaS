#!/bin/bash
# Offline only. Optional first argument receives representative SwiftUI renders.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/journey-art.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
args=(-swift-version 5 -parse-as-library -DDEBUG -Xfrontend -disable-sandbox -module-cache-path "$tmp/modules")
files=(SonaNativePreview/Sources/StudioJourneyDrawing*.swift)
swiftc "${args[@]}" -target arm64-apple-macosx14.0 "${files[@]}" tests/StudioJourneyDrawingChecks.swift -o "$tmp/check"
"$tmp/check" "$@"
xcrun --sdk iphoneos swiftc "${args[@]}" -target arm64-apple-ios15.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -typecheck "${files[@]}"
