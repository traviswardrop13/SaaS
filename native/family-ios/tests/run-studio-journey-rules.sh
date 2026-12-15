#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cp SonaNativePreview/Content/Studio{Catalog.json,Script.txt,Original.txt} "$d/"
swiftc -DDEBUG -swift-version 5 -module-cache-path "$d/modules" \
  SonaNativePreview/Sources/{StudioModels,StudioJourneyRules}.swift \
  tests/StudioJourneyRulesChecks.swift -o "$d/rules"
"$d/rules" "$@"
