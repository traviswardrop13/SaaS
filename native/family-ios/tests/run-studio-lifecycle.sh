#!/bin/bash
# No URLSession implementation exists in this test variant. Only synthetic
# HTTP data and local fixture JPEGs cross the app's real validation boundary.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-studio-lifecycle.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/Content"
cp SonaNativePreview/Content/{StudioCatalog.json,StudioBrief.txt,StudioOriginals.json,StudioOriginal.txt,StudioScript.txt} "$scratch/Content/"
swiftc -D DEBUG -D STUDIO_LIFECYCLE_FIXTURES -swift-version 5 -module-cache-path "$scratch/modules" \
  SonaNativePreview/Sources/{StudioModels,StudioLibrary,StudioOriginalEditorModel,StudioPassportPuzzles}.swift \
  tests/StudioLifecycleChecks.swift -o "$scratch/check"
"$scratch/check"
