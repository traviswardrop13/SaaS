#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-art.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/StudioArt.json "$scratch/"
swiftc -D DEBUG -D STUDIO_ART_GEOMETRY_ONLY -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioArt.swift tests/StudioArtChecks.swift -o "$scratch/check"
"$scratch/check"
