#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-composer.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioModels.swift SonaNativePreview/Sources/StudioDirector.swift SonaNativePreview/Sources/StudioBrainstorm.swift tests/StudioBrainstormChecks.swift -o "$scratch/check"
"$scratch/check"
