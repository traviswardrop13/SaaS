#!/usr/bin/env python3
"""Exercise authored SwiftUI stages using the real VM and offscreen views.

Run on a Mac with Xcode. Pass an output folder to inspect rendered screens.
The temporary test adapter sends board coordinates and button presses to
the production handlers, without creating synthetic OS events or audio.
"""
import argparse
from pathlib import Path
from shutil import copyfile
import subprocess
import tempfile

arg = argparse.ArgumentParser(description=__doc__)
arg.add_argument('images', nargs='?',type=Path)
options = arg.parse_args()
root = Path(__file__).resolve().parents[1]
app = root / "SonaNativePreview"
src = app / "Sources"

with tempfile.TemporaryDirectory(prefix='sona-original-stage-') as temp:
    scratch = Path(temp)
    for name in (app / "Content").glob('Studio*'):
        copyfile(name,scratch / name.name)

    # Compile the same shared audio environment as the main target. The
    # SwiftUI test does not opt in to producing any sound.
    board = (src / 'StudioQuestBoard.swift').read_text().split('@MainActor struct StudioQuestBoard:',1)[0]
    band = (src / 'StudioQuestLogic.swift').read_text().split('struct QuestBand {',1)[1].split('static let capacity',1)[0]
    (scratch/'Audio.swift').write_text(board + 'struct QuestBand {' + band + '\n}\n#endif\n')

    presentation = (src / "StudioScriptBoard.swift").read_text()
    def hook(original, extra):
        global presentation
        assert presentation.count(original) == 1, original
        presentation = presentation.replace(original, original + '\n' + extra)
    hook('.contentShape(shape)', '''
        .onReceive(TestControls.motion) { input in
            let from=CGPoint(x:input[0]*geometry.bounds.width/100,y:input[1]*geometry.bounds.height/100)
            let to=CGPoint(x:input[2]*geometry.bounds.width/100,y:input[3]*geometry.bounds.height/100)
            handle(from,to,geometry:geometry)
        }''')
    hook(r'.accessibilityIdentifier("script-\(title.lowercased())")', '''
        .onReceive(TestControls.control) { value in
            if value == title && enabled && phase == .active { action() }
        }''')
    hook(r'.accessibilityIdentifier("script-move-\(i)")', '''
        .onReceive(TestControls.choice) { value in if value == i { send(event) } }''')
    code = scratch / 'TestStage.swift'
    code.write_text(presentation + '\n' + (root / 'tests/test-script-stage.swift').read_text())

    compiler = ['xcrun','swiftc','-swift-version','5','-DDEBUG','-Xfrontend','-disable-sandbox',
                '-suppress-warnings','-parse-as-library','-module-cache-path',str(scratch/'modules'),
                str(src/'StudioModels.swift'),str(src/'StudioShowcase.swift'),str(src/'StudioQuestSynth.swift'),str(scratch/'Audio.swift')]
    sdk = subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-path'],text=True).strip()
    subprocess.run(compiler + ['-target','arm64-apple-ios15.0','-sdk',sdk,'-typecheck',
                              str(src/'StudioScriptBoard.swift')], check=True,cwd=root)
    binary = scratch/'stage'
    subprocess.run(compiler + ['-target','arm64-apple-macosx14.0',str(code),'-o',str(binary)],check=True,cwd=root)
    cmd = [str(binary)]
    if options.images:
        options.images.mkdir(parents=True, exist_ok=True)
        cmd.append(str(options.images.resolve()))
    subprocess.run(cmd,check=True,cwd=root)
