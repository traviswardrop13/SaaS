#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
swiftc -DDEBUG -DSTUDIO_LIFECYCLE_FIXTURES -swift-version 5 -Xfrontend -disable-sandbox -module-cache-path "$scratch/modules" \
  SonaNativePreview/Sources/{StudioModels,StudioLibrary,StudioOriginalEditorModel,StudioPortable,StudioImagineModel,StudioImagine,StudioCatalogIdeas}.swift \
  tests/StudioImagineChecks.swift -o "$scratch/test"
"$scratch/test"
