"""The live game entry must use its real practice controller and packaged scene."""
from pathlib import Path
import sys
root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
sources = root / "SonaNativePreview/Sources"
view = (sources / "GuidedPracticeView.swift").read_text()
assert 'ArcadeChargeScene(' in view, "The twelve Arcade entries still show the generic Practice card"
for path in sources.glob('*.swift'):
    text = path.read_text()
    assert 'Grown-ups: audio is never uploaded or saved.' not in text and 'Text(model.selection.microphonePromise)' not in text, path
stage = (sources / 'ArcadeChargeScene.swift').read_text()
assert 'UP NEXT' not in stage, 'Redundant card during handoff'
assert 'FruitOrchardBackdrop()' in (sources / 'FruitSliceView.swift').read_text()
# The charge-up is the website's: a big Echo over five places that fill.
assert 'bigEcho(' in stage and '"orchard-game"' in stage
orchard = stage.split('struct FruitOrchardBackdrop:', 1)[1]
assert 'NativeSetupArtworkLoader.image(' in orchard, 'The basket and live board should use the same painted scene'
assert any(name in orchard and (root / 'Artwork/crafted' / (name+'.webp')).is_file()
           for name in ('fruit-market-v3','orchard-game'))
for game in ('glide', 'rise', 'sprint', 'tiles', 'slice', 'dino', 'bubbles', 'feed', 'soccer', 'hoops', 'stack', 'train'):
    assert 'case .' + game + ':' in stage, game
for image in ('flying-rise-balloon', 'flying-shield'):
    assert image in stage and (root / 'SonaNativePreview/Assets.xcassets' / (image + '.imageset')).is_dir(), image
for name in ('sprint-lane', 'piano-stage', 'glide-countryside', 'game/rise-garden', 'game/dino-site', 'game/dino-sand',
             'painted-wood-ivory', 'balloon-practice-v2', 'fox-runner', 'fruit-watermelon', 'fruit-grapes', 'fruit-orange', 'fruit-strawberry', 'fruit-lemon', 'game/bubbles-sky', 'picnic-game', 'game/soccer-stadium', 'game/hoops-gym',
             'stack-workshop-v3', 'game/train-countryside-v1', 'game/train-engine-coach-v1',
             'game/bubble', 'game/ball', 'game/soccer-ball'):
    assert name in stage and (root / 'Artwork/crafted' / (name+'.webp')).stat().st_size > 100, name
for binding in ('reps: model.reps', 'total: model.requiredReps', 'model.startAfterConsent()', 'model.replay(slow: false)', 'model.replay(slow: true)', 'model.retryQuietAfterTap()', 'model.pause()'):
    assert binding in view, binding
assert '.advance(' not in stage and 'Timer.publish' not in stage
for screen in ('GuidedPracticeView', 'GameSpeechGateView', 'NativeFeedRound'):
    text = (sources / (screen + '.swift')).read_text()
    assert '.onAppear' in text and 'scenePhase == .active' in text
    assert not any(x in text for x in ('"guided-start"', '"game-speech-start"', '"native-feed-start"'))
    assert 'phase == .active && model.' in text and '== .ready { model.start' in text
print('All twelve native charge scenes use the packaged illustrations and live rep counts. Speech controls retained.')
