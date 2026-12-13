#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
w="$1"
mkdir -p "$w/Cache"
cp TrialApp/Content/* "$w/"
xcrun swiftc -target arm64-apple-macosx14.0 -swift-version 5 -DDEBUG -parse-as-library -module-cache-path "$w/Cache" TrialApp/Engine/*.swift TrialApp/ReviewData.swift tests/ReviewDataChecks.swift -o "$w/data-check"
"$w/data-check"
