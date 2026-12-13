#!/usr/bin/env python3
"""Drive the actual SwiftUI map and chapter composer in a temporary Mac build.

The adapter exposes each real button closure, enabled state and editor binding
to the native test. It never synthesizes events, calls an AI or writes family
files. Use --compact to test a phone-sized viewport in the Mac renderer.
"""
from argparse import ArgumentParser
from pathlib import Path
from shutil import copyfile
from tempfile import TemporaryDirectory
import subprocess

parser = ArgumentParser(description=__doc__)
parser.add_argument('images', nargs='?', type=Path)
parser.add_argument('--compact', action='store_true')
opts = parser.parse_args()
root = Path(__file__).resolve().parents[1]
src = root/'SonaNativePreview/Sources'

def replace(text, part, other):
    assert text.count(part)==1, 'Changed shell control: '+part
    return text.replace(part, other)

def buttons(text, mappings):
    for key, needle in mappings.items():
        assert needle.startswith('Button')
        marker = 'QAButton("'+key+'"'
        if needle.startswith('Button('):
            marker += ','+needle[7:]
        else:
            marker += ')'+needle[6:]
        text=replace(text,needle,marker)
    return text

with TemporaryDirectory(prefix='journey-shell-') as temp:
    work=Path(temp)
    for item in (src.parent/'Content').glob('Studio*'):
        copyfile(item,work/item.name)
    # Keep the audio environment, with volume set to zero in the fixture.
    board=(src/'StudioQuestBoard.swift').read_text().split('@MainActor struct StudioQuestBoard:',1)[0]
    part=(src/'StudioQuestLogic.swift').read_text().split('struct QuestBand {',1)[1].split('static let capacity',1)[0]
    (work/'Audio.swift').write_text(board+'struct QuestBand {'+part+'\n}\n#endif\n')
    view=buttons((src/'StudioJourneyView.swift').read_text(),{
        'map':'Button { home() }',
        'create':'Button{newChapter()}',
        r'chapter-\(i)':'Button {go(i)}',
        'next':'Button {\n                    guard ready,',
        'done':'Button("Back to my map")',
    })
    if opts.compact:
        view=replace(view,'.frame(minWidth:650,idealWidth:760,minHeight:610,idealHeight:760)','')
    (work/'StudioJourneyView.swift').write_text(view)
    composer=buttons((src/'StudioJourneyComposer.swift').read_text(),{
        'build':'Button{build(rules)}',
        'addMove':'Button("Add move")',
        'undo':'Button("Undo change")',
        'previewRequest':'Button("Preview request")',
        'continue':'Button("Continue in Studio")',
        'append':'Button {append(item)}',
        'edit':'Button("Edit a copy in Studio")'
    })
    composer=replace(composer,'.onChange(of:mode)', r'''
        .onReceive(ShellProbe.mode){mode=$0}
        .onChange(of:mode)''')
    composer=replace(composer,'TextEditor(text:value)','TextEditor(text:value).onReceive(ShellProbe.text){value.wrappedValue=$0}')
    composer=replace(composer,'text:$change)','text:$change).onReceive(ShellProbe.change){change=$0}')
    (work/'StudioJourneyComposer.swift').write_text(composer)

    board=replace((src/'StudioScriptBoard.swift').read_text(),'.onChange(of:session.frame?.won)',r'''
        .onReceive(ShellProbe.step) { _ in
            guard let frame=session.frame,!frame.won,phase == .active,!session.book else {return}
            session.reveal()
            guard let action=session.hint else {fatalError("No legal hint")}
            send(action)
            ShellProbe.moves+=1
        }
        .onChange(of:session.frame?.won)''')
    (work/'StudioScriptBoard.swift').write_text(board)

    names=['StudioModels','StudioPortable','StudioQuestSynth']
    files=[src/(name+'.swift') for name in names]
    files.extend(f for f in sorted(src.glob('StudioJourney*.swift')) if not (work/f.name).exists())
    files.append(root/'tests/StudioJourneyShellChecks.swift')
    for f in files:
        copyfile(f,work/f.name)
    files=sorted(work.glob('*.swift'))
    cmd=['xcrun','swiftc','-target','arm64-apple-macosx14.0','-swift-version','5',
         '-DDEBUG','-DSTUDIO_SCRIPT_STAGE','-Xfrontend','-disable-sandbox',
         '-parse-as-library','-whole-module-optimization','-suppress-warnings',
         '-module-cache-path',str(work/'modules'),*map(str,files),'-o',str(work/'check')]
    subprocess.run(cmd,cwd=root,check=True)
    output=opts.images.resolve() if opts.images else work/'proof'
    output.mkdir(exist_ok=True,parents=True)
    subprocess.run([str(work/'check'),str(output),'compact' if opts.compact else 'regular'],cwd=root,check=True)
