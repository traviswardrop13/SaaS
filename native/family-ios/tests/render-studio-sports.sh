#!/bin/bash
# Local macOS SwiftUI snapshots of the same arena and controls shown on iOS.
# Pass a destination directory and optionally --play for live button checks.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-sports-gallery.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
src=SonaNativePreview/Sources
cp SonaNativePreview/Content/Studio{Art.json,Catalog.json,Brief.txt} "$scratch/"
{ echo 'import SwiftUI'; sed -n '/^enum SonaPalette {/,/^}/p; /^struct SonaPressStyle: ButtonStyle {/,/^}/p' "$src/HomeView.swift"; } > "$scratch/Palette.swift"
xcrun swiftc -Xfrontend -disable-sandbox -j 3 -DDEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    "$src"/StudioModels.swift "$src"/StudioArt.swift "$src"/StudioSports*.swift \
    "$scratch"/Palette.swift tests/StudioSportsGallery.swift tests/StudioSportsInteraction.swift -o "$scratch"/gallery
"$scratch"/gallery "${1:-/tmp/sona-sports-gallery}" "${2:-}"
