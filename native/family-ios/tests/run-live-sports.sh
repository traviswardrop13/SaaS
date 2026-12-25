#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
src="${1:-.}/SonaNativePreview/Sources"
if [[ ! -f "$src/LiveSportRun.swift" ]]; then
    echo 'FAIL: Soccer and Hoops do not have the live arcade path.'
    exit 1
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-live-sports.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
xcrun swiftc -swift-version 5 -module-cache-path "$scratch/modules" \
    "$src/NativeArcadeMotionClock.swift" "$src/NativeArcadeRun.swift" \
    "$src/SportMatch.swift" "$src/LiveSportRun.swift" \
    tests/LiveSportChecks.swift -o "$scratch/check"
"$scratch/check"
