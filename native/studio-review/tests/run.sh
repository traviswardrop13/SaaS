#!/bin/bash
# Use a private empty directory for the resource bundle and test defaults.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/sona-review.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
bash tests/ReviewDataChecks.sh "$work"
flags=(-target arm64-apple-macosx14.0 -swift-version 5 -DDEBUG -parse-as-library -module-cache-path "$work/Cache")
xcrun swiftc "${flags[@]}" TrialApp/ReviewStore.swift tests/TrialStoreChecks.swift -o "$work/store-check"
"$work/store-check"
xcrun swiftc "${flags[@]}" TrialApp/Engine/*.swift TrialApp/Review{Data,Store,Shelf,Player}.swift tests/ReviewPlayerChecks.swift -o "$work/route-check"
"$work/route-check"
bash tests/ReviewViews.sh "$work"
