#!/usr/bin/env python3
"""Run the real SwiftUI builder in two offscreen Mac windows. Optionally pass a folder for PNGs.

These checks invoke existing button actions and text bindings only. No input
events, active windows, audio, family account or model service are needed.
"""
from argparse import ArgumentParser
from pathlib import Path
from shutil import copyfile
from tempfile import TemporaryDirectory
import subprocess

parser = ArgumentParser(description=__doc__)
parser.add_argument('images', nargs='?', type=Path)
opts = parser.parse_args()
root = Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview/Sources'


def inject(body, token, replacement):
    if body.count(token) != 1:
        raise ValueError('Check the SwiftUI test adapter for ' + token)
    return body.replace(token, replacement)


with TemporaryDirectory(prefix='imagine-ui-') as temp:
    work=Path(temp)
    for item in (src.parent/'Content').glob('Studio*'):
        copyfile(item,work/item.name)
    # Share the map test's enabled-state button adapter and gesture subjects.
    probe = (root / 'tests/StudioJourneyShellChecks.swift').read_text()
    (work / 'Probe.swift').write_text(probe[:probe.index('@main @MainActor enum StudioJourneyShellChecks')])
    board=(src/'StudioQuestBoard.swift').read_text().split('@MainActor struct StudioQuestBoard:',1)[0]
    part=(src/'StudioQuestLogic.swift').read_text().split('struct QuestBand {',1)[1].split('static let capacity',1)[0]
    (work/'Audio.swift').write_text(board+'struct QuestBand {'+part+'\n}\n#endif\n')

    view=(src/'StudioImagineView.swift').read_text()
    for token, key in [
        ('Button {submit()}', 'build'),
        ('Button {history.undo()', 'undo'),
        ('Button {history.redo()', 'redo'),
        ('Button {direction=examples[i]}', r'example-\(i)'),
        ('Button {\n                if accept(draft.item)', 'review'),
    ]:
        view=inject(view,token,'QAButton("'+key+'")'+token[6:])
    view=inject(view,'Button(s){direction=s}',r'QAButton("quick-\(s)",s){direction=s}')
    view=inject(view,'TextEditor(text:$direction)',r'''TextEditor(text:$direction)
        .onReceive(ShellProbe.text) { direction=$0 }''')
    view=inject(view,'.onDisappear {stop()}',r'''
        .onReceive(ShellProbe.poll) {
            ImagineProbe.draft = current
            ImagineProbe.prompt = direction
            ImagineProbe.round = round
            ImagineProbe.ready = ready
            ImagineProbe.problem = problem
            ImagineProbe.working = working
            precondition(!useModel)
        }
        .onDisappear {stop()}''')
    (work/'StudioImagineView.swift').write_text(view)
    board=inject((src/'StudioScriptBoard.swift').read_text(),'.onChange(of:session.frame?.won)',r'''
        .onReceive(ShellProbe.step) { _ in
            guard let frame=session.frame,!frame.won,phase == .active,!session.book else {return}
            session.reveal()
            guard let action=session.hint else {fatalError("No legal hint")}
            send(action)
            ShellProbe.moves+=1
        }
        .onChange(of:session.frame?.won)''')
    (work/'StudioScriptBoard.swift').write_text(board)
    files = [src / ('Studio'+name+'.swift') for name in
             ['Models','Portable','QuestSynth','Imagine','ImagineModel']]
    files.extend(src.glob('StudioJourney*.swift'))
    files.append(root/'tests/StudioImagineShellChecks.swift')
    for f in files:
        copyfile(f,work/f.name)
    cmd=['xcrun','swiftc','-target','arm64-apple-macosx14.0','-swift-version','5',
         '-DDEBUG','-DSTUDIO_SCRIPT_STAGE','-Xfrontend','-disable-sandbox',
         '-parse-as-library','-whole-module-optimization','-suppress-warnings',
         '-module-cache-path',str(work/'modules'),*map(str,sorted(work.glob('*.swift'))),'-o',str(work/'check')]
    subprocess.run(cmd,cwd=root,check=True)
    output=opts.images.resolve() if opts.images else work/'proof'
    for width in (390,760):
        folder=output/str(width)
        folder.mkdir(exist_ok=True,parents=True)
        subprocess.run([str(work/'check'),str(folder),str(width)],cwd=root,check=True,timeout=90)
