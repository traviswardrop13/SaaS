#!/usr/bin/env python3
"""Exercise the bundled Swift/JS bridge, authored music, paths and artwork.
Run from the Swift project on a Mac with Xcode. No playback, network or mic.
Pass a directory to retain offscreen renders and two synthesized WAV samples.
"""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

args = argparse.ArgumentParser(description=__doc__)
args.add_argument('out', nargs='?', type=Path)
args.add_argument('--runtime', type=Path, help='Optional matching studio-script.js under development')
args = args.parse_args()
project = Path(__file__).resolve().parents[1]
source = project / 'SonaNativePreview/Sources'

with tempfile.TemporaryDirectory(prefix='kinetic-') as d:
    temp = Path(d)
    for item in (project / 'SonaNativePreview/Content').glob('Studio*'):
        shutil.copyfile(item, temp / item.name)
    if args.runtime:
        shutil.copyfile(args.runtime, temp / 'StudioScript.txt')
    board = (source/'StudioQuestBoard.swift').read_text().split('@MainActor struct StudioQuestBoard:',1)[0]
    note = (source/'StudioQuestLogic.swift').read_text().split('struct QuestBand {',1)[1].split('static let capacity',1)[0]
    (temp/'Audio.swift').write_text(board + 'struct QuestBand {' + note + '\n}\n#endif\n')
    player = (source/'StudioScriptBoard.swift').read_text()
    compiler = ['xcrun','swiftc','-swift-version','5','-DDEBUG','-parse-as-library',
                '-Xfrontend','-disable-sandbox','-module-cache-path', str(temp/'modules'),
                str(source/'StudioModels.swift'), str(source/'StudioQuestSynth.swift'), str(temp/'Audio.swift')]
    sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    subprocess.run(compiler+['-target','arm64-apple-ios15.0','-sdk',sdk,'-typecheck',str(source/'StudioScriptBoard.swift')],check=True)
    (temp/'Run.swift').write_text(player + '\n' + (project/'tests/StudioJourneyMotionTests.swift').read_text())
    subprocess.run(compiler+['-target','arm64-apple-macosx14.0',str(temp/'Run.swift'),'-o',str(temp/'test')],check=True)
    cmd = [str(temp/'test')]
    if args.out:
        args.out.mkdir(parents=True,exist_ok=True)
        cmd.append(str(args.out.resolve()))
    subprocess.run(cmd,check=True)
