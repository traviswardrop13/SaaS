#!/bin/bash
# Exercise the actual shipping flags. No account, transaction or network call.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
read -r -a conditions <<< "$(sed -n 's/^SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) //p' Release.xcconfig)"
flags=()
for condition in "${conditions[@]}"; do
    flags+=("-D$condition")
done
cp SonaNativePreview/Content/{StudioCatalog.json,StudioScript.txt,StudioOriginal.txt,StudioImagine.txt,StudioBrief.txt} "$tmp/"
src=SonaNativePreview/Sources
swiftc -parse "${flags[@]}" -swift-version 5 "$src"/{StudioPurchase,StudioOriginalEditor,StudioEditor,GamesView,BookShelfView,StudioShelf,GrownUpsView,SonaNativePreviewApp}.swift
swiftc "${flags[@]}" -swift-version 5 -Xfrontend -disable-sandbox -module-cache-path "$tmp/modules" \
    "$src"/{StudioCreatorProof,StudioModels,StudioPortable,StudioImagine,StudioImagineModel,StudioLibrary,StudioOriginalEditorModel}.swift \
    "$src"/{StudioJourneyAuthor,StudioJourneyGameWriter,StudioJourneyLocalWriter}.swift \
    "$src"/{StudioCatalogIdeas,StudioCatalogStart}.swift \
    tests/{StudioReleaseChecks,StudioCatalogStartChecks}.swift -o "$tmp/check"
"$tmp/check"
