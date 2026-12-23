#!/usr/bin/env python3
"""Exercise the native conversational editor with generated schemas and injected responses.
Run with --live on a supported Mac for an additional on-device test using only fictional details.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse, subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--live", action="store_true", help="Also test the installed model. Exit 77 if unavailable.")
args = parser.parse_args()

project = Path(__file__).resolve().parents[1]
author = project / 'SonaNativePreview/Sources/StudioImagineModel.swift'
checks = project / 'tests/StudioImagineModelChecks.swift'
catalog = project / 'SonaNativePreview/Content/StudioCatalog.json'

with TemporaryDirectory(prefix='imagine-model-') as d:
    box = Path(d)
    swift = ['xcrun','swiftc','-parse-as-library','-swift-version','5','-Xfrontend','-disable-sandbox',
             '-module-cache-path',str(box/'cache')]
    subprocess.run(swift+['-DDEBUG','-target','arm64-apple-macosx14.0',str(author),str(checks),'-o',str(box/'run')],check=True)
    subprocess.run([str(box/'run'),str(catalog)],check=True)
    sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    subprocess.run(swift+['-DSONA_STUDIO','-DSONA_STUDIO_SALES','-DSONA_STUDIO_JOURNEYS','-target',
                          'arm64-apple-ios15.0','-sdk',sdk,'-typecheck',str(author)],check=True)
    print('PASS iOS 15 deployment typecheck with the creator flags enabled')

    if args.live:
        result = subprocess.run([str(box/'run'),str(catalog),'--live'])
        raise SystemExit(result.returncode)
