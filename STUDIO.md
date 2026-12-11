# Sona Studio

Review candidate for the clinician dashboard, family API and iPhone creator. All server routes are off by default. No existing tiers change. Family access to a shared activity does not require a Studio purchase. Creating a new activity uses a separate permission.

## Review the flow

- A parent opens Grown-ups → Practice → Sona Studio in the matching iPhone Debug project. They type or dictate an idea, check the activity, revise and save it. Try “Make a four-turn matching game about rockets and lightning for the R sound” followed by “Make it a silly book.” Try changing children and returning to the original child.
- A clinician opens Sona Studio next to a new family login or from the linked child's dashboard. Check the recipient and target, review every page or turn, then send. Try a second login, revocation, and a password reset using synthetic accounts. The first family must never see another login’s work. Existing installs may need to sign in again for a bound ticket.
- The family's Games and Books tabs show compatible items under Made for you. An active practice focus and specific assignments take priority. Linked items refresh on app activation and tab changes. Family progress sharing remains a separate choice. A fresh sync needs network access.
- Ask Rachel to check sound selection, word positions and homework handling, the generated text and the silent, skipped and voiced flows on iPhone before release. Check older phones, VoiceOver, text size, offline recovery, local dictation and denied permissions.

## What the model receives

The same parser and catalog run in the dashboard and iOS. They turn a message into one to five interests, a target, length, tone, format, game mode and revision number. A named character can map to a broad interest such as lightning. Unrecognized details cannot reach the writer. The model receives these preferences, permissible words, settings and an original animal hero. The server never sends family identifiers, speech audio, login details, homework records or raw chat to the model.

The writer returns plain structured story text for four or six turns. The server checks vocabulary, text and assets, then requests a second safety review. The adult sees the draft before saving or sharing. Failed reviews, missing AI configuration or exhausted AI budgets use the labeled guided version. It uses one original manuscript for each of 18 initial sounds and artwork from Sona’s catalog. The 84 themes, three puzzle modes and book reader are constrained choices. The model cannot supply scripts or arbitrary media.

Parent creations stay on the device, up to 16 per child. Shared activities are held separately from progress, up to eight per family login. Draft proofs last 30 minutes. Unclaimed shares follow invite expiry. Claimed shelves have a 150-day lifetime on claim or write, subject to the underlying login and account. Revocation and deletion remain available when creation access lapses.

## Configuration for a separate test environment

1. Use an isolated roster and KV store, a private SLP_AUTH_SECRET, and SONA_STUDIO_ENABLED=1. Keep real child records out of testing. Use the existing KV_REST_API_URL and KV_REST_API_TOKEN or Upstash equivalents. The dashboard uses its existing authentication and ordinary plan checks.
2. For a test clinician, grant the extra permission using SONA_STUDIO_CLINICIANS with comma-separated test account emails. Clear manual grants before launch. For subscriptions, STRIPE_PRICE_ID_SLP_STUDIO must identify a distinct recurring monthly item on the clinician's active Pro subscription. No SLP amount, purchase page, invoice or automatic upgrade is created. Decide pricing and configure checkout before selling it.
3. Set ANTHROPIC_API_KEY and SONA_STUDIO_MODEL on the server only. Both generation and review share the attempt budget. Defaults are 12 attempts per creator per hour and 250 globally per day. SONA_STUDIO_HOURLY and SONA_STUDIO_DAILY override those counts. Check real drafts, provider retention settings, latency, costs, safety refusals and fallback behavior in staging.
4. Parent pricing is intended to be USD 20 per month. Confirm the exact App Store price, subscription group 22245134, app ID 6785755867 and bundle com.speaksona.app before provisioning com.speaksona.app.studio.monthly as an upgrade. Configure the monthly RevenueCat package in the studio offering and include existing full family access. The client shows Apple's localized price. The server requires an active signed Apple transaction and current subscription status.
5. Server-only Apple configuration uses SONA_STUDIO_APPLE_ROOTS (comma-separated base64 DER trust roots), SONA_STUDIO_APPLE_ISSUER_ID, SONA_STUDIO_APPLE_KEY_ID and SONA_STUDIO_APPLE_PRIVATE_KEY (PEM). Use SONA_STUDIO_APPLE_SANDBOX=1 only in isolated nonproduction. Do not commit any credentials.
6. Debug uses guided local creation. Release omits Studio unless SONA_STUDIO is set. Add SONA_STUDIO_SALES only for a signed sales test with configured products. Both StudioAPI and StudioPurchase point to app.speaksona.com by default. Use a staging host consistently for the app and all login and sharing requests before integrated testing. Verify upgrade, cancellation, restore, refund, failed verification, parental approval and expired subscription behavior. Leave production off pending review.

## Verification

Run the focused checks below. They use synthetic inputs and mock billing and AI providers. A new activity must be valid for both platforms. Keep public/studio-brief.js and public/studio-catalog.json byte-identical to StudioBrief.txt and StudioCatalog.json in the iPhone project's Content directory.

```sh
node tests/studiotest.mjs
node tests/studioSharingtest.mjs
node tests/studioAccesstest.mjs
node tests/studioDashboardtest.mjs
node tests/syntaxtest.mjs
npx tsc --noEmit -p tsconfig.json
npm run build
```

Run the complete node tests/run-all.mjs battery before pushing. The focused checks do not establish production readiness. Follow the project's clinical and release approvals.
