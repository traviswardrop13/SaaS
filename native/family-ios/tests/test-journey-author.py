#!/usr/bin/env python3
"""Offline author checks. Uses saved synthetic model output, no live generation."""
from pathlib import Path
import tempfile, shutil, subprocess

project = Path(__file__).resolve().parents[1]
source = project / 'SonaNativePreview/Sources'
author = source / 'StudioJourneyAuthor.swift'
with tempfile.TemporaryDirectory(prefix='book-author-') as d:
    temp=Path(d)
    for name in ('StudioScript.txt','StudioOriginal.txt','StudioCatalog.json'):
        shutil.copyfile(project/'SonaNativePreview/Content'/name, temp/name)
    draft=temp/'Run.swift'
    draft.write_text((author.read_text() if author.exists() else '')+'\n'+(project/'tests/StudioJourneyAuthorTests.swift').read_text())
    swift=['xcrun','swiftc','-swift-version','5','-parse-as-library','-Xfrontend','-disable-sandbox','-module-cache-path',str(temp/'modules'),str(source/'StudioModels.swift')]
    subprocess.run(swift+['-DDEBUG','-target','arm64-apple-macosx14.0',str(draft),'-o',str(temp/'test')],check=True)
    subprocess.run([str(temp/'test')],check=True)
    sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    subprocess.run(swift+['-DSONA_STUDIO','-DSONA_STUDIO_JOURNEYS','-DSONA_STUDIO_SALES','-target','arm64-apple-ios15.0','-sdk',sdk,'-typecheck',str(author)],check=True)
