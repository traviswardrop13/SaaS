#!/bin/bash
# Local iOS Simulator only. No developer account, certificates or simulator
# service required. Supply a folder without an existing Sona Review.app.
set -euo pipefail
if [[ $# -gt 1 ]]; then
    printf 'Usage: bash Build-iOS.sh [output-directory]\n' >&2
    exit 2
fi
project="$(cd "$(dirname "$0")" && pwd)"
out="${1:-$project/Build/Simulator}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$project"
destination="$out/Sona Review.app"
if [[ -e "$destination" || -L "$destination" ]]; then
    printf 'Choose another output folder. Already present: %s\n' "$destination" >&2
    exit 1
fi
sources=(ReviewApp.swift ReviewShelf.swift ReviewData.swift ReviewStore.swift ReviewPlayer.swift
         Engine/StudioScriptBoard.swift Engine/StudioModels.swift Engine/StudioQuestSynth.swift
         Engine/StudioAudio.swift Engine/StudioShowcase.swift)
resources=(Content/StudioScript.txt Content/StudioOriginal.txt Content/StudioCatalog.json
           Content/StudioShowcase.json Content/TrialPairs.json)
icon=Assets.xcassets/AppIcon.appiconset/AppIcon.png
for file in "${sources[@]}" "${resources[@]}" "$icon"; do
    [[ -s "$file" ]] || { printf 'Missing file: %s\n' "$file" >&2; exit 1; }
done
arch="$(uname -m)"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
work="$(mktemp -d "$out/.simulator.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/Sona Review.app"
mkdir -p "$app" "$work/modules"
cp "${resources[@]}" "$app/"
# Legacy icon entries let this standalone build run without actool.
sips -z 120 120 "$icon" --out "$app/Icon60@2x.png" >/dev/null
sips -z 180 180 "$icon" --out "$app/Icon60@3x.png" >/dev/null
sips -z 152 152 "$icon" --out "$app/Icon76@2x.png" >/dev/null
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>Sona Review</string>
    <key>CFBundleExecutable</key><string>SonaReview</string>
    <key>CFBundleIdentifier</key><string>com.speaksona.studio.trialreview</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Sona Review</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
    <key>DTPlatformName</key><string>iphonesimulator</string>
    <key>LSRequiresIPhoneOS</key><true/>
    <key>MinimumOSVersion</key><string>16.0</string>
    <key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
    <key>CFBundleIcons</key><dict><key>CFBundlePrimaryIcon</key><dict>
        <key>CFBundleIconFiles</key><array><string>Icon60</string></array>
    </dict></dict>
    <key>CFBundleIcons~ipad</key><dict><key>CFBundlePrimaryIcon</key><dict>
        <key>CFBundleIconFiles</key><array><string>Icon60</string><string>Icon76</string></array>
    </dict></dict>
    <key>UIApplicationSceneManifest</key><dict>
        <key>UIApplicationSupportsMultipleScenes</key><false/>
        <key>UISceneConfigurations</key><dict/>
    </dict>
    <key>UILaunchScreen</key><dict/>
    <key>UISupportedInterfaceOrientations</key><array>
        <string>UIInterfaceOrientationPortrait</string>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UISupportedInterfaceOrientations~ipad</key><array>
        <string>UIInterfaceOrientationPortrait</string>
        <string>UIInterfaceOrientationPortraitUpsideDown</string>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
</dict>
</plist>
PLIST
plutil -lint "$app/Info.plist"
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$arch-apple-ios16.0-simulator" \
    -swift-version 5 -D DEBUG -parse-as-library -module-name SonaReview \
    -whole-module-optimization -module-cache-path "$work/modules" \
    "${sources[@]}" -o "$app/SonaReview"
codesign --force --timestamp=none --sign - "$app"
codesign --verify --deep --strict "$app"
mv "$app" "$destination"
printf 'Created %s for %s iOS Simulator.\n' "$destination" "$arch"
