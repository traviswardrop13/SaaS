#!/bin/bash
# Synthetic data only. Runs against the app's real model, policy, disk store and networking.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-library-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/Content"
cp SonaNativePreview/Content/StudioCatalog.json SonaNativePreview/Content/StudioBrief.txt "$scratch/Content/"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioModels.swift SonaNativePreview/Sources/StudioLibrary.swift \
    tests/StudioLibraryChecks.swift -o "$scratch/check"
"$scratch/check"
