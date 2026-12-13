#!/bin/bash
# Offline suites only. No entitlements, speech input or live accounts.
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d "${TMPDIR:-/tmp}/worlds.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
for game in Play Ride; do
    file=StudioPlayPuzzle
    if [ "$game" = Ride ]; then file=StudioRideLogic; fi
    swiftc -DDEBUG -swift-version 5 -module-cache-path "$temp/cache" \
        "SonaNativePreview/Sources/$file.swift" "tests/Studio${game}Checks.swift" -o "$temp/game"
    "$temp/game"
done
for runner in tests/run-studio-*.sh; do
    echo "Running $runner"
    bash "$runner"
done
echo "All Studio model and lifecycle suites passed."
