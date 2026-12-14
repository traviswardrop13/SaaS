# Test Studio purchases on an isolated iPhone

The ordinary release connects to Sona’s live server. Use this separate Xcode copy to test **parent Studio creation** with Apple sandbox transactions. Running the preparation script makes no network calls and changes no checkout files. It creates no accounts, DNS records, subscriptions or keys.

## Before testing

- Use a dedicated iOS 16 or newer test device and a sandbox tester. The copy needs Sona’s real bundle identifier to reach the correct product. Installing it on a family phone could replace the live app and reuse its data.
- Set up a private nonproduction deployment at `https://studio-staging.speaksona.com` with a valid certificate, direct access to `/api/studio` without redirects, an isolated data store, a separate provider budget and the [server settings](../../../ORIGINALS-API.md). Use `SONA_STUDIO_APPLE_SANDBOX=1` there only. Production must keep rejecting sandbox transactions.
- Verify the sandbox product and the RevenueCat Studio offering. Enable the staging sales switch only with approval. A sandbox subscription can trigger **real paid AI calls**. Use fictional content and get a spend limit before sending a prompt.
- Only Studio’s offer check and parent creation requests go to staging. The generated app blocks Studio family requests. Other parts of the app still use their normal services. Avoid real logins, ordinary family purchases and real child profiles.

## Run the test

From `native/family-ios`, run both commands.

```sh
python3 tests/check-studio-sandbox.py
python3 tests/prepare-studio-sandbox.py
```

Open the printed project path in Xcode. Use **Run** on the test device and confirm the app is called **Sona Sandbox**. Keep the scheme’s StoreKit Configuration set to **None**. Local StoreKit fixture transactions cannot authorize hosted writing. The test scheme omits Archive and the generated copy rejects install/archive builds.

1. Open **Grown-ups → Sona Studio**. Verify the sandbox offer, purchase and restore. Stop if Apple’s purchase sheet does not identify the sandbox. An unavailable or unverified sandbox app transaction keeps the offer hidden.
2. With an approved AI budget, try a four-round game and a branching book. Revise one scene, review the result and save it. Try a guided activity as well. Verify the staging counters with no logging of request bodies or receipts.
3. Verify an expired sandbox subscription blocks new drafts. Test shared activities separately in the ordinary family workflow.
4. Close the sandbox project. Keep the original project for distribution. This check does not enable TestFlight or App Review sandbox purchases against production.
