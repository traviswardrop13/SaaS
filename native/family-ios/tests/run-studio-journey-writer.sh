#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp SonaNativePreview/Content/Studio* "$tmp/"
swiftc -DDEBUG -swift-version 5 -Xfrontend -disable-sandbox -module-cache-path "$tmp/modules" \
    SonaNativePreview/Sources/{StudioModels,StudioJourneyAuthor,StudioJourneyGameWriter}.swift tests/StudioJourneyGameWriterChecks.swift -o "$tmp/check"
"$tmp/check"
