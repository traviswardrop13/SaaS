#!/bin/bash
# Synthetic in-memory gate tokens and family links. No microphone, purchases or network.
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-passport-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/Content"
cp SonaNativePreview/Content/{StudioCatalog.json,StudioBrief.txt} "$scratch/Content/"
swiftc -D DEBUG -swift-version 5 -module-cache-path "$scratch/modules" \
  SonaNativePreview/Sources/{StudioModels,StudioLibrary,StudioPassportPuzzles}.swift \
  tests/StudioPassportChecks.swift -o "$scratch/check"
"$scratch/check"
