# Sona Studio · Adventure worlds

Review candidate for the clinician dashboard, family API and iPhone creator. All server routes are off by default. No existing tiers change. Family access to a shared activity does not require a Studio purchase. Creating a new activity uses a separate permission.

## Imagine

[Imagine for clinicians](IMAGINE.md) adds a conversational editor with a local vocabulary and a private signed preview. It works independently of the hosted writer. Enable it only in a test environment with matching family app support.

## Create from scratch

[Original activities](ORIGINALS-API.md) are the primary authoring workflow for entitled adults when configured. The model writes event rules, layered drawings and story scenes. Revisions carry the approved manuscript forward. Only the bundled interpreter runs. The selected practice sound and approved word list are shared with the app. A rejected project stays rejected. Switching to Guided is an explicit choice.

The iOS Debug build includes direct editing of three authored projects. Live parent generation needs the subscription build, Apple verification, an enabled server and valid price and budget settings. The server withholds the new purchase offer when metered creation is unconfigured. Playing a saved clinician assignment never uses a creator entitlement or a generation call.

## Guided activities

Adults combine four or six stops into one adventure. They can pick the order, hero, ride, colors, mood and mission. The director fills open slots. The 22 boards cover cooking, gardening, pet care, fishing, baking, volleyball, bowling, mini golf, skateboarding, hoops, cranes, fossils, circuits, music, sailing, building, coloring, tracing, racing, matching, patterns and finding pictures. A repeated coloring stop gets its own canvas. Later driving games use the first painted vehicle.

Goal, obstacle and prize settings apply where the board supports them. Easy games use fewer actions and suppress obstacles. Each practice turn uses the app’s normal spoken-word gate. Looking at the map, drawing, completing a puzzle or watching an animation cannot award a speech rep.

A book branches after page two. The two paths use the same practice words in the same order. The guided writer has two original plots for each of 18 initial sounds. The child’s island grows with accepted practice and includes three bonus games that do not record practice.

Families can also make an independent coloring album, vehicle workshop, race, trail game, picture book or one of the three original puzzle formats. A saved creation can seed a new edition without overwriting the original. Parent artwork and stickers persist in the device’s child-scoped library. Art for a therapist’s shared world stays in memory and clears when access changes. No drawing data is included in a sharing or generation request.

## Review the flow

- A parent opens Grown-ups → Practice → Sona Studio → From scratch in the iPhone Debug project. Try a local example, edit a game rule, play through the program and review each scene before saving. Typing or dictating a new idea previews the outgoing request. Switch to Guided for local planning. Try “Make a four-stop rocket adventure with space and dinosaurs for the R sound” followed by “Make it a train delivery with a fox pilot.” Paint a few parts, add a sticker and check the same ride at the final stop. Try “Make it a coloring book” and check the gallery. Try changing children and returning to the original child.
- A clinician opens Sona Studio next to a new family login or from the linked child's dashboard. Check the recipient and target, review every page or turn, then send. Try a second login, revocation, and a password reset using synthetic accounts. The first family must never see another login’s work. Existing installs may need to sign in again for a bound ticket.
- The family's Games and Books tabs show compatible items under Made for you. An active practice focus and specific assignments take priority. Linked items refresh on app activation and tab changes. Family progress sharing remains a separate choice. A fresh sync needs network access.
- Ask Rachel to check sound selection, word positions and homework handling, the generated text and the silent, skipped and voiced flows on iPhone before release. Check older phones, VoiceOver, text size, offline recovery, local dictation and denied permissions.

For a one-to-five-day caseload plan, use Weekly Copilot. See [the walkthrough](STUDIO-COPILOT.md) for the offline review, adult sign-off and shelf capacity behavior. An opaque login binding blocks access to a replacement family from a stale tab. Publishing puts each approved activity on the shelf immediately. Dates are a printable schedule.

## What the model receives

In From scratch, the writer sees a reviewed adult idea, format, approved words, length, and, for revisions, a previously reviewed manuscript. The writer supplies the complete program and artwork for each game scene or book page. The server validates the program, checks for a winning route in each game, and requests an independent model review before the adult preview. This path never calls the guided planner or switches to a guided draft. See [the service guide](ORIGINALS-API.md) for costs, private staging and privacy boundaries.

### Guided mode

The same parser and catalog run in the dashboard and iOS. They turn a message into one to five interests, a target, length, tone, format, game mode and revision number. Worlds, coloring, trails, races and workshops also accept a validated design with one of six vehicles, four palettes, three challenge levels, three missions and an optional hero override. A named character can map to a broad interest such as lightning. Unrecognized details cannot reach the writer. The model receives these preferences, permissible words, settings and an original animal hero. The server never sends family identifiers, speech audio, login details, homework records or raw chat to the model.

The writer returns plain structured story text for four or six turns. The server checks vocabulary, text and assets, then requests a second safety review. The adult sees the draft before saving or sharing. Failed reviews, missing AI configuration or exhausted AI budgets use the labeled guided version. It uses 36 original branching manuscripts across 18 initial sounds and artwork from Sona’s catalog. The 84 themes, 18 original vector pictures with 312 paintable parts, activities, and narration are constrained choices. The writer receives the suggested route, required starting games and any chosen rules. It can fill open slots, set allowed game parameters and select scenes. The server validates the word bank, page text, both endings, adult choices and every game field. Random level seeds and identifiers are assigned by the server. The approved mechanics come from the installed player. Children can choose a sticker for an interest even when a dedicated illustration for that theme is unavailable. The model cannot supply scripts or arbitrary media.

Parent creations stay on the device, up to 16 per child. Shared activities are held separately from progress, up to eight per family login. Draft proofs last 30 minutes. Unclaimed shares follow invite expiry. Claimed shelves have a 150-day lifetime on claim or write, subject to the underlying login and account. Revocation and deletion remain available when creation access lapses.

## Configuration for a separate test environment

1. Use an isolated roster and KV store, a private SLP_AUTH_SECRET, and SONA_STUDIO_ENABLED=1. Keep real child records out of testing. Use the existing KV_REST_API_URL and KV_REST_API_TOKEN or Upstash equivalents. The dashboard uses its existing authentication and ordinary plan checks.
2. For a test clinician, grant the extra permission using SONA_STUDIO_CLINICIANS with comma-separated test account emails. Clear manual grants before launch. For subscriptions, STRIPE_PRICE_ID_SLP_STUDIO must identify a distinct recurring monthly item on the clinician's active Pro subscription. No SLP amount, purchase page, invoice or automatic upgrade is created. Decide pricing and configure checkout before selling it.
3. Set ANTHROPIC_API_KEY and SONA_STUDIO_MODEL on the server only. Both generation and review share the attempt budget. Defaults are 12 attempts per creator per hour and 250 globally per day. SONA_STUDIO_HOURLY and SONA_STUDIO_DAILY override those counts. Check real drafts, provider retention settings, latency, costs, safety refusals and fallback behavior in staging.
4. Parent pricing is intended to be USD 20 per month. Confirm the exact App Store price, subscription group 22245134, app ID 6785755867 and bundle com.speaksona.app before provisioning com.speaksona.app.studio.monthly as an upgrade. Configure the monthly RevenueCat package in the studio offering and include existing full family access. The client shows Apple's localized price. The server requires an active signed Apple transaction and current subscription status.
5. Server-only Apple configuration uses SONA_STUDIO_APPLE_ROOTS (comma-separated base64 DER trust roots), SONA_STUDIO_APPLE_ISSUER_ID, SONA_STUDIO_APPLE_KEY_ID and SONA_STUDIO_APPLE_PRIVATE_KEY (PEM). Use SONA_STUDIO_APPLE_SANDBOX=1 only in isolated nonproduction. Do not commit any credentials.
6. The iOS Debug review offers on-device AI where available and guided local creation elsewhere. Release omits Studio unless SONA_STUDIO is set. Add SONA_STUDIO_SALES only for a signed sales test with configured products. Both StudioAPI and StudioPurchase point to app.speaksona.com by default. Use a staging host consistently for the app and all login and sharing requests before integrated testing. Verify upgrade, cancellation, restore, refund, failed verification, parental approval and expired subscription behavior. Leave production off pending review.

## Verification

Run the focused checks below. They use synthetic inputs and mock billing and AI providers. A new activity must be valid for both platforms. Keep public/studio-brief.js, public/studio-catalog.json and public/studio-art.json byte-identical to StudioBrief.txt, StudioCatalog.json and StudioArt.json in the iPhone project's Content directory.

```sh
node tests/studioScripttest.mjs
node tests/studioOriginalApitest.mjs
node tests/studioOriginalDashboardtest.mjs
node tests/studioCoststest.mjs
node tests/studioAuthortest.mjs
node tests/studiotest.mjs
node tests/studioBlueprinttest.mjs
node tests/studioCopilottest.mjs
node tests/studioWorldGuidedtest.mjs
node tests/studioSharingtest.mjs
node tests/studioAccesstest.mjs
node tests/studioDashboardtest.mjs
node tests/syntaxtest.mjs
npx tsc --noEmit -p tsconfig.json
npm run build
```

For a cross-platform round trip, run `bash tests/check-studio-contract.sh /path/to/web` from the Swift project.

Run the complete node tests/run-all.mjs battery before pushing. The focused checks do not establish production readiness. Follow the project's clinical and release approvals.
