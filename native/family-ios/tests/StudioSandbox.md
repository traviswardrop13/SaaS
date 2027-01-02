# Test Sona Premium creation on an isolated iPhone

The ordinary release connects to Sona’s live server. Use this separate Xcode copy to test **parent Studio creation** with Apple sandbox transactions. Running the preparation script makes no network calls and changes no checkout files. It creates no accounts, DNS records, subscriptions or keys.

## Before testing

- Use a dedicated iOS 16 or newer test device and a sandbox tester. The copy needs Sona’s real bundle identifier to reach the correct product. Installing it on a family phone could replace the live app and reuse its data.
- Set up a private nonproduction deployment at `https://studio-staging.speaksona.com` with a valid certificate, direct access to `/api/studio` without redirects, an isolated data store, a separate provider budget and the [server settings](../../../ORIGINALS-API.md). Use `SONA_STUDIO_APPLE_SANDBOX=1` there only. Production must keep rejecting sandbox transactions.
- Verify the ordinary annual and monthly Premium products in the family storefront. Confirm that staging reports a ready writer for the full entitlement. A sandbox subscription can trigger **real paid AI calls**. Use fictional content and get a spend limit before sending a prompt.
- Only Studio’s writer availability check and parent creation requests go to staging. The generated app blocks Studio family requests. Other parts of the app still use their normal services. Use only sandbox purchases and fictional profiles.

## Run the test

From `native/family-ios`, run these commands.

```sh
python3 tests/check-studio-premium.py
python3 tests/check-studio-sandbox.py
python3 tests/prepare-studio-sandbox.py
```

Open the printed project path in Xcode. Use **Run** on the test device and confirm the app is called **Sona Sandbox**. Keep the scheme’s StoreKit Configuration set to **None**. Local StoreKit fixture transactions cannot authorize hosted writing. The test scheme omits Archive and the generated copy rejects install/archive builds.

1. Open **Grown-ups → Sona Studio** and tap **View Premium plans or restore**. Verify the annual plan is selected, the monthly plan appears below it and only monthly can show a trial. Stop if Apple’s purchase sheet does not identify the sandbox. After purchase or restore, dismiss the family storefront and check that the editor opens automatically. An unavailable or unverified sandbox app transaction keeps online writing hidden.
2. With an approved AI budget, try a four-round game and a branching book. Revise one scene, review the result and save it. Choose online writing in **From scratch**. While offline, confirm on-device drafts still work. In **Guided**, confirm that catalog and on-device AI drafts never trigger a hosted generation. Verify the staging counters with no logging of request bodies or receipts.
3. Verify that an expired or refunded sandbox subscription blocks new drafts when it was the only Premium grant. Confirm an active legacy monthly or lifetime purchase also opens the editor. Non-Apple Premium grants enable on-device creation only. Test shared activities separately in the ordinary family workflow.
4. Close the sandbox project. Keep the original project for distribution. This check does not enable TestFlight or App Review sandbox purchases against production.

## Check built-in titles

Run \`python3 tests/check-studio-catalog-routing.py\` and \`bash tests/run-studio-release.sh\` for the offline checks. On the isolated iPhone, use a fictional profile with an active initial R sound and access to the two titles below.

1. In Games tap **Rise Up**. Check that the original opens directly. Return, press and hold the card and choose **Customize in Studio**. Also try the named VoiceOver action. A wrong code and closing the check must leave the shelf and progress unchanged. Reopen and complete the grown-ups check.
2. Confirm the draft starts with the balloon and shield idea and R. Type an extra detail and switch from **Dinosaur rescue** to **Underwater**. Only the theme should change. Open **Review idea**, cancel and confirm the text is still editable. These steps should spend no generation.
3. With the test subscription and budget above, generate a draft. Check how the requested theme affects the actual moves and art. Revise a round. Try every round before saving, then reopen it under **Made for you**. Confirm the original still opens with its original controls.
4. Repeat in Books for **Rabbit and the Rocket**. Review both paths. Leave the last page unchecked and verify saving stays disabled until the review is complete. Reopen the saved story after restarting the app. A second profile must have its own shelf.
5. On each saved activity, check that silence earns no practice credit. Try the requested word and verify ordinary practice resumes. The parent's preview must earn no credit. Check VoiceOver, large text, a narrow phone and the return from background. The app must repeat the grown-ups check after backgrounding.
6. Confirm locked, unreleased and out-of-season titles have no shortcut. Check a game and a read-along under **Found adventures**. The read-along should start a branching book only for the matching sound.

Before release, have Rachel review the generated language and the way existing sound and word-position rules apply to these new versions.
