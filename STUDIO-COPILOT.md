# Weekly Copilot

Review build for the browser dashboard. Billing, access policy, family login rules, existing homework and the speech evaluator stay unchanged.

## Try without an account

From the web repository with Node installed, run the following command and open the resulting HTML file in a browser.

```sh
node scripts/preview-studio-copilot.mjs /tmp/Sona-Weekly-Copilot.html
```

1. Start with the selected sample family. Choose one to five days, then check the shelf.
2. Try “A silly dinosaur adventure with a fossil dig and then mini golf.” Apply the idea, inspect the matched settings, and adjust the stops. Choose **Create** to make private drafts.
3. Review every turn and both book endings. Approve each day, check the family login and confirm the simulated send. Print one plan at a time.
4. Close the planner. Choose the same family and open **Studio → Family shelf**. Switch to a different login to check isolation. The home screen can also simulate restricted access and one failed draft.

The offline file contains 36 fictional families, local art, the guided composer and an in-memory shelf simulator. It makes no network requests or model calls. Reloading clears the sample shelves. Native gameplay is in the Swift review build.

## Use in an enabled review environment

Open **Caseload → Plan the week**. Existing caseload selections carry through. Linked children and pending invitations need family logins. Archived entries and duplicate logins are excluded. Only selected shelves are checked. The server checks authorization again on creation and publication. Clinician Studio access is separate from family playback, which stays free for shared activities.

The planner respects assigned sounds. It substitutes a matching game for a book when a custom word list or middle or final position requires games. A clinician can choose a theme for empty profiles and customize individual days. Dates are for a printable schedule. Sending publishes the approved activities immediately to one family’s shelf. The app displays them when the sound and words match its active practice settings. Game previews and printouts distinguish story words from prompts chosen by the family’s current plan. It never sends messages, changes the assignment, updates repetitions or schedules background jobs.

In a world, expand the game choices to set the route and adjust **Game goal**, **Reward** and **Obstacle**. Try “Collect shells. Three rounds with no obstacles.” Each game interprets the goal according to its own mechanics. Classic games keep their usual settings. Easy mode caps the goal at three and turns obstacles off. “Reset rules” clears these preferences while keeping your route and guide.

## Limits and recovery

- Each shelf holds eight activities. Check existing space before planning. Use single-family Studio for removal.
- Each private draft is valid for 30 minutes. The browser holds drafts and reviews only in memory. Closing or leaving discards unsent work. Review in five-family batches when useful.
- The planner estimates the existing 240-request hourly limit. Other tabs or users sharing a network may consume the same allowance. Server limits control access. AI availability and quota vary. Each preview identifies an AI or guided draft.
- The creator receives matched settings and approved tags. Free text and family labels stay in the browser. Each clinician Studio request includes a roster reference and an opaque value tied to the displayed family login. If another tab replaces that login, reload the caseload and review the new recipient before continuing. Publishing also requires the signed draft. The printable schedule covers one family for up to five days and omits the login, label and private messages. Chromium tests check a one-page layout on Letter and A4.
- Stop pauses queued work. In-flight requests can finish. Retry only unfinished days. Changed or expired drafts need fresh review. After an ambiguous publish, check that shelf before confirming any remaining activities. Already published items stay available.

## Verify

With Playwright and Chromium installed, run the focused tests from the web repository.

```sh
node tests/syntaxtest.mjs
node tests/studioDashboardtest.mjs
node tests/studioCopilottest.mjs
node tests/studioWorldGuidedtest.mjs
node tests/studioBlueprinttest.mjs
```

The dashboard suites intercept requests locally and use synthetic families. The weekly suite also builds and opens the offline HTML. Set STUDIO_SHOTS to an output path prefix to capture browser screenshots. The server and native player have separate tests. Clinical content and presentation still require review before release.
