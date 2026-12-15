# Sona Family for iOS

This project combines the shorter six-question setup, the 1.0.18 game fixes, Voice Powers, and the Sona Studio creator. It includes the family iPhone and iPad app and a separate Mac workshop for reviewing activities.

## Try it in Debug

Open `SonaNativePreview.xcodeproj` and run the SonaNativePreview scheme on an iPhone simulator. Use a fictional age-seven profile with R selected.

1. In setup, check that families can choose session length without a question about days per week. An older draft on the retired question resumes at the next step.
2. Under **Games**, tap **Voice powers** to see how an earned power changes each game. Try Fruit Slice or Feed Echo. The [power guide](Review/Power-guide.md) covers 25 games and 14 adventures. Normal access rules still apply. The standalone Powers simulator's all-access fixture lives only in the tests.
3. Open **Grown-ups → Sona Studio → From scratch → More ways to create → Offline builder**. Try “Make a dinosaur race in space,” then “Make round two a swipe.” Review the result, save it, and return to Games to see the child's shelf. See the [creator guide](STUDIO-WORLDS.md) and [Imagine walkthrough](Review/IMAGINE.md).

## Release settings

The follow-up release is 1.0.19 (18). It uses the existing family identifier and automatic signing. Release includes Studio, independent Studio purchase verification, and Journeys. Debug uses the Sona Worlds review identifier. The release app does not contain the review-only entitlement shortcuts.

### Family subscription plans

The Swift paywall reads the separate RevenueCat offering `family_annual_weekly`. Keep the default offering available for older builds. Both packages grant `full`. The yearly plan is selected first. The weekly choice appears below it when available. Both use localized Apple prices, with no introductory offer or trial reminders. Studio creation requires its own access.

The local StoreKit configuration `tests/Sona Annual Weekly.storekit` also contains the older monthly trial and lifetime products for regression testing. It is separate from the synced catalog and is not included in the release. Verify both selections, the first charge, renewal period and Restore Purchases in the Apple sandbox before release. The weekly subscription needs its own review screenshot and approval.

### Test an original activity

1. Open **Grown-ups → Sona Studio → From scratch** with a verified creator subscription in the test environment. Select Game, R and four rounds. Type or dictate “Build a race where a dinosaur delivers packages to planets.”
2. Choose **Review idea**. Review the outgoing brief before choosing online creation. On supported devices you can choose on-device creation instead. Verify that a failed request preserves the draft and never switches providers.
3. Play each round, choose round two and request “Rescue a stranded robot by dragging it into the ship.” Verify that only that round changes. Review all rounds again and save. Try **Revise a copy** to preserve the saved game.
4. Start a Storybook with the same interests. Read both endings, revise one page, and verify the rest of the story is intact. Repeat with two fictional profiles and check that each saved item appears only for its owner.
5. From the clinician dashboard, send an adult-reviewed activity to one fictional family. Verify that the assigned family can play it with no Studio subscription. Check that neither a sibling nor a different login can open it. Revoke the activity and check the shelf again.

The build flags do not grant a subscription or activate a paid provider. See [Studio setup](../../STUDIO.md) and [writing service](../../ORIGINALS-API.md) for the store product, receipt verification, provider budget and availability checks. The existing speech and repetition rules apply. A voice power never adds a second practice record.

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
