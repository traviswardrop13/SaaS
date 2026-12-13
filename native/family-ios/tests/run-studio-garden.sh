#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-garden.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
swiftc -swift-version 5 -D DEBUG -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioGardenLogic.swift tests/StudioGardenChecks.swift -o "$scratch/check"
"$scratch/check"
