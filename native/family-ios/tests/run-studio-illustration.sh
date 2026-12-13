#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-illustration.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/Studio* "$scratch/"
ln -s "$PWD/Artwork/crafted" "$scratch/crafted"
sources=(SonaNativePreview/Sources/{StudioModels,StudioArt}.swift Review/StoryPreview.swift)
for file in SonaNativePreview/Sources/StudioIllustration*.swift; do
    if [ -f "$file" ]; then sources+=("$file"); fi
done
swiftc -D DEBUG -D STUDIO_ART_GEOMETRY_ONLY -swift-version 5 -module-cache-path "$scratch/modules" \
    "${sources[@]}" tests/StudioIllustrationChecks.swift -o "$scratch/check"
"$scratch/check" "$@"
