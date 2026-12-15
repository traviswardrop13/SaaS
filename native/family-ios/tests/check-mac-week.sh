#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
swiftc -DDEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
  SonaNativePreview/Sources/StudioModels.swift Review/ReviewWeek.swift tests/StudioWeekChecks.swift -o "$scratch/check"
"$scratch/check" "$@"
