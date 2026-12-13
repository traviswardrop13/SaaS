#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioModels.swift tests/StudioRehearsalChecks.swift -o "$scratch/check"
"$scratch/check"
