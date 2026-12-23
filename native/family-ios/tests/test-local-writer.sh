#!/bin/bash
# Simulated model responses. Run without paid credentials or Apple Intelligence.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp SonaNativePreview/Content/Studio{Script.txt,Original.txt,Catalog.json} "$tmp/"
args=(-parse-as-library -swift-version 5 -module-cache-path "$tmp/cache" -DSONA_STUDIO -DSONA_STUDIO_JOURNEYS -DSONA_STUDIO_SALES)
src=(SonaNativePreview/Sources/{StudioModels,StudioJourneyAuthor,StudioJourneyGameWriter,StudioJourneyLocalWriter}.swift)
xcrun swiftc "${args[@]}" -target arm64-apple-macosx14.0 "${src[@]}" tests/StudioLocalWriterChecks.swift -o "$tmp/check"
"$tmp/check"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun swiftc "${args[@]}" -typecheck -target arm64-apple-ios15.0 -sdk "$sdk" "${src[@]}"
