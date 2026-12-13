# Sona Worlds

This is the creator review for the existing Sona 1.0.18 (15) Swift app. Open the Xcode project in Debug. The review has its own identifier, com.speaksona.family.worlds-review, and displays as Sona Worlds. The main creator is **From scratch**. **Guided** remains a separate option.

## Describe a game or story

Choose **From scratch → Imagine a game or book**. Start with “My kid loves dinosaurs and race cars. Make a space game for R.” Ask for one change, then try turning it into a book. The [Imagine guide](Review/IMAGINE.md) covers the conversation, editable code, optional on-device interpreter and family review.

## Start with Lantern Bay

Open **From scratch → My adventure**. Design a four-round game, give a drawing a role and write a sequel from a story choice. The [Journeys guide](Review/JOURNEYS.md) covers the offline rule language, on-device authoring, book reader, progress and private staging.

## Play the 50 new projects

Start in **Grown-ups → Practice → Sona Studio → From scratch** with a fictional profile. In a new draft choose **Browse 50 projects**. Try **The Ring Remote** to program a robot, **One Key at the Cloud Hotel** to choose who gets the last room, or **Pip the Pig Makes Jump Shoes** to design and test a pair. The adult review shelf can filter by sound or activity. **Read the request** shows what each fictional adult asked for. A saved activity still follows the existing practice sound and sharing checks.

The [trial notes](Review/Trial/README.md) cover the 50 prompts, first drafts, revised code, playtest results and reproduction steps. They also distinguish what was tested locally from the measurements that require paid staging access.

## Create from scratch

The server asks a paid model to write each level as an event program or each book as an illustrated branching manuscript. There is no game lookup or fallback to a guided plan on this path. Characters use original shapes, colors, poses and motion. The program can define its own rules for taps, drops and swipes. A coloring game can change individual layers of its drawings in response to the child's choices. A four- or six-round game has its own score, conditions and reachable finish for every round. A picture book has four or six pages per path with an adult-reviewed choice after page two.

An original is a small program for the bundled interpreter. It cannot install native code, open URLs, call the microphone, award speech credit or read child records. The 18 beginning sounds and practice words still come from Sona. The app keeps the existing speech checks separate from the game. The same two scripts ship in the dashboard and the app. Changing an event rule changes play immediately without recompiling Swift.

1. Use a fictional age-seven profile with R selected. Under **Grown-ups → Practice → Sona Studio → From scratch**, open **The Cloud Post Office**. Tap the cloud twice and carry the spark to the battery.
2. Choose **Edit the program**. Replace both occurrences of `on tap cloud` with `on swipe cloud right` and update the instruction. Run the scene. The cloud now responds to two right swipes. Test the other three rounds as well.
3. Open **The Moon in the Peas** and review both endings. For S, try **Paint the Sky Awake**. Pick colors for all three characters before you tap the star. The final gallery keeps winning pictures in memory during play. Replaying clears them.
4. Review every scene before saving. A matching active sound is needed on the child’s shelf. Adult review never counts as a practice attempt.
5. On Mac, use **Create from scratch** to design a project, arrange objects, draw layers, edit code and test both paths. Save an unfinished draft with Shift-Command-S or export a validated project. The Mac app can also prepare a request for an external AI tool. The Mac app sends nothing itself.

The seven original featured examples are editable, locally tested projects. Review/PLAYTEST.md records how the examples and the separate revision were made. In the iOS Debug review, users can type or dictate a request, inspect it and edit local programs. Paid generation requires the configured server and separate creation entitlement. In a sales build adults review the outgoing brief, ask for a new project, review it, request revisions, undo changes and save a copy. The server checks a second model response for suitability and validates every scene before returning it. Revisions send the current manuscript and the requested changes. Avoid real names, contact details, diagnoses and other personal information.

See ORIGINALS-API.md in the web patch for server settings, staging checks and the owner cost report. New requests and revisions can cost Sona money, including failed drafts and repairs. Replaying a saved project uses no generation. Remove the Originals flag to stop new builds while retaining family playback. The parent offer is disabled when required metering configuration is absent.

## Revisions and project files

In the Debug build, expand **Project files** to bring in a checked Mac or browser project, or paste an AI reply. An import is a new private draft with a fresh ID. It never inherits approval, purchase credentials, recordings or a child account. Check every scene before saving or exporting. Keep a backup before leaving the app. The review editor clears unsaved work on backgrounding or switching accounts.

A whole-project edit is the default. Choose one round or one story page to lock every other scene. For a one-scene response, select the original project and the same scene when returning to the editor. The prompt handoff copies instructions to the device clipboard for five minutes only when the adult chooses to do so. Third-party AI charges and terms may apply. Review the changes, undo or redo a version, then approve the new scenes. Undo history holds five versions.

## Try an idea before staging

Open Sona-Workshop.html in a browser and select **New project**. Describe an imaginary game or story, pick the practice sound and review the request. The offline preview can prepare a prompt for an external AI service. Copy it only after removing identifying details. That service may charge for use. Import its JSON response to validate, play and edit the result. Review every scene yourself. This local path has no second AI review and cannot publish to a family. Export the project before closing the page to keep it. The Mac workshop opens the same portable project.

Rebuild the self-contained browser preview with `python3 Review/build-originals-preview.py /path/to/web /tmp/Sona-Workshop.html`. The service guide also covers private staging with the production writer, per-request limits and no family account. Sona-Creator-Costs.html is an editable estimate with an illustrative ledger. Actual usage requires the server report.

## Guided activities

Choose **Guided** to use the existing planner and its 22 mixable games. The three island puzzles and the base app’s 25 game choices and 14 adventure boards are still available.

1. Use a fictional age-seven profile with R selected. Under Grown-ups → Practice, open Sona Studio. Keep real family accounts and child details out of the review.
2. Type or dictate “Make a world with dinosaurs and trucks near volcanoes. First dig for fossils, cook and then play mini golf for the R sound.” Check the matched interests. Try Suggest a game plan. Use this plan fills the controls for review. You can pin games, reorder them, or leave slots for the director.
3. Create a draft. Choose Try the games to play a station. Use the menu to jump between stops. Preview paint, restarts and wins are temporary. The preview uses no microphone and awards no practice.
4. Revise with “Replace cooking with pet care. Make it windy and collect shells for three rounds.” Edit individual stops for a different goal, obstacle, illustration, seed or reward. Use edited copy creates a separate draft. A new text revision rebuilds from the plan, so save any detailed edits you want to keep.
5. Save the world. In the child’s Games tab, look under Made for you. A matching active sound is required. The assignment and speech rules still apply. From My world, choose a treasure or return to an activity. Treasure trail, Sky lights and Make a nest unlock through practice. The adult can pin topics, turn off local memory and reset island progress.
6. Try “Make a short, silly storybook with robots and rockets.” Use Read both endings to compare the paths after page two. “Tell me another story” changes the plot. Change the illustration on one branch and leave the other intact. Review all pages before saving to Books. Try a PDF with both routes, paper games or coloring pages.

The Mac ZIP includes the same game boards in an adult-only workshop and sample PDFs. Use the sliders in the header to edit a stop. The Mac workshop has no accounts, billing, microphone or speech credit. Its recent history and paintings last for the session. The island simulates progress. Run `bash Review/build.sh` on an Apple silicon Mac with a current Xcode toolchain to create a local copy. A downloaded ad hoc build can be restricted by macOS.

## What the child can play

| Group | Activities |
| --- | --- |
| Kitchen and garden | Assemble a dish, plant and harvest crops, care for a pet, fish, decorate cookies |
| Sports | Volleyball, bowling, mini golf, skate park, hoops |
| Discovery | Operate a crane, uncover fossils, connect circuits, play a melody, sail |
| Classics | Assemble a vehicle, color, trace a trail, race, find pairs, repeat patterns, find a picture |
| Books | 36 guided stories, each with two paths, across 18 beginning sounds. AI may write additional stories. |

A world has four or six stops. The first vehicle painting carries forward to later rides. Repeated coloring stops give additional pictures. Global goals and obstacles affect supported boards. Easy and simplified controls can lower the challenge. A game goal never changes speech repetition requirements. The book paths use the same target words. For an assignment with a custom list or different word position, the app can substitute the current practice cues in games. It hides incompatible books. The native profile’s word eligibility check also runs before a parent creates a game.

## How guided creation works

- The same local parser and catalog run on the phone and dashboard. Messages are bounded and resolved into up to five theme IDs from 84 interests, a sound, tone, format, length, hero, ride, palette, mission, difficulty, games and optional rules. References to familiar media can become original themes and animal characters. A request cannot install code or load arbitrary media.
- The guided path works offline. Explicit book requests keep their format when the story includes an adventure or a world. When an adult removes a game, the planner fills the remaining slots and pins that route so the removed game stays out. Reset the route to start automatic selection again. It uses original scripts, 126 word pictures, 18 colorable designs with 312 regions and layered illustrations. Artwork follows known story events, props and locations. Other details use a supported visual approximation. The collection cannot portray every object or exact scene.
- On supported systems with Apple Intelligence ready, the Debug build and Mac workshop offer the system language model. The optional Find a theme for my idea action interprets the current adult message locally, proposes visual tags and a short original premise, and displays it before use. That premise is outside the network request type. Generated prose, routes and both endings go through structure checks, a second model review and adult review. Unavailable or rejected output falls back to a labeled guided draft.
- Eligible iPhones can make an optional on-device image for a saved story page. The adult approves each replacement. Private images stay on the device, outside cloud backups. Printable PDFs use the built-in illustrations.
- Local memory uses a child-specific protected archive. Adults can remove favorites or stop remembering. The review supports 16 saved creations per profile. A family’s shared shelf holds up to eight. Borrowed items and their decorations remain in memory and clear on login changes or the next successful revocation refresh. Changing the login password may require a fresh sign-in.
- The child player uses the existing speech controller and receipt path. Practice advances only through those existing controls. Drawing, preview play, navigation, bonus puzzles and finishing an animation cannot award a spoken repetition.

## Clinician review and pricing

Open the standalone Weekly Copilot HTML for a synthetic caseload. Check the login and targets, draft one to five days, inspect the activities, approve each one and confirm the simulated send. Try switching families or interrupting a batch. Dates guide the printed schedule. Approved work appears immediately when published. Nothing is emailed.

### Play a sample week on Mac

1. In Sona-Weekly-Copilot.html, review and send the approved activities to a fictional family. Choose **Download sample week** for that shelf. The Mac ZIP also has two ready-to-play samples. Sample week.json starts with dinosaurs. Lightning.json follows Flick the fox through five R activities, including a circuit game, painting, a story, a rescue and a race.
2. In the Mac workshop choose **Open sample week** and select the JSON. Pick a book, coloring activity or game from the list. Close week returns to the previous activity. A new import replaces the current sample and its temporary artwork.
3. This demo transfers only the approved settings for one fictional shelf, in publication order. The Mac validates each field, then recreates the guided activities with its own content. It accepts no names, prose, credentials, external assets or scripts. It grants no real account access. Live sharing uses signed server drafts and bound login tickets instead.
4. To regenerate the connected preview, first run \`node scripts/preview-studio-copilot.mjs /tmp/base-copilot.html\` in the paired web project. Then run the following from this Swift project.

\`\`\`sh
node Review/connect-copilot.mjs /tmp/base-copilot.html /tmp/Sona-Weekly-Copilot.html
bash tests/check-mac-week.sh Review/sample-week.json Review/Lightning.json
node tests/test-copilot-export.mjs /path/to/web /tmp/Sona-Weekly-Copilot.html /tmp/week-exports
bash tests/check-mac-week.sh /tmp/week-exports/sample-*.json
\`\`\`

The companion web patch contains the dashboard, the server author, entitlement and sharing routes and their tests. Its base is dd34c315. It includes the Studio work through b0d4ff0c and the follow-up corrections to book and game requests, stop removal and the macOS browser test for a repeated prompt. Apply it to a separate checkout of that base with `git apply --check Sona-Worlds-18-Web.patch` and then `git apply Sona-Worlds-18-Web.patch`. See STUDIO.md and STUDIO-COPILOT.md in that tree. The app and web service require a coordinated staging environment for signed-in reviews. Their public production hosts are unchanged. Do not use a live roster for a simulation.

Family playback of clinician activities does not require a creator subscription. The proposed parent price is USD 20 per month. Clinicians have a distinct premium permission with the price undecided. No products, prices or subscriptions have been activated. Default Release excludes Studio. SONA_STUDIO is a build flag for the feature. SONA_STUDIO_SALES requires its own signed product and server configuration. The server feature is off by default. The release bundle is unchanged. Keep real pricing and data out of the review.

## Repeatable checks

On a Mac with Xcode, Python 3 and Node.js, run the following from the project root.

```sh
python3 Review/bundle-originals.py --check
bash tests/run-studio-portable.sh
node tests/check-original-graphs.cjs
node tests/workshop-preview.cjs
bash tests/run-studio-original.sh
bash tests/check-studio-original-parent.sh
python3 tests/test-script-stage.py /tmp/sona-stages
bash tests/run-studio.sh
bash tests/run-studio-illustration.sh --all-books
python3 tests/run-studio-garden-ui.py
python3 tests/run-studio-quest-ui.py /tmp/sona-quest
bash tests/render-studio-sports.sh /tmp/sona-sports --play
bash tests/render-studio-passport.sh /tmp/sona-island
bash tests/render-studio-illustration.sh /tmp/sona-books
python3 tests/check-games.py
python3 tests/check-model-assets.py
python3 tests/check-book-history.py
python3 tests/run-setup-continuation-tests.py
for module in modules/Sona*; do swift test --package-path "$module" || exit 1; done
bash Review/build.sh
"Review/Build/Sona Worlds.app/Contents/MacOS/Worlds" --check-boards
```

Run `bash tests/check-original-contract.sh /path/to/web` to compare the interpreter and compiler, simulate writing the 50 new projects, seven featured examples, one focused revision and 72 combinations of length, sound and format, and replay the projects in Swift before revalidating them on the server. Run `bash tests/check-studio-contract.sh /path/to/web` with the paired web tree and its dependencies installed. It compares all three shared content files, generates real server manifests with an offline author fixture, checks Swift decoding and both routes, then sends the locally re-encoded objects back through the server validator in memory. It makes no network calls.

## Verification boundaries

The review was compiled directly for arm64 iPhone and Simulator with the iOS 15 deployment target, the six local Swift packages and cached RevenueCat objects. The normal Xcode package sandbox and CoreSimulator service were unavailable to this session. These are local builds. There is no installed-device, distribution-signing, TestFlight or App Store result. The separate simulator ZIP includes a manifest, packaging notes and a startup check.

A Mac that denies complete file protection will reject the storage suites. Run those checks in a session that permits protected writes. The app requires complete protection for its files.

The Mac board and PDF rendering checks are offscreen. A complete interactive macOS window, real iPhone microphone sessions, physical gestures, VoiceOver, hardware audio routes, printer output, supported Apple Intelligence generation, Image Playground, live AI calls, subscription transactions and signed-in cross-device delivery remain for device or staging review. The simulated dashboard uses fictional logins only. Rachel should check practice wording, age handling, the two story paths, the speech flow and clinician-facing information before a release.
