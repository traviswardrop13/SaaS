#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-sports.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
swiftc -DDEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioSportsPhysics.swift \
    SonaNativePreview/Sources/StudioSportsMatch.swift tests/StudioSportsChecks.swift -o "$scratch/check"
"$scratch/check" "$@"
