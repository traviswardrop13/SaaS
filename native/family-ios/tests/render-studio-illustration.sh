#!/bin/bash
# Optional native Mac review. Capture the real story, both paths and all
# print formats. The only substituted view is the button's press effect.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-story-review.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
dest="${1:-/tmp/sona-story-review}"
mkdir -p "$dest"
cp SonaNativePreview/Content/Studio* "$scratch/"
ln -s "$PWD/Artwork/crafted" "$scratch/crafted"
sed 's/\.buttonStyle(SonaPressStyle())/.buttonStyle(TestPress())/' Review/StoryPreview.swift > "$scratch/StoryPreview.swift"
xcrun swiftc -Xfrontend -disable-sandbox -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/{StudioModels,StudioArt,StudioIllustration*}.swift Review/Artwork.swift \
    "$scratch/StoryPreview.swift" tests/StudioIllustrationReview.swift -o "$scratch/review"
"$scratch/review" "$dest"
