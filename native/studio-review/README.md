# Sona Review

Private, offline review for adults

## Try it

Open the Mac app or run the iPhone project. The 50 fictional requests each have two independent versions. Both are bundled. No account, network, microphone or purchase is needed. The app never awards practice credit.

1. Open **16 · The Little Rolling Pizza Shop**. Try picking up a box twice in round five. **Moves** lists the actions and **Hint** shows the next step.
2. Open **38 · Two Ears and a Little Antenna**. At the second page, pick a path. At the ending, read the other path. The first two pages are shared.
3. Open **48 · Petal Lane Opens Up**. Choose two flowers in the third picture and check which colors stay in the vase.

**New** opens the reviewed version from the second round of writing. **Earlier** opens an independently written version of the same request. Switching keeps the page number and restarts that scene. The two versions have separate review records.

**Flag a page or round** by selecting a concern, such as Wording or Controls. Select it again to clear it. Opening a project returns to the first flag or the first unfinished page. The flag filter on the shelf shows items to revisit. Search by number, interest, practice word or title.

**Mark as reviewed** becomes available after every game or coloring round has been won or both story paths have been opened, and all flags have been cleared. The mark is a personal progress record. Clinical approval and release remain separate decisions.

**Export review** offers a printable HTML summary or a JSON data file. Both include activity from both versions. The summary lists the affected round or the path and page. No free-text notes, real child profiles or voice recordings are collected. Review marks stay on the device. Exporting a file does not sync devices or send anything.

## Build the review app

Run these commands from `native/studio-review` with Xcode installed. The Swift project uses a separate bundle identifier. Its test content stays outside the family app.

- **Mac** on Apple silicon, macOS 14 or later. Run `bash TrialApp/Build-Mac.sh` and open `TrialApp/Build/Mac/Sona Review.app`.
- **Simulator** on Apple silicon. Run `bash TrialApp/Build-iOS.sh` and drag the app from `TrialApp/Build/Simulator` into a booted simulator.
- **iPhone or iPad** on iOS 16 or later. Open `TrialApp/Reviews.xcodeproj`, select Sona Review, choose your team and device, then run.
- **Browser** for offline testing. Run `python3 Browser/build.py /tmp/Sona-Review.html` from this folder and open the file. Select a project and switch versions to compare edits and play. The browser edition combines the same paired data with the current Studio player and the family workshop examples. Use the native app to flag pages and export review notes.

## Verify

- `bash tests/run.sh` checks both native versions, the two story routes, persistence, reporting and layout. The view tests use an active Mac desktop. All test data is temporary.
- `bash tests/browser.sh` builds a temporary browser edition, exercises the current web compiler against the paired data and checks version switching, import safety, music and touch. Install the repository's Playwright and Chromium dependencies first.

The two independent sets each cover 50 fictional requests. Files under `fixtures/retry` are eight additional Workshop imports from a writing experiment. Six passed on a single rewrite. Examples 16 and 17 are the independent retests of the two that still needed work. The review app excludes these alternatives. The invalid repeated-pickup game in `fixtures/repeated-pickup.json` exercises the editor's rejection of a dead end. The test reports describe technical checks only. Review the wording and gameplay with an adult before any family release.
