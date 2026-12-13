#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/sona-quest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
swiftc -D SONA_STUDIO -O -swift-version 5 -module-cache-path "$scratch/modules" \
  SonaNativePreview/Sources/StudioModels.swift \
  SonaNativePreview/Sources/StudioQuestLogic.swift \
  SonaNativePreview/Sources/StudioQuestSynth.swift \
  tests/StudioQuestChecks.swift -o "$scratch/check"
"$scratch/check"
