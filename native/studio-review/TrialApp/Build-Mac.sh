#!/bin/bash
# Self-contained private Apple silicon preview. No accounts or network.
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/Build/Mac}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
if [[ -e "$out/Sona Review.app" ]]; then echo 'Pick a folder without Sona Review.app';exit 1; fi
work="$(mktemp -d "$out/.review.XXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/Sona Review.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS" "$work/modules" "$work/Icons"
cp Content/*.txt Content/*.json "$res/"
python3 - "$app" "$work/Icons" <<'PY'
from pathlib import Path
import sys,plistlib,struct,subprocess
app=Path(sys.argv[1])/'Contents'
icons=Path(sys.argv[2])
d=dict(CFBundleIdentifier='com.speaksona.studio.trialreview',CFBundleName='Sona Review',
       CFBundleDisplayName='Sona Review',CFBundleIconFile='SonaReview',CFBundleExecutable='SonaReview',
       CFBundleShortVersionString='1.0',CFBundleVersion='1',CFBundlePackageType='APPL',
       NSHighResolutionCapable=True,NSPrincipalClass='NSApplication',LSMinimumSystemVersion='14.0')
(app/'Info.plist').write_bytes(plistlib.dumps(d))
items=b''
for kind,size in [('icp4',16),('icp5',32),('icp6',64),('ic07',128),('ic08',256),('ic09',512),('ic10',1024),('ic11',32),('ic12',64),('ic13',256),('ic14',512)]:
 path=icons/(str(size)+'.png')
 if not path.exists():subprocess.run(['sips','-Z',str(size),'Assets.xcassets/AppIcon.appiconset/AppIcon.png','--out',str(path)],check=True,stdout=subprocess.DEVNULL)
 bits=path.read_bytes()
 items+=struct.pack('>4sI',kind.encode(),len(bits)+8)+bits
(app/'Resources/SonaReview.icns').write_bytes(struct.pack('>4sI',b'icns',len(items)+8)+items)
PY
xcrun swiftc -target arm64-apple-macosx14.0 -swift-version 5 -DDEBUG -parse-as-library -whole-module-optimization \
    -module-cache-path "$work/modules" Engine/*.swift Review*.swift -o "$app/Contents/MacOS/SonaReview"
codesign --force --timestamp=none --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/SonaReview" --check-content
mv "$app" "$out/Sona Review.app"
echo "Built $out/Sona Review.app"
