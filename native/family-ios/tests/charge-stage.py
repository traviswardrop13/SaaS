"""The live game entry must use its real practice controller and packaged scene."""
from pathlib import Path
import sys
root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
sources = root / "SonaNativePreview/Sources"
view = (sources / "GuidedPracticeView.swift").read_text()
assert 'ArcadeChargeScene(' in view, "The six Arcade entries still show the generic Practice card"
for path in sources.glob('*.swift'):
    text = path.read_text()
    assert 'Grown-ups: audio is never uploaded or saved.' not in text and 'Text(model.selection.microphonePromise)' not in text, path
stage = (sources / 'ArcadeChargeScene.swift').read_text()
for name in ('orchard-game', 'sprint-lane', 'moon-village', 'piano-stage', 'glide-countryside', 'game/rise-garden',
             'painted-wood-ivory', 'balloon-practice-v2', 'fruit-watermelon', 'fruit-grapes', 'fruit-orange', 'fruit-strawberry', 'fruit-lemon'):
    assert name in stage and (root / 'Artwork/crafted' / (name+'.webp')).stat().st_size > 100, name
for binding in ('reps: model.reps', 'total: model.requiredReps', 'model.startAfterConsent()', 'model.replay(slow: false)', 'model.replay(slow: true)', 'model.retryQuietAfterTap()', 'model.pause()'):
    assert binding in view, binding
assert '.advance(' not in stage and 'Timer.publish' not in stage
for screen in ('GuidedPracticeView', 'GameSpeechGateView', 'NativeFeedRound'):
    text = (sources / (screen + '.swift')).read_text()
    assert '.onAppear' in text and 'scenePhase == .active' in text
    assert not any(x in text for x in ('"guided-start"', '"game-speech-start"', '"native-feed-start"'))
    assert 'phase == .active && model.' in text and '== .ready { model.start' in text
print('All six native charge scenes use the packaged illustrations and live rep counts. Speech controls retained.')
