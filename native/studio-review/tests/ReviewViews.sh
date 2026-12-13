#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
w="$1"
mkdir -p "$w/Cache" "$w/Screens"
cp TrialApp/Content/* "$w/"
xcrun swiftc -target arm64-apple-macosx14.0 -swift-version 5 -DDEBUG -parse-as-library -module-cache-path "$w/Cache" TrialApp/Engine/*.swift TrialApp/Review{Data,Store,Shelf,Player}.swift tests/ReviewViews.swift -o "$w/check-screens"
"$w/check-screens" "$w/Screens"
