# Sona Family for iOS

This project contains the Swift family app for iPhone and iPad, Sona Studio, and a separate Mac workshop. The daily arcade is local to each player on a device.

## Try it in Debug

Open `SonaNativePreview.xcodeproj` and run the SonaNativePreview scheme on an iPhone simulator. Use a fictional age-seven profile with R selected.

1. In setup, pick a sound. Check the optional Fruit Slice preview against the selected sound. Try slow motion, return to normal speed and skip the demo on a second visit. The preview never asks to listen or credits a rep. Confirm the game, book and optional routine match the plan.
2. Under **Games**, choose Flappy Glide, Sound Sprint, Piano Tiles, Fruit Slice, Rise Up or Dino Dig. Only eligible games appear. The other built-in IDs remain decodable for existing data. Family-made activities stay separate.
3. Give four distinct accepted reps and pause. Resume and give a fifth. The first move starts the run. In the five moving games, a new rep slows play before it gradually recovers. Keep moving to avoid losing hearts. In Dino Dig it widens the brush. Finish all eight discoveries.
4. Play again, charge and finish another run. The end screen shows one number: how many times the child said their sound, including the five from the charge. There is no leaderboard and no limit on tries. Games and books both count toward the days in a row on Home.
5. Open **Grown-ups → Sona Studio → From scratch → More ways to create → Offline builder**. Try “Make a dinosaur race in space,” then “Make round two a swipe.” Review the result, save it, and return to Games to see the child's shelf. See the [creator guide](STUDIO-WORLDS.md) and [Imagine walkthrough](Review/IMAGINE.md).

## Try Today's story

1. Tap the big card on Home. It opens one book from the child's own shelf, for the sound they practice. Echo reads each page, then asks "Can you say rabbit?", twice, at every age. Skip moves on. Close and reopen to come back to the same page. Progress stays separate for each profile.
2. After the last page, **Play!** opens a game as the prize: a whole ordinary run, with no charge-up. Leave before it and the card on Home becomes the game. Once a run ends, the card says "Come back tomorrow!".
3. The book changes at local midnight. Every book for the sound has a turn before one comes back. Eight sounds (P, M, N, T, D, V, J, voiced TH) have a single book, so theirs repeats every day until there are more.
4. Under **Grown-ups**, check active player, sounds, practice preferences, Premium, therapist access and help. Check longer text with a larger font size, including the player switcher, permission screens and delete confirmation.

## Release settings

The next release is 1.0.21 (25). The release before it is 1.0.20 (24), which took the AI builder (Studio) out of Release, see `Release.xcconfig`. It uses the existing family identifier and automatic signing. Release has no Studio shelf, so games and books saved in Studio by 1.0.19 or earlier do not open in it. Their files stay on the phone until that child is removed, which deletes them. Debug builds still include Studio. Debug uses the Sona Worlds review identifier. The release app does not contain the review-only entitlement shortcuts.

### Family subscription plans

The Swift paywall sells Yearly and Monthly. It reads both by product ID from the RevenueCat offerings that already exist (`default`, which holds Monthly, and `family_annual_weekly`), so no RevenueCat change is needed. Both grant `full`. Each new visit starts on Yearly, marked Best Offer and charged today. Monthly appears below it when available. A pending purchase keeps the selected product during refresh. Check that both choices fit without scrolling. The only text between the plans and **Start practicing!** is "No commitment · Cancel anytime", for both plans, in setup and outside it, whatever Apple says about the trial. Every price is Apple's localized one. Setup shows this same screen, with the first-session card (the child's name, sound and minutes) between the benefits and the plans.

Monthly shows its free trial only when Apple confirms this buyer can have it. Setup asks for that answer as it opens (and again on the Ready step if there was none) and keeps it in memory for the current owner. The paywall never waits for it: until Apple answers, Monthly shows its price and "Cancel anytime", with no trial and no claim about today's charge. A late answer updates the Monthly row, except during a purchase, a restore or a pending approval. An ineligible buyer sees that same row. Weekly (`com.speaksona.app.weekly`) is no longer sold here. Existing weekly subscribers keep access and can restore.

The trial reminder is asked about once, after Apple confirms a monthly trial: before the microphone step in setup, or behind the grown-ups check when the trial starts elsewhere. iOS asks for permission only when the parent taps **Turn on reminder**. The notification (`sona-trial-end`) shows 48 hours before the real end date. It does not turn on daily practice reminders. Accelerated sandbox and TestFlight trials are shorter than two days, so the question does not appear there; `python3 tests/trial-reminder.py` checks it with a fake phone. In builds that include Studio (Debug, or Release with its three flags added back), either plan and existing Premium grants enable creating and revising, and saved and therapist-assigned activities remain playable after Premium ends. The 1.0.20 Release has none of this.

The local StoreKit configuration `tests/Sona Annual Weekly.storekit` contains the yearly, monthly trial, weekly and lifetime products. It is separate from the synced catalog and is not included in the release. Verify both selections, the first charge, renewal period and Restore Purchases in the Apple sandbox before release. Check both an eligible and an already-used-trial Apple account.

### App Store review prompt

Sona asks for Apple's own review prompt once per install (`ReviewPromptGate`), one second after the results of the first finished game appear, won or lost, from Games or after Today's story. Leaving the results sooner asks nothing, and the next finished game tries again. Launches with `--picture` or `--demo-roster`, and XCTest, never ask. Apple decides whether the prompt appears, and never shows it in TestFlight. Nothing is counted. `python3 tests/review-prompt.py` checks the rule.

### Website access

Access restored with a website email is checked again at launch and when the app comes back to the front, at most once a day (`FamilyWebsiteAccessRefresher`). Lifetime access is never removed by this. A subscription, or an App Store plan past its end date, is turned off only after two clear "not active" answers at least three days apart, and never while a game, book or story is open. A failed or unclear reply changes nothing. Records saved by 1.0.19 have no type and are never removed; a successful answer gives them one. `python3 tests/website-recheck.py` checks the play rule, and the Storefront package tests the rest.

### Test an original activity

These steps need a build that includes Studio. Release has not since 1.0.20.

1. Open **Games → Create a game** or **Books → Create a book**. Pass the adult check. On a locked profile, buy or restore Premium in the sandbox and confirm the original format is still selected. Check that an expired subscription cannot create or save.
2. Select R, enter “A dinosaur race in space” and choose **Review idea → Build offline**. Review all four rounds, then request “Make round two a swipe.” Save, restart and use **Revise a copy**. Check that the first game still plays and neither version appears under a sibling. Only the approved project and its fixed design choices should be in the local archive.
3. Make a book using “A stranded humpback beneath the waves.” Preview both branches, save, then read both endings. Check the same practice words on both paths. An offline draft uses the illustrated cast, supported settings and moves. The device uses English word vectors when installed to match new vocabulary to those choices.
4. On an iPhone with Apple Intelligence ready for English, select **Create on this device** from the review screen. Ask for four original rounds or a four-page story and then revise one round or page. Verify that a failed request preserves the draft and never switches providers. The optional online writer appears only with a current production Apple purchase and a configured endpoint. It requires separate consent before sending an idea.
5. From the clinician dashboard, send an adult-reviewed activity to one fictional family. Verify that the assigned family can play it without Premium. Check that neither a sibling nor a different login can open it. Revoke the activity and check the shelf again.

The build flags do not grant a subscription or activate a paid provider. See [Studio setup](../../STUDIO.md) and [writing service](../../ORIGINALS-API.md) for the store product, receipt verification, provider budget and availability checks. The existing speech and repetition rules apply. A voice power never adds a second practice record.

## Repeat the offline review

Use a Mac with Xcode and its command line tools, Python 3.9 or newer, Pillow and Node.js. Run the following commands from this folder. Each runner reports failures with a nonzero exit code.

```sh
python3 tests/check-games.py
python3 tests/render-daily-home.py
python3 tests/daily-story.py
python3 tests/review-prompt.py
python3 tests/guide-snapshot.py
python3 tests/voice-fruit-frame.py
python3 tests/render-games.py --powered
python3 tests/render-games.py --powered --simple
bash tests/run-studio.sh
python3 tests/check-studio-premium.py
python3 tests/check-studio-catalog-routing.py
python3 tests/test-imagine-model.py
for module in modules/Sona*; do
    swift test --package-path "$module" || exit 1
done
```

The Studio browser checks use the web project at the repository root. To run them from a standalone copy, point `SONA_STUDIO_WEB` at the paired web checkout.

The game checks compile Swift controllers or extract the actual gesture and motion methods for a deterministic host. They supply audio frames, recognition results, clocks, touches and storage. The render passes use macOS SwiftUI, local artwork and stand-ins for some controls. They also check the visible height of the Robot Builder power button. A separate run of any individual game check can take a previous project path as its first argument. The render script takes --project for that comparison.

## Anonymous usage counts

The app sends allow-listed counts to `https://app.speaksona.com/api/track`. The server forwards them to PostHog. The phone does not load PostHog, does not record the screen, and does not send a child's name, age, email, free text, audio, transcript or practice word. The identifier is a random value minted on the phone. Only a real App Store install marks `environment` as `production`. Debug, simulator, development-signed and TestFlight builds mark `debug`: Apple names their receipt `sandboxReceipt`, and the App Store's `receipt`. `python3 tests/analytics-environment.py` checks this. Native events carry `platform` = `ios-native` and `source` = `family-ios`. A failed count never blocks setup or play.

The plan screen also counts, once per visit, that the paywall was shown, which plans the storefront loaded, which plan was selected, that the paywall was dismissed, that a purchase started, and that a purchase completed. Those counts carry the plan (`annual`, `weekly`, `monthly`, `lifetime`), the price the storefront loaded, and whether that plan had a free trial. `trial` is `free` only when Apple has confirmed the free days for this buyer, and `none` when the buyer is charged today or Apple has not answered. A completed purchase is counted when Apple confirms the sale, never for Restore, a cancellation or a purchase waiting for approval. The trial reminder question after the sale is not counted. `python3 tests/paywall-analytics.py` checks this with a fake store and sends nothing. They never carry a receipt, transaction or customer id.

## What still needs a device

- Verify permission denial, recovery, backgrounding during a word and switching audio routes. A child should have to resume listening explicitly. A turn must never charge twice.
- With a consenting adult present, compare quiet, room noise, a held sound, an unrelated word and the target spoken naturally. Check the game and the on-device practice history separately. Keep the comparison on the phone.
- Check tapping, swiping, haptics, speaker level, frame rate and VoiceOver. Repeat on the smallest supported phone and on an iPad after rotation.
- Check all six guided openings. Silence and expiry at fewer than five accepted reps must keep the child on the charging screen with progress preserved. Confirm an interruption at the fifth rep results in a single launch and a single write.
