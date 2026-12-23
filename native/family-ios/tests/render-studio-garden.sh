#!/bin/bash
# Render the production SwiftUI views at three sizes and a larger accessibility size.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-garden-views.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
src=SonaNativePreview/Sources
cp SonaNativePreview/Content/Studio{Art.json,Catalog.json,Brief.txt} "$scratch/"
{ echo 'import SwiftUI'; sed -n '/^enum SonaPalette {/,/^}/p' "$src/HomeView.swift"; } > "$scratch/Palette.swift"
xcrun swiftc -Xfrontend -disable-sandbox -j 3 -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    "$src"/StudioModels.swift "$src"/StudioArt.swift "$src"/StudioGarden*.swift \
    "$scratch/Palette.swift" tests/StudioGardenGallery.swift -o "$scratch/gallery"
"$scratch/gallery" "${1:-/tmp/sona-garden-gallery}"
