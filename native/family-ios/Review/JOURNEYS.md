# Sona Journeys

The review opens on Lantern Bay. Lumi has lost a song. Collect stars and light a lighthouse, then follow a whale underwater or an owl above the clouds. Both routes lead to the bells. Finish the story again to change what the next chapter remembers.

## Build a game in a minute

- **Browser** — Open Sona-Journeys.html in a browser. Choose **Build a game**. You can also play the three chapters, draw a hero, or explore the 50 examples under **Project shelf**. Save a journey file before clearing local data or changing browsers.
- **Mac** — Open Sona Worlds and choose **Create from scratch → My adventure → Create → Write rules**.
- **iPhone review** — In a fictional profile with R selected, open **Grown-ups → Practice → Sona Studio → From scratch → My adventure → Create → Write rules**.

Try this with R selected.

> Tap the star twice, drag the bunny to the moon, then swipe the bunny up.

Choose **Play my game** in the browser or **Build my game** in Swift. Try changing the first move to “tap the star or the sun”. One set of moves creates four layouts. To design all four rounds separately, try this.

> Tap the frog | Drag the frog to the leaf | Swipe the frog left | Tap the leaf three times

The offline compiler accepts up to eight actions and five objects per round. Use **What can I write?** or **Which words can I use?** for the vocabulary. It creates event rules with goals, feedback and word prompts. Open a copy in Studio to edit a scene, change a rule or test a different solution. The interpreter can run only the actions in its language. It cannot execute downloaded Swift or access private family data.

## Make it yours

Choose **Draw a hero** in Swift or **Draw your hero** in the browser. Import a drawing you own on plain paper or draw directly. Inspect the cutout before saving. Pick a role in the game and try the scene. Some actors have to keep their own colors to make a puzzle readable. Choose another role in those scenes.

Swift keeps up to twelve chapters on one map per profile. Choose **Add to my adventure** after checking your draft. You can try added chapters in the editor before the map unlocks them. A saved choice can be included when previewing a new idea. Use made-up details only. When memory is off, the map warns that changes last only while the editor stays open. Clearing progress keeps the projects and artwork. Removing the profile erases its private adventure.

The adventure map is for adult review. To put an activity on the iPhone child shelf, open a copy in Studio, check every scene and save it for a matching practice sound. Check both endings of books. Completing a chapter in the editor never awards speech credit. Portable activity JSON contains the program or manuscript. It excludes private drawings and practice records. A PDF can contain the artwork visible on the page, so review it before sharing.

## What writes the activity?

| Choice | Behavior |
| --- | --- |
| Write rules | Runs offline with supported words and actions. No model, account or metered request. |
| New idea on a supported device | With Apple Intelligence available, preview a brief for a new game or branching story. The device writes a structured plan, checks the content and builds the scenes. Unavailable models leave the offline editor usable. |
| External handoff | The review editor can prepare a request. An adult chooses whether to send it to another service and bring back a response. Check the result before use. |
| Configured service | Parent and clinician creation require separate creation rights. A paid writer can build and revise event programs and illustrated manuscripts. Provider charges can apply to drafts or repairs. Assigned activities can be played without a creator subscription. |

The review packages have sales and the hosted writer switched off. Apple model generation, Image Playground, physical device speech, printed output and a real paid creation still need testing on appropriate hardware or private staging. Model output used in the automated checks was simulated. No clinical release is implied.

## Reproduce and stage

In the Swift checkout, build the Debug app in Xcode or run `bash Review/build.sh` on an Apple silicon Mac. The regular build keeps the feature disabled. The opt-in build requires `SONA_STUDIO`, `SONA_STUDIO_SALES` and `SONA_STUDIO_JOURNEYS`. The additional `SONA_STUDIO_JOBS` condition selects background creation when the matching server and worker are configured. Keep all credentials on the server. See JOBS.md and ORIGINALS-API.md in the web patch for setup, caps and failure recovery. A submitted job may finish after disconnect. Closing the client discards its in-memory polling ID. Check the server record before submitting a replacement.

Run `bash tests/run-studio.sh` for the core Swift checks. The test-journey Python scripts exercise writing, the reader, drawings in child play, motion and the native map. Use `node tests/journey.cjs /path/to/web` to check Lantern Bay against the web runtime. Review/Trial documents the separate 50-project collection.
