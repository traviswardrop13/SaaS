#!/bin/bash
# Usage: bash tests/check-studio-contract.sh /path/to/sona-studio-web
set -euo pipefail
web=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
src=SonaNativePreview/Content
cmp "$src/StudioBrief.txt" "$web/public/studio-brief.js"
cmp "$src/StudioCatalog.json" "$web/public/studio-catalog.json"
cmp "$src/StudioArt.json" "$web/public/studio-art.json"
cp "$src"/Studio* "$scratch/"
node tests/studio-contract.cjs "$web" "$scratch/assignments.json"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioModels.swift tests/StudioContractChecks.swift -o "$scratch/check"
"$scratch/check" "$scratch/assignments.json" "$scratch/replies.json"
node tests/studio-contract.cjs "$web" "$scratch/replies.json" return
