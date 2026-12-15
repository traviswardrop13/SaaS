# Sona Family for iOS

This project combines the shorter six-question setup, the 1.0.18 game fixes, Voice Powers, and the Sona Studio creator. It includes the family iPhone and iPad app and a separate Mac workshop for reviewing activities.

## Try it in Debug

Open `SonaNativePreview.xcodeproj` and run the SonaNativePreview scheme on an iPhone simulator. Use a fictional age-seven profile with R selected.

1. In setup, check that families can choose session length without a question about days per week. An older draft on the retired question resumes at the next step.
2. Under **Games**, tap **Voice powers** to see how an earned power changes each game. Try Fruit Slice or Feed Echo. The [power guide](Review/Power-guide.md) covers 25 games and 14 adventures. Normal access rules still apply. The standalone Powers simulator's all-access fixture lives only in the tests.
3. Open **Grown-ups → Practice → Sona Studio → From scratch → Imagine a game or book**. Try “Make a dinosaur race in space,” then “Make round two a swipe.” Review the result, save it, and return to Games to see the child's shelf. See the [creator guide](STUDIO-WORLDS.md) and [Imagine walkthrough](Review/IMAGINE.md).

## Release settings

Debug uses the Sona Worlds review identifier. The default Release configuration keeps the existing family identifier, automatic signing and version 1.0.18 (15). Select an unused build number before an App Store upload. Studio stays excluded from default Release. Hosted generation and creator sales are off. The existing family access, purchase, speech and repetition rules still apply. A voice power never adds a second practice record.

## Repeat the offline review

Use a Mac with Xcode and its command line tools, Python 3.9 or newer, Pillow and Node.js. Run the following commands from this folder. Each runner reports failures with a nonzero exit code.

```sh
python3 tests/check-games.py
python3 tests/guide-snapshot.py
python3 tests/voice-fruit-frame.py
python3 tests/render-games.py --powered
python3 tests/render-games.py --powered --simple
bash tests/run-studio.sh
for module in modules/Sona*; do
    swift test --package-path "$module" || exit 1
done
```

The Studio browser checks use the web project at the repository root. To run them from a standalone copy, point `SONA_STUDIO_WEB` at the paired web checkout.

The game checks compile Swift controllers or extract the actual gesture and motion methods for a deterministic host. They supply audio frames, recognition results, clocks, touches and storage. The two render passes use macOS SwiftUI, local artwork and stand-ins for some controls. They also check the visible height of the Robot Builder power button. A separate run of any individual game check can take a previous project path as its first argument. The render script takes --project for that comparison.

## What still needs a device

- Verify permission denial, recovery, backgrounding during a word and switching audio routes. A child should have to resume listening explicitly. A turn must never charge twice.
- With a consenting adult present, compare quiet, room noise, a held sound, an unrelated word and the target spoken naturally. Check the game and the on-device practice history separately. Keep the comparison on the phone.
- Check tapping, swiping, haptics, speaker level, frame rate and VoiceOver. Repeat on the smallest supported phone and on an iPad after rotation.
- All six guided openings in the tested R profile ask for five attempts. One accepted sound can start play when 20 seconds of listening expires. No input stays locked. Review that existing behavior with Rachel before changing it.
