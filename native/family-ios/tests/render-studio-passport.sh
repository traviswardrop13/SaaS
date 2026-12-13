#!/bin/bash
# Offscreen macOS SwiftUI renders and button actions. Only app-provided
# illustrations and synthetic content. First argument is the output folder.
set -eu
cd "$(dirname "$0")/.."
out="${1:-/tmp/sona-studio-islands}"
if [ "$#" -gt 0 ]; then shift; fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-islands-gallery.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
src=SonaNativePreview/Sources
cp SonaNativePreview/Content/Studio{Art.json,Catalog.json,Brief.txt} "$scratch/"
{ echo 'import SwiftUI'; sed -n '/^enum SonaPalette {/,/^}/p; /^struct SonaPressStyle: ButtonStyle {/,/^}/p' "$src/HomeView.swift"; } > "$scratch/Palette.swift"
# The offscreen binary has no asset catalog. Load the same source illustrations
# directly. Probe only the three plain button *styles* to expose SwiftUI's
# trigger for tests, leaving all game actions and models unchanged.
python3 - "$src" "$scratch" <<'PY'
from pathlib import Path
import sys
source, target = map(Path,sys.argv[1:])
for file in source.glob("StudioPassport*.swift"):
    text = file.read_text().replace('Image("customize-', 'passportArt("customize-')
    if file.name == "StudioPassportBonusView.swift":
        marker = ".buttonStyle(.plain)"
        assert text.count(marker) == 3, "Recheck puzzle button locations"
        for key in [r"trail-\(tile)",r"light-\(i)",r"nest-\(post)"]:
            text = text.replace(marker,'.buttonStyle(StudioPassportButtonProbe(key:"' + key + '"))',1)
    (target/file.name).write_text(text)
PY
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" "$@" \
    "$src"/{StudioModels,StudioArt,StudioLibrary}.swift "$scratch"/{Palette,StudioPassport*}.swift \
    tests/StudioPassportGallery.swift -o "$scratch/gallery"
"$scratch/gallery" "$out"
