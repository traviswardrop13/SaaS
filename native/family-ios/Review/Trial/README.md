# Sona Workshop • 50 fictional requests

## What to try

Open Sona-50.html in a browser or choose **Browse 50 projects** in a new adult review draft. Read the request, play the result, then change a scene and export a copy. The games use a small event language. The interpreter supports drawings, movement, variables, conditions, taps, drops and swipes. Books support two paths. None of these examples is used as a lookup when someone requests a new activity.

| Project | Try this |
| --- | --- |
| 01 • Pep and the Orbit Taco Truck | Catch ingredients, cook them and serve a customer. In round four, tap the same order repeatedly and check that play can continue. |
| 19 • The Ring Remote | Program a robot, step through its route, undo a wrong direction and collect the ring. |
| 31 • One Key at the Cloud Hotel | Read to the choice, give Drip the room, then start again and give it to Fluff. |
| 50 • Pip the Pig Makes Jump Shoes | Color the two shoes independently. Change the laces and soles, then try the jump. |

## Results

Five coding agents wrote new programs from Sona's requested sound, assigned words, length and fictional adult idea. Each preserved a first attempt before local testing and revision. The authors had access to code and feedback. These results measure what the current tools can express with iteration. They cannot predict how often an unattended model will succeed.

| Check | Result |
| --- | --- |
| Coverage | 30 games, 10 books and 10 coloring activities across 18 sounds |
| First draft | 40 compiled. 39 also passed the game trap check or book validation. |
| Revision | 39 projects changed, including fixes to artwork, wording and control placement. All 50 final projects passed. |
| Artwork | 250 distinct scene programs with 9,754 drawing instructions. Every scene includes custom drawing. |
| Gameplay | 174 rounds, 1,686 nonwinning states, 4,438 enabled moves. Each checked state could reach a win and had a hint on a shortest route. |
| Stories | 76 illustrated scenes and 20 paths, with both endings checked for each book |
| Browser | 318 taps, 254 drops, 219 swipes, zero missed gestures. Opened the editor and verified a portable export for each project. |
| Swift | 750 offscreen scene renders and 13,314 control placements across three widths. Imported and exported the collection plus seven earlier projects. |
| Server and Swift | 130 round trips comprising 50 new projects, seven earlier examples, 72 sound, length and format combinations and one focused revision |

The original taco truck game compiled and had a winning path. Repeating one order could still leave the player stuck. A guard now limits that tap to the correct point in the recipe. The new server check can flag a proven trap and request a correction. The browser also ignores decoration when deciding what a finger touched. This fixed missed inputs on the laces, art supplies, stripes and laundry.

The graph tests group cosmetic differences when the differences cannot affect future rules. They do not measure how easy a child finds the gestures. The guitar activity uses rhythm cues and written sound effects. The interpreter does not synthesize pitched guitar notes. All examples need adult review for suitability. No children participated, and there was no clinical or physical-device evaluation.

## What remains unmeasured

The staging provider and private spending ledger were unavailable. No paid generation was submitted. Live time to create, invoice cost, automatic repair rate and model review quality remain unknown. The server round trips used simulated author and reviewer replies. Separate tests used simulated token counts and quota responses to check the spending limit, interrupted requests and resumption. No account, payment or assignment was created.

A second offline test ran the staging command with a simulated transport. It returned each saved first attempt, then supplied the corrected manuscript only if the actual writer asked for a rewrite. The writer requested 11 rewrites, including the taco truck game. All 50 reached the simulated reviewer and exported successfully. That made 111 simulated calls. The test verifies error detection and retry handling. It does not evaluate whether a live model could produce those corrections unaided.

The paired web project includes the staging runner, its 50 requests and instructions in ORIGINALS-API.md. Running the script without arguments checks the manifest offline. Billing and family publishing stay off in the review builds.

## Repeat the offline checks

The Swift source contains the first attempts and repair notes in Drafts.json, the approved local examples in SonaNativePreview/Content/StudioShowcase.json and the per-project measurements in results.json, geometry.json and browser.json. Use the paired web project at the repository root with development dependencies and Playwright Chromium installed. Run these commands from the Swift project on a Mac with Xcode. Choose a fresh temporary directory each time.

```sh
web="$(node -p 'require("./tests/studio-web.cjs")')"
dest="$(mktemp -d)"
node Review/Trial/replay.cjs "$web" "$dest/run"
node Review/Trial/rehearse.mjs "$web"
node tests/check-showcase.cjs "$web" "$dest/geometry"
bash tests/check-original-contract.sh "$web"
bash tests/run-studio-portable.sh
SONA_TEST_SCENES="$dest/run/projects" python3 tests/test-script-stage.py "$dest/images"
python3 Review/build-originals-preview.py "$web" "$dest/Sona-50.html" --collection "$dest/run/projects"
node tests/workshop-collection.cjs "$dest/run/projects" "$dest/Sona-50.html" "$dest/browser"
```

The replay script refuses a changed brief, a duplicate scene, an invalid final project or a game with an incomplete search. Drafts.json is only a test fixture. Some first drafts intentionally remain broken so the checks can be repeated.
