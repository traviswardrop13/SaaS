#!/bin/bash
# Build the real store, HTTP client and account scope against the app's two
# local packages. The test session intercepts every request before networking.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/Sources"
cp SonaNativePreview/Sources/{FamilyConnectionStore,FamilyConnectionScope,FamilyLoginClient}.swift tests/FamilyPasswordChecks.swift "$work/Sources/"
# The store asks which games are offered. Take that list without the screens.
{ echo 'import Foundation'; sed -n '/^enum NativeGame:/,/^}/p' SonaNativePreview/Sources/GamesView.swift; } > "$work/Sources/NativeGame.swift"
ln -s "$PWD/modules" "$work/modules"
cat >"$work/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "FamilyPasswordChecks", platforms: [.macOS(.v13)],
    dependencies: [.package(path: "modules/SonaFamilyMigration"), .package(path: "modules/SonaFamilyAccess")],
    targets: [.executableTarget(name: "FamilyPasswordChecks",
        dependencies: ["SonaFamilyMigration", "SonaFamilyAccess"], path: "Sources")]
)
SWIFT
swift run --package-path "$work" "$@" FamilyPasswordChecks
