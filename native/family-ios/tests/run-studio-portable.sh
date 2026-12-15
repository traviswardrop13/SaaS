#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" SonaNativePreview/Sources/{StudioModels,StudioPortable}.swift tests/StudioPortableChecks.swift -o "$scratch/check"
"$scratch/check"
