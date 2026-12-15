#!/bin/bash
set -euo pipefail
web=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
python3 Review/bundle-originals.py --check
src=SonaNativePreview/Content
cmp "$src/StudioOriginal.txt" "$web/public/studio-original.js"
cmp "$src/StudioScript.txt" "$web/public/studio-script.js"
cmp "$src/StudioCatalog.json" "$web/public/studio-catalog.json"
cp "$src"/Studio* "$scratch/"
node tests/studio-original-contract.cjs "$web" "$scratch/assignments.json"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/StudioModels.swift tests/StudioOriginalContractChecks.swift -o "$scratch/check"
"$scratch/check" "$scratch/assignments.json" "$scratch/replies.json"
node tests/studio-original-contract.cjs "$web" "$scratch/replies.json" return
