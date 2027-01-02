#!/usr/bin/env python3
"""Fruit Slice has no piano or note in it, and the sound trace never ships.

The run itself is a Debug launch argument on a simulator. It plays one game,
writes /tmp/fruit-slice-audio-trace.log and exits 0 or 1:
  xcrun simctl launch --console-pty <device> <bundle id> --fruit-slice-audio-smoke
An optional path to a Release .app also checks that the trace is not in it.
"""
from pathlib import Path
import re
import sys

sources = Path(__file__).resolve().parents[1] / 'SonaNativePreview/Sources'
read = lambda name: (sources / (name + '.swift')).read_text()

board = read('FruitSliceView')
assert not re.search(r'Piano|NativeMotorChime|AVAudio|playSoundFileNamed|SKAudioNode|DiscoveryEffects|SportEffects', board)
assert re.findall(r'cues\.play\((\.\w+)', board) == ['.slash'], 'a slice is the only sound the board makes'
assert 'cues.prepare([.slash])' in board, 'no other cue is even loaded'

ear = read('NativeArcadePowerController')
assert ear.count('PianoSound.boostChime') == 1
assert 'selection?.gameID == "slice" ? Self.breath : PianoSound.boostChime' in ear

cue = read('ArcadeCue')
assert re.search(r'case \.slow: air\([^\n]*\)\n', cue), 'the slowdown is air, with no tone in it'

trace = read('AudioTrace')
assert trace.startswith('#if DEBUG && os(iOS)\n') and trace.rstrip().endswith('#endif') and trace.count('#if') == 1
for path in sources.glob('*.swift'):
    if path.name == 'AudioTrace.swift':
        continue
    debug = [True]
    for line in path.read_text().splitlines():
        word = line.strip()
        if word.startswith('#if'):
            debug.append(bool(re.fullmatch(r'#if DEBUG( && os\(iOS\))?', word)))
        elif word.startswith('#else'):
            debug[-1] = False
        elif word.startswith('#endif'):
            debug.pop()
        elif re.search(r'AudioTrace|FruitSliceAudioSmoke|SmokeMicrophone|smokeSwipe', line):
            assert len(debug) > 1 and any(debug[1:]), f'{path.name} uses the trace outside #if DEBUG: {word}'

if len(sys.argv) > 1:
    for binary in Path(sys.argv[1]).rglob('SonaNativePreview*'):
        if binary.is_file():
            data = binary.read_bytes()
            for word in [b'AUDIO_TRACE', b'fruit-slice-audio', b'trace-audio', b'tracedPlay', b'SmokeMicrophone']:
                assert word not in data, f'{word} is in {binary.name}'
    print('PASS the Release app has no trace in it')
print('PASS Fruit Slice plays a slash and a breath, no notes; the trace is Debug only')
