#!/bin/bash
# Build from the same game source as iOS, with a local macOS review shell.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$PWD/Review/Build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
app="$out/Sona Worlds.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res" "$out/Derived" "$out/modules"
cp SonaNativePreview/Content/Studio* "$res/"
cp -R Artwork/crafted "$res/"
cp -R Review/Originals "$res/"
for a in SonaNativePreview/Assets.xcassets/customize-*.imageset; do
  name="$(basename "$a" .imageset)"
  f=$(find "$a" -type f ! -name '*.json' | head -1)
  if [[ -n "$f" ]]; then cp "$f" "$res/$name"; fi
done
icon="$out/Worlds.iconset"
mkdir -p "$icon"
for sz in 16 32 128 256 512; do
    for factor in 1 2; do
        suffix=''
        if [[ $factor == 2 ]]; then suffix='@2x'; fi
        sips -Z "$((sz*factor))" SonaNativePreview/Assets.xcassets/AppIcon.appiconset/AppIcon.png --out "$icon/icon_${sz}x${sz}${suffix}.png" >/dev/null
    done
done
python3 - "$icon" "$res/Worlds.icns" <<'ICON'
from pathlib import Path
from struct import pack
import sys
out = bytearray()
for kind,size in zip(["icp4","ic11","icp5","ic12","ic07","ic13","ic08","ic14","ic09","ic10"],[16,16,32,32,128,128,256,256,512,512]):
    retina = "@2x" if kind in ("ic11","ic12","ic13","ic14","ic10") else ""
    data=(Path(sys.argv[1])/f"icon_{size}x{size}{retina}.png").read_bytes()
    out.extend(pack(">4sI",kind.encode(),len(data)+8)+data)
Path(sys.argv[2]).write_bytes(pack(">4sI",b"icns",len(out)+8)+out)
ICON
cp Review/Info.plist "$app/Contents/"
src=SonaNativePreview/Sources
sources=()
for f in "$src"/Studio{Models,Portable,Imagine*,Journey*,Showcase,ScriptBoard,Maker,Art,Director,Tuner,Tuning,Brainstorm,PassportIsland,PassportPuzzles,PassportBonusView,PlayPuzzle,Ride*,Illustration*,Garden*,Sports*,Quest*}.swift; do
    dest="$out/Derived/$(basename "$f")"
    sed 's/Image(theme.backdrop)/art(theme.backdrop)/g;s/Image("customize-/art("customize-/g' "$f" > "$dest"
    sources+=("$dest")
done
swiftc -target arm64-apple-macosx14.0 -Xfrontend -disable-sandbox -DDEBUG -DSTUDIO_SCRIPT_STAGE -swift-version 5 -parse-as-library -whole-module-optimization -module-cache-path "$out/modules" "${sources[@]}" Review/*.swift -o "$app/Contents/MacOS/Worlds"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
printf 'Created %s\n' "$app"
"$app/Contents/MacOS/Worlds" --check-boards
