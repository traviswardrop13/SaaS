#!/usr/bin/env python3
"""Run all guided arcade speech paths on macOS without a microphone or network.

An optional project path selects an older source tree for regression checks.
The Swift harness replaces hardware, local transcription, prompt playback and
storage. The app's own rules, sample analysis, timing and decisions run.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

TESTS = Path(__file__).resolve().parent
PROJECT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else TESTS.parent
APP = PROJECT / "SonaNativePreview"
CORE = PROJECT / "modules/SonaSpeechCore/Sources/SonaSpeechCore"
SOURCES = [
    "GameSpeechGatePlan", "GameSpeechNarration", "GuidedPracticeController",
    "GuidedPracticePlan", "GuidedPracticeNarration", "PracticeDialogueCatalog",
    "NativeArcadeCheckpointAudio", "NativeArcadeCheckpointSelection", "NativeArcadeCheckpointController",
    "NativeArcadePowerController", "PianoSound", "ArcadeCue", "NativePracticeOccurrence",
]

SELECT = """
import fs from 'node:fs';
import vm from 'node:vm';
const folder = 'modules/SonaFamilyRules/Sources/SonaFamilyRules/Rules/';
const context = vm.createContext({});
for (const name of ['host', 'sona', 'gamecontent', 'story-game-copy', 'charge-selection', 'arcade-checkpoint-selection']) {
    const source = fs.readFileSync(folder + name + '.js', 'utf8');
    vm.runInContext(source.replace('try { _reportTouch(); } catch (e) {}', ''), context);
    if (name === 'host') context.nativeInstall(JSON.stringify({storage:{},access:{premium:true},canSell:true}));
}
vm.runInContext('Math.random = () => 0.7', context);
context.Sona.saveProfile({focusSounds:['R'], targetSound:'R', childAge:'7', wordPosition:'i'});
const read = (operation, input) => JSON.parse(context.nativeRun(JSON.stringify({operation,input}))).result;
const fixtures = ['slice','glide','run','rise','dino','tiles','bubbles','feed','soccer','hoops','stack','train'].map(game => {
    const round = read('practiceTarget', {game:'arcade-' + game + '.html'});
    if (round.gameTitle !== context.Sona.gameAct(game).name) throw Error(game + " charged as " + round.gameTitle);
    const cards = (game==='slice'?[0,1]:[0]).map(card => read('arcadeCheckpoint', {
        game,card,sound:round.sound,boostLevel:round.target.level,boostAsk:round.target.t,
        boostPosition:round.practicePosition
    }));
    const hiss = read('arcadeCheckpoint', {game,card:0,sound:'S'});
    const quick = read('arcadeCheckpoint', {game,card:0,sound:'K'});
    return {game,round,cards,hiss,quick};
});
process.stdout.write(JSON.stringify(fixtures));
"""


def main():
    with tempfile.TemporaryDirectory(prefix='sona-arcade-voice-') as directory:
        host = Path(directory)
        fixtures = host / 'turns.json'
        fixtures.write_bytes(subprocess.check_output(['node', '--input-type=module', '-e', SELECT], cwd=PROJECT))
        # Supply the same resources Bundle.main would resolve in the app.
        resources = host / 'Resources.swift'
        resources.write_text('import Foundation\nextension Bundle { static let module = Bundle.main }\n')
        for item in (CORE / 'Resources/PracticeSyllableTables.json',
                     APP / 'Content/PracticeDialogue.json', APP / 'Audio/R-sound.wav'):
            (host / item.name).symlink_to(item)
        swift = ['swiftc', '-Xfrontend', '-disable-sandbox', '-module-cache-path', host / 'module-cache', '-j', '3']
        subprocess.run([*swift, '-O', '-enable-testing', '-emit-module', '-module-name', 'SonaSpeechCore',
                        '-emit-module-path', host / 'SonaSpeechCore.swiftmodule',
                        '-emit-library', '-static', *sorted(CORE.glob('*.swift')), resources,
                        '-o', host / 'libSonaSpeechCore.a'], check=True)
        # Compile the actual iOS analyser against the fake input source. The
        # native AVAudioEngine and iOS-only APIs remain outside this test.
        apple = (CORE / 'ApplePracticeAudioDriver.swift').read_text()
        analyse = apple[apple.index('    private func analyse('):].split('\n}', 1)[0]
        family = (APP / 'Sources/NativeFamilyState.swift').read_text()
        selection = family[family.index('struct NativePracticeSelection:'):family.index('struct NativeRuleFields:')]
        source = host / 'ArcadeVoice.swift'
        source.write_text((TESTS / 'ArcadeVoiceChecks.swift').read_text().replace('// INSERT ANALYSER', analyse) + selection)
        program = host / 'arcade-voice'
        subprocess.run([*swift, '-I', host, '-L', host, '-lSonaSpeechCore',
                        *(APP / 'Sources' / (name + '.swift') for name in SOURCES), source,
                        '-o', program], check=True)
        return subprocess.run([program, fixtures], timeout=150).returncode


if __name__ == '__main__':
    sys.exit(main())
