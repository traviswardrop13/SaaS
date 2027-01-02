# Working with Travis (and Rachel)

## Communication style
**Talk to Travis like he's 10 years old, and keep it short** (Travis, 25 Sep
2026: "explain as if im 10 years old and be more concise"). Short sentences,
everyday words, no tech words unless explained in a few plain words. Say what
happened, what he needs to do, and stop. If a reply is more than a few short
lines, cut it.

- Be concise. Default to a few sentences; use short bullets when listing.
- Lead with the answer or the thing that happened. Cut background, caveats,
  and strategy essays unless asked.
- One recommendation, not a menu. No recaps of prior context.
- Long-form only when explicitly asked ("go deep", "full plan").

**Concise is not the same as compressed.** Travis is the founder, not a reader
of this codebase. He has not memorised the function names, the file names, or
the internal shorthand for things — and a sentence he cannot act on because he
does not know what it points at is not brief, it is just short.

Asked for outright, 19 Sep 2026. Three decisions had been flagged as needing
him or Rachel, written as "the not-sure routing", "whether accuracy by sound
stays a percentage", and "the replay boundary". All three were real,
load-bearing questions. None of them meant anything to him, so none of them
could be answered. Four hours of correct work sat waiting on three phrases.

So:
- **Name things by what a parent or a child SEES**, not by the function or the
  storage key that implements it. "The button under the win screen", not
  "planEligible()". Internal names are fine *after* the plain version, or in a
  commit message or PR body where the diff is sitting right there.
- **The first time an internal word appears in chat, define it in one clause.**
  "The demonstration — the one free run a new family gets before any price —"
- **When something needs his decision or Rachel's, give three things:** what
  happens today, what would change if they chose differently, and why it is a
  person's call rather than an engineering one. A decision he cannot picture is
  a decision he cannot make.
- **Explain it the way you would to a smart fifth grader.** That is a clarity
  bar, not a length one — it usually costs a clause, not a paragraph. Being
  brief and being clear are not in tension; being brief and being cryptic is
  just a failure with fewer words.

## Project
**The Swift app after 1.0.19 went live (Travis, 23 Dec 2026; `native/family-ios`).**
- **The AI builder (Studio) is out of the app.** Release leaves its three
  build flags out and `studioContext` answers nil in Debug. The code stays;
  adding the flags back in `Release.xcconfig` brings it back.
- **Saying the sound slows the game with the voice that charged it.** In play
  the loudness bar is the charge screen's (0.035, or 3x the room; it was 0.05),
  and a held sound (`HeldSoundMeter`: R S L TH THV SH F V Z M N, steady for
  250 ms) counts at once without Apple's word check, which wrote "Go" or
  "Well" for a good "rrrr". Words still never count ("wow", "taco"), short
  sounds (K, G, P...) still ask Apple, and the check forgets old talk after
  4 seconds. **For Rachel:** what counts as held, and "One more time!" when a
  different word is heard.
- **The charge-up is the website's again:** big Echo over five places that
  fill (fruit counter, keys, road, balloon, dig).
- **Flappy Glide, Rise Up and Sound Sprint have sounds and effects**
  (`ArcadeCue`, made on the phone). The mic cannot listen through our own
  sounds, so they give way to the child (`mayPlayCue`): none plays over a
  voice, and a run of them ends after 0.9 s. A new sound in these games must
  go through it. A gold edge shows while the child's sound is slowing the game.
- **Fruit Slice is a sunny orchard with a fruit stand (25 Dec 2026).** The
  charge screen's painting at full colour (the pale, blurred market is gone),
  a counter the fruit jump out from behind with Echo and the child's buddy on
  it, and a white edge round each fruit so it stands out.
- **Rise Up climbs past things and never starts over:** clouds, a bee and a
  hot-air balloon, then planets and a rocket (`RiseSight`), at the sides and
  behind play, slowed by the child's sound too, none under Reduce Motion. The
  sky goes garden, clouds, stars, and stays in the stars.
- **Quick sounds (K, G, CH, P...) get longer quiet:** taps make no sound and
  1.5 seconds pass between the game's other sounds (`mayPlayCue`), because a
  "k" is over before a short gap comes.
- **Games fill the screen, and the words sit under the hearts (Travis, 30 Dec
  2026: "I don't want that at the bottom ... underneath where the red hearts
  are").** No coloured bar under any game. `ArcadeBanner.swift` holds the one
  line ("Say rrrr to slow it down!", gold when the game has just sped up;
  Travis, 31 Dec 2026: Echo says "It's getting faster!", the screen does not), SLOW-MO!, and the
  pause card. The top-left button pauses; leaving is on the pause card.
- **Games speed up every 8 seconds, the same for every age (Travis, 30 Dec
  2026: "pick up speed faster"; `ArcadePace`).** 20% faster at 8 seconds, then
  12% more every 8 seconds, up to three times the starting speed. Saying the
  sound drops it to 55% for 3 seconds. Not Dino Dig. It was 15 and 6 seconds.
- **Echo says it: "It's getting faster! Say rrrr to slow it down!"**, at the
  first speed-up and then every other one (`saySpeedUp`), never over the
  child or while their sound is slowing the game. His voice says the words and
  Rachel's own recording the sound; all three parts or nothing (never the
  robot voice). **The mic stays open while he talks or our chime plays, and
  everything it hears then is thrown away** (`deafUntil`), so he can never
  count as the child. Closing and reopening it froze the game each time.
  **For Rachel:** how often he asks, and the same speed for ages 2 to 4.
- **Game sounds play at 0.3 of the volume** (`gameShare`), and a tap makes no
  sound at all. Fruit Slice makes a slash (`ArcadeCue.slash`), not piano notes.
- **A grown-up's deep voice charges a game up too.** A held sound at 75 to 100
  Hz used to be ignored; it counts now when the pitch is steady and there is
  speech energy above it, so a hum still does not. **For Rachel:** it changes
  what counts as practice.
- **Every game is open (Travis, 31 Dec 2026: "leave them all unlocked for
  right now").** `ArcadeUnlocks.on = false`. True brings back Rise Up at 30
  reps and Dino Dig at 60, shown on the locked cards alone: the yellow "30
  more reps to open Rise Up" bar is gone for good.
- **A quick noise no longer passes for a held sound in play (Travis, 31 Dec
  2026: "I was saying random sounds and it was passing it").** "Apple is not
  sure" used to be a yes, so "bah" or a laugh slowed the game. For the sounds a
  mouth can hold (R S L TH THV SH F V Z M N) the sound must be held, or Apple
  must write it down as the sound; a wobbly try has until it ends. K, G, P...
  are as before. **Known:** a held "ahhh" still passes for "rrrr", and the
  charge screen still counts any voice of the right broad kind. Travis,
  the same day, of the charge screen: "it doesn't need to be stricter". **For
  Rachel:** whether a short "er" Apple misses should count in play.
- **No leaderboard, no ranked tries, one big number (Travis, 31 Dec 2026).**
  The Games page has no "Daily leaderboard" and no "Best today"; a finished
  game says "12 times you said rrrr!", Play again, and nothing else.
  `ArcadeLedger` stays only to remember which games a child has played.
  Travis also said **no treasure chest**: do not put chests, coins or a shop on
  Home or after a game (the older rewards screen behind the days-in-a-row line
  is as it was).
- **48 more books are written, not in the app:** six each for P, M, N, T, D, V,
  J and the voiced TH, which had one each (`design/more-books/`: edit
  `books.txt`, run `build.py`, which checks every asked word by a pronouncing
  dictionary, then `page.py` for Rachel's page). They go on the shelf only
  after **Rachel** okays the words and each page has its picture.
- **The new books have no pictures yet.** Travis does not want OpenAI used for
  them (31 Dec 2026), and turned down a 3D clay look made with code ("I just
  don't like the look", 1 Jan 2027). Ask before sending book art to any paid
  service, and show one page in a new look before drawing a book.
- **Settings ends with the version** ("Sona 1.0.21 (31) · Test version").
- **Today's story, no more daily adventure (Travis, 30 Dec 2026: "drop
  today's adventure ... just have it be books ... the reward is to play a
  game afterwards").** Home's big card is one book from the child's own shelf
  for their sound (`DailyStory`), a new one each day, then a whole game as the
  prize, with no charge-up (`storyReward`). The two have
  nothing to do with each other. The old adventures are off Home and Games
  (`showsFoundAdventures`); ten that were built around one sound are books now
  (R S L Z F K G SH CH TH, `story-*` in `Books.json`, without their last page
  about the helper map). Eight sounds have one book, so theirs repeats.
- **Every book page asks "Can you say rabbit?", at every age**, two sayings,
  a Skip under it. Until then a child under the sound's usual age (7 for R)
  was never asked (`anyAge` in `host.js`). **For Rachel:** asking at any age,
  and twice a page.
- **Once the mic is allowed, the bottom of a page is one row** (Travis, 31 Dec
  2026: "I want this bottom stuff to be simpler ... I like the idea of saying
  the word 2 times"): a round mic, "Can you say rabbit?", two circles that
  fill, a small Skip. Tapping the row says the word again, or listens again
  after a quiet spell (the mic turns purple, "Tap the mic, then say it"). The
  Yes / Not now question shows once on a phone. **Echo says "Say Rosie, two
  times."** (Travis, same day), then "One more time... Rosie." if he is asked
  again after the first. `game-selections.mjs` fails if any page of any book
  has no word to ask, at age 3 or 9. **For Rachel:** the word inside that
  sentence, where Echo used to say it on its own after "Can you say...".
- **The picture fills the screen** in the reader (`BookArtwork.bleed`): it
  runs down behind the words, loses at most a twelfth of each side, and on a
  tall phone its own top edge, softened, carries the sky on above it.
- **The app must open on every iPhone back to iOS 15.** On 31 Dec 2026 both
  versions closed at launch on iOS 18: one WebKit call (`callAsyncJavaScript`,
  the `async` one) needs a library that came with iOS 26. Use
  `runLegacyScript`. `ios.yml` opens both versions on an iOS 18 iPhone and
  fails if the app insists on such a library; 1.0.19 has the same call.
- **Setup and the price are the App Store pictures' loud look (Travis, 2 Jan
  2027: "not the cream", then "I love it").** One solid colour a page, a wave, a
  big Echo, Baloo 2 (`NativeSetupStage.swift`). A new family's pages: hello,
  name and age, sound, **what's hard about practice**, **try it** (the child
  says their sound and a watermelon splits), Rachel, the first day, **a
  practice reminder**, the price, then straight into Fruit Slice. Gone: what
  they love, speech therapy, minutes, practice time and partner, the watch-only
  demo, the microphone and hand-off pages. The email is asked once, after the
  first finished game (`reportAsk`).
  - **The try** (`NativeSetupTaste`) uses the games' own ear. Nothing said there
    is a rep or is kept, and Skip is always there. "Not sure yet" tries "mmm".
  - **What's hard** stays on the phone and only picks one line of the plan.
  - **The reminder** is real on every plan: one a day at the time they said
    yes (3:30 to 7:30 pm), set once they have a plan, kept a week ahead by each
    day's first rep, so a family that stops playing stops hearing from Sona.
    Never on the trial reminder's day. The iOS question comes only from the tap.
  - **The price is setup's next page, never a sheet** (`presentedSheet`): it
    slides in over the same purple, and is drawn whole while Apple answers.
    Three lines ("Every game and book", "Real speech practice", "No ads, ever"),
    yearly picked, monthly "7 days free", Lindi's five-star review always on
    screen, "No commitment · Cancel anytime", and under it what Apple charges
    and when (`billingLine`, the store's own price). **Keep that line.**
  - **An iPad held upright draws the same pages bigger** (`SetupZoom`, up to
    1.5), never a phone-sized column in the middle. New sizes there take `zoom`.
  - **For Rachel:** the try before any price, "mmm" for not sure, the four
    "what's hard" answers, and her line without "in her clinical fellowship".
- `.github/workflows/ios.yml` builds the app on GitHub's Mac, runs its checks
  and takes pictures of Home, the books and the games on every PR.
- **1.0.20 is only the iOS 18 launch fix** (`claude/ios-crash-fix`, the live 1.0.19
  and nothing else). All of the above is 1.0.21; its App Store words:
  `native/family-ios/Review/APP-STORE-1.0.21.md`.

**The grown-ups' pages, simplified (Travis, 5 Nov 2026: "simplify drastically
the settings").** This supersedes every older note below that puts a goal
picker, a rep line, Saved tries, a summary box, "How scoring works", the review
ask, Firsts or Recent practice on Progress.
- **The Grown-ups door is silent.** No tap chime on the Grown-ups button, no
  success chime when the code is right (`today.html`).
- **Progress is one phone screen:** the week's tries and seven practice-day
  bubbles (a bubble is a day with practice, `momWeek().days`, not a goal day),
  "Accuracy by sound — Coming soon" (no percentage anywhere on the page),
  Practice levels (each sound's tries and ladder rung; kept over Recent
  practice as the more useful of the two) and the pilot-only "Send progress to
  my SLP". **No footnote** (Travis, same day: "take out built with Rachel on
  the progress sheet. Take out a practice snapshot, not a clinical
  assessment"): Progress no longer names Rachel, so `shiptest`'s list of pages
  that introduce her drops it. This is an exception to the clinical rule that
  parent-facing summaries carry the hedge and her byline, made while the page
  shows no percentage, score or verdict; **Rachel to confirm**, and a
  percentage coming back brings the hedge back with it. **No goal
  can be changed on any grown-up page now**: the days-a-week buttons and the
  daily reps picker went ("the new goal ... is just minutes per day", which
  setup asks and saves as `dailyGoal`). The goal machinery itself (gift ring,
  chests, goal stamps, homework's own number) is unchanged.
- **No clip is kept any more** (Travis, same day: "dont save"). Saved tries
  left Progress, so `saveRecording` keeps nothing (it stays only as a name an
  old cached page may call), practice never calls it, and each device clears
  every clip an older build kept, once (`_dropAllRecordings`, done-mark
  `_sonaClipsGone`, never `sona.` so a backup can't carry it; never on Home,
  which only reads, so the first other page does it: `roadtest`). `MIC_PROMISE`,
  `parents.html`, `for-slps.html`, `privacy.html` (updated 5 Nov 2026),
  `/support` and `/families` now say audio is never saved. The practice page
  still runs its recorder into memory while it listens and throws the result
  away; removing the recorder itself is a separate, larger change.
- **Settings shows the chosen sounds as one line** ("S, L, R", or "All
  sounds") with a **Change** button that opens the grid of every sound
  (Travis, same day: "yeah change button").
- **Talk to us fits one screen:** Rachel's card is her name with "MS, CF-SLP ·
  Co-founder" and one line, "I'm a pediatric speech-language pathologist in
  my clinical fellowship."; "We read every message." is the page's subtitle;
  the form asks "What would make Sona better?", with its helper text inside
  the boxes. **No "Recommend us?"** and **one privacy line**, "We use your
  email only to reply." (Travis, same day: "take out please leave out your
  child's name. And take out it isn't added to any mailing list"; both stay
  true, they are just unsaid). A clinician on the web still reads the
  student-name line. The body no longer carries `recommend`; the route still
  accepts it blank.

**Sound-focused review build (29 Oct 2026, Travis's request).** A parent may
pin one of the child's existing selected sounds as the current target, like
a language choice. Target changes stay in Settings behind Grown-ups; Home
and Books only display the shared `targetSound()`, with no child picker or
preference writer (Travis, 31 Oct 2026). Other focus sounds and all progress
remain. No saved pin
keeps the existing practice rotation. Active clinician homework wins and
disables family target changes. **Books shows only the current target's
stories** (Travis, 30 Oct 2026, superseding More books below): no other-sound
fold, free-book fallback or seasonal fallback. Changing the selected sound
switches the shelf. Unpinned play mode with no family target or homework can
still browse every sound. Access rules for every book remain unchanged.
Home's Books tag counts only free books on that shelf; it never advertises
a different sound's free title.
**Adventure Studio Home approved (Travis, 4 Nov 2026).** Travis chose the
new standalone comparison, changed its small coral label to **"Practice"**,
then explicitly said **"And then let's merge this new look."** This
supersedes the Play Map's appearance described below. The day's original
picture comes first beneath the buddy, Rewards and Grown-ups header; its
title and complete hook sit in a separate dark footer with the teal Start
today action. The smaller coral Practice area follows, showing the current
sound read-only, then the lavender Games and yellow Books cards with tilted
original artwork and drawn line arrows. The decorative trail, tomorrow pill
and map stars are removed. A completed day's main card still shows tomorrow
dark and stays inert; accurate day, locked/seen labels, access, earned replay
games and Books tags keep their shared rules. Talking stories keep their
original Home covers; the original story portraits and fallback chain stay.
Home stays silent and reads only. Practice is a visual landmark, not a new
session: no Gym route, microphone, scorer, cue or practice rule is added.
The measured fit keeps the whole Home still only when everything fits;
shorter screens may scroll safely, and the Arcade always scrolls. Release
validation and publication are tracked separately; this approval records
the requested appearance and merge authorization, not a completed release.

**Improved Play Map is the chosen Home (Travis and Rachel, 31 Oct
2026).** Rachel preferred the first direction; the improved Map has been
restored after the Studio comparison. This supersedes the tall game-video
Home and earlier compact layouts below. A large original portrait story
picture contains the Start action, accurate day, title and hook. Gold stars
represent only saved completed adventures, labelled with their real story
days; skipped days never become stars. Tomorrow is dark and locked, with no
early play. A completed day's story stays inert. Buddy, Rewards and Grown-ups
remain at the top, with Games and Books below the trail. The small current
sound badge is read-only; target changes stay behind Grown-ups. Home remains
silent and reuses original artwork. A bounded fit check caught 18 px of
overflow on the busiest 320×568 screen. Only the most compact layout now
visually hides the “Your games” heading, preserving its accessible label and
every replay button; that exact case passes. Release checks remain pending. The
Arcade still scrolls. Access, saved progress, models, cues and rep rules are
unchanged. Travis confirmed Rachel's approval of the parent-only target
behavior and the new books on 2 Nov 2026 (below).

The alternative Studio Home was saved outside the active Home. Unfinished
Practice Gym runtime changes and its standalone test are preserved in
`/private/tmp/sona-unshipped-gym-before-merge/` with exact hashes and a restore
note. They are excluded from the merge; `charge.html` and `sona.js` were
restored to their pre-Gym versions. Avatar work is deferred. Do not resume
either draft without a new request.

**Merge authorized (Travis, 31 Oct 2026).** Travis's explicit “merge”
supersedes the earlier keep-local instruction for the finished Play Map,
parent-only target settings, sound-specific books and existing review-branch
work. The unfinished Gym and avatar work are excluded. The full 164-suite
release battery remains unfinished and must pass before a push, along with
the required typecheck. The stopped pre-redesign run is not a release pass;
do not claim that publishing or the merge has completed before it happens.

**Release resumed (Travis, 2 Nov 2026):** “okay finish and release the home
screen and books first.” This resumes the stopped release of the approved
Map and sound-specific books. The latest main changes (#255/#256), including
name-first setup and the store-owned seven-day monthly trial on top, are
preserved. The Map keeps its measured layout; page movement is locked only
while its complete content fits, and the Arcade always releases that lock.
The new lock check fails the pre-fix page and passes all 21 compact Home
scenarios. A fresh full battery is still required before any push. GitHub
access was subsequently restored through the normal Git sign-in and a
successful push dry run; nothing has been published yet. **Rachel's review
confirmed (Travis, 2 Nov 2026): “Yes, Rachel has approved them”**, answering
the explicit question about the new books' words and pictures and the
parent-only target sound setting. This confirms that scope, not the separate
upstream Day 1 review questions recorded below. No Gym, avatar or new
clinical behavior is included.

The first 2 Nov release run stopped after 69 completed suites: 65 passed and four
failed on leftover test expectations (the new R book's title, the old Home
wash selectors and the retired Picnic alias). It was not a release pass.
The Picnic-specific tests were restored exactly from current main, the R
title guard now includes the exact new title and rejects off-sound books,
and the Home fallback check follows the approved Map. These are test-only
corrections; that candidate's production files remained identical to
`82d3c70e`. The next complete run (`250f4b4e`, 164 suites) exited 1: 154
passed, two retained outdated Home-wash/free-book shelf expectations and
eight timed out during system sleep. Neither run is a release pass.
The two stale checks now follow the Map's opaque picture fallback and the
selected-sound shelf; the free Rory check remains on an explicitly selected
R shelf. The affected activity suite passes 568 checks. Latest main #257
is integrated at `bbe56df1`, preserving `FREE_PLAY_ON = false`, its new
helpers and the sound-target readers. Its free-round suite passes 19/19.
Home, its CSS, Books and Settings are unchanged from `82d3c70e`.
The generated voice index changed only source line references and is
current. A fresh complete 165-suite run with the Mac kept awake from its
start is required against this frozen candidate before any push.
That third run also stopped (exit 143) after confirmed repeated machine deep
sleep despite a verified idle-sleep prevention assertion: 38 suites had
completed, 27 passed and 11 had timing failures. Its results are not a
release pass and justify no app or test expectation change. Runtime, tests,
tools and the voice index were frozen at `bbe56df1` at that stop. A fourth
run waited for Travis to confirm the Mac was plugged in, open and awake. The existing
late-web-charter-price assertion remains valid on source review: it tests
the separate annual web checkout, not the native monthly seven-day offer.

**Current release candidate (4 Nov 2026): `146fa107`.** Travis confirmed
physical readiness on 3 Nov. The fourth run then stopped deliberately after
eight green suites to integrate published main `4a30d86d` (#258/#259).
The integrated candidate preserves the approved Map, parent-only target pin,
strict sound shelf and seven eight-page books, plus upstream's TALK2 stories,
sixth Home fit step and test font normalization. The headless audio-output
fix is retained. Books and Settings remain unchanged; Home keeps its
fit-dependent scroll lock. All six focused groups exited 0: compact Home
21 scenarios, Home 761 checks, talking stories 61, setup stability 322,
setup screens 268 and trial hand-off 84. The clean tracked-source typecheck
also exited 0; the voice index is current (808 fixed lines, 80 expansions,
356 bank words).

The fifth full run was stopped on 4 Nov (exit 143): 75 suites completed,
with 19 failures/timeouts, while macOS repeatedly entered Maintenance Sleep
and DarkWake on battery despite the scoped keep-awake assertion. It is not
a release pass. The power record is
`/private/tmp/sona-r5-machine-sleep-evidence.log`; exact results are in
`/private/tmp/sona-home-books-release-20261103-r5-stopped.json`.
All 2,105 frozen source/test/tool files still match `1c2260c8`; no product,
test, tool or voice-index edit was made in response. No further local full
run is started automatically. **Review-branch upload exception approved (Travis, 4 Nov 2026): “Run full
checks on GitHub.”** This explicitly permits uploading the finished review
branch and opening its draft PR before a local full pass, so the complete
battery can run independently of this Mac. It does not waive validation:
production publication must wait for the complete passing checks. No upload
or release is claimed by this record.

Published main `ef791055` (#260, TALKCLIP) is also integrated. Its twenty
new clip/poster assets, recorder/capture tools, asset test and rulebook notes
are retained exactly. The approved Map keeps its original portrait picture:
its HTML, CSS and JavaScript are byte-identical to `1c2260c8`, with no video
element, reel loader or request, so these assets are not activated there.
The updated Node-only asset test exits 0 (35 clips); optional decoded-frame
checks are skipped because ffmpeg is unavailable locally. Voice-index
freshness still exits 0; no TypeScript changed. The new source manifest has
2,125 files. The complete battery is still pending; the limited pre-push
exception above is approved. This integration is not a release pass.

**GitHub validation and test portability (4 Nov 2026).** The approved
review-branch upload is complete; the first cloud run reported a genuine
failure in `speechevidencetest`: quick F counted 3 of 4 (246/247 checks),
with no script error. This is not attributed to Mac sleep. The same quick
suite passed 10/10 twice locally without changing any assertion or sound.
Main `4a30d86d`'s Ubuntu run `41750629238` passed the complete battery,
including F 4/4 and speech evidence 247/247. The headless
`--disable-audio-output` workaround is now scoped to macOS, where its clock
fix was demonstrated. Mac launch arguments remain identical; Linux launch
arguments now match main exactly. This is a test portability correction,
not proof that the flag caused the F failure. No product, fixture, scoring
or clinical threshold changed. Syntax and argument checks pass; a fresh
complete cloud pass remains required before release.

The first GitHub run (`41870353527`) completed all 165 suites: 163 passed,
with the quick-F failure above and one test-output portability error.
`compacthometest` tried to save its screenshot under `/private/tmp`, which
does not exist on Ubuntu. It now uses the shared `_env.OUT` contract
(`TEST_OUT` or the operating system's temporary directory); screenshot
filenames and all 21 scenarios/checks are unchanged. The corrected focused
run exits 0 on macOS with the standard `/tmp` default exercised explicitly.
A search of every test changed by this branch found no other absolute Mac
output path. No app, fixture or acceptance assertion changed. Both test
portability corrections require a fresh complete passing cloud run before
production publication.

The second GitHub run (`41876745642`, with the Darwin-scoped audio fix)
completed all 165 suites: 164 passed, and only the pre-fix compact screenshot
path failed. Speech evidence passed 247/247, including F 4/4; this is an
observed pass after the portability correction, not proof of causation.
The portable screenshot fix has now passed its 21 focused scenarios. A
fresh complete passing cloud run of the final candidate is still required.

**Latest first-day flow (upstream #251/#253, 31 Oct 2026) supersedes the
earlier Picnic-first review experiment.** Setup opens ordinary Fruit Slice,
through its existing practice page, for every age. Home then offers Day 1's
sound-specific talking story for R, S, L, Z or F, otherwise the original
lighthouse. The upstream fourteen-slot calendar and saved `t1` identity for
completed Day 1 remain authoritative. No `signature-v1` route or Picnic
alias is activated. `storyDay(id)` returns the upstream story object, not a
numeric display day. The target pin feeds the existing `rotSounds()` reader,
so the selected sound and active homework also govern the new Day 1 choice.
Upstream's speech prompts, three-saying word moments, counting and first-game
rules are preserved; their Rachel-review questions remain recorded below.

**More books, 8–12 pages** (Travis, 30 Oct 2026): the review adds one
eight-page story each for R, S, L, SH, CH and TH: Rabbit and the Rocket,
Seal and the Sock, Lion and the Lock, Sheep and the Ship, Chicken and the
Picnic, and My Thumb Paints a Gift. Bear's Lost Ball is a seventh new book
relative to published main, expanded from its six-page local draft: those
six lines/pictures stay, with two new play scenes before bed.
Every key is an existing initial-bank word; no target bank, age gate,
microphone, scorer or play-rep rule changes. All seven meet the fuller-book
whole-line phonology rule, with one independently stored picture per page.
The catalog holds 49 year-round books, 55 during October. The original 13
six-page books and existing twelve-page books remain unchanged.
**Keep the original artwork** (Travis, 30 Oct 2026): existing books including
Sunny the Seal are unchanged, and new book/adventure art matches the original
soft3D look. New art is versioned. Review sources/prompts live in
`design/sound-first-session/` and `design/adventure/fruitpicnic-*`.
**Rachel reviews the selected-target behavior, every new story line/key and
matching picture before release.** The review page and generated
`VOICE_SCRIPT.md` list the exact words. Travis confirmed on 2 Nov 2026 that
Rachel has approved the new books' words and pictures and the parent-only
target sound setting. Children's voice replacement remains
research only: no licensed,
clinically approved recording pack was selected or installed.

Sona (speaksona.com) — kids' speech-practice PWA in public/, Next.js API
routes, Capacitor iOS shell that remote-loads the site. Solo founder, ships
fast.

**Two people work in this repo.** Travis builds. Rachel is a pediatric
speech-language pathologist and co-founder — she owns clinical correctness.

**Her credential wording is settled — say exactly this.** Rachel holds an
**Idaho CF licence** (confirmed by Travis, 1 Sep 2026) and is a **Clinical
Fellow (CF-SLP)**: master's complete, supervised fellowship year in progress.
She does **not** hold ASHA's CCC.

So: **wherever Rachel is presented as an SLP, her name carries "MS, CF-SLP"**
(Travis, 29 Sep 2026: "make sure that it says everywhere that you're talking
about her being a SLP … that she's a CF. So like MS, CF-SLP" — reversing the
23 Sep call to leave the fellowship out). **The line is Travis's, word for
word** (1 Oct 2026: "need to add this to speaksona.com, the onboarding and
anywhere else where it mentions rachels credentials"): **"Built with Rachel,
MS, CF-SLP, a pediatric speech-language pathologist in her clinical
fellowship."** The plain words beside her name are always "a pediatric
speech-language pathologist in her clinical fellowship" ("in my clinical
fellowship" where she speaks): "Rachel Wardrop, MS, CF-SLP · Co-founder ·
Pediatric speech-language pathologist in her clinical fellowship", "Reviewed
by Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her
clinical fellowship", a sign-off "Rachel, MS, CF-SLP · Co-founder". It
replaced the 29 Sep line, "licensed pediatric speech-language pathologist",
which `shiptest` now keeps off every surface (her Idaho CF licence is still
real; the line just says where she is). **Wherever copy presents Sona's SLP,
it names her**: "Built with Rachel, MS, CF-SLP", "reviewed by Rachel, MS,
CF-SLP, a pediatric speech-language pathologist in her clinical fellowship" —
never an anonymous "built with a licensed SLP" or "our SLP". (A child's OWN therapist — "your SLP", "your
child's speech-language pathologist" — is someone else, and stays generic.)
**Her cards name nobody else** (Travis, 29 Sep 2026: "don't mention my name").
Never "fully licensed", never anything that suggests the fellowship is behind
her. `tests/shiptest.mjs` scans every public page, the manifest and every
`app/` and `lib/` source with comments stripped, and fails on: "Rachel" or
"Rachel Wardrop" followed by a clinician word without ", MS, CF-SLP"; an
anonymous "built / made / designed / shaped / reviewed with / by a (licensed)
(pediatric) SLP / speech-language pathologist" or "our SLP"; a page that puts
Rachel and "SLP" or "speech-language pathologist" in one sentence without
"MS, CF-SLP" somewhere on it; any CCC or "certified" claim; and any of the
pages that introduce her (parents, subscribe, trial, talk, slp)
missing it (Progress left that list on 5 Nov 2026, when it stopped naming
her).
One of those places is setup (Travis, 29 Sep 2026: a Meet Rachel screen with
her photo). **Since 22 Oct 2026 she has her own screen again** (Travis: "a
bigger slide of Rachel that's just like all by itself of like her
credentials"), the fourth of setup (since 1 Nov 2026 after the child's
name and the Fruit Slice demo; before that, before the name): her photo, big,
and the settled line word for word, "Built with Rachel, MS, CF-SLP, a
pediatric speech-language pathologist in her clinical fellowship.", shown
once (its first words are the heading, "Built with Rachel, MS, CF-SLP,", the
rest the line under it; `#rachelLine`'s own text is the whole sentence, its
start not drawn or read twice), and a pill, "Sona co-founder". Nothing else.
From 5 to 22 Oct 2026 (option B) she sat in an "About Sona" box on the ready
screen; the ready screen no longer carries her. Where her credential sits is
hers and Travis's to change. She still is a
Clinical Fellow: if an SLP, a district or a board asks, the answer is yes.

**Never "CCC", "certified", "board-certified" or "ASHA-certified".** The
landing page claimed "Licensed & board-certified (CCC-SLP)" until it was caught
— a specific, checkable false claim about a trademarked certification, on the
page that sells the app. `tests/iaptest.mjs` fails if it comes back, and if
the licence ever lapses or she moves state, that pin is where to start — and
setup's Rachel screen (`onboarding.html`, her line pinned word for word in
`tests/setupscreenstest.mjs`) shows her credential to every new family.
If a change
touches what a child is asked to say, how a sound is cued, what counts as
practice, or what an SLP is shown, it is Rachel's call, not an engineering
one. Surface those in the PR body so she can review them without reading
the diff.

## Where the money comes from (Travis, 20 Nov 2026)
**Speech therapists paying for Sona Pro through Stripe are the main revenue
channel**: $19.99 a month, unlimited family logins for their caseload (sold
on the GoHighLevel site's checkout and the dashboard). Families buying
Premium in the iPhone app (RevenueCat) stays on, as a side channel. So the
**family login a therapist makes** (the first screen's "I have a login from
my speech therapist", `/api/family/login`, then "Yes, share progress") is
the most important door in the kids' app, and the native rebuild Codex is
doing (Travis, 20 Nov 2026: the web app "lags and is jumpy" and the
keyboard covers things) must make it work first, end to end, with no price
screen for a covered family.

## Refer 3 SLPs, and the chat button (REFER1, CHAT1, 20 Nov 2026; reward changed 10 Dec 2026)
Travis: every dashboard account gets a link to share with other SLPs.
From 20 Nov to 10 Dec 2026 that paid **$8 a month cash** per active paying
customer, by hand from /leads.html (he had chosen cash over a bill credit).
On 10 Dec 2026 he replaced it: SLPs feel weird earning money off their
friends. **Refer 3 SLPs who are paying for Sona Pro, and your own Sona Pro
is free for as long as those 3 keep paying.** No new cash accrual. Nothing
was stored as a balance, so there is no ledger to pay down; do not delete
the referral records. And "a chat button for them to leave feedback ... use a
microphone if they want to just speak"; asked, he chose **the phone's own
dictation**. (He chose not to have a GoHighLevel app-builder prompt: the
dashboard works on phones, and the Sona for SLPs app is ready to submit.)
- **Refer 3 SLPs** (`lib/referral.ts`, `/api/slp/referral`, the dashboard's
  `#refer` page and menu item, both `data-sells`, so web only). Each account
  gets one code (`refCode`, `slpref:<code>`); the link is
  app.speaksona.com/?ref=<code>. The plans page keeps it 60 days
  (`sona.slp.ref`) and sends it with the sign-up; it rides in the signed
  pending sign-up, and **only a brand-new account takes it** (`referredBy`,
  set once in `finishSignIn`), never your own, never an existing account.
  **Paying** = a referred clinician's own Sona Pro in Stripe status
  `active` (past the free trial). Trialing, past_due, and an owned Sona
  Clinic do not count. At 3, coupon `sona-pro-refer-3` (100% off, forever,
  made the first time someone qualifies) goes on the referrer's own Sona
  Pro and comes off again below 3. `proration_behavior: none`. Re-checked
  on the subscription webhook and the daily cron. **Therapist to therapist
  only:** nothing a family does is ever read, so the creator-only rule
  below (no clinician earns on their own caseload) holds by construction.
- **/leads.html's "Referrals"** lists who is at 3 (Sona Pro free). It no
  longer totals a payout. A buyer from the GoHighLevel checkout counts
  only if their account was made through a referral link.
- **The chat button** (`#chatFab`, bottom right, every dashboard page, the
  app too: it sells nothing): "Message the Sona team", Help / Idea / Problem
  (categories question / feature / bug), a plain text box, and "Rather
  talk? Tap the microphone on your keyboard and speak." It posts to
  `/api/slp/feedback`, the same inbox as Talk to Rachel. **No page listens
  itself:** the browser's speech API sends audio to Google or Apple, and
  `mictest` bans it. Every word is Travis's to change.
`referraltest` plays it.

## Pricing — a free version, Premium, and the cohorts no flip can take back
**Current release (checked against `main`, 11 Nov 2026): families pay, and
only inside the iPhone/iPad app.** Read this first; everything below it in
capitals with a date is history, and the newest one wins.
- **Paid since 30 Sep 2026** (Travis: "separate free from paid" ... "we add
  the paywall today"). `FREE_MODE = false` in `public/sona.js` and
  `lib/pricing.ts`, unchanged since that day. The launch lock that kept
  families out until 2 Oct 2026 is long gone (see "The family app is locked
  until launch day").
- **The website sells families nothing** (Travis, 2 Oct 2026: "turn off
  payments on website"). `WEB_SALES = false` in the same two files:
  `/api/checkout` refuses a family purchase and a browser family is told
  Premium is in the app. Anyone already paying through Stripe keeps their
  plan. Clinician plans are still bought on the web and read neither switch.
- **What the iPhone price screen sells** (Travis, 11 Nov 2026: "7 days free
  then 9.99/mo and $59 lifetime"; the store price is $59.99):
  1. **Monthly: 7 days free, then $9.99 a month.** Top row, picked when the
     screen opens, tagged "Recommended". The 7 days are App Store Connect's
     introductory offer (set 2 Nov 2026), not a number in this repo.
  2. **One payment: $59.99** (`com.speaksona.app.lifetime`, since 22 Oct
     2026). Under monthly, no tag, no free days. The row's own label says
     "Lifetime" / "Yours Forever" (24 Oct 2026); the sentences `planWords`
     writes never say "lifetime".
  3. **No yearly row.** The 19 Oct 2026 build made it optional (shown only
     when RevenueCat's offering lists it), but `IAP_SELL_YEARLY = false`
     since 23 Oct 2026 ("get rid of the yearly option. I just want two
     payment options") hides it whatever RevenueCat says; `true` brings it
     back the 19 Oct way. The product stays in `IAP_PRODUCTS` so a yearly
     buyer still restores.
  Every iPhone price and free-day count comes from App Store Connect through
  RevenueCat: change it there, not here. The card's current rules are "THE
  FREE TRIAL ON TOP AND PICKED AGAIN (2 Nov 2026)" below; the store-side
  steps are in `NATIVE.md` ("One payment, a third row" and around it).
- **Era five's sweep shipped.** `_grandfatherFreeEra5()` was in the 30 Sep
  paywall build, so every device set up during the 24–30 Sep free window
  keeps Premium for good (see "Five free eras" below).
- **The web prices below are parked, not deleted.** The charter yearly
  ($59.99 for the first 50 families, then $99.99) and the web monthly ($9.99,
  no trial) sell only if `WEB_SALES` goes back on. Their rules stay true for
  that day and for Stripe subscriptions already bought. The web trial is
  still 3 days (`TRIAL_DAYS`), not the app's 7.

**The free version:** daily practice, **two games for each age group**
(Travis, 30 Sep 2026: "the two free games for older kids, the two free games
for younger kids"): **Fruit Slice and Piano Tiles** for 5-8 (Piano Tiles
turned free that day; Block Stacker, Sound Sprint, Flappy Glide, Rise Up,
Hoops, Soccer Goal and Dino Dig are Premium), **Feed Echo and Bubble Pop** for 3-4 (Bubble Pop came back from
Coming soon that day), and **one book, Rory and the Rainbow** (`FREE_BOOKS`
in sona.js). Everything else is Premium and greyed out ("ask a grown-up");
buying opens every finished game and every book. Unfinished games stay
closed regardless of subscription, trial or earned access, and since 19 Oct
2026 have no card on Home (see "Coming soon games are hidden"). **The daily
story is Premium too** (STORY1, 22 Oct 2026), by the books' rule: shown
locked where Sona can sell, and on a phone that cannot buy replaced by the
game of the day (see "Daily story (STORY1)"). **Since 3 Oct 2026 the free version is not every
family's:** where Sona can sell, a family set up from then on starts with the
trial (see "TRIAL FIRST" right below).

**TRIAL FIRST: THE PRICE BEFORE THE FIRST GAME, NOTHING FREE WHERE SONA CAN
SELL** (Travis, 3 Oct 2026: "lets add the paywall before they try anything in
the app. and then they unlock everything. so fruit slice and piano tiles and
feed echo and bubble pop are all part of paid or needing to start a trial";
then, with ReciMe's onboarding screenshots, "something like this. yeah home
locked", and "using chatgpt art"). One rule in `sona.js`, `freeVersion()`:
the free version (the free-tier games, `FREE_BOOKS`, and the practice that
opens them) is open only to
- **a phone that cannot buy:** an app build with no purchase plugin (the App
  Store's 1.0.4) or a browser while the website does not sell
  (`canSellHere()`). A wall nobody can pass is a broken app, not a paywall;
- **a household already set up on this build's first load:** the one-shot
  sweep `_keepFreeVersion()` stamps `sona.freever.v1` "kept" (set up: it was
  told those games were free) or "post" (not set up yet: it starts with the
  trial). It keeps the free version, never Premium; it reads no free era's
  stamp; and it is on `NO_IMPORT`, so a backup never brings it;
- **a family who joined through their speech therapist** (`slpVerified()`):
  every clinician page promises those families the free version. A pasted
  backup can carry `sona.slpok` and with it the free version (never Premium):
  accepted, since that is what those pages promise.
Premium from any source, a trial, or Sona being free open everything, as
before. These three were defaults Travis did not pick; ask him before
changing one. What follows from the rule:
- **PLAY STUDIO SETUP (Travis, 24 Oct 2026; supersedes the earlier visual
  descriptions below):** the approved cream/coral prototype is now the family
  setup. A short hello ("Little sounds. Big adventures."), separate Fruit
  Slice and Piano Tiles speed comparisons, then Rachel and the existing
  questions. **Since 31 Oct 2026** (Travis: "get rid of the slide that says
  speech practice through play. And maybe put that speech practice through
  play above the fruit slice game. And then the second one ... say the
  sound to slow the keys") there is no one-message slide (the `problem`
  step is gone): the Fruit Slice preview is headed "Speech practice.
  Through play." and the Piano Tiles one "Say the sound to slow the keys.",
  each under the kicker "See speech help". The demos use
  painted game pieces and offer Normal speed / After practice; they are
  silent previews, never microphone requests, speech verdicts or practice
  credit. They release their loops on departure/background and stay still
  under Reduce Motion. The old recorded reel assets remain available but
  are not loaded by setup.
  **Since 1 Nov 2026** (its demo and email-example parts undone on 4 Nov
  2026, below) (Travis: "we'll ask the child's name and age first,
  right after the hello. And let's improve them, make the demo speed
  buttons more clear, and play the slowdown by itself"; then "we can get
  rid of piano tiles as the demo. And just keep fruit slice"): a first
  setup is the hello → **name and age** → the Fruit Slice demo → Rachel →
  what they love → their games → therapy → sounds → minutes → email →
  (the build beat) → ready → (reminder) → the price → microphone →
  hand-off. **There is one demo, Fruit Slice's, and it plays itself**
  (`DEMO_PHASES` in `onboarding.html`): normal speed (3.2 s), then Echo's
  bubble glows and "Your child says “rrrr”" (1.6 s, the game still at
  normal speed), then the game slows down ("Slower!", "The game slows
  down!", the scene ringed teal, 3.8 s), round and round. Under it, in
  place of the two "Normal speed / After practice" buttons, three steps
  that light up as it plays, each with a bar filling for its phase: **"1
  Normal speed" › "2 Says “rrrr”" › "3 Slows down"**; a tap on one jumps
  there and it plays on from it. Off the screen or in the background it
  stops and starts again at normal speed. Under Reduce Motion nothing
  moves: the scene is a still frame, the steps do not advance and draw no
  bar, and a tap shows that step. The Piano Tiles demo and its script
  (`onboarding-piano-demo.js`) are gone. **Each sound on the sound picker
  carries a word** (Travis left this step to us): the letters, and under
  them the first start-of-word word in Sona's word bank (`Sona.WORDS`; the
  voiced TH has none, so its first word, "mother"), its sound's letters
  orange (`Sona.soundMark`), read as "R, as in rabbit", under one line,
  "Tap the sounds your child is working on." (it steps aside on a 4-inch
  phone, where the letters shrink so all nineteen fit). **The email step
  shows what the weekly email looks like** (Travis: "a small picture of an
  email or an example, like the Leo said his R sound 140 times this
  week"): a small card marked "Example", the real report's subject and
  lines (`lib/report.ts` `kidLines`) for the Monday email's made-up child
  (`lib/weekly.ts` `EXAMPLE`: "Last week on Sona: 86 reps", "Said their
  sound out loud on 4 days", "Reached the daily goal on 3 days", "86 reps:
  52 in practice, 34 in games and books", "Sound: R"), hidden while the
  keyboard is up on a short window. **It names no child**: the real email
  never says a name ("Child 1" with two), so the example does not either
  (Travis's "Leo" would promise what the email does not do; his to change
  only with the email itself). `setupscreenstest` pins it to `EXAMPLE`.
  **Travis's to change:** every word, the phases' lengths, the order.
  **Rachel's:** the example word shown for each sound (and "mother" for
  the voiced TH, a mid-word sound), the example report's words, and that
  the demo still shows R ("rrrr") to every parent, before any sound is
  picked. Returning families, second children and clinicians
  keep their shorter paths. Native keyboard, privacy/replay, purchase,
  reminder eligibility and explicit hand-off rules are unchanged.
  **Since 4 Nov 2026: the two old demos back, the games screen gone, and
  less text** (Travis: "I want to go back to the old two slides that we had
  on the onboarding for demoing what it's like to play a game. I don't like
  this new update. And then the slide that says games for Joe, let's
  improve it or get rid of it. It hardly shows anything additional ... the
  Joe's practice is ready page has too much text and so does the weekly
  progress. Get rid of the box above that's the example and underneath it
  ... instead of we'll also send occasional tips from Rachel, just say
  something like ... track weekly progress"). A first setup is now the hello
  → name and age → **the Fruit Slice demo → the Piano Tiles demo** (the
  31 Oct slides exactly: "Speech practice. Through play." and "Say the sound
  to slow the keys.", each with the two buttons **Normal speed / After
  practice** the parent taps; nothing plays by itself; `onboarding-piano-demo.js`
  is back) → Rachel → what they love → therapy → sounds → minutes → email →
  (the build beat) → ready → (reminder) → the price → microphone → hand-off.
  - **"Games <Name> will love" is gone** (the demos just before it show the
    same games playing). What they love is still asked and kept on the
    profile (`profile.interests`), but no screen now shows a result of it;
    `INTEREST_GAMES` went with the grid.
  - **The email step is the heading, the box and one line**: "Track your
    child's progress every week. Unsubscribe anytime." The example email
    card is gone, and so is "We'll also send occasional tips from Rachel."
    on this step (as on the landing pages since 25 Sep 2026). **The address
    still joins the email list**, so Rachel's tips still reach it; the step
    no longer says so. Travis's call; the clinician's own email step and the
    other email boxes keep the tips line.
  - **Since 5 Nov 2026 the email step is easier to say yes to** (Travis:
    "lower it so it's easier to press ... make skip less appealing and
    entering the email more appealing"). Top to bottom: "See their progress
    every Monday", three ticked lines saying what the report holds ("Days
    they practiced", "Times they said their sound", "Sounds they're working
    on": `lib/report.ts`'s lines in plain words, never a made-up example),
    Echo cheering in the room left (`echo-cheer.webp`, smaller or gone on a
    short phone, gone while typing), then, low by the thumb, "Your email",
    the box and "Unsubscribe anytime." ("Free." went on 9 Nov 2026,
    Travis: "remove free"), and the footer's **"Get the
    report"**. **An empty box no longer goes on as a Skip**: the button asks
    for the address ("Add your email, or tap Skip.", the box focused).
    **Skip is a small grey word at the top right**, across from "Sona" (the
    price screen's X), still one tap and 44 px. No "(optional)" on the
    label: the Skip says it. Every word is Travis's to change; the address
    still joins the email list as above.
  - **The ready screen is Echo, "<Name>'s practice is ready!", the chips and
    the Day 1 card**, the card one line ("Play a game, then read a book.").
    Gone: "Fruit Slice first, then <story>.", "A new story every day.", the
    therapy sentence ("Sona is practice for the days between speech
    visits." / "… you can do at home.") and "Sona practices — it doesn't
    test or diagnose." (the sounds screen still says it). The card still
    names Home's Day 1 story in `data-story` (`Sona.day1For`). **So the
    therapy answer is now shown nowhere**: it is still kept on the phone
    (`Sona.setupAsksSave`), and whether the question stays is Travis's call.
  Name uses the label "Age" with more space before it. Minutes are 3 / 5 /
  10, with five selected only for a fresh first parent; a restored skip or
  existing family retains its goal. At the existing six-reps/minute product
  conversion these save 18 / 30 / 60 reps, not a clinical dosage claim.
  Suggested games were a few larger previews, still filtered by the actual
  catalog, age and access (that screen went on 4 Nov 2026). Rachel's full
  credential remains. **The microphone step carries no grown-ups line since 31 Oct
  2026** (Travis: "let's get rid of the grown-ups audio is never uploaded,
  one try a day ... Just get rid of that"): only "Let Echo hear <Name>",
  "Turn on Echo's ears" and "Not now". The promise (`MIC_PROMISE`) stays on
  every other mic ask (the games, the books, the practice page). Home, Settings, stories, books and App
  Store artwork are outside this change.
  The setup offer keeps its complete benefits, store billing disclosures,
  trial eligibility, purchase/restore and legal links. Its Lifetime row now
  says "Lifetime", "Yours Forever" and "Billed today" under the store's
  amount (expressly superseding the older "never lifetime" wording below);
  its "Best Value" tag at the top right went on 2 Nov 2026, when the free
  trial row took "Recommended" there ("THE FREE TRIAL ON TOP AND PICKED
  AGAIN"). Prices and free periods
  still come from the store. The three benefit lines are bolder and have
  modest extra space above/below on screens that have room; compact layouts
  retain room for payment choices and legal links.
- **THE PLAN MOMENT, THEN STRAIGHT INTO A GAME (Travis, 31 Oct 2026:
  "build the plan moment and straight into day 1"; the same evening, "when
  somebody starts, I want them to go straight into either piano tiles or
  fruit slice. Because that's what is advertised and what people are
  seeing in the marketing ... day one, let's just say is to play a game and
  to read a book", then "Fruit Slice for everyone" and the daily story kept,
  after the game).** The beat and the card are a parent's first setup only
  (never a child walking setup again, a second child or a clinician); the
  hand-off's change is every family's:
  - **A short build beat before the ready screen.** As the parent moves on
    to "<Name>'s practice is ready!", the page shows Echo, "Building
    <Name>'s practice…" and their own answers coming in one by one (the age
    group, the sounds or "Every sound, easiest first", "N min a day": the
    ready screen's chips, one list, `readyAnswers()`), about 2.2 s, then the
    ready screen. Under Reduce Motion everything is there at once, about
    1 s. Silent, never recorded (`ph-no-capture`, and recording is turned
    off before it, REPLAY1), and nothing under it takes a tap or a key.
    Once a visit: Back from ready and on again goes straight there
    (`planBeat()` in `onboarding.html`).
  - **The plan card on the ready screen**, under the chips: Day 1 is a game,
    then a book. Fruit Slice's Home picture (`home-fruit.webp`), a "Day 1"
    pill and "Play a game, then read a book." (until 4 Nov 2026 also
    "Fruit Slice first, then <today's story>." and "A new story every
    day."; since then the story is only the card's `data-story`). The story is `Sona.day1For(sounds)` with the sounds
    setup is about to save: the talking story in the first sound that has
    one (R Robo's Rocket, S Sandy's Sandcastle, L Lulu's Lantern Party, Z
    Zippy's Zoo Parade, F Fizz and the Sleepy Fireflies, and since 2 Nov
    2026, TALK2, K Kiki's Camping Night, G Gus's Goose Chase, SH Shelly's
    Shell Show, CH Chip's Cherry Pie, TH Theo's Big Show; "Pick all sounds"
    gives Kiki, K being the first of them in play order), else The
    Lighthouse Sneeze (now only P, B, M, N, T, D, V, J and the voiced TH); `_talkDay` uses the same rule (`_talkFor`), so the
    card and Home can never disagree. Where this child is shown no story
    (`Sona.storyShown()` false: a phone that cannot buy, without Premium)
    the line is "Fruit Slice first, then a book." "A new story every day."
    sits under the card only where a story is named. A picture is never
    broken: one that has failed by the time the screen is drawn is left out,
    and the card is its words; one that fails while the screen shows keeps
    its empty box, so nothing moves. On a phone 600 px tall or less the
    picture steps aside so a long name still fits. (From the morning to the
    evening of 31 Oct 2026 the card was the story alone, with the story's
    own picture.)
  - **"Let's play!" opens Fruit Slice** (its practice page first,
    `Sona.firstGameStart()`, `/charge.html?game=arcade-slice.html`) for
    every age (Feed Echo is no longer the 3-4s' first game:
    `firstGameKey()` in `sona.js` answers "slice") and for a family back
    from the price as well. **This replaces the 17 Oct 2026 "go to the
    homepage" after a purchase** (below) and the morning's "straight into
    Day 1" (`storyNow()`, gone): today's story waits on Home, the card's
    "read a book". An unpaid family is still sent to the price, never handed
    a locked game; a clinician still ends on Home.
  - **Travis's and Rachel's to change:** every word ("Building <Name>'s
    practice…", "Day 1", "Play a game, then read a book.", "Fruit Slice
    first, then …", "A new story every day."), the beat's length
    (`PLAN_BEAT_MS`, 2200; 1000 under Reduce Motion), and Fruit Slice as
    every child's first game. **For Rachel:** a 3-4 year old now starts on
    Fruit Slice, a big-kid game with hearts, where Feed Echo was built for
    them; and its "Say it 5 times" page asks their sound before the game.
  `setupscreenstest` (the beat, the card, `day1For`, the fit),
  `setupsteadytest` (the card from its first frame, a late picture moves
  nothing), `replaytest`, and `onboardingtest`, `firstgametest`,
  `setupbuytest` and `trialfirsttest` (where "Let's play!" goes) play it; `_phone.mjs`'s
  `setupWalk` waits the beat out.
- **FREEPLAY1: ONE FREE ROUND BEFORE THE PRICE, BUILT SWITCHED OFF (2 Nov
  2026)** (Travis: "its cuz they wanto to try it first so lets come up with
  something where they get a free session", then "lets make day 1 just be a
  game like fruit slice ... no charge up just str8 to the game", and, as the
  parent most likely plays it, no hand-off screens; he agreed to wait about
  two weeks, to ~16 Nov, to see whether the 7-day trial alone is enough,
  then turn this on). **`FREE_PLAY_ON = false` in `sona.js`** is the one
  switch. On, for a family who owes the price (`trialFirst()`, not a
  clinician) and has never had the free round on this phone
  (`Sona.freePlayDue()`):
  - leaving setup's ready screen (or the reminder screen) goes on to the
    microphone, not the price (the store is still asked whether this Apple
    ID already has Premium); the microphone, either answer, goes straight
    into **one round of Fruit Slice** (`playFree()` in `onboarding.html`,
    `Sona.freePlayStart()`): no "Hand the phone to <Name>!" card and no
    "Say it 5 times" page. The round opens on the play token the practice
    page would have written (`gameAccess`'s "earned"), written by setup's own
    tap; nothing comes from the address. It ends the tab's recording
    (REPLAY1) as the hand-off does;
  - the household's one round is spent the moment it opens
    (`sona.freeplay.v1`, this phone's: `NO_EXPORT` and `NO_IMPORT`), so a
    reload, a quit or a second setup never makes another;
  - the round is the round (waves, hearts, Super Slice, the say-it cards and
    a new life all ask the child's sound as ever); its end card keeps its
    title and best line and has ONE button, **"Keep playing!"**, to the price
    (`/subscribe.html?setup=1`, with setup's grown-ups stamp:
    `Sona.freePlayEnd()`), with no "Back home" or "Play again"; the ✕ goes to
    the price too. There, "Not now" goes to a locked Home, and a purchase to
    Home with everything open (the microphone was asked already);
  - a phone that cannot buy, a family with Premium, and the switch off: the
    flow as before. The tests turn it on for a tab with sessionStorage
    `sona.freeplayon` = "1", honoured on a test server only.
  **Travis's to change:** the words ("Keep playing!"), Fruit Slice as the
  game, and when to turn it on. **For Rachel:** the free round has no "Say
  it 5 times" page before it, so a child's first ask of their sound is Echo's
  mid-round Super Slice ask or the card between waves. `freeplaytest` plays
  it.
- **SETUP, REBUILT FROM SCRATCH: SELL SONA, A FEW QUESTIONS, THE PRICE, THEN
  THE PHONE IS HANDED OVER** (Travis, 22 Oct 2026: "I want to do a
  completely new onboarding ... from scratch. I want animation ... make it
  live, animated. We want to sell the product in the onboarding ... simplified,
  some of the slides have too many words"; he approved the storyboard, then
  "ok go build it all"). It replaced option B (4-5 Oct 2026). For new
  families only: a family already set up keeps everything. A parent's first
  setup is the hello → **"Speech homework is hard at home."** → **"Practice
  through play."** (the games playing) → **Rachel on her own** →
  name and age (**"Who's practicing?"**) → **"What does <Name> love?"** →
  **"Games <Name> will love"** → **"Is <Name> in speech therapy?"** →
  sounds (**"Which sounds?"**) → **"How long each day?"** → **"Get the weekly
  progress report"** → (a short build beat, since 31 Oct 2026) → **"<Name>'s
  practice is ready!"** → (**"Want a
  reminder before your free trial ends?"**, where it can be kept) → the price
  → microphone ("Let Echo hear <Name>") → "Hand the phone to <Name>!" →
  Fruit Slice, for every family (31 Oct 2026, above). A headline and at most
  one short line a screen; **every word is a default for Travis and Rachel to
  change.** A child set up before walking setup again (`REWALK`: Back from the
  first game, a second visit) gets the questions only if the household was
  never asked them (no `sona.setupasks.v1`: set up before 5 Oct 2026): hello,
  name, therapy, sounds, minutes, the email step while the household has
  none, ready, microphone. Any family set up since, a second child, or a
  family already asked gets hello, name, sounds, ready, microphone; the clinician's own setup is unchanged. Five progress segments,
  one a question (name, what they love, therapy, sounds, minutes); the screens
  that sell, the email step, ready, the reminder, the microphone and the
  hand-off take none. The machinery under it is the old page's (the globals
  `draft`, `ORDER`, `ORDER_PARENT`, `ORDER_SLP`, `REWALK`, `obPhone`, the tap
  lock, the name step's keyboard system, the replay hooks, the draft, the way
  to the price and back), and so are its pins. `onboardingtest` walks it,
  `setupscreenstest` holds the new screens, `setupsteadytest` the steadiness,
  `replaytest` the recordings; `tests/_phone.mjs`'s `setupWalk(page, to,
  answers)` walks it by the screen showing, so a new screen is taught once.
  - **The hello is alive** (Travis: "make it live, animated"). The orchard
    without Echo painted in (`orchard-game.webp`, the Fruit Slice practice
    page's own; `welcome-orchard.webp` has him painted in and is no longer
    used), and ONE live Echo on the path: on a visit's first hello he hops in
    with a squash, says "Hi! I'm Echo!", "Sona" drops in letter by letter and
    "Speech practice kids love." rises; then he bobs, now and then waves
    (`echo-welcome` and `echo-wave` faded into each other), a cloud drifts, an
    orange drops from a tree and rolls to a stop, a star twinkles. CSS
    keyframes only (transform and opacity: a session recording holds no
    stream of changes), in a layer outside `.ob` that is drawn on the hello
    alone and hidden while the page is held blank; the loops never live
    inside a step (a test settling a step finishes its motion, and a loop
    would throw). Its button is "Get started", the last thing to fade in on
    a first hello, and it takes no tap until it has (1.75 s, `hello-wait`).
    **Under Reduce Motion nothing in setup moves, and each screen's first
    frame is its last** (the review of 22 Oct 2026: `sona.css` cuts an
    animation to 0.001 ms but keeps its delay, so a delayed one showed its
    first keyframe: the problem screen's game card was invisible for 1.15 s,
    then jumped): Echo stands on the path and says hi, the problem screen's
    before and after are both in place, the ready screen's sparkles are not
    drawn and Echo cheers there, the reel is one still poster under its
    heading (which stays), and "Get started"
    takes a tap at once. `setupsteadytest` watches the problem and ready
    screens for 2.3 s and holds Reduce Motion's first frame to where the
    motion-on run ended.
  - **The problem** (redone 23 Oct 2026, Travis: "the flashcard solved
    with games ... slide isn't very good. It's either too fast or just
    confusing. Like the picture of a game shows up too quickly"): a before
    and an after, one under the other, each a picture and its own words:
    three flashcards (rug, red, run) beside "Flashcards / turn into
    fights.", then, a clear beat later (1.5 s), Fruit Slice's painted card
    beside "Sona's games / turn into practice.", ringed teal. Each fades up
    in place, once; nothing is tossed or flies. A statement, nothing stored.
  - **The reel** (Travis, 22 Oct 2026: "Do like a little clip of a few
    games so that parents can see it"; redone 23 Oct 2026: "I want it to
    take up the whole screen. And I want it to rotate through fruit slice,
    piano tiles, and Flappy Glide ... they're saying ... the letter R ...
    And then the game slows down"; then "i dont want a darkened screen up
    there just have it say practice by playing ... for 2 seconds and then
    fade it away. other than that they just watch the game being played",
    and the words: just "practice through play"): three clips of real play
    (`REEL_ORDER`: Fruit Slice, Piano Tiles, Flappy Glide, round and round),
    4 s each, filling the screen (a layer outside `.ob`, `#reelBox`, as the
    hello's is: a step slides in with a transform, which boxes a fixed
    layer into it). In each clip the game's own top bar shows Echo asking
    for the R sound ("Say rrrr when Echo asks"), the child heard ("Got
    it!") and the game slowing down (Super Slice, slow keys, the slow help).
    The heading, "Practice through play.", is a cream card in the middle of
    the screen that shows for two seconds and fades away (opacity only, so
    it keeps its focus and a screen reader still reads it); then only the
    game, Back (on a cream pill) and Continue. No caption, no darkening, no
    sound. In the iPhone app the layer starts under the status bar (the
    clip's own top bar never sits under the clock or the Dynamic Island,
    where its ✕ would look like a way to close); on a screen wider than a
    phone (an iPad, a laptop window, aspect 3:5 or wider) the whole 1:2 clip
    shows, centred on the dark backdrop, since filling the screen there cut
    off its top bar and Echo's ask (the review of 23 Oct 2026). Filmed frame by frame by `tools/setupreel/record.mjs`
    into `public/assets/setup/reel/<key>.mp4` and a poster `<key>.webp` (see
    SETUPREEL1 below; `setupreeltest` holds the files), two muted inline
    videos taking turns. A phone that cannot play them or refuses to start
    one (Low Power Mode, the tests' Chromium) gets the posters, changing
    every 4 s; a game with no poster its painted Home card. Off the screen
    nothing plays; under Reduce Motion it is the first game's poster, still,
    and the heading stays. **The R example:** every clip is filmed on R,
    before any sound is picked, so a parent of a 2–4 year old sees R, a
    sound not asked of that age (`SOUND_NORM`): Rachel's to rule on, with
    which moment each clip shows (Travis's).
  - **Setup makes no sound** (Travis, 23 Oct 2026: "turn the sound off when
    they press the buttons in the onboarding"; "Hear Echo", setup's one
    sound since 22 Oct, went with the reel's redo the same day): no tap
    chime on any button, chip, tile or answer, the build overlay's ticks
    included, and no voice.
  - **Rachel on her own screen** (Travis: "a bigger slide of Rachel that's
    just like all by itself of like her credentials"; she sat on the ready
    screen from 5 Oct): see her credential section above.
  - **"What does <Name> love?"**: seven tiles, any number (Sports, Music,
    Dinosaurs, Animals, Space, Building, Food), each a piece of the games'
    own painted art; Continue or Skip, nothing picked for them. Kept on the
    profile as ids (`profile.interests`) when asked (an older profile's story
    themes stay when not). **(Since 4 Nov 2026 the games screen is gone and
    the picks order nothing on screen; what follows is its history.)** The
    picks only ordered the next screen: **"Games
    <Name> will love"** shows the games a pick fits first, ringed, then the
    rest, each part in Home's order (`INTEREST_GAMES` in `onboarding.html`:
    sports Hoops and Soccer Goal, music Piano Tiles, dinosaurs Dino Dig,
    animals Sound Sprint and Feed Echo, space Rise Up, Flappy Glide and
    Bubble Pop, building Block Stacker, food Fruit Slice and Feed Echo; the
    pairs are Travis's to change; the games opened on 22 Oct 2026 joined
    them: sports Race Car, animals Puppy Bath and Fish Tank, space Space
    Trip, Rocket Blast and Bedtime Stars, building Castle Builder, Robot
    Builder and Build a Snowman, food Pizza Chef and Birthday Cake). The grid
    is the catalog's (never a Coming soon game; where no price follows, only
    the games that phone opens), with no Free or Premium label, and **a peek,
    not the catalog** (#232, 22 Oct 2026, when 18 games opened and the grid
    ran off a phone): nine games of one age group, or three little-kid and
    six big-kid games with no age (`SELL_CAP`), the loved ones first so the
    cap never hides one, each group's rest counted under it ("and 7 more",
    `.sell-more`). They change nothing a child is asked to say.
    **The ids are setup's own** (`sports`, `music`, `dinosaurs`, `animals`,
    `space`, `building`, `food`: `INTERESTS` in `onboarding.html`), no longer
    the story themes (`dragons`, `space`…) the parked adventure reads:
    `library.html`'s hidden adventure tile and the parked `story.html` take
    `profile.interests[0]` as a story theme ("A brand-new sports story"), so
    map the ids to a theme before either comes back (a comment in each says
    so; `story.html` also reads `dailyMinutes`, now 5, 10 or 15, as a story's
    length).
  - **The two questions are one tap each and can be skipped.** **Therapy**
    ("Yes" / "No" / "Not yet", since 16 Oct 2026, Travis: "add a no so
    there's yes, no, and then not yet"; "Not yet" is the old "Not right now",
    id `t_no`, and "No" is `t_none`; "Your answer stays on this phone.")
    changes nothing a child is given: it puts one true sentence about SONA
    on the ready screen, never one about the child ("Sona is practice for the
    days between speech visits." / "Sona is practice you can do at home.",
    the second for both No and Not yet; Travis took "It does not replace a
    speech therapist." off the second on 15 Oct 2026). **"How long each
    day?"** (Travis, 22 Oct 2026: "more so like how many minutes per day";
    5 min / 10 min / 15 min) replaced "How many days a week will you
    practice?": a real setting, the daily goal in reps (`MINUTE_REPS`: 30,
    60, 90; 5 minutes is the 30 every family had by default), saved as
    `profile.dailyGoal` beside `profile.dailyMinutes`, the goal Home's gift
    button fills toward and Progress shows (Settings until #233, 22 Oct 2026, moved the picker). Skip leaves both as they were. A second child is
    never asked (as the days a week were not) and keeps the default 30
    reps (whether a second child should be asked is Travis's call). The
    days a week are no longer asked, and **setup writes none**: a new
    family's goal reads as 4 days (`Sona.goalDays()`; Progress still offers
    3, 4, 5 or every day, Settings no longer), and the weekly report names a plan
    only for a child whose days a grown-up picked (REPORT1 sends `gw` only
    when `profile.weeklyGoal` is set; with none the email says "Reached the
    daily goal on N days" and never "That's the plan you set."). **The
    minutes table is Rachel's call, and so is this edge of it:** it is one
    table for every age, so a 2–4 year old can be set to 15 minutes, 90 reps
    a day; the daily chest and goal days come only on a goal day, so a
    little one who plays only Feed Echo and Bubble Pop needs about 18 rounds
    for a chest at 90 (six at the default 30). The words, the two sentences,
    the minutes-to-reps table (and whether it should differ by age) and how
    much practice a family is asked for are Rachel's.
  - **Built on defaults, for Rachel and Travis to rule on** (22 Oct 2026).
    Rachel's: every word a child's parent reads in setup; 5/10/15 minutes as
    30/60/90 reps a day (and 90 for a three-year-old); the R example shown
    to every parent, a 2–4 year old's too; that a recording
    may show what the child loves; that the therapy screen now says "stays on
    this phone". Travis's: every word; the interests and the games each
    fits; the reel's order; the reminder's words (the notification's are
    NOTIFY1's); that a re-walk by a household never asked the questions
    (set up before 5 Oct 2026) is asked the minutes again (and the email
    step while the household has none), while one set up since is not; that
    the reminder ask is only on a first setup.
  - **The email comes before the price** (Travis, 13 Oct 2026: "also move
    the email box before the price"). It used to be on the hand-off, after
    the price, so a parent who closed the price was never asked. Now it is
    its own one-tap-skippable step (`updates`) before the ready screen,
    asked once per family and only while the household has no parent email
    (`Sona.parentEmail()`). It is not one of the questions and has no
    progress segment. It is optional: Skip goes on (since 5 Nov 2026 an
    empty box and the button do not: see above), and a
    wrong-looking address stays with one line ("That email doesn't look
    right."). (Since 4 Nov 2026 its line was "Track your child's progress
    every week. Unsubscribe anytime.", and since 5 Nov "Unsubscribe
    anytime." ("Free. Unsubscribe anytime." until 9 Nov) under "See their
    progress every Monday": see above.) Travis's line, "We'll also send occasional tips from Rachel.
    Unsubscribe anytime.", is on screen before anything is sent. **Its
    heading is "Get the weekly progress report"** (Travis, 15 Oct 2026: "i
    want the setup page to say get the weekly progress report", with no
    "Optional. Rachel's tips…" line under it; Echo's bubble says "Want a
    weekly report?"), **and the report is real**: an address given here sets
    `profile.weeklyReport`, and only that sends a child's numbers (see "THE
    WEEKLY PROGRESS REPORT" under the email list). The address is saved in the
    profile and posted once, by `postParentLead()` (the address and nothing
    else), to `/api/lead` (`source "app-setup"`, role `parent`, nothing
    about the child), when the parent leaves the ready screen (or the
    reminder after it), before the price, never waiting on the network. The hand-off has no email box and
    no ×. After a Skip, the one other place to give an email is Settings'
    weekly report switch (23 Oct 2026, WEEKLY1).
  - **The therapy answer stays on the phone**: a household key
    (`sona.setupasks.v1`, `Sona.setupAsks()`), not in the profile, not in a
    backup (`NO_EXPORT`), in no request, event, title or log. In a browser
    Meta's pixel reports the words on tapped buttons by itself, so the setup
    page's pixel tag carries `data-autoconfig="off"` (that page only; whether
    the landing pages should too is Travis's call). Asked once per family.
    PostHog's session recording (REPLAY1, below) is off while this question
    and the ready screen are on screen, and both steps carry `ph-no-capture`,
    so no recording holds the answer.
  - **The ready screen** (shorter since 4 Nov 2026: no therapy sentence and
    no hedge, see above) ("<Name>'s practice is ready!", Echo cheering with
    a sparkle that plays once, no sound) repeats only what the parent said
    (the age group if given, the sounds, or "Every sound, easiest first",
    and "N min a day") with the therapy sentence and "Sona practices — it
    doesn't test or diagnose." Never "plan", an age norm, a result or a
    price. On a first setup it also carries the plan card, Day 1 as a game
    and a book (31 Oct 2026, "THE PLAN MOMENT" above): a fact about Sona's
    calendar, never about the child. **The profile is saved when the parent leaves it** (or the
    reminder screen after it), before the price and before the microphone.
  - **The reminder ask** (Travis, 22 Oct 2026: "can we add push
    notifications and have that be a step in the onboarding where we ask
    them to turn it on to notify them a day before their trial ends"):
    "Want reminders during your free trial?", "A practice reminder each
    day, and one the day before it ends." (since 30 Oct 2026, NUDGE1; until
    then "Want a reminder before your free trial ends?", "One notification,
    the day before."; the trial reminder shows about 30 hours before the
    end, so a cancel still counts: NOTIFY1), a teal "Turn on reminders"
    (`Sona.nudgeConsent()`, the yes to the daily ones, then iOS's own Allow
    box, `Sona.notifyAsk`) and a cream "Not now"; Echo says "I'll give you
    a heads-up!". Only on a family's first setup, in an iPhone build that can
    set one (`Sona.notifyAvailable`), while iOS has never been asked
    (`Sona.notifyState()` "prompt"), and where the price follows
    (`trialFirst()`) — **and only for a buyer the store says will be given
    free days** (the review of 22 Oct 2026: an Apple ID that already had them,
    a reinstall or a second iPad, is charged today and must never be told
    about "your free trial"). As the ready screen shows, beside the
    "already has Premium?" ask, setup asks the store for its plan
    (`Sona.storePlan`) and, where sona.js has it, iOS for its real answer
    (`Sona.notifyRefresh`, NOTIFY1: `notifyState` alone is a guess on a page
    that has not heard from iOS), both feature-checked and bounded together
    at 2.5 s (`remindAsk`). Leaving ready shows the reminder screen only when
    the monthly row, the one the price screen picks on arrival, is `"free"`: a product with free days and a buyer
    Apple has not called ineligible (a definite "not eligible" is `"paid"`),
    **and the store is sure of it** (`plan.sure`, the price line's own test
    in `trialReminderOn`: a "new subscribers" row may charge today, and the
    price screen then promises no reminder, so setup asks none).
    No store answer by then: no reminder screen, never a guess. The ready
    screen's Continue waits on that ask ("One moment…") only while it is in
    flight; a store that found a purchase meanwhile skips the screen too.
    Either answer, or "Not now", goes on to the price; nothing is set here
    (the reminder is set only once a free trial really starts: NOTIFY1).
    While iOS's Allow box is up both buttons and Back are still; a bridge
    that never answers holds the screen 12 s at most (`REMIND_ASK_MS`; NOTIFY1
    itself waits 60 s), then it goes on to the price. Its two buttons are its
    way on (no Continue), and leaving it is leaving the questions: the
    profile is saved then. The words are Travis's and Rachel's; asking only
    where the store offers this buyer free days (and skipping the screen
    when it has not answered) is a default Travis did not pick (the
    alternative, words that assume no trial, is his call).
  - **Leaving the questions goes to `/subscribe.html?setup=1` when
    `trialFirst()` says so** (after asking the store once whether this Apple
    ID already has Premium, `Sona.setupWall()`, 2.5 s at most; the grown-ups
    check is marked passed), else on, in the page, to the microphone. A
    clinician's own setup still ends on Home.
  - **The look** (Travis: "not sure I love the greenish button"): the main
    buttons are a brighter teal (#11b3b0, edge #0a8784: a #16c2be → #0e9c99
    face, a dark teal shadow under the white words), a picked chip, tile or
    answer a teal ring on a pale teal fill; words on the page's cream, no
    cards. Every colour is `onboarding-crafted.css`'s (the page's own
    `<style>` is layout only). The price screen's button
    (`.planbuy .btn.go` in `crafted-family.css`) takes the same teal with
    the one-payment change of 22 Oct 2026 (the lifetime work, which owns
    that file), so the two buttons a parent taps in a row match.
  - **A purchase or a restore comes BACK to setup** for the microphone and the
    hand-off: a tab-only marker (`sona.setupafter.v1`, `Sona.setupAfter()`)
    written when setup leaves for the price. **The hand-off's "Let's play!"
    then opens Fruit Slice** (Travis, 31 Oct 2026: "when somebody starts, I
    want them to go straight into either piano tiles or fruit slice", then
    "Fruit Slice for everyone"; see "THE PLAN MOMENT" above), as it does
    for a phone that never left for the price. From 17 to 31 Oct 2026 it
    went Home (Travis, 17 Oct: "once I start a trial, I don't want it to go
    jump straight into a game. I just want to have it go to the
    homepage"), and on the morning of 31 Oct to Day 1's story. The marker picks a screen and
    grants nothing; without it (app closed on the price) the family lands on
    Home and the games ask for the microphone themselves.
    `Sona.firstGameStart()`'s mark is written by the hand-off's last tap.
  - **Nothing moves under a finger:** for about half a second after a setup
    step changes, and after the price card changes shape, taps are ignored.
  - **The name step holds still** (Travis, 15 Oct 2026: "the onboard feels
    jumpy especially on the page where i put the name and age"). In the
    iPhone app the keyboard shrinks the whole page about half a second after
    it starts to rise, and setup's screen-height rules laid the name card out
    again on the way up and down: Echo came and went, the heading shrank or
    vanished, the box and the age choices jumped by up to 190 px, Continue
    sat under the keyboard and then jumped 300 px, and an age tap closed the
    keyboard and did all of it under the finger. Now the step has one layout
    that already fits above the keyboard, sized by the phone and never by
    the keyboard (`html.ob-short` / `ob-tiny`, `obPhone` in
    `onboarding.html`: the window's height, taken only with no box focused
    and the keyboard down; in the app an iPad turned while the keyboard is
    up takes its screen's height the new way at once, and the window's own
    once the keyboard is down, while on the website a turn waits for the
    keyboard to go down (a browser's bars make its window 80-180 px shorter
    than the screen); on a touch screen only, so a short laptop
    window, a clinician's setup in a browser, keeps the progress bar and the
    label, and its margins and Continue follow the window's height like the
    screens around it). The cost: no Echo and no "So Echo knows who to cheer
    for." on this one screen (the line is still the box's spoken
    description; Travis's to bring back); and under Reduce Motion nothing in
    setup fades, Continue included. **The smallest size (`ob-tiny`) also
    has no progress bar on this screen, and the box's label is read, not
    drawn.** It goes by the touch window's height with no keyboard, not by
    the phone's size: 600 px or less, or 700 or less when 340 wide or less.
    So it is a 4-inch iPhone, a Face ID iPhone in Display Zoom (320×693, in
    the app: its notch and taller keyboard leave it less room than an
    iPhone SE), **and also any bigger iPhone whose window is that short in
    Safari**: a 4.7-inch iPhone on the website is about 553 px tall under
    Safari's bars, so it loses the bar and the drawn label too. Whether a
    phone on the website should keep them is Travis's call: nothing breaks
    either way. **In the iPhone app** an age tap keeps the keyboard up; **on
    the website** it still lets go of the box, because nothing there lifts
    Continue above the keyboard and the keyboard going down is what shows
    it. Continue steps aside while the keyboard rises and fades in above it;
    an iPad's hardware keyboard (a height under 80) is no keyboard to the
    layout and moves nothing; leaving the step with the keyboard up draws the
    next screen once, at full height (`whenRoomy`); during the tap lock no
    tap takes the focus off the box (a double tap on "Let's go!" or Back, a
    tap on an age or the box's label); every step slides in as one piece,
    and under Reduce Motion each screen's first frame is its own (sona.css's
    0.01 ms transitions painted it in the last screen's layout). Only two
    things still change its size. A window taller than 700 px that the
    keyboard leaves 400 px or less (an iPad on its side) takes the `ob-tiny`
    layout while the keyboard is up. And a phone whose keyboard is too tall
    for its own size (on an iPhone SE, over 280 px, the footer counted: a
    third-party keyboard with a number row; Apple's is 260) takes `ob-tiny`
    as that keyboard first starts to rise, and keeps it (`ROOM` in
    `obPhone`): with motion on that is while the step fades in, under
    Reduce Motion its first two frames show the bigger size. Without it
    the age choices sat under the footer, and a tap on "5–6" pressed
    Continue with no age picked. A phone never changes size for a keyboard
    its own size fits above (an iPhone SE with a 268 px keyboard, and a
    phone in Display Zoom, used to lose the bar and the label as the
    keyboard rose, the box jumping 67 px). The email step still re-lays out
    for the keyboard as before. `setupsteadytest` measures every frame at
    390×844, 375×667 and 320×568, with motion on and under Reduce Motion,
    again with the SE's taller keyboards (268, 280), keyboards too tall for
    it (291, 320) and at 320×693 (300, 336), turns a phone on the website
    and narrows a laptop window while a name is typed, and plays each of
    these edges.
- **The price is ONE screen** (the two ReciMe-style screens before it are
  gone): a two-row timeline, **Today** ("Everything opens. Nothing to pay
  today.") and **the billing day** (the store's price starts "unless you
  cancel at least 24 hours before", Apple's own measure), one button, and
  "Not now" in plain sight. See "THE IPHONE SELLS ONE PLAN" for where every
  word comes from. **No email reminder is promised:** since 16 Oct 2026
  Sona sends one ("Your free days end soon", RCHOOK1, below), but only to a
  parent who gave the app an email, so the price screen never promises that
  email, and the words email and notify, and remind outside the one line
  below, may not appear on it (`pricescreentest`, `setupbuytest`,
  `planwordstest`). **The one line, since 22 Oct 2026** (Travis: setup asks
  iPhone for its Allow box, so the phone itself reminds, NOTIFY1; "THE TRIAL
  REMINDER ON THE PRICE SCREEN", below): under the button and its small
  print, **"We'll remind you the day before it ends."**, only when `Sona.trialReminderOn(picked
  row)` says this phone will show it AND the picked row is a free trial
  (`planWords`' `headsUp`, painted into `#iapAhead`; the page feature-checks
  the function), and only on a row whose free days are certain (`plan.sure`;
  on a "for new subscribers" row Apple may charge today, with no trial and
  so no reminder). Never on a charged-today row or the one payment, never
  otherwise; `planwordstest` holds it to that word for word and
  `pricescreentest` (1d, 15c) plays it. The words are Travis's and Rachel's
  to change. "Paywall viewed" and the one-shot (`planShown`) count only once
  a priced card is on screen.
- **THE PRICE SCREEN IS ONE ROW, NO DATE, AND AN X (Travis, 6 Oct 2026, with
  a reference paywall: "too many words ... I don't want it to say Friday
  October 9th I just want it to say three days", then "Get rid of not now ...
  just like a subtle X in the top right", "get rid of the built with Rachel
  information on the bottom", "just say cancel anytime period").** This
  replaces the two-row timeline described just above and under "THE IPHONE
  SELLS ONE PLAN". On Apple's card, as an offer: Home's game pictures and
  Echo, the headline, "Unlimited access", three features with small icons
  (every game and every book · real speech practice in every game · "No ads,
  ever"), then one row that looks like a picked radio: "Monthly" over "3-day
  free trial", the store's price as "$9.99/mo" on the right. Under it one
  check line, "No payment today · Subscription auto-renews", the button
  ("Start practicing!", his words; charged today it stays "Subscribe — $9.99
  a month"), and one small line: "3 days free, then $9.99 a month. Cancel
  anytime." Restore Purchases looks like Terms and Privacy beside it. No
  header, no line under the headline, no "at-home practice companion" line,
  no Rachel line under the offer (her
  line is still on setup's Rachel screen and on Settings › Your plan). **The X
  IS "Not now"** (the same link, labelled "Not now" for a screen reader), so
  it leaves exactly as before. Every word is still `Sona.planWords`' and the
  store's: `name`, `sub`, `amount`, `check`, `note`, `noteLast`; `rows` is
  always empty. Charged today: "Charged today" under the name and
  "Subscription auto-renews". Not sure of the free days: "3-day free trial
  for new subscribers", no "No payment today", and the "Only new subscribers
  …" note between the row and the button. **"No ads, ever" is a promise:**
  Sona shows a child no ads; do not add one without taking the line off.
  **Since 23 Oct 2026 the card is two rows: this monthly row on top,
  picked, and the one payment under it** (below, "TWO ROWS: MONTHLY ON
  TOP"); the yearly row of 19 Oct is no longer sold.
- **"Not now" goes to Home with everything locked:** every game and book is
  "Premium" and Home's Books door says "Premium"; no microphone ask and no
  hand-off. Settings then says "Plan: none yet", never "free version".
- **A tap on a grey game or book opens the price at once** (Travis, 4 Oct
  2026: "I want it to open automatically if they click on a game that is
  grayed out"): no "Ask a grown-up" note, no grown-ups check, straight to the
  plan screen as the offer on that game (`?from=<game>`, a book `?from=library`,
  Home's locked story card `?from=adventure` since 22 Oct 2026, STORY1),
  for any family Sona can sell to (`offerOnLock()`), free version or not. The
  plan screen asks no check for a `?from=` visit that shows the offer: Apple
  wants a parental gate before a buy screen only in its Kids category, which
  Sona is not in, and Apple's own sheet asks for Face ID or the password
  before anything is bought. A `?from=` visit that shows no offer (Premium
  already, a phone that cannot buy, an unknown game) is Settings › Your plan
  and goes through the check. On a phone that cannot buy, the note stays:
  there is nothing to open. A typed address to a grey game (`?locked=` from a
  bounce) still shows the note: it is not a tap.
- **No surface tells such a family something stays free.** Home's "Free"
  label and "1 free book", the plan screen's third check, its card lines, its
  header line, "What stays free", the decline ("Not now", never "keep the free
  version"), the Premium page's notes: each asks the rule. The website's cost
  answer (`parents.html`) no longer promises free games ("Sona is free to
  download …"), and the Terms say who keeps the free version. The old
  `/families` page, the Next `/subscribe` page and `trial.html` still describe
  the free version: true in a browser (which cannot sell), and nothing in the
  app links to them.
- **Known and left for Travis:** a family sent by a speech therapist who
  opens the iPhone app (not the website) meets the trial too, unless they
  bring their link across (Settings › Moving to a new phone?), though the
  clinician pages promise them the free version. (The Apple card's "3 days
  free" tag and button were typed until 5 Oct 2026; since then every line on
  it is painted from the monthly product's own answer.)
- **THE OFFER, ONCE, FROM HOME** (Travis, 13 Oct 2026: "yeah, let's show
  the offer again"). Some families' Home locked with no offer ever on screen:
  set up on the App Store's 1.0.4 (no purchase plugin, so setup skipped the
  price and opened the free games) after the 3 Oct build stamped them "post",
  then updated to a build that can buy, which took the free version away.
  Now, the next time Home opens for a family who owes the price
  (`trialFirst()`: a phone that can sell, no free version, no Premium, no
  trial), is set up, is not a clinician's own setup, and has never been shown
  the offer on this phone, Home is not painted: the store is asked once (2.5 s
  at most, `Sona.setupWall`, so a payer who reinstalled is found and gets
  Home), then the plan screen opens as the offer (`?from=home`, "Unlock every
  game for <Name>", no grown-ups check, as a grey-game tap), and its X comes
  back to Home. **Once per phone, whatever they do:** `subscribe.html`
  spends `sona.offerseen.v1` once the offer frame is up, from ANY door
  (setup, a grey game, a first run, Home), AND the store gave a definite
  answer (a priced card, which also spends `sona.planmoment.v1`; nothing to
  sell; Premium already there). **An error card is not the showing:** a frame
  the store never priced ("We couldn't reach the App Store.") marks only that
  visit (`sona.offerseen.tab`, sessionStorage, so X never loops) and counts a
  try (`try:N`); the next launch tries again, three tries at most, so a
  broken store never opens an error card on every launch.
  `Sona.homeOfferDue()` only reads. While the store is asked, Home shows only
  its background (2.5 s at most, on that one load). The mark is on `NO_EXPORT` and
  `NO_IMPORT` (true of this phone); `planmoment` still travels, so a backup can
  take the offer away, never add one. Never on `?gate=`, `?locked=` or a
  preview. Who it catches: the 1.0.4 households above; a household set up on
  1.0.5 before 13 Oct whose setup price never showed a figure; a "post"
  household whose Apple Premium lapsed; a browser household only if
  `WEB_SALES` turns on. **Travis's to know:** it is the first time Home opens
  the plan screen by itself, so whoever holds the phone (maybe the child) sees
  it, as a grey-game tap already does. Test seeds: a set-up `_phone.mjs` seed
  carries the mark unless `homeOffer: true`; a suite seeding a "post"
  household by hand on a phone that can sell sets it too. `homeoffertest`
  plays it.
`tests/trialfirsttest.mjs` plays the rule on every kind of phone, setup's last
tap, both screens, "Not now", the first game after the free days start, a
store that sells no free days or never answers, and the smallest phones.

`premium()` recognizes subscriptions, founders, free-era families, founding
pilots, and covered caseloads. Never a fixed count of free games: the plan
screens name them from the catalog, and the free book from `FREE_BOOKS`.
Clinician dashboard and Caseload Premium work stays separate and intact.

**Era five shipped in this build:** `_grandfatherFreeEra5()` keeps Premium for
every device already onboarded when it first loads this build (the window
that opened when #140 restored free on 24 Sep 2026). Preserve all five
sweeps. `tests/freetest.mjs` checks that both pricing switches agree. The
next free window, if there is one, gets its own sweep in the build that ends
it, never before.

**Before families can buy on the iPhone** (Travis's tasks, not this repo).
On 1 Oct 2026 none of the three was true, so **only the web checkout sold**:
1. **The app build must carry the purchase plugin.** 1.0.4, the build on the
   App Store, does not (`@revenuecat/purchases-capacitor` is missing from the
   iOS project in `~/Documents/SaaS`; 1.0.3 build 6 had it). Without it the
   app has no buy button: `Sona.iapAvailable()` is false.
2. **RevenueCat:** the yearly product attached to the `full` entitlement. It
   was attached to none (only an old `lifetime` product was), so a purchase
   would have been taken by Apple and left the app locked.
3. **App Store Connect:** the yearly subscription approved at the price he
   wants. It was listed at $79.99, under a description saying $59.99.
`NATIVE.md` says how to check each. **Since 5 Oct 2026 the iPhone sells the
monthly plan alone**, with 3 free days (see "THE IPHONE SELLS ONE PLAN"
below): `com.speaksona.app.monthly` approved in App Store Connect at the
monthly price with its free introductory offer, and in RevenueCat's `full`
entitlement. All three were true that day (1.0.5 Ready for Distribution).

**THE CHARTER PRICE IS TRUE BY CONSTRUCTION, OR IT IS THE BANNED ANCHOR AGAIN
(19 Sep 2026).** This repo already threw out one struck-through price
($119.88) for anchoring against a number nobody could pay. "$59.99 for the
first 50 families, regular price $99.99" is honest only because spot 51 really
is charged $99.99: `/api/checkout` reads `charterSpots()` (`lib/charter.ts` —
Stripe `subscriptions.search`, memoised a minute, falls OPEN if Stripe is
unreachable so a lookup failure never costs a family $40) and picks the tier
at the moment of purchase, whatever any page showed. Every surface reads that
same count — `/api/charter` for the static pages, `charterSpots()` for the
landing page — and the in-app plan screen disables its button until the count
answers, so a parent never taps $59.99 and meets $99.99 on the Stripe page.
A spots-left number is printed ONLY when Stripe answered it; a fallback count
is a guess, and a guessed scarcity number is the one thing no surface may show.
A spot is a subscription that checkout stamped `tier: charter`, in any status
but the two "never finished paying" ones; the yearly subscriptions from before
the offer existed carry no stamp and are not spots — they are Travis's own
test purchases ("dont count", 19 Sep 2026).
`tests/chartertest.mjs` pins the counting rule and every surface.

The word is **charter**, never **founding**: "founding family" already means
the free SLP-referred cohort, with a banner on Home saying so, and one word
for a paid tier and a free one is a support ticket. `CHARTER_LABEL` in
`lib/charter.ts` is the one user-facing constant. The arithmetic rule extends:
$99.99 ÷ 12 = $8.3325, so "**under $8.50 a month**" and never "$8.33".

The native card shows none of this. App Store Connect owns the iOS price;
mirroring the charter tier there is an ASC introductory offer, not a change in
this repo — `NATIVE.md` says what and why.

**TWO WAYS TO PAY: YEARLY, AND MONTHLY AGAIN** (Travis, 1 Oct 2026: "we need to
add to the paywall a $10 a month option. So that does not have a free trial.
That's a pay today, but the $59.99 has a three-day trial. And have that as the
default option selected"). Monthly was retired on 18 Sep 2026 and is back on
sale: **$9.99 a month, charged at purchase, no trial** (`MONTHLY_CENTS` /
`MONTHLY_PRICE` in `lib/charter.ts`, the one figure checkout, `/api/charter`,
the pages and the Terms use). The yearly plan keeps its 3 free days and the
charter price, and **it is the one picked when the plan screen opens**.
- **The plan screen** (`subscribe.html`, web and Apple cards, offer and
  Settings views): two boxes that are radios, yearly picked, **one button**
  under both. Everything true of only one plan follows the pick, from one
  paint function per card: the button ("Start 3 days free" / "Subscribe —
  $9.99 a month"), the billing line and "no charge today" (yearly only),
  "charged today" (monthly only), the small print and the heading. Nothing
  yearly stays on screen beside a button that charges today. The monthly box
  says **"Charged today"**, never "no free trial" (Travis, 1 Oct 2026: "dont
  say no free trial at the bottom"), and never the word "free" at all.
- **Under the button, one line: the day they are billed** (Travis, 2 Oct
  2026: "there's still too much information ... just briefly say like what
  day they'll be billed on the bottom"). Yearly: "Free until October 5, then
  $X a year." and, on Apple's card, "Renews unless canceled in Settings →
  Subscriptions." (on the web, "Cancel anytime.": a web buyer has no cancel
  button "in your account", and Stripe's page spells out the renewal). The
  date is the same +3 days the charge uses; the price is the store's string
  on Apple's card and the charter figure on the web, so the line never names
  a different number from the box above it, and it never promises a reminder
  itself: on Apple's card the one line that may ("We'll remind you the day
  before it ends.", NOTIFY1) is its own, shown only where the phone will set
  that notification, and RCHOOK1's email follows an App Store trial for a
  parent who gave the app an email, never a web purchase. It replaced a dated three-row timeline and the
  Apple card's paragraph of small print, and the web's yearly small print
  steps aside for it; monthly keeps its own line, which says how to cancel.
  What Apple requires stays: each plan's price and period, the renewal, where
  to cancel, and Restore Purchases, Terms and Privacy as links. The button is
  setup's teal (`.planbuy .btn.go` in `crafted-family.css`, "for
  now": painted art for it has not arrived), since 22 Oct 2026 setup's
  BRIGHTER teal (Travis: "not sure I love the greenish button"; a
  `#16c2be → #0e9c99` face, a `#0a8784` edge and shadow, a white label with
  a `#087572` shadow), so the two buttons a parent taps in a row still
  match (`pricescreentest` 14).
- **Monthly never touches the charter.** `/api/checkout` has its own short
  branch for it — its own amount, a month interval, no `trial_period_days`,
  **no `tier` stamp**, inline `price_data` only (never an env Price), and it
  does not even call `charterSpots()`. Routed through the yearly block it
  would be charged $59.99 or $99.99 every month. Its price does not move when
  the charter closes, and no surface calls it "charter" or gives it a
  spots-left number.
- **Only the plan screen can ask for it, by the exact word.** `pickPlan` sells
  monthly for `"monthly"` and nothing else; a missing plan, a typo or "month"
  is the yearly plan. **A plain GET link is always yearly**, whatever its
  `?plan=` says: an old ad or email link has no plan screen and no grown-ups
  gate in front of it, and must never open a pay-today checkout.
- **On the iPhone the store owns every figure.** Since 5 Oct 2026 the Apple
  card is not two ways to pay but one plan (see "THE IPHONE SELLS ONE PLAN"
  right below); the web card, which sells nothing while `WEB_SALES` is off,
  keeps both. No dollar saving and no ratio on the Apple card.
- **The comparison figures did NOT come back with it.** **$119.88** and
  **"save $59.89"** are still banned, on every surface, in both pricing
  states (`chartertest`). Twelve months of $9.99 is a real price again, but
  the saving is $59.89 only while the charter price lasts: at family
  fifty-one the yearly plan is $99.99 and the saving is $19.89, and on the
  iPhone the numbers are Apple's.
- **The receipt is Stripe's.** `/api/checkout/session` answers only a session
  Stripe marks `complete` (an opened, unpaid form used to unlock Premium), and
  the success page takes the plan from the subscription's interval, never
  from the address: a monthly buyer is never told "$0 charged" or shown the
  charter line.
`caseloadtest` plays the checkout route against a fake Stripe (what each plan
is charged, charter open and closed); `progtest` and `iaptest` play the pick on
both cards; `firstgametest` keeps both boxes and the button on the first
screen at seven phone sizes with the charter line showing, and re-prices
every yearly figure when the price check answers late.

**THE 3-STEP TRIAL TIMELINE (Travis, 4 Nov 2026: "let's just leave the
pricing options as they are ... But let's add a 3-step trial timeline";
made shorter on 5 Nov 2026: "just a little bit too busy")**. The rows, their
order, the pick and the tags are unchanged. Under the rows, only while the
picked row is a SURE free trial counted in days (3 or more; a week reads as
7): **Today** "Free" › **Day N-1** "Reminder" where this phone will show the
reminder (`trialReminderOn`), else "Still free" › **Day N** "$9.99/mo" (the
store's amount) (`planWords`' `steps`, drawn across the card in
`#iapTL.steps`). On such a card the check line ("No payment today ·
Subscription auto-renews") steps aside (`check` is empty: the steps say it)
and the small print under the button carries the renewal: "7 days free, then
$9.99 a month. Auto-renews. Cancel anytime." When the middle step is the
reminder, the line under the button ("We'll remind you the day before it
ends.") steps aside too: one promise, said once (`PLAN_STEP_HEADS_UP`, the
only other reminder word `planwordstest` allows). No dates, still (6 Oct
2026). Never on the one payment, a charged-today row or a not-sure row.
Every word Travis's and Rachel's to change. The same days: **setup's
reminder screen shows Sona's two real notifications** (NUDGE and
TRIAL_REMIND, word for word, marked as iPhone draws them); **Rachel's
screen** centres the line under her name and draws no comma at the end of
the heading (it is still read aloud, `.sr-comma`, so her line reads as one
sentence); and **setup's two game demos swap by themselves** (Travis, 5 Nov
2026: "I don't want them to click on it to see it. I just want it to auto
do it ... 1 to 2 seconds"): Normal speed 2 s, After practice 2 s, round and
round, the matching button shown picked (`DEMO_SWAP_MS` in
`onboarding.html`); a tap jumps to a side and the swapping carries on; each
demo starts on Normal speed; nothing swaps off screen, in the background or
under Reduce Motion. `pricescreentest`, `planwordstest`, `setupbuytest`,
`notifytest`, `iaptest`, `trialfirsttest`.

**THE FREE TRIAL ON TOP AND PICKED AGAIN, 7 DAYS, "RECOMMENDED" (2 Nov
2026)** (Travis, after asking whether the trial or the one payment should be
the default: "I just changed it to a 7-day trial at App Store Connect ...
put it at the default option ... just have the second option be a way of
pointing people to the monthly 7-day trial and make it more of an easy
choice"). This replaces the order, the pick and the "Best Value" tag of
"THE ONE PAYMENT ON TOP AND PICKED" right below (the rest of it stands), and
brings back "TWO ROWS: MONTHLY ON TOP" further down.
- **Monthly on top, picked when the screen opens** (its free trial: "No
  payment today", "Start practicing!"), the one payment under it
  (`kindsOf`, the markup's order, `APPLE.pick` "monthly" in
  `subscribe.html`). Why: a parent from an ad has not seen their child
  play yet, and "No payment today" is the easiest yes; the one payment
  beside it still makes the month look small, and anyone who wants to pay
  once can.
- **The free trial row wears "Recommended"** (top right, where "Best Value"
  sat), only on a card of more than one row, only while that row is a free
  trial, and not beside the yearly row if it is ever switched back on (its
  own "Best value" is `planWords`'). **The one payment wears no tag**: it
  still says "Lifetime", "Yours Forever", the store's price and "Billed
  today". `paintRow` in `subscribe.html`; the tag's place is
  `onboarding-price-studio.css`.
- **The 7 days are App Store Connect's** (Travis set the monthly
  introductory offer to 7 days there on 2 Nov 2026): every word on the
  Apple card follows the store by itself ("7-day free trial", "7 days
  free, then $9.99 a month. Cancel anytime."), and the free week gets its
  daily practice reminders (NUDGE1: about four) and the reminder 30 hours
  before it ends (NOTIFY1). Nothing in this repo types the app's trial
  length. **The website's own card, `/api/checkout`'s Stripe trial,
  `trial.html` and the Next `/subscribe` page still say 3 days**, true of
  the web checkout, which sells nothing while `WEB_SALES` is off; matching
  them to 7 is a change to the Stripe trial too, Travis's call.
- **Travis's to check outside this repo:** the App Store listing's own
  description and screenshots, if they name 3 days, and any ad that does.
  **Measure it:** leave this for 2 to 3 weeks and read /leads.html's "Free
  trials" report (TRIAL1) and RevenueCat's money per price-screen view.
  `pricescreentest` (1b) and `setupbuytest` play it.

**THE ONE PAYMENT ON TOP AND PICKED (31 Oct 2026)** (Travis: "I want to put
the lifetime as the default. So put it at the top, like above monthly. And I
want to switch the 7-day free trial down to 3-day trial"). This replaces the
order and the pick in "TWO ROWS: MONTHLY ON TOP" right below (the rest of it
stands).
- **The one payment first, picked when the screen opens**, the monthly row
  (its free trial) under it (`kindsOf` and the markup's order in
  `subscribe.html`, `#iapLife` before `#iapPlan`; `APPLE.pick` starts at
  `"lifetime"`). So the card opens on the one payment's words and button
  ("Billed today"), its "paywall viewed" counts that pick, and the heads-up
  line ("We'll remind you the day before it ends.") shows only once a parent
  taps a sure free Monthly row. A one-payment row that arrives late (the card
  showed monthly alone first) still comes in unpicked; one that goes away
  while picked takes the pick to monthly; with none, the card is the monthly
  row alone, as before.
- **The free days are App Store Connect's**, not this repo's: the card says
  what the store's introductory offer says (`planFree`). Travis set the
  monthly subscription's introductory offer back to 3 days free there on 31
  Oct 2026 (it was one week from 19 Oct), and every line follows by itself:
  "3-day free trial" on the row, "3 days free, then $9.99 a month." under the
  button. Nothing in this repo types a trial length.
- **Setup's reminder ask still follows the monthly row** (it asks when the
  store is sure that row is a free trial), although the one payment is now
  picked on arrival: a parent may still pick the trial, and its daily and
  last-day reminders need the yes asked before the price. Asking only when
  the trial is the picked row would mean never asking (Travis's call).
  `pricescreentest`, `setupbuytest` play it.

**TWO ROWS: MONTHLY ON TOP AND PICKED, THE ONE PAYMENT UNDER IT (23 Oct
2026)** (Travis, with a screenshot of three rows: "We need to get rid of the
yearly option. I just want two payment options"; first with the one payment
on top and picked, then the same day: "can we just have the ... a month as
the top default option and then below it is the pay one time?"). This
replaces the yearly row below and the pick under "ONE PAYMENT, A THIRD ROW".
- **No yearly row:** `IAP_SELL_YEARLY = false` in `sona.js` (beside
  `IAP_PRODUCTS`) stops `storePlan` asking for the yearly product even when
  RevenueCat's offering lists it, so `plan.year` is always null and no page
  (the price screen, the Premium page, setup's reminder ask) shows a year.
  `IAP_PRODUCTS.annual` stays for restore; `true` brings the row back by the
  offering, as built on 19 Oct. Taking the yearly package out of the
  offering in RevenueCat is tidy but not needed.
- **Monthly on top, picked when the screen opens** (its free trial: "No
  payment today"), the one payment under it (`kindsOf` and the markup's
  order in `subscribe.html`; `APPLE.pick` starts at `"monthly"`). Why the
  free trial is the default: most parents take the row already picked, and
  "No payment today" is the easiest yes for one who came from an ad; the
  one payment beside it still makes the month look small. With no
  one-payment row the card is monthly alone, as before; one that arrives
  late comes in unpicked, and one that goes away while picked takes the
  pick to monthly. The prices are App Store Connect's: changing monthly to
  $7.99 there changes the card by itself.
- **Setup's reminder ask** follows the monthly row (the one picked on
  arrival again): it shows when the store is sure that row is a free trial.

**TWO PLANS ON THE IPHONE AGAIN, AND A 7-DAY TRIAL** (Travis, 19 Oct 2026, until 23 Oct 2026,
"yes" to a funnel expert's review: one plan leaves a parent only "buy or
don't buy"; two let them compare; 3 days is too tight to see a child use it).
This replaces "one plan, no pick" below.
- **Yearly above monthly, yearly picked on arrival**, one button under both;
  the button, check line and small print follow the pick, and the button buys
  the picked product (`Sona.buyPlan`). Each row's words are its own
  product's store answer and eligibility (`plan.year`). **"Best value"** sits
  on the yearly row only when the store's yearly price is below twelve
  monthly ones; still no saving in dollars and no ratio. The page is sized
  to fit with either plan picked, so a tap moves no row; a yearly row that
  appears after the card showed monthly alone comes in unpicked.
- **The yearly row shows only when RevenueCat's current offering lists
  `com.speaksona.app.annual`** (`Purchases.getOfferings()`) and the store
  returns it; missing, slow or throwing, the card is the monthly row alone,
  exactly as before. That listing is Travis's switch, because on 1 Oct the
  yearly product was attached to no entitlement and a sale would have
  charged a parent and unlocked nothing: attach it to `full`, then add it to
  the current offering.
- **The free days are the store's.** Travis sets the introductory offer to
  one week in App Store Connect; `planFree` reads a week as "7 days", so the
  card, the Premium page and the small print follow by themselves. The
  welcome emails no longer name a number ("Try Sona free."). The web card,
  `/api/checkout`'s Stripe trial and `trial.html` keep 3 days: the website
  sells nothing.
- **No "<Name> wants to play <Game>" line** on the offer: by then the one
  tapping is the grown-up. The headline names the game.
- **A parked game is never offered:** `?from=<a Coming soon game>` is
  Settings › Your plan, behind the check.
`pricescreentest` (1b, 15, 15b) and `planwordstest` (2b) play both rows.

**ONE PAYMENT, A THIRD ROW (22 Oct 2026, iOS 1.0.9)** (Travis: "ok go build
it all", the one-time purchase on the price screen; "i dont wanna say
lifetime"). Apple's card can show a third row, under monthly.
- **The product:** `IAP_PRODUCTS.lifetime = "com.speaksona.app.lifetime"`, a
  NON-CONSUMABLE in the same `full` entitlement, App Store name "Sona
  Premium, One Payment", $59.99 (Travis's to set in App Store Connect; the
  card shows the store's price). The id is the store's and never shown. **It
  is July 2026's "Sona Lifetime" ($79.99) product, edited, not a new one:**
  App Store Connect never reuses an id, and Apple's buy sheet shows the
  display name, so a leftover "Sona Lifetime" puts the word on screen.
- **No "Best value" beside it:** the yearly row's tag compares twelve monthly
  prices, so it goes whenever the one payment shows at a price at or under
  the year's, or the two cannot be compared (one payment $59.99 under a
  "$59.99/yr · Best value" would be a false comparison).
- **Shown only by the yearly row's rule:** RevenueCat's CURRENT offering
  lists it (among its packages or as its `lifetime` package; one
  `getOfferings` read serves both rows, `_offered`) AND the store returns it
  by its own id with a price (`iapProduct("lifetime")`, category
  `NON_SUBSCRIPTION`). Missing, slow (the same 1.2 s grace), throwing, an
  unnamed product, no price, or one that claims free days: no row, the card
  exactly as before. No monthly product sells nothing, this row included.
  It is `plan.life` on the Plan `storePlan()` answers: always "paid", `per`
  "once", no eligibility asked.
- **Its words (`planWords`, Travis's to change):** "One payment" over "Yours
  to keep. No subscription.", the store's price with no period; picked, the
  check line "One payment · Every update included" (since 1 Nov 2026,
  Travis: "instead of one payment, no subscription, have it say one payment
  every update"; it was "One payment · No subscription": the one payment is
  the `full` entitlement for good, so every new game and book is in it),
  the button "Start practicing!" (since 31 Oct 2026, Travis: "change paywall
  button to 'Start practicing!' for the lifetime option too ... not get sona
  prem"; it was "Get Sona Premium — $59.99") and the small print "One
  payment of $59.99. No subscription." (kept, so a parent reads that it
  never renews).
  Never "lifetime", "free", "Best value", a trial or a renewal (planwordstest).
- **The pick (until 23 Oct 2026; now see "TWO ROWS: MONTHLY ON TOP"):** yearly, monthly, then the one payment, top to bottom; yearly
  picked on arrival (monthly without a yearly row), never the one
  payment; a row that arrives on a card a parent is reading comes in
  unpicked, and one that goes away while picked takes the pick to monthly
  (`take()` keeps the row the parent was reading while it is there). The fit
  holds for every row picked (`APPLE.others`, `APPLE.alt(kind)`), so a tap on
  any row moves no row; for three rows on the smallest phone in the longest
  shape one more level closes the rows up (`fit9`, last, never reached with
  one or two rows). The arrow keys go round all three.
- **Buying and keeping it:** `Sona.buyPlan(plan.life)` buys it through the
  same one purchase call (`purchaseStoreProduct`; an old plugin's
  `purchaseProduct` with type "inapp"); success is the `full` entitlement on;
  the list hears "paid" (`_tellPlan`); Restore finds it by the same
  entitlement; it never arms the trial reminder. RevenueCat tells the server
  with `NON_RENEWING_PURCHASE`, already "paid" in `lib/revenuecat.ts` (the
  welcome series stops; no note is queued: nothing ends).
- **The web sells no such thing** (`/api/checkout` is subscription mode only,
  `iaptest`): the one payment is Apple's alone.
- **The Premium page and Settings › Your plan:** in the app the Premium
  page's price line names the one payment when the store's answer carries
  it ("…, or one payment"), and the cancel line says a one payment has
  nothing to cancel.
- **Travis's tasks (NATIVE.md, "One payment, a third row"):** the existing
  non-consumable edited in App Store Connect, submitted with the build; in
  RevenueCat, attach it to `full`, THEN add its package to the current
  offering (offered but not attached, Apple would take the money and open
  nothing). **Travis's to know:** a family who bought the one payment and
  still has an old subscription that later ends would be told "We miss you
  at Sona" by RCHOOK1 (its EXPIRATION does not know of the one payment). It
  cannot happen from Sona's own card (an Apple ID with Premium is never sold
  a second plan), only from a subscription bought somewhere else beside it.
`planwordstest` (2c), `pricescreentest` (1c, 15c) and `rcwebhooktest` (3b)
play it.

**THE IPHONE SELLS ONE PLAN: 3 DAYS FREE, THEN $9.99 A MONTH** (Travis, 5 Oct
2026: "get rid of the annual option and update the copy so that it says three
days free, then $9.99 a month", after giving `com.speaksona.app.monthly` a
free 3-day introductory offer in App Store Connect). On the Apple card of
`subscribe.html` (offer and Settings views):
- **One plan, no pick:** the tile says "3 days free, then $9.99 a month."
  (Travis's words, built from the store's answer), the button "Start 3 days
  free", and the two-row timeline above it. Charged today: "$9.99 a month,
  charged today." and "Subscribe — $9.99 a month", no timeline.
- **The store decides every word, and the page types none.**
  `Sona.storePlan()` asks for the monthly product only, through
  `iapProduct("monthly")` (which refuses any other id), and answers one of
  `free` / `paid` / `none` / `owned`; `Sona.planWords(plan)` returns every
  sentence the card may show. `subscribe.html` ships no price, no day count
  and no "free" of its own: until the store answers the button reads
  "Checking the App Store…", and with no answer in 4 seconds the card says
  "We couldn't reach the App Store." with Try again and Not now. A store with
  no monthly product, or one that answers with the yearly product, sells
  nothing in its place. A late answer repaints the card by itself.
- **The buyer's own eligibility is asked** (the plugin's
  `checkTrialOrIntroductoryPriceEligibility`; Apple gives free days once per
  subscription group). A definite "not eligible" removes the free days. When
  the phone cannot tell (the call is missing, slow or unsure) the free days
  still show, but nothing is stated as plain fact: the rows say "new
  subscribers" and a line says "Only new subscribers get 3 days free.
  Otherwise Apple charges $9.99 today. Apple shows your exact terms before
  you confirm." An Apple ID that already holds Premium is told "You already
  have Sona Premium. Welcome back!" and sold nothing.
- **Never less able to sell than before:** purchase goes through the calls
  real phones already use; every new native call is optional and may only
  ever leave the card as if it did not exist.
- **The yearly product is not removed from sale in App Store Connect:** Apple
  says that also stops renewals for anyone who bought it. It is only no
  longer offered, and `IAP_PRODUCTS.annual` stays in `sona.js` for restore.
- **Not changed:** the web card and `/api/checkout` (the website sells
  nothing while `WEB_SALES` is off; turning it on would sell the yearly plan
  and a pay-today monthly, as built on 1 Oct), the clinician plans, the
  Terms (which name no Apple price or trial length). The Premium page says
  "One plan, month by month" in the app, and names the free days only once
  the store reports them.
`planwordstest` plays the store answer and every sentence; `pricescreentest`
the card in each store state (trial, none, no monthly product, the wrong
product, not eligible, unsure, already owned, the store silent) and that it
ships no typed figure; `setupbuytest` a new family from setup through a
purchase to the first game; `iaptest` and `trialfirsttest` the rails around
it; `chartertest` that the card's price span ships empty.

**THE TRIAL REMINDER ON THE PRICE SCREEN (NOTIFY1, 22 Oct 2026, iOS 1.0.9)**
(Travis: "notify them a day before their trial ends"). The one exception to
"No reminder is promised" above: on Apple's card, under the button, "We'll
remind you the day before it ends.", only when `Sona.trialReminderOn(picked
row)` is true: a build that can set a phone notification, a parent who
allowed it on setup's reminder screen, and a picked row that is a free trial
the store is SURE of (`plan.sure`: a "new subscribers" row may be charged
today, with no trial to remind of) whose reminder moment is more than an
hour away. The notification shows about 30 hours before the trial ends
(`TRIAL_REMIND_LEAD_MS`), not 24: Apple counts a cancel only at least 24
hours before the end, so a reminder at exactly a day before came too late to
act on; 30 hours is still "the day before" and "tomorrow".
Never on a charged-today row or the one payment. It is a promise
the code keeps: the purchase sets the reminder at once (`buyPlan`, before
the page leaves 1.2 s after a sale), and the daily check moves it or takes
it back. The line's words and the notification's ("Sona" / "Your free trial
ends tomorrow.") are Travis's and Rachel's to change. The rest (the four
native methods, the daily check, why never on Home) is under "THE TRIAL
REMINDER (NOTIFY1)" beside RCHOOK1.

**Do not hand-edit copy for a pricing flip. The surfaces read the switch.**
The switch changed **thirteen times in eight weeks**, 4 Aug to 30 Sep 2026
(`git log --first-parent -m -G'const FREE_MODE = (true|false)' --
public/sona.js`; without `--first-parent -m` the 24 Sep re-free, a merge
(#140), does not show) — twice on the same day, twice on consecutive days. It
has not moved since 30 Sep 2026. Every purchase surface now branches on the switch and keeps
BOTH states: `app/families/page.tsx`, `app/terms/page.tsx`, `app/subscribe/page.tsx`,
`public/subscribe.html`, `public/trial.html`, `public/today.html`. Flipping
pricing is **one boolean in two files**. If you find yourself rewriting a price
into a page, stop — you are undoing this.

**The iOS price does not live in this repo.** `subscribe.html` overwrites the
figures with whatever RevenueCat reports from App Store Connect, so the native
card never states a saving at all, in dollars or as a ratio. Change
ASC, not this repo. And **flipping to free here cancels no Apple or Stripe
subscription** — anyone who bought during a paid window keeps being billed
until it is stopped in those dashboards. That is an operations task.

**The ask happens after the product proves itself** (for a family who keeps
the free version; since 3 Oct 2026 a family set up where Sona can sell meets
the price at the end of setup instead: see "TRIAL FIRST"). Setup goes straight into
the first game (Travis, 27 Sep 2026: "it will choose feed echo for the littles
and fruit slice for ages five and up"; since 31 Oct 2026 Fruit Slice for every
age, "Fruit Slice for everyone"): Fruit Slice (its practice page first), a
clinician's own setup still ends on Home.
**That first game ends with no price** (Travis, 30 Sep 2026, after playing the
27 Sep version where it did: "the top stays as play again ... when they see
home they see the other games they can play and that there are premium ones
... the flow was not good"): "Play again" on top, "Back home" under it.
`Sona.firstGameStart()` marks the game for this tab and `firstGameEnd(key)`
spends the mark once and always answers Home. For a family who keeps the free
version, the offer is made in exactly two
places (a family who starts with the trial also meets it at setup's end, on a
grey-game tap, and once from Home: see "TRIAL FIRST" and "THE OFFER, ONCE,
FROM HOME"), both behind the grown-ups gate: **once**, automatically, at the end of
the first completed practice run ("Show a grown-up →" to
`/subscribe.html?first=1` while `planEligible()` says so), and **whenever** a
grown-up answers a child's tap on a locked game or book ("Ask a grown-up" →
`premium.html`, which forwards a family it would offer to
`/subscribe.html?from=<game>` or `?from=library`). Since 4 Oct 2026, wherever
Sona can sell, the tap itself opens that offer, with no note and no check in
between (see "A tap on a grey game or book opens the price at once" under
"TRIAL FIRST"); the note and `premium.html` remain for a phone that cannot buy. Never during onboarding,
which used to end at a price screen before the child had said a word. It is an
offer, not a wall, it is inert while free, and it never fires for anyone
already entitled. Declining leaves Home with every game but the free ones
greyed out (still tappable: "ask a grown-up"). `tests/firstgametest.mjs` pins
all of it.

**The plan screen reached as an offer is a moment, not Settings** (Travis, 30
Sep 2026: "this paywall is absolutely terrible!"). With `?first=1` or `?from=`
and a purchase card on screen, `subscribe.html` sets `body.offer`: the
grown-ups tabs, crumb, "Your plan" head and summary box step aside, and the page
leads with the Premium games in Home's own art (`Sona.CRAFTED_CARDS`, one map
for both pages), one line built only from what the device recorded ("Milo just
practiced the R sound — 12 words out loud!") or the tapped game ("Milo wants to
play Hoops"), a headline, three checks, then the plan card (two ways to pay
since 1 Oct 2026, above) with the button on the first screen at 360×740,
375×667 and up. **The fit is measured, never guessed from the screen's
height:** `fitOffer()` looks at where the button actually landed and takes
one step at a time (`body.fit1`…`fit5`: a smaller picture, a strip, tighter
type and boxes, then the third check gives way to the "What stays free" card
under the offer, and only last the picture goes) until it is on screen. A
height rule failed between 701 and 855 px tall with the charter line showing.
Everything it resizes has `transition:none`, because `sona.css` gives every
property a near-instant transition under Reduce Motion and a box
mid-transition reports the size it WAS. **The line under the headline says
who Premium's games are for, never how many** (Travis, 1 Oct 2026: "a
different way to say 6 more games today, like more games for littles and for
bigs ... new ones on the way is fine"), and it is read from the catalog so it
is true for the parent reading it: "More games for little kids and big kids,
and new ones on the way." only once BOTH age groups have a Premium game a
child can open. On 1 Oct every playable Premium game was a big-kid (Arcade)
one, so it says "More games for big kids, and new ones for little kids on the
way." and changes by itself the day a little-kid Premium game is released. No
date is promised. **Anything switched with the `hidden` attribute is hidden**
(`[hidden]{display:none !important}` on this page): a display rule on the same
element once showed an empty win pill and Rachel's line twice. Rachel's line moves under the
decline, word for word, and the note under the decline steps aside (2 Oct
2026). Settings › Your plan (no flag) is the page as it was.
Every pricing rule in this section still applies to the card itself.

**Eligibility and impression are two functions, and merging them is the bug.**
`planEligible()` answers "should we take them to the plan screen" and changes
nothing; `planShown(surface)` is called by the paywall once it has actually
rendered, and is the only thing that spends the one-shot and logs "plan moment
shown". They were one function (`planMoment()`, now an unused shim) that
decided and consumed in the same breath — so a parent who backed out of the
grown-ups gate in between lost the only ask Sona will ever make, while the
funnel counted an impression nobody saw. `iaptest.mjs` pins both halves.

### Sona Pro only, sold on the website (SLPSITE1, 18 Nov 2026)
Travis, 18 Nov 2026: "i actually wanna get rid of the 99 or hide it for
now", "and they dont purcahse in the dashboard. just on the site", and "you
can take out the dont type a childs name box". This supersedes every line
below that puts Sona Clinic on sale, or a plan page, plan card, price or
trial button in the dashboard.
- **Sona Clinic is hidden, not deleted.** One switch: `CLINIC_ON = false` in
  `lib/caseload.ts` and `var CLINIC_ON = false` in `public/for-slps.html`,
  pinned equal (`shiptest`, `caseloadtest`). While off: `/api/slp/plan`
  refuses `{ plan: "clinic" }` (409 `{ unavailable }`, "Sona Clinic isn't
  available right now.") before Stripe or the store is asked, and its GET
  offers no Clinic (`clinic.on` and `clinic.offer` false, no name, price,
  seats or trial); `/api/slp/team` adds nobody (403 `{ unavailable }`); the
  lock and the own-phone refusals name Sona Pro alone (`planNames()`);
  `/plans` shows the Sona Pro card alone; the Terms render no Clinic
  paragraph (each kept behind `clinicOn()` in `app/terms/page.tsx`, back
  word for word with the switch); the privacy page names no Clinic. Nothing
  a clinician reads says "$99". **Still honoured while off:** a Clinic plan
  that somehow exists keeps covering whoever it covers (`clinicStatus` is
  unchanged), and remove, leave and Delete my account always work.
- **Turning it on** is Travis's go: both values `true`, and the privacy
  page's Clinic lines put back from commit `72a51019` (the section "Sona
  Clinic: a practice's plan for its clinicians"; the owner's two numbers in
  the SLP-sharing section; "or Sona Clinic" in Payment information and in
  Stripe's line; the owner's list in the data store and retention lists; the
  invitation in Email delivery, twice; the Cancel answer's owner sentence).
  Know too: a Sona Pro holder can then buy Clinic straight from `/plans`
  (no page in between), and pays for both until they cancel Pro; Settings
  and the thank-you say so (`alsoRenews` "pro", below), nothing earlier.
- **The test seam:** `SONA_CLINIC_FORCE=1` turns `clinicOn()` on where
  `NODE_ENV` is not "production" (a laptop, a test; never a Vercel build,
  previews included). `caseloadtest` sets it so the Clinic checks still play
  the dormant code, and turns it off for its "Sona Clinic hidden" block.
- **The dashboard sells nothing, on the web or in the app.** No "Your plan"
  page or menu item, no top-bar offer, no plan card, price or trial button.
  The menu: Session games, Today, Caseload, Settings (and Your clinic for a
  Clinic owner). A **locked account on the web** sees one centred screen
  (`#locked`) in place of the dashboard's pages: Echo, "Your dashboard comes
  with Sona Pro.", "Start your 14-day free trial on speaksona.com." (the
  length is the server's; once the trial is spent, "You've had your free
  trial. Get Sona Pro on speaksona.com.") and a teal **See plans** to
  `/plans#pricing`; Settings (Sign out, Delete my account) and Talk to
  Rachel stay reachable, and Add a family or any gated action shows that
  screen. The clinicians' app keeps its plain locked card (`#applock`, no
  price, no link). **A paying or trialing clinician** sees in Settings one
  line ("Sona Pro · free trial until Dec 2", "Sona Pro · renews Dec 18"; a
  yearly plan still renewing, "Your yearly plan · renews …") and, on the web
  only (`data-sells`), **Manage billing**. **Don't pay twice** (review, 18
  Nov 2026): the plan GET's `alsoRenews` (`lib/caseload` `alsoRenews`) says
  an older plan still renews beside the one now on, and under the line
  Settings says "Your yearly plan still renews too. Cancel it in Manage
  billing so you don't pay for both." (a retired yearly plan beside Sona
  Pro or an owned Sona Clinic) or "Sona Pro still renews too. …" (Pro
  beside an owned Clinic); the thank-you back from Stripe adds the same
  sentence. Never for a Pro-era account (no yearly plan was ever sold it). A Clinic member's line and Leave
  show in the app too (they sell nothing). The own-phone card ("Email me my
  Premium link") moved to Settings, web only as before. Back from Stripe, a
  one-line thank-you (or "Check again") shows over whatever page opens, and
  goes once the clinician moves on; while that payment is still unconfirmed
  ("Check again"), the locked screen shows only "Checking your payment…",
  no trial line and no See plans (which could start a second subscription),
  and a confirmed return for an account with no code yet opens its one
  form. The caseload-link card's "With Sona Pro
  they get every game." links to `/plans#pricing` (web only). Delete my
  account's "still renews" answer and the Terms say "Settings → Manage
  billing".
- **Stripe's checkout is the website's payment page, so TRIALGO1 stays and
  grows:** a brand-new account goes from its email link straight to the
  trial checkout, and so does any account the plan GET offers that plan to
  (`pro.offer`: locked, or an open dashboard whose families are not covered,
  such as the free-dashboard cohorts, which have no other way to buy now)
  that arrives with `localStorage "sona.slp.wantplan"` (written by `/plans`
  as `{plan, at}`, and only once acted on: the email was sent, or a
  signed-in visitor pressed a button; counted for an hour, since the link
  lasts 15 minutes, and an older, bare or unreadable value is dropped
  unread, so a clinician who only looked never lands on Stripe days later):
  with the trial if it is still theirs, else charged from day one. The pick
  and `?start=trial` are cleared once the page has decided (before it
  leaves for Stripe); a new account whose plan read fails keeps both and
  sees "Couldn't check your plan. Try again." (Try again goes on), never
  Session games as if open. A pick with nothing left to sell says so in a
  toast ("Sona Pro is already on.", "Your dashboard and families are
  already covered."). "clinic"
  counts only while the plan GET offers Clinic (`clinic.on` and
  `clinic.offer`), else Pro. Never in the clinicians' app. Stripe's success
  and cancel still return to `/slp.html…#premium`, which the dashboard
  reads as Settings (open) or the locked screen (locked; `#applock` in the
  app); a refused or failed checkout shows its reason under See plans.
- **`/plans`:** #302's words and trial form; `#pricing` is the Sona Pro card
  alone, centred (`.plans.one`), under the heading "Simple pricing." ("Pick
  your plan." with the switch on), with the parents' $9.99 line; the Clinic
  card waits inert in `<template id="planClinicTpl">` (not on the page, not
  read aloud), and the kid-side line says "every game while your Sona Pro
  plan is on." ("Sona Pro or Sona Clinic" with the switch on). A plan
  button only picks (held on the page); the trial form, once the email is
  sent, records that pick, else "pro", so the email link goes to checkout
  even for an account that exists but is locked (a failed send records
  nothing). **Already signed in** (the locked screen's See plans): the page
  asks `/api/slp/auth/me` once, and on its yes every trial button (a plan
  button, the form's, the closing one) remembers the plan and goes straight
  back to `/slp.html`, which opens the checkout: no second email; the form
  hides its email box and says "You’re signed in. This opens your free
  trial." It then asks `/api/slp/plan`, and when the trial is spent every
  button says "Get Sona Pro" and its small print "$19.99 a month, charged
  today. Cancel anytime." (the server's figures), never "free".
  `landingtest` plays all of it.
- **The sign-in email** (`sendMagicEmail`, `lib/slpAuth.ts`) is "Your Sona
  sign-in link" for everyone. A new address: "… New to Sona? You'll start
  your free trial first." and the three first steps. An existing account,
  which may be locked: "Here's your link to your Sona dashboard. Every
  family you send home gets Sona's free version." and no steps (it said
  "Your Sona dashboard is ready … Add a child"). `caseloadtest` pins both.
- **Session games** lost the grey "Don't type a child's name…" box. One
  small muted line stays under "What do they love?", beside the character
  count: "No names, please." (`#playNote`, still the box's spoken
  description). The page still refuses a caseload child's name ("Take out
  “Mia” first"). The removed box also said what goes to Anthropic; the
  privacy page's Session games section and `/plans`' storage answer still
  say it (whether the dashboard should again is Rachel's and Travis's).
- **A little more life (SLPLIFE1, 18 Nov 2026**, Travis: "a little bit more
  life to this dashboard. not as many colors as before but this is too dull
  and lifeless"). Still white everywhere; teal the one main colour; Echo
  waves hello beside Today's greeting (and keeps an empty page company, at
  most one Echo a screen); page titles in Sona's own rounded heading font
  (Baloo 2, `/fonts.css`); teal line icons in the menu and on Today's
  groups (no tile behind a menu icon, no colour per item); one warm accent,
  butter yellow, in tints only (the week's glow, every child's avatar the
  same tint). Never orange (the kids' speech-sound colour), never a colour
  that says how a child is doing. `slptest` 11 pins it.

### Sona Pro — one clinician's plan (12 Nov 2026)
**Since 17 Nov 2026 (SLPPRO1, below) the dashboard comes with Sona Pro or
Sona Clinic, the 14-day trial first, for every account but those made before
12 Nov 2026 (promised a free dashboard forever) and App Review's.** The
homepage's free-dashboard signups of 13 to 17 Nov 2026 moved to the trial
too (Travis, asked: "Move them to the trial"), and no email tells them.
Every door (the plans page's trial form, the sign-in page, the clinicians'
app, a Clinic invite, the hidden clinician setup) makes a new account
`terms: PRO_TERMS`.

**$19.99 a month for the dashboard, every game on the clinician's own phone,
and every game for every family on their link, with no cap on families**
(Travis, 12 Nov 2026: "i needa get this setup to sell to slps ... price it
between 15 and 30 a month for the dashboard and unlimited accounts for
clients"; asked, he chose **$19.99 a month**, **a 14-day free trial**,
**remove the limit**, and **make /for-slps findable**). `plan: slp-pro`,
`PRO_*` in `lib/caseload.ts`, its own mirror `slpplan-pro:<email>`,
`STRIPE_PRICE_ID_SLP_PRO` optional.
- **The trial: 14 days, card up front, once per clinician.** Stripe
  `trial_period_days`, `payment_method_collection: always`, and a trial that
  ends with no card cancels. Any Pro or Clinic subscription an email ever
  had, in any status, spends it (`proStatus().trialAvailable`: ONE trial
  per clinician across both plans since 17 Nov 2026); a second checkout is
  charged from day one and its button says "Get Sona Pro". The checkout's
  own text beside Stripe's button states the terms (no charge today; then
  $19.99 a month until you cancel; cancel in the trial and pay nothing) —
  an automatic renewal after a free trial is what renewal laws want spelled
  out at the point of purchase. Never "$20", never divided into a smaller
  figure: "$19.99 a month" is what is charged.
- **The dashboard is part of the plan for accounts made from 12 Nov 2026**
  (`terms: PRO_TERMS`, "pro-2026-11-12"); who keeps it free, and what a
  locked account sees, is SLPPRO1's. **The lock is held on the server**
  (`lib/proGate.ts`, 402 `{ needPlan }`, "Your dashboard comes with Sona Pro
  or Sona Clinic.", Sona Pro alone while Clinic is hidden): the roster, homework, archiving, adding a child,
  Session games, Play now and Add a family. **Never on a removal**: removing
  a child, clearing homework and deleting an invite always work, paid or
  not — a district privacy officer checks that a clinician who stops paying
  can still take a child off. Never on the family side either (redeem,
  claim, sync, covered).
- **Unlimited, and true** (Travis: "Remove the limit"). A COVERED code has no
  redeem cap at all — Sona Pro, Sona Clinic (owner or joined member), a
  yearly plan still renewing, or grandfathered — so "Unlimited families" is
  now a fact on `/plans` and the Terms. An uncovered code keeps 60, per code and
  per clinician; the counters keep counting for a covered one, so a plan
  that lapses meets 60 with the year's real number. The accepted risk: a
  paying clinician's link posted in public gives strangers every game on
  their plan; the remedy is Rotate in Settings.
- **The yearly plans are retired from sale, not cancelled** (the same rule as
  the family plan's monthly price). `/api/slp/plan` refuses anything but
  `{ plan: "pro" }` or `{ plan: "clinic" }` with 409 `{ retired }` ("Reload
  this page to see Sona Pro and Sona Clinic", Sona Pro alone while Clinic is
  hidden), so a tab showing $59.99 a
  year never opens a monthly checkout. Every
  yearly subscription keeps renewing at its price and keeps covering what it
  covered; a clinician holding one is offered Pro only for what it does not
  already cover (`pro.offer`), on the same Stripe customer, and once Pro is
  on Settings says to cancel the yearly plan (`alsoRenews`, SLPSITE1).
- **Gone since 18 Nov 2026 (SLPSITE1, above): the dashboard has no plan
  page and no top-bar offer.** What follows is its history. The plan page
  was **Your plan** (nav, crumb, title; "Sona Pro" before Sona
  Clinic), at the same `#premium` address Stripe returns to: two cards in
  SLPCLEAN1's clean look, Sona Pro and Sona Clinic, each its name, one short
  line, the price, two or three short bullets (Pro's: Session games and who
  practiced at home, unlimited families on your link, every game on your own
  phone; never "plan sessions" or "draft homework"), one button and the
  trial terms in small print. The top-bar button says **Try Sona Pro free ·
  then $19.99 a month** (or **Get Sona Pro** once the trial is spent), and
  nothing once there is nothing to sell. The family price line
  ("Families you don't cover can buy Premium themselves…") went with the
  caseload add-on: with Pro every family on the link is covered, and the
  dashboard still prints no family price.
- **One parents' price line, on `/plans` only** (Travis, 17 Nov 2026), under
  the Sona Pro card: "Families on your link get every game at no cost.
  Parents who buy Sona on their own pay $9.99 a month in the iPhone app."
  Shown only while `/api/charter` answers `{ ok: true, free: false }`, so it
  hides itself when the family app goes free or the route is silent.
  Exactly "$9.99", never "$10". It is App Store Connect's figure typed by
  hand: `shiptest` pins it, and `NATIVE.md` says to change it with ASC.
- **Rachel to review the copy** that tells a clinician what Sona does for
  their families (the Pro and Clinic cards, `/plans`, the sign-in and Clinic
  invite emails). Nothing a child is asked to say changed.

### Sona Clinic — a practice's plan (17 Nov 2026; HIDDEN since 18 Nov 2026)
**Not on sale while `CLINIC_ON` is false (SLPSITE1, above).** Everything
below is built and kept for the day it is switched on.
**$99 a month, bought on the web by the practice owner. Every clinician
they add gets everything Sona Pro gives** (their own dashboard, the
clinicians' app, every family on their link covered, every game on their
own phone), **and the owner sees the clinicians as sub-accounts** (Travis,
17 Nov 2026). `CLINIC_*` in `lib/caseload.ts`; `plan: slp-clinic` and `slp:
<owner email>` on the session AND the subscription, never a `tier`; mirror
`slpplan-clinic:<owner>`; optional `STRIPE_PRICE_ID_SLP_CLINIC`. "$99 a
month", never "$99.00" or "$100", never divided per clinician: the seat
count is a ceiling, not a unit price.
- **Words.** `acct.clinic` already means the practice's NAME, so in code the
  membership is **team** (`lib/team.ts`, `/api/slp/team`, `slpteam*` keys);
  the plan kind and Stripe stamp are `clinic`; the screen says "Sona Clinic"
  and "Your clinic".
- **Your clinic is deliberately minimal** (Travis, 18 Nov 2026, shown a
  busier one inside the old dashboard: "i was having you drastically
  simplify ... it was simpler and better"). `#team`, in the menu for an
  owner only, in SLPCLEAN1's look: the heading, one line ("Add the
  clinicians at your practice. You see how many children each has on Sona
  and how many practiced in the last 7 days, never a child's name."), one
  email box and Add, then one plain row per clinician: their name (the email
  while invited, "You" for the owner), "14 children · 9 practiced this
  week" (or "Invited" and Resend), and Remove; "4 of 25" is the only count
  of seats. No eyebrow, footnote, separate explaining cards or Refresh.
  **A member's Settings card** is one line, "You're on <owner>'s Sona Clinic
  plan.", and Leave.
- **The trial is Pro's:** 14 days, card up front, the same text beside
  Stripe's button, and one trial per clinician across both plans.
  `CLINIC_SEATS = 25`, the owner included; an invited address holds a seat
  until it joins or is removed. "Email us to add more" is a manual job, and
  25 is ours, not Travis's: he confirms it.
- **A clinician joins from their own inbox, never on the owner's say-so,
  and the invite never signs anyone in** (the review of 18 Nov 2026: a
  14-day link that signed in was a key to a clinician's whole caseload in a
  forwarded email or a shared inbox). The owner types an email (30 invites
  a day). The invite link (`slpteaminv:<sha256>`, 14 days) opens a page
  (GET reads only: `noindex`, `no-store`) naming who asks and what the owner
  will see, with one **Join your clinic** button that POSTs, same-origin; a
  mail scanner's GET joins nobody. Joining writes the seat and, with that
  clinician's own session in the browser, lands on
  `/slp.html?joined=team#premium`; otherwise on the sign-in page ("You've
  joined your clinic's Sona plan. Sign in with the email your invite went
  to."), where the ordinary 15-minute link or code signs them in (a new
  account is PRO_TERMS, and the email list hears of it there, under the
  consent line, never from the invite). Only the newest link works: Resend
  retires the older one (the seat keeps its hash, `inv`). Refused, writing
  nothing: an owner whose plan is off ("Your clinic's plan isn't on right
  now"; the link stays good) and a clinician with their own live Clinic
  plan. Add never says whether an address is on another practice's plan
  (that told any owner who is where); the Join page tells only the invitee
  that joining takes them off it. A store that does not answer spends no
  link. A member is
  covered only while their row is `active`, `slpteam-of:<member>` names that
  owner, and the owner's plan is live (`clinicStatus()`, read by
  `planStatus`, `selfStatus`, `dashboardOpen` and `covered()`, so the family
  caps lift too). One team at a time; joining another leaves the first.
  Leave is on a member's Settings (and was on Your plan, until 18 Nov 2026); Remove always works, plan
  or no plan.
- **When the owner's plan ends, the team locks with it:** a member made from
  12 Nov meets the lock and their families drop to the free version; an
  account made before 12 Nov keeps its free dashboard. No grace period
  (Travis's call).
- **Pro → Clinic is a second subscription.** Stripe's portal cannot swap
  plans, so a Pro holder buys Clinic as a second plan (from `/plans`
  straight to Stripe, since 18 Nov 2026) and, once it is on, Settings and
  the thank-you say "Sona Pro still renews too. Cancel it in Manage billing
  so you don't pay for both." (`alsoRenews`). Only the owner
  has Manage billing; a member's portal answers "Your clinic's owner manages
  billing for Sona Clinic."
- **Delete my account** is refused while a Clinic plan renews; an owner's
  delete ends their team, a member's leaves it. An owner who cancelled can
  still delete before the paid month ends, and that ends every member's
  coverage that day: the delete card and the Terms say so. Refusing it
  until the month ends, or keeping the team to the end of the month, is
  Travis's call. `/leads.html` shows clinic
  owners and members, and whether each account's dashboard is free.
- **Web only, like Pro.** In the clinicians' app a member's Settings card
  and the owner's Your clinic page show, with no price, offer or billing
  (the member's line names the plan, as the app's locked card names Sona
  Pro); everything that sells carries `data-sells`.
- **Neither card names the Sona for SLPs app**: it is not on the App Store
  yet. Naming it once it is live is Travis's.
- **Open, Travis's:** invited clinicians become GoHighLevel contacts
  (`sona-team-invite`); a member sees the owner's renewal date; the
  free-forever cohort is shown the Clinic offer.
  **Rachel's:** the invite email and the owner-view sentence, and whether
  the family consent (`join.html`, which names only "your child's speech
  therapist") should name the practice owner.

The history below is still the rule for every account and subscription made
under it.

### The yearly clinician plans, 24 Sep to 12 Nov 2026 (retired from sale)
**Two yearly plans, bought on the web by the clinician** (Travis, 24 Sep 2026
— this reversed "there is no payment path for an SLP or clinic"; re-priced 29
Sep 2026: "they're going to still pay the 60 bucks for an account, and they
can pay an extra 60 bucks a year for all of their caseload"):
- **"Sona Premium for you", $59.99 a year** (`plan: slp-self`): every game on
  the clinician's own phone or tablet, by the emailed own-phone link.
- **"Sona Premium for your caseload", $59.99 a year MORE** (`plan:
  slp-caseload, addon: "1"`): every family who joins through that clinician's
  link gets Premium — whether or not they say "Yes, share progress": access
  and sharing are separate promises. **An add-on:** `/api/slp/plan` refuses
  it (`needSelf`) until the clinician's own Premium is on, and the page and
  Settings say so. Its own subscription, under the same Stripe customer, so
  Manage billing shows both and each cancels on its own.
Stripe hosted checkout from the dashboard's Premium page or the Premium card
in Settings, **no trial**, renews yearly, cancel anytime in Stripe's billing
portal. $59.99 ÷ 12 = $4.9991, so "**under $5 a month**"; both, $119.98 ÷ 12
= $9.998, "**under $10 a month**". Neither is the family plan at the same
figure: never a charter spot, never $99.99 when the spots run out.
`lib/caseload.ts` holds every constant; the static landing page cannot import
it, so `shiptest` pins its copy to it. The caseload's fixed-Price env var is
`STRIPE_PRICE_ID_SLP_CASELOAD_ADDON` (new, so an old $79.99
`STRIPE_PRICE_ID_SLP_CASELOAD` can never be charged under a $59.99 page); the
own plan's is `STRIPE_PRICE_ID_SLP_SELF`. Both optional.
- **Three account eras, one `terms` stamp, never backfilled.** No `terms`
  (before 24 Sep): caseload AND own phone free forever. `terms:
  "caseload-2026-09"` (`FREE_SELF_TERMS`, 24–29 Sep): own Premium free with a
  work email or a founder's approval, as they were told; caseload is the
  add-on. `terms: "premium-2026-09-29"` (`CASELOAD_TERMS`, from 29 Sep): buy
  both. A caseload subscription sold before 29 Sep has no `addon` stamp: it
  keeps renewing at $79.99 (`LEGACY_CASELOAD_PRICE`) and keeps switching on the
  clinician's own phone. `selfStatus()` in `lib/caseload.ts` is the one place
  those rules live; `/api/slp/covered` reads it for an own-phone ticket.
- **Covered = paid or grandfathered.** Paid is a Stripe subscription stamped
  `plan: slp-caseload, slp: <email>` in active, trialing or past_due. Stripe
  keeps a cancelled plan active to its period end, so families keep Premium to
  the end of the year that was paid for, then drop to the free version — and
  that holds by construction, not by a dashboard toggle: **Manage billing opens
  the caseload's OWN billing-portal configuration, whose cancel button cancels
  at period end** (`openCaseloadPortal()` in `lib/caseload.ts` creates it once
  and reuses it — its id cached per Stripe mode in the `stripe:portalcfg:caseload`
  hash — or reads `STRIPE_PORTAL_CONFIG_CASELOAD`). A "no plan" answer is
  remembered for 60 seconds only, so a payment whose redirect was lost is
  found by the recovery search within a minute. The account's
  default portal, which the family billing page shares, is only the fallback
  if Stripe refuses that configuration. Never a `tier` stamp: only
  `tier: charter` is a charter spot.
- **Clinicians who signed up before 24 Sep keep "free forever".** They were
  promised "Free forever, unlimited families — for you and every kid on your
  caseload", and they and their caseload stay covered, free. Structural, no
  dates: an account with no `terms` predates it. Never backfill that field.
- **Since 12 Nov 2026 a covered code has NO cap, and "unlimited" is true
  (Sona Pro, above).** Until then: **"Every family on your caseload", never
  "unlimited".** The redeem cap was
  300 for a covered clinician (60 uncovered, still), counted **per code AND per
  clinician** (`slpredeem:<code>` and `slpredeem-owner:<email>`, ~a year each)
  — a clinician can claim a new code at any time and every code shares one
  family key, so a per-code cap alone multiplied with every rename. It counts
  successful sign-ups, not distinct families (a second phone or a re-tapped
  link counts again), so the Terms say "a single link allows up to 300
  sign-ups a year … we raise it on request", and the error at the cap says
  "ask your speech therapist to contact Sona" — a fresh link hits the same
  wall.
- **Coverage rides the enrolment ticket, and the ticket never freezes.**
  `/api/slp/covered` answers a correctly signed ticket at any age and, past
  half its 400-day life, hands back a fresh one that `Sona.caseRefresh()`
  stores — before this, from day 400 a family's coverage stuck in whatever
  state it was last in. The SLP link state (`sona.slp`, `sona.slpok`,
  `sona.slpticket`) **travels through backups** (Settings › Moving to a new
  phone?; setup has had no code box since 2 Oct 2026), because
  the iOS app keeps separate storage from Safari and that is the only way a
  covered family's Premium reaches the iPhone app; the cached answer
  (`sona.caseplan.v1`) never travels, and the server is asked afresh.
- **The clinician earns nothing on their caseload, ever** — the creator-only
  rule below is unchanged, and the Terms say so in words (the dashboard's
  plan page did too, until it went on 18 Nov 2026).
- **Gone with the add-on on 12 Nov 2026** (every family on a Pro link is
  covered): **The family price, on the Premium page, comes with its conditions** —
  "on the web, $59.99 a year for the first 50 families" (price and cap from
  `/api/charter`), "on the web, $99.99 a year" once the charter spots are
  gone, and nothing when the route doesn't answer. A clinician repeats what
  she reads, and a bare launch price is a figure most families will not see.
- **Their own phone: bought, or free where it was promised.** The dashboard
  stays open to any email (the landing page collects every one). The
  own-phone link is emailed to anyone whose own Premium is on. Only a 24–29
  Sep account without a work email sees "No work email? Request access",
  approved by hand on `/leads.html` (which, and `/api/founders/approve`,
  refuse an approval for any other account: it would change nothing).
  Approval sends no email, so the card says "Requested — once we approve it,
  this button will work." beside the greyed-out button. **Never "one phone":**
  each link works once, but three can be sent a day and none is retired, so
  the copy is "Premium on your own phone or tablet. Each link works once."
  How many devices a clinician may have is Travis's open call.
- **The family surfaces refuse both clinician receipts** (`isClinicianPlan()`):
  restore-by-email, the family billing page and the family success page.
- **Web only.** Clinician pages never render in the iOS shell, so neither plan
  has an App Store product or meets an in-app purchase rule (`NATIVE.md`).
  They do not read `FREE_MODE`, which is the FAMILY paywall switch.

### Five free eras, and the sweeps that honour them
`_grandfatherFreeEra()` through `_grandfatherFreeEra5()` run at load and are
pinned in `iaptest.mjs` and `freetest.mjs`. **Do not "clean them up".** Each is
a promise to a real cohort that no later flip can revoke:
- **Era one** — before pricing existed. An onboarded device carrying no stamp
  predates pricing.
- **Era two** — nine days in August (20–28).
- **Era three** — 31 Aug to 15 Sep, announced as permanent.
- **Era four** — 20 Sep 2026 ("make it free" merged to main) to the Caseload
  Premium build of 24 Sep 2026. (The 17–18 Sep flip is NOT this era: it never
  reached main, so no family was told anything.) **`_grandfatherFreeEra4()`
  shipped in that same build**, as this rule required (Travis, 24 Sep 2026), and
  it also counts a device that had redeemed a clinician's link
  (`sona.slpunlock` / `sona.slpok`): before that build a redemption WAS
  free-forever access. The rule stands for the next window: a sweep ships in
  the build that ends a free window that actually SHIPPED (merged to main) —
  never earlier, because a sweep shipped during the window stamps the very
  families it exists to protect before they onboard, and they would pay.
- **Era five** — 24 Sep 2026 (#140 made the family app free again the
  afternoon Caseload Premium merged) to the paywall build of 30 Sep 2026.
  **`_grandfatherFreeEra5()` shipped in that build**: every device already
  onboarded on its first load keeps Premium for good (`freeEra5` on the
  profile, `sona.freeera5.v1` stamped). Unlike era four, a clinician's link on
  its own is not this era's evidence: since 24 Sep a redemption is a ticket
  whose Premium is the clinician's coverage, and that promise keeps itself.
  The launch lock means most families meet this sweep on launch day, their
  first load of the build.

**The sweeps are one-shot and structural, and that is load-bearing.** A device
already onboarded on the first load of the build carrying a sweep necessarily
predates that build; a family arriving afterwards is stamped before they
onboard and correctly still pays. Each new sweep must NOT read the earlier
stamps — a device whose first load happened during a later window carries all
the earlier ones and belongs to no earlier cohort.

**Test seeds must set EVERY era stamp.** An onboarded seed missing the newest
`sona.freeeraN.v1` looks exactly like that era's cohort, gets grandfathered,
and silently disables the paywall inside that test. This has bitten once per
era across `iaptest`, `progtest`, `loadtest` and `hwtest`. The trial-first
stamp works the other way round: an onboarded seed without `sona.freever.v1`
is judged "kept" and has the free version, as every suite before it assumed;
a test about trial first seeds "post". The kept-buddies stamp (11 Oct 2026, OWN1)
works the same way: an onboarded seed without `sona.buddyset.v1` is judged
"kept" (its profile gains every legacy buddy, hat and place on first load);
a suite about a new family's Buddy Shop seeds "post". A suite that loads a
page before it seeds must set the stamp itself: that first load stamps
"post". A suite that holds a page's first load to writing nothing seeds
"kept", as it seeds `sona.freever.v1`: the sweep writes on that first load.
The story calendar (CAL1, 28 Oct 2026) is the same kind of first-load
write: a set-up child whose `sona.quest.v1` has no `a` gets it (today) from
the first page that loads, and one who has finished no story, on a phone
that shows the stories, gets `sv` too. A suite that seeds after a first
load and then holds a later load to writing nothing seeds both itself
(`roadtest`), and a suite that holds the record to its seed puts `a` in a
seed whose stories are finished (the FOUND seeds of `storygametest`,
`lighthousetest`, `winduptest`, `bridgetest`).

**Tests do not pin the switch's value.** They pin that the two copies agree,
and they exercise the purchase rails through the `?paid=1` / `sona.paidui` seam
so they hold in either state. A test that must be hand-edited on a business
decision guards nothing and taxes every flip. `IS_FREE_NOW` in `iaptest.mjs`
reads the live state from source where a suite genuinely needs it.

Free regardless of the switch: practice, the free games (Fruit Slice, Piano
Tiles, Feed Echo and Bubble Pop) and the free book (Rory and the Rainbow), for every
family that keeps the free version (since 3 Oct 2026 not every family: see
"TRIAL FIRST"); founding pilots (`ff-` codes) and founders; every device onboarded, or
that redeemed a clinician's link, before the Caseload Premium build; every
device onboarded before the paywall build of 30 Sep 2026. **Not**
an SLP-code pilot: "Yes, share progress" makes every consenting family a
pilot, so counting `isPilot()` in `premium()` would hand every uncovered
clinician's families Premium and undo the caseload plan.
- **Founding status is the household's** (`sona.founding.v1`, written by the
  verified `?ff=` path — or carried out of a slot an older device's `ff-` code
  is about to be overwritten in — and on `NO_IMPORT`). It used to be read off the
  per-child pilot code, which "Yes, share progress" overwrites with the
  clinician's code — so a founding family lost every game the day they joined
  an uncovered clinician, and a second child never had them.
- **Founding Families places are closed** (Travis, 14 Nov 2026; server.md
  B4). `POST /api/founding` answers 410 and reads, stores and forwards
  nothing (the old form took a child's first name and a parent's cell, kept
  them for good, sent them to `LEAD_WEBHOOK_URL`, and gave any sign-up a free
  Premium link). `founding.html` is a short "Founding Families places are
  closed." note with a link to `/for-parents`, and no box. **Every existing
  founding family keeps Premium:** `GET /api/founding`, the verified `?ff=`
  path, `foundingPilot()`, `sona.founding.v1` and its `NO_IMPORT` entry are
  unchanged, so a code minted before closing still verifies. The stored
  `ff:app:<id>` records (child names, cells) are Travis's to redact to
  `{id, at}` (never DEL: that strands an unopened link). `shiptest` pins it.
- **Grandfathering is the household's too.** `addKid()` copies `earlyAdopter`
  onto a new child, and an import never takes a free-era mark away from the
  device it lands on (it never brings one either). It is still a mark on the
  device the sweep ran on: it does not travel to a new phone. **What a clinician's link
brings changed on 24 Sep 2026 (Travis):** until then it was free-forever
access, in writing on `for-slps.html`; now it is the free version, plus every
game while that clinician's caseload is covered. Entitlement is never granted
from a URL parameter: coverage is the server's answer to the enrolment ticket
the device earned by redeeming code + key (`Sona.caseRefresh()`, re-asked every
6 hours; only an authoritative answer changes anything).

**SELLING TO SLPs AGAIN, FROM 12 NOV 2026** (Travis: "i needa get this
setup to sell to slps"). Since 17 Nov 2026 `/` is the clinicians' packet
opt-in and `/plans` their landing page (below). The family landing page
moved to `/for-parents`, linked from both clinician pages' footers.
`/for-slps` redirects to `/` with campaign parameters intact. `llms.txt` and
family setup still speak to parents. Marketing replay follows the family
landing page to `/for-parents` and stays off both clinician pages.

**THE SLP SIDE WAS THE CHANNEL, 21 Sep to 22 Oct 2026** (Travis, 21 Sep
2026: "im keeping it free. targetting slps first"; since 22 Oct speaksona.com
does not look for therapists at all, below, and clinicians already here keep
everything). It was hidden on 19 Sep as "not a priority" and that
is now reversed. **Setup itself is for parents** (Travis, 5 Oct 2026: "I want
to take out the button of who's setting up Sona because it's just for the
parents"): the "Who's setting up Sona?" screen of 1 Oct is gone, and the
hello (Echo in his world, one Continue) goes on to the screens that sell
(see "SETUP, REBUILT FROM SCRATCH"; a family's first setup only), then the child's name. A
speech therapist signs up at speaksona.com/for-slps. The clinician's own
setup (`ORDER_SLP`) is kept, and kept tested, behind its own address,
`/onboarding.html?slp=1`, which nothing in the app links to (in the iPhone
app that address sets the app up for a child in a clinician's words, with no
price, and ends on Home). `for-slps.html` is `noindex` and linked from
nothing a parent reads since 22 Oct 2026 (below), and `betatest` pins that
setup asks no such question. Since 24 Sep 2026 the channel can
also pay: the dashboard and the free version stay free, and a clinician who
wants every game for their families buys their own Premium and adds their
caseload — yearly prices, never per family, never to the clinician. **Parents come first now** (Travis,
29 Sep 2026: "lose my attachment in stop caring about the SLP stuff, but still
leave the $5 a day add on"): the offer sits in plain sight on the dashboard,
and the new ads, and the work, go to parents. The SLP ad kept running until
22 Oct 2026; stopping it is Travis's, in Meta.

**speaksona.com is for parents and caregivers** (Travis, 26 Sep 2026: "change
it to target parents and caregivers only. not slps"). Its yellow is pale
butter, not sun (27 Sep 2026: "the more pale yellow. to help the app icon in
top left stand out"), so Echo's bright tile is the yellowest thing on it. The
root is `parents.html`: the headline "Speech practice kids love." (Travis, 4
Oct 2026: "I want to make the website say speech practice kids love"; until
then it was the parent ads' "Speech practice kids ask for.", which the ads
still say; setup's hello says "Speech practice kids love." since 22 Oct 2026),
the new Echo and the two game screens from those ads, one email box and one
button (role `parent`, nothing else — no name, no "I'm a…"), then the App
Store (Android: the web app). **Right under the top come the sliding games
and books, then Rachel** (the same day: "I want that a lot higher up ... and
I also want Rachel's bio higher up"), then the rest in its old order. **The
email goes straight to the App Store** ("I just want it to go immediately"):
once the server says yes the Lead fires, the button reads "Opening the App
Store…" and the page leaves 150 ms later (`LEAVE_MS`, the time the pixel's
request needs to get out). No panel and no second button come first; the
"You're in" panel with "Get the app" is only what an iPhone visitor finds
when they come back from the App Store. `landingtest` plays it. No Sign in in its header, and
nothing on it links to `/for-slps` (22 Oct 2026, below). Its pictures were cut from the ads and
changed only where the ads showed what the app no longer does — the STAR MODE
gold tile, gold key and star fruit, and the "Say rrrr for GOLDEN KEYS / a
FRENZY" banners are painted out — and the ads' text thread and "Max's" fridge
note are not used: they quote parents who do not exist. It never prints a
dollar figure; its cost answer reads the switch from `/api/charter`. Its
game count (every game Home opens, never a Coming soon one), its book count
(only the books the shelf has opened: each book tile carries its opening day,
and the page counts and tags them on the visitor's own calendar) and "19
speech sounds" are pinned to the catalog by `shiptest`, and its game strip
shows only games a child can open: bring a game back and the test fails until
the page says so. **The strip's game tiles are the app's own painted Home
cards** (1 Oct 2026; they were the old flat stickers and three frames of a
canvas court beside painted book covers): `python3 tools/art/site-tiles.py`
cuts each `public/assets/crafted/home-<name>.webp` to a square in
`public/assets/site/games/<key>.webp`. A new game on the strip is one line in
that script's `TILES`. **Two kinds of phone screens** (Travis, 6 Oct 2026):
the game sections further down show today's painted games
(`/assets/site/slice.webp`, `piano.webp`, fresh captures), but behind Echo at
the top the ads' old flat screens stay (`hero-slice.webp`, `hero-piano.webp`):
the painted ones "don't go with Echo or the app icon", and "what we had before
was better even though it's not what the screens actually look like anymore".
They are decoration (`aria-hidden`), and `landingtest` pins them.

**speaksona.com/try is the ads' bridge page** (Travis, 9 Oct 2026: "more of
a bridge page. I don't want to collect email ... just like a headline, a
sub-headline, a button. Maybe a picture of a screen"). `public/try.html`,
rewritten from `/try`: the brand, Echo between the two flat hero screens, "Speech
practice kids love.", one sub-headline, one teal button ("Try Sona free") to the
App Store (Android: the web app), "Free to try on iPhone and iPad", and
"Built with Rachel, a pediatric speech-language pathologist in her clinical
fellowship." (Travis, the same day: without "MS, CF-SLP" on this page only;
`shiptest` allows that exact line there and nowhere else). No email box and nothing posted; a tap sends the
pixel `ViewContent` (the fact, never who) and leaves 150 ms later. `noindex`
(the root is the page search finds), on `OPEN_PAGES` and on the pixel's
allow-list. The root page with its email box is unchanged. `landingtest` plays
it on an iPhone and an Android phone.

**THE HOMEPAGE STARTS THE SONA PRO TRIAL (18 Nov 2026)** (Travis, of the
Meta ad to SLPs, "Try Sona Speech Free — for you + your caseload": "i need
them to start a trial", the trial required over a skippable one). This
supersedes the free-dashboard offer just below for new sign-ups from the
page; every account made before keeps its terms. The page matches the ad:
"Try Sona free with your caseload.", "Kids say their sound to play. Send it
home for more reps, use it in sessions too, and see which kids practiced at
home.", the button **Start my free trial** with "14 days free, then $19.99 a
month. Cancel anytime. We'll email you a link to start." (pinned to
`PRO_TRIAL_DAYS`/`PRO_PRICE` by `shiptest`), "With Sona Pro, every family
who joins through your link gets every game and book.", and every FAQ answer
shown open (a review that never tapped saw four with no answer). The form
posts `flow: "pro-trial"`: the sign-in page's door with a trial email
("Start your free Sona Pro trial", button "Start my free trial"), so a new
account takes `PRO_TERMS` and its dashboard opens on the plan page's
14-day trial (card up front, Stripe). A returning account is only signed
in, with the plain email. The clinicians' iPhone app keeps the
free-dashboard door (it sells nothing). **Rachel's to review:** the new
headline and lede. **Not built yet:** real SLP quotes (Travis sends them).
(The share picture says "Start your free trial" since 17 Nov 2026,
`og-slp.png?v=4`.)
`landingtest`, `shiptest`, `caseloadtest`, `slpapi`.

**The clinician page is the homepage**, updated to offer a free dashboard
on 13 Nov 2026. The hero features Echo beside an actual Fruit Slice screen.
**Get the free dashboard** collects an email and nothing else (Travis, 14
Nov 2026: "remove the your role and work setting from the opt-in page and
just have it be your email"; until then it also asked SLP or SLPA, and
Clinic or School). The box is labelled "Your work email" with the example
"you@yourclinic.org" (he asked for an example that "motivates them to put
in their work email"; it was "you@example.com"). The server still accepts
a role or setting another caller sends, and still refuses a wrong one; an
account made from the page holds neither. The subtitle is "Auto-plan home
practice, share the app with clients, and see who practiced at home."
(Travis, 14 Nov 2026: a third benefit "that is not like the community";
then "auto plan lessons", not "with AI"; no How it works link in the
header); "What you can do with Sona" has four cards, "Plan tomorrow’s sessions" first, two to
a row. A single-use email link opens the dashboard. The signup
page has no prices or checkout, and describes the AI homework draft, family
links, and clinician community. `tests/landingtest.mjs` drives both pages.
Its share image comes from `tools/og/og-slp.html` (`og-slp.png?v=3`).
**`/` is a free packet for an email; the plans are at `/plans`** (Travis, 17
Nov 2026; the free dashboard this page offered from 13 Nov is reversed,
under Sona Pro). Both keep the clinician page's look ("use the same look we
currently have"), and every email box asks for an email and nothing else
(14 Nov 2026: "just have it be your email"), labelled "Your work email",
"you@yourclinic.org" (an example that "motivates them to put in their work
email"). `landingtest` drives both.
- **`/` serves `public/packet.html`**: a free printable home-practice packet.
  Its first script is for-slps' app guard (the FAMILY iPhone app opens `/`
  on every launch). "Send me the free packet", the tips line, Rachel's
  settled line, "No thanks — see the plans →", no price. It posts
  `/api/lead` (`role: "slp"`, `source: "slp-packet"`, ad tags flat), fires
  `Lead`, and goes to `/plans?packet=1#pricing`; the email never rides in a
  URL. `lib/packet.ts` sends ONE email with the packet's link (`packetmail:
  <email>`, a year; never to an unsubscribed address; skipped quietly without
  `UNSUB_SECRET`, `EMAIL_POSTAL` or mail; tag `sona-packet`), never the
  parents' series.
- **`/plans` serves `public/for-slps.html`** (canonical `/plans`), the
  clinicians' page with SLPPRO1's words (below): the hero (Echo beside a
  real Fruit Slice screen), the lede "Play Sona games in your sessions,
  share the app with clients, and see who practiced at home.", the form's
  "Start your free trial" with "14 days free, then $19.99 a month. Cancel
  anytime.", four cards ("Pick Sona games for each session", "Share the app
  with clients", "See who practiced at home", "Send homework home"), then
  the prices (`#pricing`): a Sona Pro card and a Sona Clinic card (the Sona
  Pro card alone while Clinic is hidden, SLPSITE1), every
  typed figure pinned to `lib/caseload.ts` by `shiptest`, the trial's terms
  under each, and the parents' $9.99 line (Sona Pro, above). A plan button
  only picks the plan ("pro" or "clinic", written to `localStorage`
  "sona.slp.wantplan" as `{plan, at}` once the link is sent, which TRIALGO1
  reads once within the hour) and brings the visitor to the one form (a
  signed-in visitor goes straight back to `/slp.html`, SLPSITE1) (`flow: "trial"`), which fires `InitiateCheckout` once the link is
  sent, never `Lead` (the opt-in owns it). Checkout opens from the email
  link (TRIALGO1), signed in, never from a dashboard page (SLPSITE1). `?packet=1` shows "Your home-practice packet is
  ready. Open it →".
- **Never reuse `/for-slps`.** It has been a cached PERMANENT 308 to `/`
  since 12 Nov 2026, so browsers hold it; it stays, and nothing links to it.
  `/packet` serves the printable.
- **The packet is generated, and it is Rachel's.**
  `public/home-practice-packet.html` (`noindex`) is built from `sona.js`
  `WORDS` by `node tools/packet/build-packet.mjs` (`--check` says it is up
  to date): single words, one sound per page, NEVER_SAY and the held medial
  T and V words left out, the app's age per sound with "the clinician's
  judgment comes first". Never hand-edit it. The lists, the ages and the
  parent guide (a draft) are Rachel's to approve, and nothing may say she
  reviewed it until she has. Share cards: `node tools/og/render-og.mjs`
  (`og-slp.png?v=4`, `og-packet.png`).

**Every clinician proves the inbox before the dashboard opens** (Travis,
13 Nov 2026, from the audit's B2/B3/B9). The sign-in page and the hidden
clinician setup no longer make an account or sign a brand-new email in on
the spot: `/api/slp/auth/request` only emails the link, and the verify
route makes the account (Sona Pro terms, from every door since 17 Nov
2026). **The CRM hears of a new address as soon as its email
is sent, before the link is opened** (Travis, 16 Nov 2026: "I want every
email to go to high level"; `tellCrmEarly`, marked `slpcrm:<email>` so the
verify route never sends the same lead twice); an address not proved yet
may be a typo or someone else's, his accepted cost. The first sign-in by an emailed link
writes `slpsessfrom:<email>` (once, NX), and every session issued before it
is refused (`liveSession` in `lib/slpAuth.ts`, at every route that reads a
session), so a cookie someone got for another person's address stops
working; the account record and its `terms` are never touched for it, and a
store that does not answer signs nobody out. A family's enrolment ticket is
never a session. The email greets an account by its own name, never one
the caller sent; one IP may ask for 20 links an hour (`slpauth`, besides 5
an email); and a `role: "slp"` lead is never put in the parents' welcome
series. Still open, Travis's: repeat Pro trials with a new address (B13).
**The sign-in link has a button page (SCANSAFE1, 25 Nov 2026)**: a
school's link scanner (Safe Links, Mimecast) opens every link in an email,
and when GET signed in it spent the one-use link before the clinician
tapped it ("That link expired"). Now `/api/slp/auth/verify` GET shows "Sign
in to Sona" with one Sign in button that POSTs back (same-origin only), as
the Clinic invite does; only the POST spends the link and signs in. A link
already spent or expired goes straight to the sign-in page saying so. The
six-digit code in the same email is unchanged.
`caseloadtest`, `slpapi`, `slpcode` and `nurturetest` play it.

**Gone since 17 Nov 2026, replaced by Session games (SLPPRO1, below):**
Plan sessions (PLANDAY1, 14 Nov 2026: up to 8 sessions' sound, position,
age range and length to the AI, `lib/dayPlan.ts`, `/api/slp/sessions/plan`,
`dayplantest`), the AI homework draft (`/api/slp/homework/draft`: sound,
position and rep count to the AI) and Plan activities (SLPCLEAN1). Their
addresses (`#plan-day`, `#homework-draft`, `#plan`) open Session games; the
homework composer still assigns homework.

**SUPERSEDED on 12 Nov 2026 (above): /for-slps is findable again.**
**speaksona.com is only for parents, and does not look for therapists at
all** (Travis, 22 Oct 2026: "speaksona.com is only for parents. I don't
want to target therapists at all"). `/for-slps` keeps working for anyone who
has the address (clinicians already signed up, some paying for Premium), but
it is `noindex`, out of the sitemap and `llms.txt`, and no page a parent
reads links to it: the parent page's footer lost "For speech therapists",
the old `/families` page its "For SLPs". The dashboard, sign-in, the
clinician plans and every covered family are untouched; not looking for
new therapists is not breaking the ones already here. A therapist ad, if
one still runs, is Travis's to stop in Meta. `shiptest` and `landingtest`
pin it.

**Search engines and AI assistants** (Travis, 22 Oct 2026: a parent asking
ChatGPT or Google how to do speech practice at home should hear about Sona).
The site is built to be read:
- `app/robots.ts`: every crawler welcome, the AI assistants' by name; only
  `/api/` and `/admin/` blocked. Never block a `noindex` page there: a
  blocked crawler never reads the noindex.
- `app/sitemap.ts`: `/` (the packet opt-in), `/plans`, `/for-parents`,
  privacy and the Terms; never an app screen or a `noindex` page.
- `app/llms.txt/route.ts`: Sona in plain text for AI assistants, every line
  one the parent page already says. Rachel's settled line word for word, no
  dollar figure, no count of games or books, and the cost line is the
  parent page's own answer, chosen by `FREE_MODE` and `WEB_SALES`.
- schema.org labels (`application/ld+json`) in `parents.html`'s head: who
  makes Sona and what the app is, with no price.
- `noindex`, so search can send parents to `/for-parents`: `try.html`,
  `check.html`, `/families`, and the private surfaces below. (`for-slps.html`
  was on this list from 22 Oct to 12 Nov 2026.)
Any page written to answer a parent's search ("how to practice the R sound
at home") explains how to practice a sound, so it is Rachel's to review
before it ships. `shiptest` pins all of it.

**The app is live, and the websites send people to the App Store** (Travis,
1 Oct 2026: "yeah send people to app store now!", with the listing checked:
a free download, not a pre-order). `APP_READY = true` in `lib/launch.ts` and
`var APP_READY` in `parents.html` (and `for-slps.html` until 12 Nov 2026, when
it stopped sending anyone to the App Store), pinned equal by
`shiptest`: the top line reads "Now on iPhone and iPad", Start free takes the
email and opens the App Store (Android: the web app), and the "launches
Friday" welcome email and the clinician's P.S. stop. **Nobody on the waiting
list is emailed by this**: they were promised an email "the moment it's
ready", and that is a broadcast Travis sends. The switch stays, both
states built, for the next time the app is not ready (25 Sep 2026: "the app
launches next week"; the iOS 27 build closed on launch). While it is `false`,
nobody is sent to the App Store: a parent or "other" is thanked
on the page ("Sona launches Friday, October 2. We'll email you the moment it's
ready.", the date Travis emailed the list on 30 Sep) and emailed the same once through Resend (`/api/lead`,
`launchmail:<email>`; a reply goes to `RESEND_REPLY_TO` when it is set, and
nowhere otherwise); a speech therapist went to their dashboard's
community (until 12 Nov 2026; Community itself went on 17 Nov) and their
sign-in email carries the same P.S. Not the web app: Travis chose to wait for the app. When the app is
live, set all three switches to true.

**The family app is locked until launch day** (Travis, 30 Sep 2026: "the
official V1 of Sona launches Friday, October 2nd ... lock the app until
Friday ... they can turn on a notification if they press notify me or ... put
in their email"). Until `LAUNCH_AT` in `lib/launch.ts` (midnight at the start
of Friday 2 October in Idaho, 06:00 UTC), `middleware.ts` answers every
family page, on the iPhone and the web, with `public/launching.html` at the
same address: the date and one email box (`/api/lead`, role `parent`, source
`app-launch`, the one launch email). `OPEN_PAGES` stay open: the two
websites, the clinician's dashboard and sign-in, the founder pages, privacy
and the lock page. Every other .html page locks, a new one included. At
`LAUNCH_AT` the app opens by itself with no deploy, and a phone left on the
lock page reloads into it. **The team door:** five taps on Echo, then the
founder key (`/api/launch/preview`, sent in a header, never the address)
sets an HttpOnly cookie that is an HMAC of the key; the iPhone app keeps its
own cookies, so open the door from inside the app. `APP_READY` still flips by
hand, once the App Store shows Get. An App Review build before launch sees the
lock page. `tests/launchtest.mjs` pins all of it.

**The lock was lifted early** (Travis, 30 Sep 2026: "Reopen the app so that I
can more easily edit", and yes to opening it for everyone now, before the
Friday launch he emailed). One switch, `LAUNCH_LOCK` in `lib/launch.ts`:
`false` opens every family page whatever the date; `true` locks them until
`LAUNCH_AT` again, as above. The date, the lock page and the team door stay,
unused, and the websites still say the app launches Friday. A lock page left
open (an iPhone app in the background) asks the server when it comes back to
the front and opens the app once Home is no longer the lock page.
`launchtest` tests the lock switched on and off, whichever way it ships.

**Community is gone from the dashboard** (Travis, 17 Nov 2026). Its page,
nav item, `/api/slp/community` and both suites went; an old `#community`
link lands on Today (the plan, when locked). **Delete my account still
scrubs** the stored `{slp-community}:*` posts, replies and the reports that
quote them (`lib/slpDelete`), and its dialog still says so. Whether to purge
the posts already stored (members' first names, shown nowhere now) is
Travis's.

Still `noindex`, correctly: `slp.html` and `slp-login.html` (a private
dashboard and its login) and `join.html` (a family's redemption link, which
carries a credential in the URL). Those are surfaces, not marketing.
`for-slps.html` was noindex from 22 Oct to 12 Nov 2026, and is indexed again
(at `/plans` since 17 Nov 2026).

Still absent now that Premium is back (24 Sep 2026): the "working with a
speech therapist?" card on the plan screen and the trial page; `progtest`
pins its absence. Bringing it back is a product call, not a cleanup.

## SLPPRO1 / SESSPLAY1: the dashboard needs a plan, and Session games play Sona in the session (17 Nov 2026)
Travis, looking at the clean dashboard (SLPCLEAN1, below): "i want this to be
sona pro tho. this is what they access when they create a free trial. also
the activity planner is not what I am after. what I need it to do is instead
of telling them something that they need to do to prepare it, I want it
built into their app so that it's accessible on the SLPs ... almost like
building a game or something digital, and have it loaded into their app. Or
just suggesting what game or activity to go and play inside of Sona speech."
Asked, he answered: the free-dashboard signups since 13 Nov, "Move them to
the trial"; the in-session tool "picks sona games but also give the slp the
opp to suggest a new game or activity to be built inside the app"; the
clinicians' iPhone app, "now they have to have a trial to be inside there".
This supersedes "Free dashboard signup (13 Nov 2026)", SLPCLEAN1's Plan
activities and SLPAPP1's free-dashboard door.
- **The dashboard needs Sona Pro or Sona Clinic** (`dashboardOpen` in
  `lib/caseload.ts`): Sona Pro trialing, active or in past_due's grace, or
  Sona Clinic owned or joined while the owner's plan is live
  (`clinicStatus`). **Kept free, forever, by stamp alone
  (`dashboardPromised`):** no `terms` (before 24 Sep 2026),
  `caseload-2026-09` and `premium-2026-09-29` (to 12 Nov 2026). Everyone
  else needs a plan: `PRO_TERMS` accounts, the homepage's 13 to 17 Nov
  signups (`FREE_DASHBOARD_TERMS`, kept for those records, made by no door
  now) and a Pro-era account a free-dashboard link once opened
  (`freeDashboard: true`, no longer read). One who never had either plan is
  offered the 14-day trial (card up front, Stripe), so a 13 to 17 Nov
  clinician meets the trial at their next visit. **Nothing is emailed to
  them about it** (Travis's to know). Every door makes `PRO_TERMS` now
  (`finishSignIn`), keeping where the clinician came from; the homepage's
  door is `flow: "trial"` ("free-dashboard" still accepted from a cached
  page). App Review's one account (`SLP_REVIEW_EMAIL` and its code) stays
  open (`reviewEmail`). `caseloadtest` pins it.
- **Straight to the trial (TRIALGO1, 17 Nov 2026**, Travis: email link,
  then the card page, then the dashboard; "i dont wanna sell on apple. just
  thru stipe"). The sign-in that MAKES an account (`finishSignIn`'s
  `fresh`: the email link, or the code typed on the web) lands on
  `/slp.html?start=trial`; once the plan answers, a dashboard still locked
  with the trial there to take opens Stripe's card page at once ("Opening
  your free trial…"), with no stop on the locked page. The address loses
  `?start=trial` first, so a reload or Back never opens checkout twice;
  Stripe's Cancel, a refused checkout or a spent trial shows the locked
  page and its button. A returning account, and the clinicians' app, never
  go to checkout by themselves (since 18 Nov 2026 an account offered the
  plan `/plans` remembered goes too, SLPSITE1). **The checkout is Sona
  Clinic's** (only while Clinic is on sale) when
  `/plans` remembered Clinic (`localStorage "sona.slp.wantplan"` =
  "clinic"), else Sona Pro's; the key is read once and cleared. `slptest`
  9d, `slpapptest`, `caseloadtest`.
- **The locked dashboard on the web** (SUPERSEDED by SLPSITE1's locked
  screen and See plans, 18 Nov 2026) showed Your plan (both plans, each
  with its trial) in place of Session games, Today, Caseload and a child's
  page; Settings (Delete my account, Sign out), Your clinic and Talk to
  Rachel stay open; Add a family opens Your plan; the server holds the lock
  (`lib/proGate`, under Sona Pro above: `/api/slp/games/pick`,
  `/api/slp/play` and `/api/slp/family` too), and removals always work.
- **In the clinicians' app** (`html.slp-app`) a locked account sees ONE plain
  card (`#applock`): "Your account doesn't have Sona Pro yet." and "Sona Pro
  opens the dashboard, every game for you, and every game for families on
  your link.", Sign out and Settings (Delete my account). No price, no trial
  words, no button or link to buy or to the website (App Store rule 3.1.1),
  and the top bar is empty beside it. `slpapptest` pins that nothing
  `data-sells`, no "$", "trial" or link off the app shows there. The app's
  sign-in tells no one about a trial ("Use the email your Sona account is
  under."). **Travis's to know:** Apple may question an app whose accounts
  need a subscription bought on the web (the reader-app rules); the review
  account is open, and the review note says Sona Pro is bought on
  speaksona.com.
- **The clinicians' page** (`for-slps.html`, the homepage until 17 Nov
  2026, now `/plans`) offers the trial: "Start your free
  trial" (both buttons), "14 days free, then $19.99 a month. Cancel
  anytime." beside the first (`lib/caseload`'s `PRO_*`, pinned by
  `shiptest`), the lede "Play Sona games in your sessions, share the app
  with clients, and see who practiced at home.", the first card "Pick Sona
  games for each session", the share picture re-rendered
  (`og-slp.png?v=4`). No "free dashboard" anywhere: the sign-in email's
  intro, `slp-login.html`, the Terms, `NATIVE.md` and the app's README.
- **Session games** (`#play`, first in the menu; `#plan`, `#plan-day`,
  `#homework-draft` and a child's `/plan` open it). The clinician picks the
  target sound (Sona's 19), word position (the homework composer's rule:
  vocalic R only for R, blends only for R, S and L), age band (3-4, 5-6, 7-8,
  9+) and session length (20, 30, 45), and may type what the child loves
  (120 characters, under the small "No names, please." line; the page refuses a caseload
  child's name there). "Start from your caseload" and a child page's
  "Session games" choose the child's sound, position and age band, never a
  name. "Find Sona games" posts only those five fields to
  `/api/slp/games/pick` (`lib/gamePicks.ts`; the planner's guards in the
  same order, 30 an hour as `slp-games`), which asks `claude-opus-5-5` (low
  effort, 2000 tokens, no `thinking` field) to pick 3 from **Sona's catalog**
  (`lib/sonaCatalog.ts`: every game a child can open, the sound's talking
  story, its bookshelf; `sessiongamestest` holds it to `GAME_ACTS` and
  `STORY_TALK`, so a game back from Coming soon is one line there). Only
  known keys, 2 to 4, the first 3 kept; else 502/422 in plain words. Each
  card: the game's Home picture, name, "Why it fits", "How to use it in
  session" (2 or 3 steps) and a teal **Play now**. Under it, **"Got an idea
  for a game Sona should have?"** (500 characters) goes to the Sona team
  through `/api/slp/feedback` (`kind: "idea"`, category "idea", its own
  Slack heading): "Sent to the Sona team. Thank you!". `lib/activityPlan.ts`
  and `/api/slp/activities` are deleted. **For Rachel:** `PICKS_PROMPT` and
  what it suggests (it lists no practice words: Sona's games choose them for
  the sound and position), and every catalog line. The privacy page's
  "Session games" says what reaches Anthropic.
- **SESSPLAY1: Play now runs the game on the clinician's device**, set to
  that child's sound. `/api/slp/play` (signed in, same origin, the dashboard
  gate, 120 an hour) answers a catalog key with the page to open (the
  catalog's, never the caller's) and an end 12 hours on; only after that yes
  does the dashboard write this TAB's record, `sessionStorage
  "sona.sessplay.v1"` = { sound, pos, age, exp, game }, and open the game
  (a round game's practice page, a Say & Play page, the sound's talking
  story told whole, or the bookshelf). In `sona.js` (block SESSPLAY1, first
  thing), while that record is valid: every `localStorage` read and write on
  the page goes to a box in this tab's sessionStorage (`sona.sp:<key>`),
  seeded with a temporary child (no name, the band's top age, the one sound
  and position, set up), so **the device's family storage is never touched**
  (a family's iPad lent to the session keeps every key); `fetch` reaches
  only the site's own files and `/api/tts`, and every other `/api` call and
  beacon is answered on the device, unsent (no progress, report, lead,
  board, trial or usage event; `track` is silent); `premium()` is true and
  `canSellHere()` false, so every game, book and the talking story is open
  and no price, offer or setup shows; any other page (Home, setup,
  Settings, the price, the Arcade) goes to `/slp.html#play`, so a game's ✕,
  Back home and end card return to Session games (`today.html`'s first
  script checks the record too, before its setup check). The mic, the word
  turn and every clinical rule are the game's own. `slp.html` ends the
  session as it opens (the record, the box, and any play token or run state
  the session left, before `sona.js` loads). A record that is broken,
  expired, more than 12 hours (and 5 minutes) ahead, or for a sound,
  position or age band that does not exist is no session: the page behaves
  as always. The address grants nothing; the record, like any local state,
  could be forged by someone with the browser's tools, and gives only what a
  forged local Premium flag would, in one tab, with its own sandbox.
  `sessplaytest` plays all of it in a browser.
- **In the clinicians' app** the game pages may load (`lib/slpApp.ts`
  `SLP_APP_PLAY_PAGE`: practice, `arcade-*`, the story, the books; never
  Home, setup or the price), and `sona.js` sends them back to the dashboard
  unless a session runs. **The next app build needs the microphone**:
  `NSMicrophoneUsageDescription`, "Sona listens to the child's practice
  words during a game. Audio stays on this device and is never saved."
  (`native/slp-ios/README.md`, `NATIVE.md`; Travis rebuilds on his Mac).
- **For Travis:** the 13 to 17 Nov free-dashboard therapists meet the trial
  at their next visit, and nothing is emailed to them; the app needs a new
  build for the mic; a session's game reps and progress are thrown away when
  the tab closes (they belong to no family); every word on the homepage,
  the locked card and Session games is his to change.
- **For Rachel:** the picks prompt and catalog lines; that a session game
  uses a temporary child at the top of the age band (3-4 plays as 4, 5-6 as
  6, 7-8 as 8, 9+ as 9), so the bookshelf asks a key word only where the
  book's sound is typical by that age (`soundNorm`: an R book asks no word
  of a 3-4 or 5-6 band), while the games and the talking story ask the
  sound at any age, as they do for families; and that a child played on the
  clinician's device starts the practice page's ladder at its first step
  (the sound alone) every session, since nothing is kept.

## SLPCLEAN1: a clean white dashboard, and an AI for planning sessions (17 Nov 2026)
Travis: "From the one I saw before, it had too many just like colors. I want
it more just like a clean white, simple look. And I want to remove unnecessary
features. I want to make sure there's an AI that is specifically for in
session activity creation and planning. So they can say, I have a kid who is
5, who's interested in XYZ, and then it auto creates activities for that
kid." He chose what goes, free typing for the AI, and (the same day) "top
right, instead of copy app link, I want ... a way that they can automatically
create a custom login username password for a parent with their email after
they've created a free trial that they can automatically and super easily
share". This supersedes the dashboard's look and menu described below.
- **The menu** (as SLPPRO1 and Sona Clinic left it): Session games (first,
  and where a visit with no address lands), Today, Caseload, Your clinic (a
  Clinic owner only), Settings; Your plan went on 18 Nov 2026 (SLPSITE1). **Removed
  from the dashboard:** Community (its route too: "Community is gone from
  the dashboard", above), Affiliate partnerships, Draft homework, Plan
  sessions (PLANDAY1) and a child page's "Next session" tab (a "Session
  games" button opens Session games with that child's sound, position and
  age band). **Talk to Rachel** left the menu: one link in Settings
  ("Questions or ideas? Talk to Rachel →"), the same form at `#feedback`
  (`/api/slp/feedback`), Rachel's line in her settled words. Old addresses
  never dead-end: `#plan`, `#plan-day`, `#homework-draft` and
  `#child/<id>/plan` open Session games; `#community` and `#affiliate` open
  Today.
- **The look** (since 18 Nov 2026 with SLPSITE1's "A little more life":
  Echo on Today, Baloo 2 titles, teal icons, a butter accent; the rest
  stands): white page, sidebar and cards; light grey hairlines; ink
  `#1f2328`, muted `#6b7280`; one accent, the existing teal (`#0e7c86`), only
  for the primary button, the active menu item, links and focus rings; a
  system font stack (no Nunito on this page), weights 400 to 650. No pastel
  icon tiles, mascots in headings, eyebrow lines, coloured avatars or
  multicolour status pills (a missed homework is the one muted red). The
  week's summary on Today is a plain card with a big number. The old CSS
  variable names stay (`--muted`, `--pink`, `--green-d`, `--line`): the
  script paints with them. `slptest` 11 pins the white, the menu and the
  redirects. **A little life, same day** (Travis: "add our actual logo top
  left ... and we can add a little more life to the interface"): Echo's own
  logo (`/assets/brand/echo-logo.webp`) top left in the sidebar, the phone
  bar and the sign-in page; Echo's yellow, coral and light blue only as
  small accents (the planner's example chips and Echo, Echo bobbing while
  the AI thinks, still under Reduce Motion, the activity cards' numbers and
  top edges in teal, yellow, coral); a teal bar on the lit menu item; a
  deeper teal primary button that presses in; and Today's "Good morning,
  <first name>", the clinician's own name from their account, never a
  child's. The four examples are ages, interests and targets, never a name.
- **Plan activities** (`#plan`, a free-typed box to the AI, `lib/activityPlan.ts`,
  `/api/slp/activities`, `activityplantest`) was SUPERSEDED the same evening
  by Session games (SLPPRO1, above), and deleted.
- **Add a family** (the top bar's primary button, every page; "Copy app
  link" is gone). A panel: the parent's email (required), the child's
  initials or a nickname (optional, never a name), age and up to three
  sounds (optional), one button, "Create login and email it". One step,
  `/api/slp/family` (`lib/addFamily.ts`): an invite as Add a child makes it
  ("New family" when no initials), its login (`lib/familyLogin`), and ONE
  email (`sendFamilyLoginEmail` in `lib/slpAuth.ts`, through `sendMail`,
  tagged `sona-parent-invite`) with the App Store link, "Open Sona and tap
  Log in", the username, the password and the web join link. Every wall of
  the two routes it joins: session, same origin, both rate limits
  (`slpinvite`, `slplogin`), the store, `dashboardGate`, a finished profile,
  the pending-invite cap, the 30-a-day parent email cap (shared with the
  invite's email); the sign-up cap is counted where it always was, at the
  family's login. Then the panel shows "Sent to <email>", the username and
  password big, "Copy message" and, on a phone, "Text it" (an `sms:` link);
  an email that did not go is said plainly and the copy and text stay.
  **Travis's accepted trade-off: the password travels in that email**, so
  it sits in the parent's inbox and in GoHighLevel's message history; Sona's
  server still keeps only its hash, and the family can change it in Sona's
  Settings › Your login (the clinician can make a new one). While nothing
  covers the caseload (no Sona Pro or Sona Clinic, not grandfathered, no
  yearly plan), one
  line in the panel says "Families get the free version. Start your free
  Sona Pro trial so they get every game." with the trial button
  (`data-sells`, so the clinicians' app hides it); it never blocks the login.
  `slptest` 12 and `familylogintest` play it.
- **Copy elsewhere follows:** `/plans` (SLPPRO1's words, above), whose
  storage answer says what reaches Anthropic and what the login email holds;
  the privacy page's "Session games" in place of "Homework drafting"; the
  Terms and the sign-in email no longer promise a community or a draft.

## The clinician's dashboard: carryover, in the honest register
**The SLP dashboard (`public/slp.html`) is built around ONE problem — carryover
(Travis, 21 Sep 2026):** a child goes home, practices, and the clinician can
see that it happened and paste it into a note. Not "assigning homework"
(table stakes), not income. So the page is Today (who practiced this week,
who went quiet, what ends soon — one action per row) → Caseload (every child,
oldest-practiced first, **Copy note on every row**) → a child page (8-week
strip, pass rate by sound and position, the current homework, the composer)
→ Your plan (its own page at `#premium`, 24 Sep 2026; "Sona Pro" until 17
Nov 2026: Today keeps exactly its four cards, and no price ever appears in
them; viewing it only reads) → Your clinic (`#team`, a Clinic owner only) →
Settings (which carries a plan card with the same button, 29 Sep 2026: "an
upsell … in like the SLP settings"). **Since 18 Nov 2026 (SLPSITE1) the
dashboard sells nothing:** no Your plan page, no plan card and no top-bar
offer; the paragraph below is history.
Since 29 Sep 2026 (Travis: "yes add the $80 button to the first screen") a
button with the server's price sits in the top bar of every page but the
plan page, because a clinician from the ad landed on Community (removed 17
Nov 2026) and never saw the price. Since 12 Nov 2026 it says **Try Sona Pro free · then $19.99 a
month**, or **Get Sona Pro** once the trial is spent, then nothing. Only
once the plan has answered; `slptest` 9b pins it, 9c the closed dashboard.
Reviewed by three lenses — a school SLP, a district privacy
officer, an engineer — whose rulings are now rules:
- **Register.** "Pass rate" (defined on the page as "did that sound like this
  sound"), "practice", "homework". Never "accuracy", "score", "adherence",
  "therapy", "treatment", "diagnosis", and no credential in an example name.
  `tests/slptest.mjs` scans the page with comments stripped.
- **`SMALL_N = 20`.** Under twenty attempts a pass rate is "too few to read"
  and no percentage is shown — anywhere: table, grid, strip, note, CSV. One
  constant; whether a percentage is shown at all is Rachel's call.
- **The note is a fixed template** and carries its own hedge: "Between {start}
  and {end}, {Name} practiced on {n} of {N} days ({avg} tries a day). {Sound}
  in {position}: {pass}% pass rate over {attempts} attempts. A practice
  snapshot from at-home listening on the family's device; not an evaluation."
  Window = the current homework, else the last 14 days. Never an age.
- **No caseload-wide average.** An unweighted mean of percentages across
  children is meaningless; the one number is "N of M children practiced this
  week". No leaderboard, no ranking, no comparison across families — a
  district officer ends the app's use on that alone. This binds the
  clinician side. The family Practice Board exists by Travis's decision (9
  Oct 2026), built switched off until his go (`BOARD_LIVE`, BOARD1/BOARD2).
  It is opt-in by a grown-up's email, off on clinician-linked and many-child
  phones and for families who say a therapist or school sent them, and never
  in `slp.html`, `sendProgress` or any clinician route.
- **A Clinic owner sees counts, never a child** (17 Nov 2026; `#team`,
  `ownerView()` in `lib/team.ts`). Per clinician, two numbers: children on
  Sona (the rows their own roster shows) and how many practiced in the last
  7 days (on the viewer's own day, `?today=`). Never a name, initials, age,
  sound, pass rate, homework or any per-child row; no percentage (SMALL_N
  never applies), no average across clinicians, no "top" or "needs
  attention". The owner first, then by name, never sorted or highlighted by
  a count: ranking clinicians is the comparison a district officer ends the
  app over. The GET never writes. The invite email and, while `CLINIC_ON` is on, the Terms
  and the privacy page say the same thing.
- **Invites hold initials, never a name.** The SLP may add a child before the
  family joins, but the placeholder is a label ("MK"), an optional age and a
  target; the family types the name when they join, so nobody at a school or
  clinic ever sends Sona a student's name. Unclaimed invites delete
  themselves after 30 days. The claim fires only on the parent's "Yes, share
  progress" — never on link open — and "No thanks" leaves the SLP seeing "not
  joined", never "declined".
- **A parent's email, typed by the clinician, is used once** (Travis, 24 Sep
  2026). **Since 17 Nov 2026 GoHighLevel sends it and keeps it as a contact**
  (Travis: "I want everything on Go High Level"; tagged `sona-parent-invite`),
  and for-slps and the privacy page say so (the dashboard's Add a family
  panel stopped saying it on 20 Nov 2026, Travis: "get rid of this"); Sona's own server
  still keeps no copy. The rest of this rule is its history. Add a child may carry it; Sona hands it to Resend to email the join
  link one time and keeps no copy — not on the invite, not in the email list or
  `/api/lead`, not in a log — at most 30 a day per clinician. Say "handed to
  Resend", never "kept nowhere": Resend has it, and a privacy officer checks.
  A parent joins the list only by typing their own email under the consent
  line (`join.html` → `/api/lead`).
- **Remove means delete.** Removing a child deletes the roster row and the
  homework AND tombstones the child (`slpgone:<code>`) so the device's next
  sync cannot resurrect them; the dialog promises exactly that, and that
  nothing on the family's device is touched. The words ship only with the
  routes.
- **One family door.** Every generated link is `join.html?slp=CODE&k=KEY`
  (`&inv=TOKEN` per child). The message says "free", never "pilot" or "trial",
  and promises what is true today: the free version, and Premium only while
  the caseload is covered. "Free forever" is gone from every clinician
  surface (`slptest`, `shiptest`); "unlimited" came back on 12 Nov 2026 only
  where it is true, Sona Pro's "Unlimited families", never in a family's
  message.

**#306's dashboard, without the free packet (20 Nov 2026, Travis: yes to
"all of it", "i dont want a free paket")**: the dashboard (Session games,
Today, Caseload, Settings), its sign-in page and the trial-only sign-up came
in from #306; the packet opt-in, the printable packet, `lib/packet.ts` and its
email did not. `/` and `/plans` both serve `for-slps.html` (the trial page),
whose sent email is the Meta Lead. Where #306's notes above say the root is
the packet opt-in, this supersedes them.

**The affiliate program, when it is built, is CREATOR-ONLY** (Travis, 21 Sep
2026 — settled, do not re-open). An SLP who makes content and brings in
families from outside their own client base can earn on it. An SLP never
earns on a family from their own caseload: a clinician taking a per-sale
commission for recommending a product to their own clients is a referral fee
under several state practice acts, and two of those reach the party OFFERING
the payment as well as the clinician. So the rule is enforced in code, not by
trust — a payout is structurally impossible for any family that arrived
through that clinician's caseload code or sits on their roster — and the
clinician's dashboard (free or on a plan) never depends on how many of
their families upgrade.

### Family logins: a username and password the clinician makes (14 Nov 2026)
Travis: "on the first screen of the onboarding … log in if they already have
an account", and "in the SLP dashboard … auto-generate login username and
password for parents that they can immediately share and have them go log
into the app and get immediate access". **Why a login and not the link:** the
clinician's link opens in Safari, and the iPhone app keeps its own storage, so
a family who taps the link and then opens the app lands in a blank app. A
login is typed INTO the app. `lib/familyLogin.ts` holds the rules;
`tests/familylogintest.mjs` pins them.
- **Travis's three calls (14 Nov 2026), each a person's call, not ours:**
  1. **A login brings access + the SLP link, nothing else.** It connects the
     device exactly as the link does (the same ticket, Premium whenever the
     caseload is covered). NOTHING about a child is stored with it, and a
     login on a new phone does not bring the old phone's practice back.
  2. **Reusable, and the parent can change the password** (Settings › Your
     login). From then on the dashboard says "the family chose their own
     password" and the clinician no longer knows it. New password on the
     dashboard makes a fresh one the clinician knows again (a forgotten one).
  3. **The dashboard is phone-friendly web, no App Store yet.** It has its own
     manifest (`public/slp.webmanifest`, "Sona SLP"), so Add to Home Screen
     opens the dashboard (it used to open the FAMILY app: the page linked the
     family manifest). `display: browser` on purpose: an iPhone home-screen
     app keeps its own cookies and the emailed sign-in link opens in Safari,
     so a full-screen icon would never be signed in. A full-screen or App Store
     clinician app needs a sign-in that works inside it first, and Apple's
     purchase rules would then reach Sona Pro: Travis's call, later.
- **A login is not consent.** After the password, join.html asks the same
  "Yes, share progress" as after a link; the invite is claimed only on yes.
- **One door's walls, two doors.** `/api/family/login` passes the same gates
  as `/api/slp/redeem` in the same order: per-IP limit, the store or nothing,
  the credential, the sign-up cap (`lib/signups.ts`: the SAME counters and
  60 as redeem, which keeps its own copy because its source is pinned;
  familylogintest fails if they disagree), then the ticket, bound to the
  device's own child id. On the device, `_slpVouched()` in sona.js is the one
  function both doors call.
- **A second phone is its own device, never the first phone's child.** A
  roster row is written whole by its device, so a fresh phone adopting the
  first phone's child id would wipe the practice the clinician sees. It joins
  as its own row instead (the same as a second phone with the link), and the
  child page says so. Merging rows is a later decision.
- **Made for a child the clinician ADDS** (an invite), never for one who joined
  by link: a fresh login there would bring the second phone in as a second
  child. Once the family claims the invite, the login moves to the child
  (`moveLoginToChild`). An unused login dies with its invite (30 days); a
  used one lives 400 days from its last use.
- **The password is shown once, stored never.** Only a salted scrypt hash; a
  made password forgives case, spaces and dashes, one the family chose is
  exact. Ten wrong tries an hour lock that username for the hour; a password
  longer than 256 characters is turned away before the hash, and is not a
  try. A write after a slow step (the cap's Stripe check, a new hash) reads
  the login again first, so a claim or a deletion in between is never
  written over with the older copy. Usernames
  are a friendly word and four digits, never a word that is also a common
  first name (a login must not look like it names the child).
- **Deleting goes with it.** Cancel invite, Remove from my caseload and Delete
  login each delete the login; Remove's words say so ("and their Sona login").
- **"I have a login from my speech therapist" on the first screen**
  (`#loginLink`; Travis, 19 Nov 2026: "just pull that button in", from #306;
  from 14 to 19 Nov a small "Log in" at the top right): a cream pill under
  Echo, just above Get started and as wide as it ("I have a login" alone on
  a phone narrower than 360 px). It shows only on the hello of a family's
  first setup, on a device no clinician has connected yet, and opens
  join.html's login form. The hello still holds no question
  (onboardingtest). **Never in the footer:** the footer's Get started stays
  in the same place on every screen, so a double tap on it moves one
  screen.
- **Two choices on the first screen** (Travis, 18 Nov 2026, "yeah do it":
  Sona sells mainly to speech therapists, who hand families a login; the
  small "Log in" at the top right, since 14 Nov, was easy to miss). The
  hello shows **Get started** (setup, unchanged, in the footer as on every
  screen) and above it a cream pill, **"I have a login from my speech
  therapist"** ("I have a login" under 360 px wide), `#loginLink`, to
  join.html's login form. Only on the hello of a family's first setup, on a
  device no clinician has connected yet. No question mark: the hello holds no
  question (onboardingtest). **Never in the footer:** the footer's button
  stays in the same place on every screen, so a double tap on it moves one
  screen. `familylogintest` pins it at 320, 375, 390 and an iPad.

### Set up the child before the login (CHILDGAMES1, 25 Nov 2026)
Travis: when a therapist sends a parent a login, "be able to customize the
app for them before hand so like being able to choose the sound and word
position even the games for them to play. so they can give full access or
limited access and customize it for each kid."
- **Add a family** now also asks **Where in the word** (the homework
  composer's list; sent only when not Mixed) and **Games**: "All games" (the
  default, as before) or "Pick games", the playable catalog's Home pictures
  by age group, any number. The sound and position ride the invite into the
  child's first homework (the claim's existing rule, 14 days), so Settings
  shows them locked as homework always has.
- **The games are their own record** (`lib/childGames.ts`, hash
  `hwgames:<code>`, field childId, ~5 months), never inside homework: every
  homework write replaces that record whole, and a new assignment must not
  give a child every game back. The claim writes it; `/api/homework` answers
  `games` beside `hw` (null: every game); `/api/slp/childgames` (GET, POST:
  session, same origin, the child on that clinician's roster, Sona Pro to
  set a list, never to go back to every game) is the child page's **Games**
  card with Change. Removing the child and Delete my account delete it.
- **On the phone** (`Sona.slpGames()`, block CHILDGAMES1 in sona.js, cached
  in `sona.homework.v1` as `games`): a game off the list is not on Home, in
  the Arcade's shelves or Today's picks, never the game of the day, and its
  address goes Home (`gameAccess` reason "therapist"): never a grey card and
  never the price. **A list is never access**: a listed Premium game on the
  free version stays locked. Stories and books are never limited. The first
  game after setup is Fruit Slice, or the list's first game when Fruit Slice
  is not on it. A grown-up's "No thanks" or Stop sharing ends it with the
  homework. Settings carries one read-only line ("<Name>'s speech therapist
  picked N games to show on Home.").
- **For Travis:** every word; that a game of the day with none of its age
  group's games listed plays the list's first game, with the line "Play
  <Game> with Echo!" when Sona has no line for it. **For Rachel:** nothing
  new is asked of a child; the therapist picks the sound and the position,
  as homework already lets them.
`familylogintest` (the server) and `childgamestest` (the phone) play it.

### Sona for SLPs: the clinicians' own iPhone app (SLPAPP1, 16 Nov 2026)
Travis: "start building the SLP dashboard mobile app"; asked, he chose **its
own App Store app** and **never sell in the app** (this supersedes "The
dashboard is phone-friendly web, no App Store yet" above for the app; the
web dashboard is unchanged). `native/slp-ios/README.md` holds the Mac steps,
App Store Connect and the review notes; `tests/slpapptest.mjs` pins it all.
- **A second Capacitor shell** (`native/slp-ios/capacitor.config.json`,
  `com.speaksona.slp`, "Sona for SLPs", Travis's to rename): it loads
  `https://app.speaksona.com/slp.html` and adds **`SonaSLPApp/1`** to its user
  agent. That word is the whole switch (`lib/slpApp.ts`): `slp.html` and
  `slp-login.html` render there (the FAMILY app is still sent home from them),
  and every other page goes to the dashboard (the middleware for `.html`,
  `sona.js` first thing, and the two front pages' first script). `sona.js`
  lets `/slps` through too: `/slp.html` 308s there, and until 17 Nov 2026
  the app reloaded forever. It grants nothing: anyone can send it, and it
  only changes which pages show. The
  Xcode project is made on the Mac and never committed. The icon in
  `native/slp-ios/assets/icon-1024.png` is a draft (Echo on the navy).
- **It sells nothing.** Every price, offer, checkout and Manage billing door
  in `slp.html` carries `data-sells`, hidden under `html.slp-app` (Settings'
  plan line and Manage billing, the web's locked screen and its See plans,
  the Clinic seat and billing words; since 18 Nov 2026 the dashboard has no
  plan page or offer on the web either, SLPSITE1);
  `#premium` opens Settings in the app (the locked card for a locked
  account).
  A plan bought on the web still works there; nothing points to buying.
- **Sign-in by a 6-digit code** (`lib/slpSignIn.ts`,
  `/api/slp/auth/code`): the emailed link opens in Safari and an app keeps
  its own cookies, so the sign-in email now carries six digits when the page
  asks (`wantCode`; in the subject too). The code proves the inbox exactly as
  the link does (they share `finishSignIn`, moved out of the verify route),
  once, 15 minutes, five wrong tries, only a hash kept, 30 tries an hour per
  IP; using either spends the other. The web sign-in page shows the code box
  too. **Since SLPPRO1 (17 Nov 2026) the app's sign-in is the sign-in page's
  own door** (until then the homepage's free-dashboard door, which opened a
  locked account): an account without a plan sees the app's one plain
  locked card (SLPPRO1, above).
- **App Review's sign-in:** `SLP_REVIEW_EMAIL` + `SLP_REVIEW_CODE` (6 digits)
  in Vercel; only while both are set, that one address is emailed nothing and
  its fixed code signs it in (`source: "app-review"`), and its dashboard stays
  open without Sona Pro (`reviewEmail` in `lib/caseload.ts`, SLPPRO1).
- **Delete my account** (Settings, web and app; `lib/slpDelete.ts`,
  `DELETE /api/slp/account` with the email typed back): deletes the account,
  the caseload, homework, notes, invites, family logins, counters, plan
  notes, messages, Premium links, community posts, replies and reports that
  quote them (still stored, though Community is gone), and the block list,
  and a Clinic team it owns or belongs to; ends every session; unsubscribes the
  address. **The clinic code stays, closed for good** (`DELETED_CODE` in
  `lib/roster.ts`): `/api/pilot` writes nothing to it, so a family phone still
  holding a ticket never puts a child back, and nobody can claim it. **Refused
  while a paid plan still renews** (cancel first, on the web, or email);
  Stripe's records stay. Defaults Travis did not pick: the unsubscribe, and
  the refusal over cancelling the plan for them. **GoHighLevel keeps the
  contact** (back as the CRM since 15 Nov 2026, below): Sona only POSTs to
  its webhook and can delete nothing there, so removing a deleted
  clinician's contact in GoHighLevel is Travis's, by hand.
- **Block went with the community** (17 Nov 2026). The README's App Store
  Connect answers no longer claim user-generated content; any already given
  in App Store Connect are Travis's to change.
- **For Travis:** build and submit from the Mac (`native/slp-ios/README.md`);
  Apple may refuse a web-only app as "a repackaged website" (4.2), and the
  fix is one native feature, not built; App Privacy answers. **Nothing here is
  Rachel's**: no word a child or a family reads changed.

### Sona for SLPs in Swift (SLPSWIFT1, 20 Nov 2026)
Travis: "a Swift build of the mobile app for the SLP dashboard"; asked, Claude
writes it and he builds it on his Mac, with Sign in, Today, Caseload (and a
child's page), Add a family, Settings and the chat. `native/slp-swift/`
(SwiftUI, iOS 17, XcodeGen `project.yml`, README has the steps) replaces the
Capacitor shell in `native/slp-ios` (same bundle id). It calls the same
routes as the web dashboard; `Derive.swift` mirrors `derive()` and the note
in `slp.html` (change both together). It sells nothing and has no Share &
earn; no microphone (the chat uses the keyboard's dictation). It has never
been compiled here (no Xcode on Linux): errors come back from Travis's Mac.
`/api/slp/family` now also answers `covered`, so the app's family message
says "Premium is included through me" only when it is true.

## Off GoHighLevel: the website is back, Resend sends every email (GHLEXIT1, 24 Nov 2026)
Travis, 24 Nov 2026: "I want to get rid of go high level ... have the whole
business running outside of high level", then "lets do site signups then.
so we'll need an opt in page too separate from payments page", at
"straight up speaksona.com". This supersedes every line below that puts
speaksona.com, an email or a lead in GoHighLevel (APPHOST1's website half,
MAIL1, the CRM webhook, STRIPEHOOK1's events, GHLPRO1's checkout).
- **speaksona.com is Vercel's again** (Cloudflare DNS, set 24 Nov 2026): the
  apex is two A records, 216.198.79.1 and 64.29.17.1, and www a CNAME to the
  project's `…vercel-dns-017.com`, all DNS only; Vercel sends the apex to www.
  app.speaksona.com, Google Workspace's MX and Resend's records are as they
  were. The app stays at app.speaksona.com (APPHOST1, below, still holds).
- **GoHighLevel is switched off by its environment, not deleted from the
  code.** In Vercel, `GHL_API_TOKEN` is Preview-only and `GHL_LOCATION_ID`
  Production-only, so no deployment has both and `lib/mail` sends through
  Resend everywhere; `LEAD_WEBHOOK_URL` is parked on one dead preview
  branch, so `/api/lead` and the Stripe webhook tell nobody. The GHL code
  (lib/mail's branch, the webhook calls, GHLPRO1's claim) is dormant; delete
  it, and the parked variables, once Travis has cancelled GoHighLevel.
  Turning it back on means the copy below changes back too.
- **The copy says Resend** wherever it said GoHighLevel: `privacy.html`
  (Email delivery and Email list; the Contact list bullet is gone),
  for-slps' and parents' "What's stored", and the dashboard's parent-email
  line ("Sona doesn't keep their address."). `shiptest`, `contactstest` and
  `slptest` pin it.
- **The ad funnel: `/` is the opt-in, `/plans` sells.** `/` serves
  `public/start.html` (Travis: "literally just focus on grabbing the email
  ... just have the button be like Get Started"): the app guard first (the
  FAMILY iPhone app opens `/`), the headline, "Your email" /
  "you@example.com", Get Started, the unsubscribe line, nothing else. It
  posts `/api/lead` (`role: "slp"`, `source: "slp-optin"` or the
  ad's utm_source, the ad's tags flat), and only on its `ok` fires `Lead`
  (no parameters) and goes to `/plans` with the same query (a `?ref=` is
  also kept 60 days, as `/plans` keeps it). The email rides in this tab's
  sessionStorage (`sona.optin.email`, which fills `/plans`' box), never in
  an address; `sona.optin.lead` tells `/plans` the Lead is counted, so its
  trial sign-up fires `InitiateCheckout` instead (no visitor is two leads).
  A refused email (400) is said on the page; any other failure still goes
  on to `/plans`, with no Lead. `telemetrytest` pins all of it.
- **`/plans` (for-slps.html, canonical www.speaksona.com/plans) sells more**
  (Travis: "we just need to do more selling"): the hero and form as they
  were, then the games and books strips (since 25 Nov 2026, in place of
  "Home practice is the hard part.", below), what you can do, **two plans**, Share &
  earn, the kid side, **Rachel** (her credential line word for word; what
  is hers to decide), good to know, the FAQ (plus which plan, do families
  pay, cancelling, how Share & earn pays), the closing button.
  - **Sona Lite, $9.99 a month, "Just the kids' app, for your sessions"**
    (Travis: "$9.99/mo for just the kids app. not trial ... for the
    slp/slpa to use in sessions", then "lets not call it sona premium ...
    like Sona lite or somethin that indicated not pro"): the family Sona
    Premium Apple sells in the iPhone app, so its button is the App Store
    listing (`lib/nurture`'s APP_URL), "Bought in the Sona app and billed by
    Apple; in the app it's called Sona Premium.", and the card promises no
    trial (App Store Connect's free days are Apple's to show).
    Nothing on the web sells it. **Open, Travis's:** a web Stripe plan with
    no trial instead is a new plan in lib/caseload, checkout, the webhook
    and the own-phone link, a real build.
  - **Sona Pro** keeps its figures, trial terms and button (`best`, "Best
    for your caseload"), with "Everything in Sona Lite" and Share & earn.
  - **Refer 3 SLPs** (`#earn`): "Refer 3 SLPs, get Sona Pro free." Three
    referred clinicians with an active, paid Sona Pro, and the referrer's
    own Sona Pro is free while they keep paying. No cash figure on the page.
    `shiptest` holds the line to lib/referral's `REFERRAL_FREE_AT` and every
    price to what is charged.
- **`/checkout` serves the plans, opened at `#pricing`**: GoHighLevel's lead
  form and emails sent people there. A Vercel project route (platform
  rewrite) did the same until this shipped; remove it after, since a
  platform route runs before next.config's.

## Black Friday 2026: Sona Pro $9.99 for 3 months, until Sunday 11:59 PM Mountain (BF1, 24 Nov 2026)
Travis: "a fresh optin and website to use this week for black friday! with
a countdown to sunday at 11:59 pm"; asked, he chose **50% off Sona Pro for 3
months** and **Mountain time**, then "but no free trial on the promo".
- **lib/caseload:** `BF_ON` (the switch), `BF_ENDS_AT` (`Date.UTC(2026, 10,
  30, 6, 59, 0)`: Sunday 29 Nov 11:59 PM MST), `BF_OFF_CENTS` 1000 (so
  $19.99 is exactly `BF_PRICE` "$9.99"; half of it is not a price),
  `BF_MONTHS` 3, `BF_COUPON` "sona-pro-bf-2026", `BF_OFFER` "bf-2026".
  `bfOn()` is the switch and the clock in production; anywhere else it is
  off unless `SONA_BF_FORCE=1`, so the suites that pin the ordinary checkout
  hold on any date.
- **Checkout does it, for every Sona Pro checkout opened before the end**,
  from any page: `/api/slp/plan` gets the coupon from `ensureBfCoupon` (made
  in Stripe the first time: $10 off, `repeating` 3 months, `redeem_by` the
  end; a race to make it takes the other's), sets `discounts` (Stripe then
  allows no promotion-code box), gives **no free trial** (charged that day,
  trial or not), stamps `offer: bf-2026` on the subscription, and its words
  say it: "$9.99 a month for your first 3 months (Black Friday), then $19.99
  a month. Charged today and every month until you cancel. Cancel anytime:
  ...". If Stripe will not give the coupon, the checkout is the ordinary
  one (the trial, for whoever still has it), in its ordinary words. Never
  Sona Clinic. `caseloadtest` plays it, the clock moved by hand.
  **The coupon's name is at most 40 characters** (Stripe's limit). Until
  the evening of 25 Nov 2026 it was 41 ("Black Friday: Sona Pro $9.99 for
  3 months"), Stripe refused to make it, and every Black Friday checkout
  showed "14 days free" and the code box instead (Travis: "i also dont want
  it to show 14 days free"). It is "Black Friday: $9.99 for 3 months";
  caseloadtest's fake Stripe refuses a longer name as Stripe does.
- **`/blackfriday` is `public/bf.html`**: the opt-in in navy and butter,
  "Speech practice kids actually want to do." and under it "Send it home
  free to every family on your caseload." (Travis, 25 Nov 2026: in place of
  "Sona Pro, half off."; the tab title and share card no longer say it either).
  **No price on it** (Travis, 25 Nov 2026: "not have
  anything about pricing in the email collection. We just want to be
  grabbing their email there"; the figures are /blackfriday/plans'), and
  under Get Started only "Unsubscribe anytime." A
  days/hours/min/sec countdown, "Ends Sunday,
  November 29 at 11:59 PM Mountain.", one email box and Get Started
  (noindex; the app guard first; the pixel's Lead only on `/api/lead`'s
  ok). It sends the visitor to `/blackfriday/plans`, or to `/plans` after
  the end, when it says "Black Friday is over." (still no price).
- **The Black Friday email (BFMAIL1, `lib/bfmail.ts`, 25 Nov 2026**, Travis:
  "set up resend to send them an email once they opt in as a lead ... I want
  to be focusing on the Black Friday promotion"): a speech therapist's email
  from `/` or `/blackfriday` (`/api/lead`, role "slp") gets ONE email from
  Rachel at once while `bfOn()`: "🎉 Sona Pro is 50% off until Sunday",
  the deal in lib/caseload's figures, Sona Pro beside Sona Lite ("For the
  price of one Sona Lite account … the dashboard and unlimited family
  accounts"), "Get in while the offer is here!", and "Get 50% off Sona Pro"
  to www.speaksona.com/blackfriday/plans. Once an address (`bfmail:<email>`,
  given back if the send fails), never to an unsubscribed one, with the
  unsubscribe link and mailing address; nothing after the end.
  **Then one a day, Thursday to Sunday** (Travis, same day: "emails every
  day through Sunday ... 1 a day"): the daily cron (`runBfDaily`, about 9 AM
  Mountain, before the welcome batch) sends that Mountain day's email
  (`bfDayContent`: Thanksgiving, Black Friday, "2 days left", "Last day!")
  to every speech therapist on the list (`everyone()`, role "slp": leads and
  clinician accounts), once a day (`bfday:<day>:<email>`), skipping the
  unsubscribed (plain mailbox too), a live Sona Pro or Clinic, and anyone
  sent the opt-in email in the last 12 hours. **Every email says 50% off,
  never "half off" or a word about a trial (Travis: "We don't have to say
  there's no free trial"), carries exactly one 🎉 and one to three "!"**
  ("a little more excitement"). Resend sends them (GHLEXIT1). Every word is
  Travis's; `bfmailtest` plays it.
  **Wednesday's email goes only by a press** (Travis, 25 Nov 2026: "all of
  my SLP emails, I want to send them today's email too. not yet tho jsut
  get it ready"): "🎉 Black Friday came early" (`BF_MANUAL_DAYS`, never the
  cron's). /leads.html's "Black Friday email" card checks first
  (`GET /api/founders/bf-send`: how many would get today's email, nothing
  sent), then "Send it now to N" (POST, behind FOUNDER_KEY): the daily
  run's own skips and once-a-day marks, so a second press or the next cron
  never doubles it; it stops at about four minutes and says how many are
  left, and pressing again carries on.
- **for-slps.html's Black Friday mode is on wherever it is served (`/plans`,
  `/blackfriday/plans`, `/checkout`) until the end**, because every Sona Pro
  checkout until then is the deal: a navy bar with the time left, the Sona
  Pro card's price struck out ("$19.99 a month" crossed, "$9.99 a month"
  beside it) over a two-line mint box ("Black Friday: $9.99 a month for 3
  months, then $19.99." / "Ends Sunday 11:59 PM Mountain."; Travis, 25 Nov
  2026: no "No free trial on this deal."), "Get the Black Friday price" on
  the buttons ("Get Sona Pro for $9.99" on the card), "Cancel anytime."
  under the card's button (the hero shows no terms line), and "Open it to
  get your Black Friday price." once the link is sent. At the end, on an
  open page, the trial and its ordinary words come back. **Known, Travis's:**
  the sign-in email still says "New to Sona? You'll start your free trial
  first." and the dashboard's locked screen still offers the trial this
  week; Stripe's page says the deal's terms.
- One end in three places (lib/caseload, bf.html, for-slps.html) and every
  figure are pinned by `shiptest`; `landingtest` sets the page clock to
  play before, at and after the end; `telemetrytest` allows the pixel on
  bf.html. **After Sunday**: nothing to undo; the ads go back to `/`.
  Deleting bf.html and the mode is a later cleanup.

## /plans opens Stripe straight away (BUYNOW1, 25 Nov 2026)
Travis: "the Get Black Friday price button, along with Get Sona Pro for
$9.99, needs to go to like a Stripe checkout, not the SLP dashboard". This
supersedes the lines above that send a /plans visitor to the dashboard or
email them a sign-in link before they can pay (SLPSITE1's "Already signed
in", TRIALGO1's `sona.slp.wantplan` from /plans, the trial form's email).
- **Signed in:** every buy button POSTs `/api/slp/plan` (`back: "plans"`, so
  Stripe's Cancel returns to `/plans#pricing`; success still lands on the
  dashboard). Nothing left to sell: the server's words on the page.
- **Not signed in:** the email box, then `/api/slp/checkout` (Sona Pro only;
  the same checks, trial rule, Black Friday coupon and terms as
  `/api/slp/plan`'s Pro branch, keep them in step), and Stripe at once. An
  email already in the box (from the opt-in) goes straight on. The
  subscription is stamped `slp: <email>`, `from: plans` (and the Share & earn
  `ref`). No account, no sign-in email before paying. Back from Stripe
  (`/plans?paid=cs_…`) `/api/slp/checkout/done` stores the plan and emails
  ONE sign-in link ("Sona Pro is on."), a signed pending sign-up carrying the
  Share & earn code. **The page says only what the server answered**:
  "Checking your payment…", then "You're in!" once the email went (the id
  then leaves the address); an email that did not go is asked about again
  (3 s apart, four asks), then "Sona Pro is on." with "Send my link again"
  and "Sign in with your email"; a payment not confirmed says "Almost
  there." with "Check again". **Stripe's webhook sends the same email** when
  a `from: plans` subscription comes on (created on, or updated from not on;
  never a renewal), for a buyer who closed Stripe; one function and one mark
  for both doors (`lib/plansMail.ts`, `slpbuymail:<subscription>`: held two
  minutes while sending, "sent" for a year, given back when the email did
  not go; the webhook answers 503 then, so Stripe tries again).
  `caseloadtest`, `stripehooktest`, `landingtest`. **Travis's trade:** the
  email is not proved before payment, so a typo is a paid plan nobody can
  sign in to until support moves it; the dashboard still opens only for the
  inbox.
- **No email box on /plans (26 Nov 2026**, Travis: "Remove the email entry
  on the checkout page"). Every buy button opens Stripe at once; Stripe's
  page asks for the email. An email typed at the opt-in in that tab
  (`sona.optin.email`) still rides along, so Stripe's box comes filled in
  and the checks below still run. With none, `/api/slp/checkout` opens a
  checkout with no owner (`from: plans`, no `slp`), and the owner is the
  email Stripe's page took: `lib/plansClaim` stamps it on the subscription
  as `slp`, from the return page (`customer_details.email`) or Stripe's
  webhook (the Stripe customer's email), whichever comes first, and the
  sign-in email follows as before. **Travis's trade:** with no email nothing
  is asked before paying, so the free trial is given on trust (outside
  Black Friday) and a clinician who already pays could buy a second plan;
  no lead is kept until they pay. `caseloadtest`, `stripehooktest`,
  `landingtest`.
- The Pixel's Lead (InitiateCheckout after the opt-in's Lead) fires as the
  page leaves for Stripe; back from it, once the server says the plan is on,
  StartTrial (a free trial) or Purchase, once per checkout (`sona.paidtold.`
  in sessionStorage). Under the button: "Secure checkout with Stripe."
- **The checkout's lead is "plans-checkout"**, whatever the ad's source (its
  tags ride along): `/api/lead` sends no Black Friday email to that source,
  so a buyer is never sent the deal they are paying for that minute.
- **Two sessions built this the same day; this one stands.** #317 (merged
  first) opened Stripe through `/api/slp/buy`, came back to `?bought=` and
  stamped `source: plans`. Its route is now only an alias of
  `/api/slp/checkout`'s POST (a /plans page loaded before the merge still
  works; delete it after Black Friday), and `?bought=`, `source: plans` and
  its checkouts are answered by this flow (the return page, the done route,
  the webhook). Its own `slpbuymail:<session>` marks are not read: a #317
  buyer already emailed could get one more email if their plan comes on
  later (rare, harmless).
- **The same day, on /plans:** the headline "Speech homework kids ask for."
  (title, share card `og-slp.png?v=6`, which the opt-in pages share), the
  hero button the form's width in capitals (`#signup .btn`, /plans only:
  Travis, "I didn't want to change the opt-in page", so `/` and
  `/blackfriday` keep their plain "Get Started"), the hero and closing buttons "Get Sona
  Pro at 50% off" and the card's "Get Sona Pro", Lindi's App Store review
  beside the hero (a real review only: her title and her first words, cut
  at "…" to two lines, "Lindi, parent · App Store review"), the Sona Pro
  lines (Sona Lite, unlimited accounts for clients, the SLP dashboard, Share
  & earn with a gift icon), "Cancel anytime." under both plan buttons, the
  two-line Black Friday box, and no parents' price box or "Good to know"
  section. **Rachel's:** the headline and the review on a clinicians' page.
- **Paid for everyone (Travis, 25 Nov 2026: "no just make it paid for
  everyone"**, of /plans telling his own early account "already free, as
  promised" in red). `/api/slp/plan` and `/api/slp/checkout` sell Sona Pro
  to any email: an account promised a free dashboard, or one still on a
  yearly plan, gets a checkout like anyone else (it loses nothing it has;
  a yearly holder is told in Settings to cancel the older plan,
  `alsoRenews`). Only a live Sona Pro ("already on") and a Sona Clinic that
  covers the address (hidden) are refused, both asked by `beforeProSale`
  (`lib/caseload`), which asks the Clinic directly (planStatus answers
  "grandfathered" first and would hide it) and brings back a yearly plan's
  Stripe customer, so the new plan goes on the same one. Whether the early accounts keep
  their free dashboard at all is a separate call, not made.
- **The games and books carousel (Travis, 25 Nov 2026: "replace the home
  practice is the hard part section with the carousel and keep what you can
  do with sona but add a tiny bit of pizazz")**: `#library`, under "What you
  can do" (below) on the page's ink, is the parent page's two sliding strips tile
  for tile with its counts ("25 games. 36 picture books."; `shiptest` holds
  them equal to parents.html's, so a game or book added there must be added
  here), looped by the same script (still under Reduce Motion). Its tiles
  are a quarter smaller than the parent page's, 112 px (Travis, the same
  day: "a little less chunky. thin it maybe 25%"); the books run the other
  way and a pointer pauses a strip. "What you
  can do with Sona." keeps its words and gains a drawn icon in a soft colour
  on each card, a thin line of that colour across its top and a small lift
  under a pointer.
- **/plans wears the opt-in's top while Black Friday lasts** (Travis, 25 Nov
  2026, with the two pages side by side: "i want this same vibe and copy on
  the checkout page too"). Until the end, `bfHero(true)` turns the hero band
  navy (bf.html's `bf-band`) and gives it /blackfriday's words letter for
  letter: the pill "Black Friday · for SLPs and SLPAs", "Speech practice
  kids actually want to do.", "Send it home free to every family on your
  caseload.", the days/hours/min/sec countdown and "Ends Sunday, November
  29 at 11:59 PM Mountain." (`shiptest` holds them to bf.html's). The price
  bar above it keeps its line and lost its own small timer (one countdown).
  The button turns butter there, as the opt-in's does. At the end, on an
  open page, the cream hero and its own words come back ("Speech homework
  kids ask for."). Its eyebrow had said "Sona Pro half off" until that
  evening's funnel check (every other step says "50% off"), and its search
  and share text no longer says "14 days free", untrue this week.
- **Light and dark take turns** (the same evening: "put the what Sona can do
  part ... above the section that has the carousel ... just to like have the
  every other vibe going"): the hero, "What you can do with Sona." (cream),
  the games and books (ink), the plans (cream).
`caseloadtest`, `landingtest`, `shiptest`, `slpapi`, `telemetrytest` play it.

## The app lives at app.speaksona.com (APPHOST1, 17 Nov 2026)
Travis: point the app at app.speaksona.com "so that I can get speaksona.com
officially inside my home base of high level". This reverses "speaksona.com
stays on Vercel" (15 Nov): the website moves to GoHighLevel, the app and
every API route stay on Vercel at app.speaksona.com. `DOMAIN_MOVE.md` is
Travis's ordered checklist; `tests/domaintest.mjs` plays it.
- **A phone's Sona is tied to the address.** So `sona.js`'s first lines send a
  browser on www (or the bare domain) to the same page on the app's address,
  and on the app's address send a phone with no `sona.moved.v1` to
  `moving.html` once. That page reads this same phone's www storage through a
  hidden `www…/handoff.html` (same site, so the browser shares it), accepts it
  only from that origin and frame, and copies it verbatim, free-era marks
  included: it is the device's own record, not a pasted backup. It never
  overwrites a child already set up on the app's address ("kept"), retries a
  silent www twice on later opens, then stops ("gaveup"). The two marks are on
  NO_EXPORT and NO_IMPORT. `today.html`'s early setup check waits for it.
- **Who stays on www:** an App Store build from before the move (Capacitor:
  its plugins are proven there), the clinicians' app (its shell allows only
  www), and a home-screen copy (its storage may not cross). The next builds of
  both iPhone apps load app.speaksona.com.
- **The copy only works while www still runs this app.** Never point
  speaksona.com at GoHighLevel before Travis's step 5 in `DOMAIN_MOVE.md`;
  never delete `handoff.html` or the move step before then either.
- **Emailed links use `APP_ORIGIN` (`lib/site.ts`)**, never speaksona.com:
  an email outlives the switch. Links built from a request's origin for an
  email go through `linkOrigin()`, which leaves previews and tests alone.

## The email list: Resend's contacts, and GoHighLevel again (Kit is gone)
**GoHighLevel sends every email (MAIL1, 16 Nov 2026)** (Travis: "I don't
want resend doing the emails. I want it all connected with high level").
Every send goes through one door, `sendMail` in `lib/mail.ts`: the sign-in
link and parent invite (`lib/slpAuth.ts`), the welcome series, the report
and its confirm email, the Monday email, RevenueCat's notes, the launch
email, the board's confirmation and "Talk to us". With `GHL_API_TOKEN` (a
Private Integration token: contacts and conversations/message scopes) and
`GHL_LOCATION_ID` both set in Vercel, the address is upserted as a GHL
contact (`POST /contacts/upsert`, Version 2021-07-28), then the email goes
as a conversation message (`POST /conversations/messages`, type Email,
Version 2021-04-15; `emailFrom` is `GHL_EMAIL_FROM` or the from line's
address); a 429 is tried once more, an 8 s fuse. Without them it is the
Resend send exactly as before, so nothing breaks until the token is in.
GHL's send has no reply-to, no List-Unsubscribe header and no idempotency
key: the callers' own sent marks stop doubles. **Consequences, Travis's to
know:** every address Sona emails becomes a GHL contact (the parent invite,
the board's confirmation, a Clinic invite and the packet email tagged
`sona-parent-invite`, `sona-board-confirmation`, `sona-team-invite`,
`sona-packet`: a GHL workflow on "contact created" must leave them alone); the weekly report's numbers (never a name) sit in GHL's
conversation; and an unsubscribe (`/api/email/unsub`) puts the GHL
contact's email on DND (`dndSettings.Email` "active"), after which GHL
sends that address nothing, sign-in links included. Resend still keeps the
email list (`lib/contacts.ts`, behind `RESEND_API_KEY`). `privacy.html`
and the parents' "What's stored" answer say so, as does `/plans`'s.
`mailtest` plays it.

**GoHighLevel is back as the CRM, beside Resend** (Travis, 15 Nov 2026:
speaksona.com stays on Vercel, "figure out how to get new leads to go into
the ghl crm"). `/api/lead` POSTs every lead, from the server, to
`LEAD_WEBHOOK_URL` (a GHL Inbound Webhook, set in Vercel for production
only), with `email` and a clinician's own `first_name` in the URL's query
(GHL's workflow reads them there; `encodeURIComponent`, so "+" is `%2B`) and
the usual body. Sona asks for no last name or phone, so neither is sent.
Never anything about a child (the body's `report` is blanked too), and
`/api/feedback` no longer falls back to that webhook. `privacy.html` names
GoHighLevel, as do both landing pages' "What's stored" answers.
`contactstest` plays it.
**Sona Pro reaches GoHighLevel too (STRIPEHOOK1, 17 Nov 2026, Travis: "add
the stripe webhook too").** The checkout return (`/api/slp/plan?session=`)
sends a clinician's start once per subscription through `/api/lead` (plan
`trial` or `paid`, mark `slpcrm-pro:<sub>`). `/api/stripe/webhook`
(`lib/stripeHook.ts`) sends what only Stripe sees, straight to
`LEAD_WEBHOOK_URL` with an `event` field: `started` (sharing that mark),
`converted`, `renewed` (a monthly charge after the first), `cancelled`,
`resumed`, `payment-problem`, `ended`. Only signed events
(`STRIPE_WEBHOOK_SECRET`, `_PREV` for a change), only Sona Pro
subscriptions, once per event id; the clinician's own email and nothing
about money. Travis's to set up in Stripe (the route's header says how).
`stripehooktest` plays it. **Sona Pro sold on the GoHighLevel checkout (GHLPRO1, 19 Nov 2026,
Travis: the website moved to GoHighLevel, whose checkout sells Sona Pro
through the same Stripe).** Its subscriptions carry no Sona metadata, so the
webhook claims a new or updated one with no `plan` whose product or price id
is in `STRIPE_PRO_PRODUCT_IDS` (Vercel, comma separated; empty claims
nothing): it stamps `plan: slp-pro`, `slp: <the Stripe customer's email>`,
`source: ghl`, drops a cached "no plan", and on a start emails one sign-in
link (`slpghlmail:<sub>`, "Your Sona Pro trial has started"). A Stripe that
does not answer the claim is a 503 (Stripe retries). The clinician then signs
in with that email and the dashboard is open. What follows is the history before it.

**GoHighLevel was deleted on 24 Sep 2026 and Kit replaced it; on 16 Oct 2026
Resend's contacts replaced Kit** (Travis: "I am done using Kit. I'm going to
be using Resend", then "every new email goes into like a resend contact list
... I want to be able to not have to go into that HTML page"). Every grown-up's
email goes through one door, `/api/lead`: the SLP sign-up (via the auth
route's `tellCrm`), the app's setup (a clinician's account email, a parent's
optional email from setup's email step, before the price), the parent's optional box on `join.html` and the Speech
Check. An address a clinician types for a parent never reaches it. That route:
- **keeps every lead first** in the store (`leads:all`, capped), whether or not
  a list takes it — it once forwarded and forgot, and 26 "leads" were unfindable;
- makes it a **Resend contact** (`lib/contacts.ts`, `upsertContact`): in
  **Parents** or **Speech therapists**. Someone who said "other", or who
  sent no role or a role Sona does not know, is a Parent. There is no Other
  segment, no General segment, and no Started Premium segment (Travis, 10
  Dec 2026: contacts live in only those two; he deletes the other three in
  Resend after this ships, and the code must not create them again). Once
  the phone's plan post says "trial" or "paid", that word is the contact's
  `plan` property — not a segment. Three properties, `role`, `source`
  (where it was given) and `plan`. The two segments and the properties are
  made the first time (or found, by name, if Travis made them) and kept in
  the store (`resend:list:v2:<hash of the key>`). The previous key
  (`resend:list:<hash>`) cached ids for Other and Started Premium; it is
  never read, and a cache that still carries a retired segment field is
  looked up again by name, so a deleted id cannot make Resend refuse the
  contact. A contact Resend already has gets the plan and the segment;
  **nobody is ever re-subscribed**: `unsubscribed` is
  only ever set to true, and an address in `email:unsub` (or its plain
  mailbox) is made unsubscribed. Only Resend holding the address counts;
- says `captured` only when a list actually said yes.

**It needs a Full access Resend key** (`RESEND_API_KEY`, the one that sends):
a "Sending access" key sends every email and adds no contact, and the ledger
says "the Resend key can only send emails". Resend allows about two requests
a second for the whole account, shared with every send, so each contact call
and each welcome email is tried once more after a 429 (the welcome's
idempotency key makes a double send impossible).

**One unsubscribe list, both ways.** Sona's own unsubscribe link
(`/api/email/unsub`) also marks the Resend contact unsubscribed at once, and
the plain mailbox's contact too (`markUnsubscribed`), so a broadcast skips
them; the address is owed (`resend:unsubowed`) until Resend says yes. The
daily `/api/cron/nurture` starts with `syncUnsubscribes` (45 seconds at
most): the owed unsubscribes; then, **every day while `KIT_API_KEY` is set**
(an old Kit email's unsubscribe link works until Kit is closed), Kit's
leavers (`importKit`: every subscriber Kit lists as cancelled, bounced or
complained, never "inactive", which in Kit is someone who never confirmed;
a bounce as the exact address only, since "john+sona@" bouncing says nothing
of "john@"); then the check both ways (`reconcileUnsubscribes`): a contact
who unsubscribed in Resend (a broadcast's link) joins `email:unsub`, so the
welcome series and the weekly report stop for them too, and a contact still
subscribed whom `email:unsub` says has left (a Kit leaver added before Kit's
list was in, another spelling of the same Gmail inbox) is unsubscribed in
Resend. A check that runs out of time keeps its place
(`resend:reconcile:after`) and the next carries on. Then the welcome emails
(`runDue`, until 150 seconds in; a day-0 email Resend turned away at sign-up
waits for this run instead of being lost), the weekly report (until 200),
the Monday email (WEEKLY1, until 255), and last, with what is left (until
265), `backfill`: first every post that
did not fully land (`resend:retry`, address to what it carried: a purchase
the phone tells Sona once is never lost to a busy Resend, and a later post
for the same address carries it too; purchases first, 50 a day, each tried
on at most 7 days, and a send-only key or a busy account costs none; an
address Resend refuses for good is not owed), then a batch of up
to 150 of the addresses Sona held before (`everyone()`: the ledger, one
address's rows read together, and every clinician account), paced. The same
run, once, adds anyone still in the old **Other** segment onto Parents
(`moveOtherIntoParents`): the backfill skips an address already in
`resend:synced`, which is how those people would be left in no segment
once Other is deleted. It does not recreate Other, it does not remove them
from it, and it does not change whether they unsubscribed. It keeps its
place (`resend:othermove`) and finishes on a later day if time runs out.
Started Premium is not moved: those contacts were already in Parents or
Speech therapists too. The run never
writes a clinician's account: the leads page's "in the list" and its "In
Resend" count read `resend:synced`. **The older addresses wait until Kit's
leavers have been copied once in full (`resend:kitunsub`), and without
`KIT_API_KEY` they wait for good**: someone who left Kit put back on a list
is the one mistake here that cannot be undone. New emails join Resend from
`/api/lead` either way. **Keep `KIT_API_KEY` in Vercel until the day Kit is
closed** (Travis's task: on that day, run the daily job once by hand with the
founder key, then delete the key). The first segments are made under a short
lock (`resend:listlock`), so two first leads at once make one "Parents".

What reaches Resend's list: the email, a **clinician's own** first name, the
role, where it was given, and, since 5 Oct 2026, whether a parent started Sona
Premium in the iPhone app. Never anything about a child. Travis sees and
emails the list in Resend's dashboard (Audience); broadcasts are his to write
there, with Resend's own unsubscribe link.

**THE WEEKLY PROGRESS REPORT (REPORT1, 15 Oct 2026)** (Travis: "i want the
setup page to say get the weekly progress report"; told that nothing sent
one, he picked "Build the real report" over changing the words alone). Every
Monday a parent who asked for it, and confirmed, gets last week's practice
from Rachel.
- **Who:** only a household whose setup email step was given an address under
  that heading (`profile.weeklyReport: true`, beside `email` on the profile
  of the child set up first). `weeklyEmail` alone (the hand-off box before 13
  Oct, which asked for a "weekly summary", and the 13-15 Oct step, which asked
  for tips) sends nothing: "Progress leaves only with a grown-up's explicit
  consent", and those grown-ups agreed to something else. **Since 23 Oct 2026
  Settings has a switch** (Travis: "Yes, add the switch", WEEKLY1 below): a
  household that skipped setup's step, or gave it for tips, turns the report
  on there, and anyone turns it off. Skip sets neither. A brother or sister set up later on the same phone
  is in the report too (the address is the household's). Removing the child
  whose profile holds the address stops the report (and tells the server the
  phone has it off, WEEKLY1).
- **Nothing is kept or sent until the address says yes** (the review, 15 Oct
  2026: a mistyped address would have sent a stranger a child's sounds every
  week, and anyone can post). The first post from a phone (setup sends one as
  it ends) emails "Confirm your weekly progress report" with a button; the
  link opens a page whose button POSTs (a mail scanner's GET confirms
  nothing) and marks that phone confirmed in `report:dev:<keyed hash of the
  mailbox>` (device ids, no address; 120 days from the last post). Asking is
  limited, each limit taken atomically before the send and given back if
  Resend refuses: once a week a phone (a stranger's post cannot take a
  phone's own link, though five of them can use up the mailbox's), five links
  a mailbox in a fixed 180-day window from the first, 300 a day in all; a
  step the store did not answer gives nothing back. A phone nobody confirms
  stops asking after eight weeks and only checks once a month, quietly (no
  numbers; the server never sends a link for a quiet check), so a mistyped
  address hears at most five times a window and a late tap still starts the
  report. A second phone confirms
  itself the same way. A confirm link for an address that has since
  unsubscribed says so. **One list:** unsubscribing from Rachel's tips stops
  the report too (and vice versa); `/api/email/unsub` now also keeps the plain
  mailbox, so every Gmail spelling of that inbox stops.
- **The phone (block REPORT1 in `sona.js`, `Sona.reportSync`,
  `Sona.reportEmail`)** posts `/api/report` as setup ends, then from
  `_goalCheck` (a rep, on a practice or game page, after the day's goal
  stamp) at most every 30 minutes, and once more when that page goes to the
  background, so Sunday evening's practice is in Monday's email. A failed post
  is tried again five minutes later; a phone still unconfirmed two weeks on
  checks in once a day, and one still "pending" after eight weeks checks
  quietly once a month ("pending", "off" and "gaveUp" are kept per address,
  so a corrected address starts fresh). A confirmed
  phone told "off" stops sending numbers and checks once a month, with no
  child's numbers, whether the address is back; only a plain "ok" ends
  "off", never "pending" (the server keeps such a phone's confirmation fresh
  so it keeps hearing "off"). Home never sends: it writes nothing. The
  body is the address (printable ASCII, at most 120 characters, as the
  unsubscribe link reads it), this phone's random device id and, for this
  week and last (local Mondays), per set-up family child (not a clinician's
  own setup, not one mid-setup, at most 8): a random child id
  (`profile.reportId`, travels in a backup, so a moved child is still one
  child), days with a rep, days at the daily goal, the plan's days a week
  (only when a grown-up picked them, `profile.weeklyGoal`: setup stopped
  asking on 22 Oct 2026 and writes none, and the default 4 is never sent),
  reps, practice tries among them, and the sounds those reps were in. Never a
  name, an age, a word, a pass rate or a voice. `sona.report.v1` (device id,
  last send, `off`/`offAt`, `pend`/`pendFor`, `gaveUp`) is on `NO_EXPORT` and
  `NO_IMPORT`: a restored phone is a second device.
- **The server (`lib/report.ts`, `app/api/report/route.ts`,
  `app/api/report/confirm/route.ts`)** takes it same-origin only, 4 KB, 40 an
  hour per IP (an IPv6 /64 as one), builds what it keeps field by field
  (numbers clamped, unknown sounds dropped), and keeps a confirmed phone's
  numbers in `report:wk:<monday>` ("<email> <device>" to the numbers) until
  three weeks after that Monday (a fixed end). An unconfirmed phone gets
  "pending", also when its address unsubscribed, so the route says nothing
  about anyone; a confirmed phone of an address in `email:unsub` (exact, or
  its Gmail-dot/+tag mailbox) is told "off" and stops. The daily
  `/api/cron/nurture` runs `runReports` after the welcome series: Monday
  (Tuesday and Wednesday catch up) emails last week, once an address a week
  (`report:sent:<monday>:<email>`, released if Resend refuses), with a 550 ms
  pause before each send (the first too: the welcome series has just sent), a
  429 tried once more after a longer pause and then the run stopped, stopping
  too 200 seconds into the run (the Monday email has the time after it), at most 250 a run. A week
  with no reps sends nothing. Two phones, one address: one email, a child
  (by its id) once with the fuller count, two quiet brothers still two, at
  most three devices. A founder's manual run with `?report=1` sends on any
  day.
- **The email** says "Child 1", "Child 2" (never a name), the week ("Oct 12
  to Oct 18"), "Said their sound out loud on N days" (not "practiced": the
  days count game and book words too, and Progress's "practiced" counts the
  practice page alone), "Reached the daily goal on N days (your plan: 5 days
  a week)" (no "(your plan: …)" for a child with no picked plan), reps split
  "in practice" and "in games and books", the sounds, a kind line ("That's
  the plan you set" only when every child has a picked plan and kept it), what a
  rep is, "A practice snapshot from your phone, not an evaluation." and
  "Rachel, MS, CF-SLP / Sona co-founder". No pass rate, no clinical words, no
  emoji, no prices (`reporttest`). **Its words, and the confirm email's, are
  Rachel's to change**, as is whether a week with no practice should send a
  gentle note (today it sends nothing).
- **For Rachel, also:** a parent who answers "Not right now" to "Is <Name> in
  speech therapy?" no longer reads "It does not replace a speech therapist."
  on the ready screen (Travis, 15 Oct 2026). Whether a family with no
  therapist should be told Sona is not a substitute is her clinical call.
- The privacy page has its own section ("The weekly progress report (only if
  a grown-up asks for it)"), and the parents' "What's stored" answer names it.
  **For Travis:** App Store Connect's App Privacy answers should now list
  usage data linked to the parent's email (no review needed). **The old
  Friday email is off** (Travis, 14 Nov 2026; server.md B5): `/api/cron/weekly`
  ("Your week of brave sounds", to the retired `trials` list, which anyone
  could add an address to, promising clips no longer kept), its cron line in
  `vercel.json` and `/api/trial` are deleted, and `sona.js` no longer mirrors
  a local trial anywhere (`mirrorTrial` is gone; the local trial readers stay).
  Those addresses hear only what the Resend list sends them. `shiptest` and
  `weeklytest` pin it.
`reporttest` plays the phone and the server.

**THE MONDAY EMAIL (WEEKLY1, 23 Oct 2026)** (Travis: "afterwards, I want to
do 1 email a week that's kind of like the weekly progress report. And just
send it to everybody so that they get one every week ... every Monday and if
they're not signed up, it'll just say like what they could be monitoring";
then "Parents only" and "Yes, add the switch"). `lib/weekly.ts`, run by the
daily `/api/cron/nurture` after the reports (Monday, with Tuesday and
Wednesday catching up, as REPORT1; a founder's run with `?weekly=1` sends on
any day, still once a week).
- **Who:** every address `everyone()` holds whose role is parent or none
  (the Speech Check, the reminder pledge), never a speech therapist, a
  clinician account or "Other". (Resend files "other" in Parents; this
  email still skips them.) Not while their welcome series is on
  (`nurture:due`) or in their first three days, so the three come first.
  Never anyone in `email:unsub` (exact or plain mailbox). An address that
  joined before Resend took the list from Kit (17 Oct 2026, `KIT_CUTOFF`) or
  has no sign-up time (`nurture:0` lasts a year) waits for Kit's leavers
  (`KIT_DONE`), as the backfill does: without `KIT_API_KEY` it waits for good.
- **What:** a household that has the real report (this week's sent, or any
  phone confirmed for it, `report:dev:<hash>`, even in a quiet week that
  sends nothing) gets that and nothing from here. Everyone else gets "Your
  child’s week on Sona, every Monday": the real report's own lines
  (`kidLines`) for a made-up child (`EXAMPLE`: 4 days, 3 at the goal, 86 reps,
  52 in practice, R), marked "Example · <last week>" and "These numbers are
  made up.", then how to get theirs ("open Sona, tap Grown-ups, and turn on
  Weekly progress report in Settings"), "Open Sona" (the App Store link), a
  line for one who turned it on and has not tapped the link, what a rep is,
  the hedge, Rachel's sign-off. Every week the same, dated. Nothing about a
  child.
- **Once an address a week** (`weekly:sent:<monday>:<email>`, SET NX, given
  back when Resend does not take it or the store did not answer; kept for an
  address that is not for this week, so the catch-up passes it with one
  call). Paced like the report, at most 250 a run (`WEEKLY_CAP`), stopping on
  a second 429 or at 255 seconds. The order is shuffled by the week, so a run
  that stops early leaves different parents for the catch-up each week.
  Three runs a week send about 750: past that, it needs Resend's batch send.
- **Settings' switch** (`#reportCard`, `Sona.reportStatus`, `reportSet`,
  `reportOff` in sona.js REPORT1): off, "Every Monday, an email with last
  week's practice: how many days, how many reps and which sounds. Never your
  child's name or voice.", a "Grown-up's email" box (the household's address
  when it has one), Turn on and Travis's line ("We'll also send occasional
  tips from Rachel. Unsubscribe anytime."); a wrong-looking address gets
  setup's "That email doesn't look right." Turn on keeps the address on the
  first family child's profile (one household address: the others' are
  cleared), posts `/api/lead` (`source "app-settings"`, an in-app lead), and
  posts the report at once so the confirm email goes now; on, "On. It goes to
  <email> every Monday.", "Check your email: tap the link we sent to start
  it. No email? Look in spam. Unsubscribed from Sona's emails? Reply to one
  to get them back." until the address says yes (Settings asks the server
  again as it opens or comes back, past the phone's daily and monthly waits,
  `reportSync(true, true)`), or "This email unsubscribed …", and Turn off
  ("Turned off on this phone.": each phone keeps its own switch). After Turn on the
  line says what the server answered: a link only while it waits for one
  ("Turned on." for a phone already confirmed). A phone with every game open
  says `premium: true` on that lead, so the series stops for a family whose
  purchase the server never heard of (an address given after it), with no
  plan word claimed. Off clears `weeklyReport` on every profile and tells the
  server `off` (lib/report.ts store): the phone is marked off for the address
  (`report:offdev:<hash>`, device ids, 400 days and kept fresh with the
  confirmation, `OFF_KEEP_SEC`; the confirmation stays, so an unsubscribed
  address still hears "off"), its numbers under any spelling of the inbox in
  every week the server could hold are deleted (its weeks are a hint: a Turn
  off from a phone with a wrong clock is still heard), Monday's report skips
  an off phone, the Monday email sees a household without the report, and a
  confirm link tapped later changes nothing ("The report is off on that
  phone"). **Only a post saying `on` lifts the mark:** the phone says `on`
  on every post until the server has answered one for that address
  (`onFor` in sona.report.v1: setup, Settings, or again after a Turn off),
  so a post that left before a Turn off and lands after it keeps nothing.
  Each Turn off is owed until the server says so (`offs` in sona.report.v1,
  one entry an address and phone, five at most: sent from Settings as it
  opens or comes back, and from the next practice page, every five minutes
  at most: "Turned off. Sona will finish this the next time it's online.");
  Turn on drops one owed for the very same address, never another spelling
  (its numbers must go: once it is taken, the phone's next post says `on`
  again); a Turn off waits for a post on its way, and Turn on for a Turn off
  on its way; Settings, as it opens or comes back, sends owed Turn offs, then
  a Turn on the server has not heard. Removing the child whose profile holds
  the address owes the same. Known and left: a post from another tab, sent
  in the instant after Turn on and landing after a later Turn off, could
  still lift it. Another phone of the household keeps its own switch. Taps wait 600 ms
  after the card changes shape. Not for a clinician's own setup.
- **Known limits, said in the run's answer:** the audience is `everyone()`,
  whose leads ledger is capped at 10,000 rows (`full: true`: the oldest
  parents are off the list), and three runs of 250 send about 750 a week
  (`stopped: "cap"` on a Wednesday). Past either, it needs Resend's batch send
  and its own list of parents.
- **For Travis:** the consent line beside every email box (but setup's
  family email step since 4 Nov 2026) says "occasional
  tips from Rachel", and the list now hears from Sona weekly: his words to
  change if they should say so. Every parent who gave an email since 24 Sep
  2026 is on it, the waiting list's included (once Kit's leavers are in).
  **For Rachel:** every word of the example, and its made-up numbers.
`weeklytest` plays the run, the email and the switch.

**SESSION RECORDING (REPLAY1, 15 Oct 2026)** (Travis, of PostHog's replay
page: "how do i start recording", then yes to recording only the grown-up
screens with names and typing blanked out). PostHog session replay runs on
four screens of **speaksona.com itself** (a preview build or a test server
never records): the home page and /try (in a browser; in the app they
redirect home), **parent setup** up to the hand-off (never a clinician's own
setup, `?slp=`), and **the plan screen's offer when a grown-up opened it**
(`?setup=1`, `?first=1`; never a child's tap on a locked game `?from=`,
never Home's own offer, never Settings › Your plan). It needs "Record user
sessions" on in PostHog too.
- **Off unless switched on.** `analytics.js` inits with
  `disable_session_recording: true` everywhere; only
  `SonaAnalytics.replay(true)` on one of those pages turns it on. Setup's
  `replayAt(key, painted)` turns it off BEFORE the therapy question, the
  ready screen (`NO_REPLAY`) or the hand-off is painted and on again only
  once a screen without them is up, so a tap on Yes / Not right now is never
  recorded (the ready card's size alone would tell the answer). The plan
  moment's build beat before the ready screen (31 Oct 2026) starts only
  after it is off, and is `ph-no-capture` too. **The
  screen a therapy answer lands on is not recorded either** (`replayHold`;
  since 22 Oct 2026 that is the sounds): a double tap's second tap, or a
  mouse moving on, would be recorded at the answer's place; recording comes
  back one screen later ("How long each day?"), reached by the fixed
  footer. **A child already set up walking setup again** (`REWALK`:
  Back from the first game, a second visit) is never recorded, and **the
  hand-off ends recording for the whole tab** (`sona.replayoff.v1` in
  sessionStorage, which `SonaAnalytics.replay` reads). The plan screen
  calls `replay(true)` once the offer is painted.
- **The name: masked where it is shown, and a backstop that drops.** Every
  spot a recorded page shows the child's name is an element of class
  `ph-name` (`#micName`, `#achName`, `#intName`, `#emName`, `#gamesName`,
  the plan screen's headline span), recorded as "[child]" whatever it holds
  (`maskTextSelector: ".ph-name"`). Before a piece of recording is sent,
  `before_send` checks the words a person reads in it (text, and the
  attributes in `READ_ATTR`; never tag names, classes, styles or
  stylesheets) for every child's name (as a whole word) and grown-up email
  this phone knows (profiles, the kids list, setup's draft), and a piece
  that holds one is **not sent at all**. Never word swapping: taking "Will"
  out of "Echo will listen", or "max" out of "max-width", reads the name
  straight back (the review of 15 Oct 2026 caught exactly that). Only
  `$snapshot` is checked: ordinary events go out exactly as PostHog wrote
  them. A name that is also a word on the page ("Echo", "Rachel", "Will")
  costs that family its recordings, never its privacy.
- **Blocked whole (`ph-no-capture`):** setup's therapy, ready, clinician and
  clinician-email steps and its build overlay; the plan screen's practice
  line (`#offerPill`) and recap card. Every box (`input, textarea, select,
  [contenteditable]`) is blocked: an empty shape, no value, no keystrokes.
- **The recorder is ours, pinned.** On speaksona.com, `analytics.js` loads
  posthog-js from `public/vendor/posthog/static/<PH_VERSION>/` (array.js and
  lazy-recorder.js, 1.438.12) with `asset_host` pointing there, so what
  records a family is exactly the build `replaytest` plays, and no other
  PostHog extension (surveys, toolbar, logs) can load. Upgrading PostHog is
  a reviewed change: replace both files, bump `PH_VERSION`, run `replaytest`.
  Off speaksona.com it is PostHog's own latest copy, and nothing records.
- **Nothing else rides along:** no console, network, canvas, heatmaps, dead
  clicks, exceptions, surveys or web vitals (forced off in the client
  config, which PostHog's project settings cannot loosen); the page address
  keeps only `setup`/`first`/`from`.
- **The hard rule still holds:** a child's name never reaches PostHog.
  `replaytest` plays the real recorder against a fake PostHog whose project
  settings are as loose as they go, and fails on a name (also one that is a
  word on the page, or inside one), an address, anything typed, a pointer on
  the therapy, ready or hand-off screens or a double-tapped answer, a
  recording after the hand-off or anywhere else, or a touched ordinary
  event. **For Travis:** the privacy page and the parents'
  "What's stored" answer say so; App Store Connect's App Privacy answers owe
  a line (NATIVE.md). What a recording may show of a child (the age group,
  what they love, the sounds and the minutes a day picked in setup) is
  Rachel's to know.

**The welcome series is three emails: day 0, day 1 and day 2** (Travis, 23
Oct 2026: "we send them one an email immediately, the next day, and then one
more day ... I want to send less emails in the sequence. So just 3"; it was
two on day 0, then days 1, 3 and 5). From the website: "Here's Sona" (the App
Store link), the recast tip ("Try this the next time they say “wabbit”"),
then "Quick answers before you decide". It is the parents' alone: a speech
therapist's lead (`role: "slp"`) is never enrolled (13 Nov 2026; those
already queued may still get the rest). Leads from inside the app
(`app-setup`, `app-settings`, `app-trial`, `app-paid`: `IN_APP_SOURCES` in
`lib/nurture.ts`) get "The 5-minute trick" in place of the first (`nurturetest`).
"The balloon problem" is gone; its "Already started? You can ignore the
button." moved to the last email. Each email has a name (`hello`, `trick`,
`recast`, `answers`) and a `next`; an address part-way through the old five
on 23 Oct 2026 kept a number, which `LEGACY` reads (the balloon or the old
day-5 answers: the answers on that day, then nothing), so nobody gets one
twice. **Then, once a week, the Monday email** (WEEKLY1, below). **A parent whose phone reports a
purchase leaves the series** (`stopSeries`, 16 Oct 2026): the plan post takes
the rest off the schedule, so the last email no longer sells free days they
started; a purchase the phone never reports (no email on it) still gets it.
A known gap, for Travis: `parents.html` uses an ad's `utm_source` as the
source, so an ad tagged `utm_source=app-setup` would skip the download email
too.

**The plan** (Travis, 5 Oct 2026: "yeah build it", to "when a family with
an email starts their free days, the app tells our server, and the server tags
them"; in Kit until 16 Oct 2026, in Resend since). Apple never tells Sona who bought, so the phone says it: once
`Sona.buyPlan()` has gone through (never a restore, a cancel or a failure), it
posts the household's parent email (`parentEmail()`: setup's optional email
step, which since 13 Oct 2026 comes before the price, so a new family's
address is on the phone before they buy; on any child's profile) to
`/api/lead` with `plan: "trial"`
(Apple's entitlement says TRIAL, or, when Apple's answer says nothing, the card
sold free days) or `"paid"`. The route keeps those two words, and only those
(`planWord` in `lib/contacts.ts`): the contact's `plan` property (trial or
paid — not a segment), and the welcome series stops; the ledger keeps the
plan too. Once per kind and address on that phone (`sona.plantold.v1`); no
email, nothing sent; nobody is asked for one at that moment. The privacy page
says the email list holds this. The note before the free days end
is RevenueCat's (RCHOOK1, below), not a broadcast; the app's
own words promise only the phone's own reminder, in one line and only where
it is set (NOTIFY1; see "TRIAL FIRST"). Not built: App Store Connect's App Privacy answers, which should now list purchases
linked to the parent's email (Travis's task, no review). `planwordstest` plays
the phone side ("the list hears"), `slpapi` the route and `contactstest` the
list. Wherever an email joins the list, the page says
so first, in Travis's words: "We'll also send occasional tips from Rachel.
Unsubscribe anytime." **Except setup's family email step** (4 Nov 2026,
Travis: "just say something like ... track weekly progress": it says "Track
your child's progress every week. Unsubscribe anytime.") **and the landing pages**, where Travis took the line
out (25 Sep 2026: "get rid of this text"); their "What's stored" answers
still say the email is on the list at Resend. **The packet opt-in at `/`
carries the line** (17 Nov 2026): that page exists to build the list; one
line in `packet.html` and its pins if Travis says no. Meta's `Lead` fires only when an email was given.

**REVENUECAT TELLS SONA (RCHOOK1, 16 Oct 2026)** (Travis: "build the revcat
webhook"; then, asked: show the parent's email in RevenueCat, stop the sales
emails for buyers, a note before the free days end, and "we miss you too"). Apple never tells an app who bought; RevenueCat does know when
a purchase starts, renews, is cancelled or ends.
- **The phone hands RevenueCat the parent's email** (`_rcEmail` / `_rcPrepare`
  in sona.js: `setEmail` with `parentEmail()`). It runs when the store is set
  up, when an email is saved (setup, Settings' report switch, the plan
  screen), before a purchase, and on Restore.   If a parent taps buy and no
  email is known, the plan screen asks "What email should we use for your
  purchase?" first (the tips line is on that step), then continues. It does
  not promise a login or a receipt email: Apple sends the receipt.
  RevenueCat's dashboard then shows the parent instead of ANONYMOUS, and
  every message it sends carries the email (`subscriber_attributes.$email`).
  That address only, never a child's name. While the customer is still
  anonymous, `logIn` aliases them onto `sona:` + a hash of the first email
  only when that id is new (RevenueCat merges this phone's anonymous
  customer). If the id already exists, the phone logs back out and does not
  unlock from it. An already identified customer is not switched. The purchase waits
  up to 2.5s for the hand-off; a missing or refusing native call still buys.
  A purchase from before any email was saved stays anonymous unless that
  phone opens Sona again with an email on it (`planwordstest` "RevenueCat hears the email").
- **The webhook** (`/api/revenuecat`, `lib/revenuecat.ts`): RevenueCat's own
  `Authorization` header (`REVENUECAT_WEBHOOK_AUTH`, 16+ characters, `_PREV`
  for a change; constant-time), 64 KB, JSON. A TEST, a type Sona has no use
  for, Apple's sandbox (unless `REVENUECAT_SANDBOX=1`) and a message with no
  email: 200, nothing kept. Otherwise once per message id (`rc:evt:<id>`, 14
  days, written LAST: every write before it is safe to repeat, so a
  delivery cut off part-way leaves no mark and RevenueCat's retry redoes
  it): the state in `rc:plans` (email to {s, exp, ts, at}: trial, paid,
  cancelled, billing, ended, moved; an older message never overwrites a
  newer one, one Lua step), `stopSeries` (the welcome series stops, as the
  phone's plan post already does; its mark now has no time limit, and
  `enroll` reads it, so a family who gives their email again years later
  gets day 0's tip alone, never "Here's Sona" selling free days Apple will
  not give twice), a new year for `nurture:0:<email>` (EXPIRE, which never creates it), the
  RevenueCat customer each address came with (`rc:uid:<id>`, 400 days), and
  the two queues. Never the price, the country or a transaction id.
  **TRANSFER** (the subscription moved to another device's customer, which
  may have no email) carries no email: the customers it left are looked up
  in `rc:uid:`, each address found is marked "moved" and loses its queued
  reminder, so a parent who then cancels on the iPad is never told "your
  plan carries on". Its time is also kept against the customers it left
  (`rc:moved:<id>`, 400 days, the latest only): a purchase message from
  before the move that arrives after it (a retry) records the address as
  "moved", never on its free days. Set-up steps for Travis: NATIVE.md
  (the webhook URL is `https://www.speaksona.com/api/revenuecat`: the bare
  domain answers a 308 that RevenueCat does not follow).
- **What it sends** (Resend, from Rachel; her words to change, `MAILS`):
  "Your free days end soon" (`rc:remind`, 50 hours before the free days end;
  the daily run at 16:00 UTC, which Vercel may start up to an hour late,
  sends it only while the plan is still on its free days and more than 24
  hours remain, Apple's line for a cancel to count, so 24 to 50 hours
  ahead, once per end; that 26-hour window always holds one run, which sends
  these notes right after the unsubscribe check and before the welcome
  emails, with its start time as "now", and a send Resend
  turns away for a moment is tried twice more in it; a note leaves its queue
  only once it is settled, and only if nobody queued it again meanwhile, so a
  store that stops answering part-way never loses one), and "We miss you at Sona"
  (`rc:miss`, a day after a plan ends, only if still ended, once a year an
  address). Only to an address that joined Sona's list (`nurture:0:<email>`)
  and is not in `email:unsub` (exact or plain mailbox): RevenueCat's
  attributes can be set by anyone holding the app's public key, so an email
  there proves nothing. No price, no number of free days (both the App
  Store's), no child. The price screen never promises this email; its one
  reminder line is the phone's own notification (NOTIFY1), shown only where
  that is set.
- **/leads.html** shows a Premium column and counts (free days, paying,
  cancelled, payment problem, ended, moved to another device), from
  `rc:plans`.
- **Not done here:** RevenueCat's word does not set the contact's `plan`
  property (the phone's plan post still does that). There is no Started
  Premium segment to broadcast to.
- **Defaults Travis did not pick:** a cancelled-then-ended trial also gets
  "We miss you"; no email for a payment problem (he did not pick it); the
  welcome series stops for good once a family started Premium, even after
  it ends. **For Rachel:** both emails' words. **For Travis:** NATIVE.md's three
  set-up steps, and the App Privacy line (the email now also goes to
  RevenueCat).
`rcwebhooktest` plays the route, the store, both emails and the words.

**THE TRIAL REMINDER (NOTIFY1, 22 Oct 2026, iOS 1.0.9)** (Travis: "can we
add push notifications and have that be a step in the onboarding where we
ask them to turn it on to notify them a day before their trial ends"). One
notification on the parent's phone the day before the free trial ends
(about 30 hours before, so cancelling then still counts: Apple's line is 24
hours): "Sona" / "Your free trial ends tomorrow." It is LOCAL, not a push: the phone
sets it and shows it, so it reaches a family who gave no email too, and
nothing leaves the phone for it. (The price screen's one line about it is in
the pricing section: "THE TRIAL REMINDER ON THE PRICE SCREEN".)
- **Native:** Sona's own plugin (SonaSpeech) gained `notifyStatus`,
  `notifyAsk` (iOS's own Allow box: alerts and a sound, no badge),
  `notifySchedule({ id, at, title, body })` (one calendar trigger that never
  repeats; the same id replaces the one waiting; past or 400+ days away
  refused) and `notifyCancel({ id })`, with UNUserNotificationCenter. No
  device token, no APNs, no Push capability, no Info.plist text:
  `scripts/install-ios-speech.py` carries it like the mic. It answers
  Capacitor's `localNotificationHandler` so a "sona-" notification also shows
  while Sona is open (it comes 30 hours before the trial ends, six hours
  before the time of day it started, often when the family plays), **as a banner and in the list, WITHOUT its sound**
  (review, 22 Oct 2026): a game's mic may be open, and iOS's chime through
  the speaker would play into Sona's own mic, against "nothing plays while
  the mic listens". With Sona closed it keeps its sound. Optional: a build
  without the four methods (1.0.8 and before) offers no reminder anywhere.
  `heartest` pins the Swift.
- **sona.js, block NOTIFY1:** `Sona.notifyAvailable()` (all four methods
  there, and none of them answered "not implemented" on this page: a
  Capacitor proxy in front of an older build answers every name, so that
  answer marks the plugin broken for the page, as the mic's `_nm.broken`
  does), `notifyState()` ("granted" / "denied" / "prompt" / "unavailable",
  iOS's last answer, read again as each app page opens; "provisional" reads
  "prompt"; on a page iOS has not answered yet it is a guess, "prompt"),
  **`notifyRefresh()`** (a Promise of the state once iOS has really
  answered, 3 s at most: setup waits on it before it decides whether to show
  its reminder screen, so a phone iOS already asked never sees it),
  `notifyAsk()` (never rejects; a bridge that never answers lets the screen
  go on after a minute, its late answer still kept), `trialReminderOn(plan?)`
  (allowed on a build that can; with a price row, also a free trial the
  store is sure of, `plan.sure === true`, whose reminder moment is more than
  an hour away), `trialReminderArm(endMs)` (id `sona-trial-end` at end −
  30 h, `TRIAL_REMIND_LEAD_MS`, only when that is more than an hour away:
  Apple's cancel line is end − 24 h, so the reminder leaves six hours to act),
  `trialReminderSync(force)` and **`trialReminderSold(plan)`** (the
  purchase step for a sale `buyPlan`'s answer did not carry: an Ask to Buy
  approved later, or Restore after "not-entitled". `subscribe.html` calls it,
  feature-checked, before it leaves: counted, the day's mark cleared, armed
  from the plan only for a sure free row, else RevenueCat asked).
- **When it is set: at once, from the purchase** (one hook on `buyPlan`'s
  success path, after `_tellPlan`): the price page leaves 1.2 s after a
  sale, and RevenueCat's record can take 8 s, so a reminder that waited for
  it could be lost with the page. A purchase that started a free trial
  (Apple's period TRIAL, or, when Apple's answer names no period, a card SURE
  it sold free days: the list's plan post decides "trial" on the card alone,
  but this states it as fact) is set for the end in the purchase's own
  record (`iapPurchase` returns it, `end`), else the store's own free time
  from now; only when the purchase named no end is RevenueCat asked, once,
  to correct it. Never waited on. **Every purchase also clears the day's
  check mark and counts one**, so the next page asks the store again and no
  check still waiting from before the sale (the price page's own, which
  heard "no Premium") can take the new reminder back ("stale").
- **And checked once a day** on an app page (and when the app comes back to
  the front), **never on Home** (Home only reads: it neither asks iOS nor
  the store for this, and writes nothing of it): RevenueCat's `full`
  entitlement on TRIAL with an end sets it afresh; a paid period, no
  Premium, or a trial the parent already cancelled (`willRenew` false) takes
  it back; a store that does not answer changes nothing and is asked again
  an hour later at the soonest, not on every page; a family who did not
  allow notifications is not looked up at all. A reminder already set for
  (within an hour of) the end stays to be shown in its last day; one set for
  an end that moved goes.
- **Never a child's name, never a price, never an event or a request:** the
  words are one fixed pair, and `notifytest` holds the block to no fetch, no
  track, no profile. `sona.notify.v1` (`state`, `asked`, `arm`, `end`,
  `sync`, `tried`) is this phone's, on `NO_EXPORT` and `NO_IMPORT`.
- **Setup's reminder screen and the price screen's one line** ("We'll remind
  you the day before it ends.") read this block: the screen shows only when
  `notifyAvailable()`, `notifyState() === "prompt"` (after
  `notifyRefresh()`) and the price follows; the line only when
  `trialReminderOn(picked row)`.
- **Defaults Travis did not pick:** the words; the time of day (30 hours
  before the end, six hours before the trial's own time of day, so a cancel
  then still counts; the line and the notification still say "the day
  before" and "tomorrow"); shown over the app when it is open (silently), where a
  child mid-game may see it; taken back when the parent cancelled the trial
  (as RCHOOK1's "Your free days end soon" email is not sent then); the
  minute setup waits on an Allow box that never answers; a store that does
  not answer asked again after an hour. **Travis's to know:** a parent with
  an email may now hear twice before the free days end (this, and RCHOOK1's
  email). Nothing here is Rachel's: the reminder says nothing about a child
  or practice. `notifytest` plays it on a fake phone; NATIVE.md and
  SPEECH_PLUGIN.md hold the Mac steps and the phone checklist for 1.0.9.

**THE DAILY PRACTICE REMINDER (NUDGE1, 30 Oct 2026)** (Travis, after "most
of them cancel", yes to "one short daily nudge during the free week"). One
local notification a day while a free trial is on: "Sona" / "Ready for 5
minutes of practice? Echo is waiting to play." (fixed words, never a name;
Travis's and Rachel's to change). Block NUDGE1 inside NOTIFY1 in sona.js,
on the same four native methods (1.0.9 and later), so it needs no new App
Store build.
- **Only with a yes under words that say so:** setup's reminder screen now
  says "A practice reminder each day, and one the day before it ends.", and
  its "Turn on reminders" calls `Sona.nudgeConsent()` (`nudge: 1` in
  sona.notify.v1) before iOS's box. A parent who allowed notifications under
  the old words ("One notification, the day before.") was promised one and
  gets no daily one; nor does a phone whose notifications are off.
- **When:** set when a free trial starts (`buyPlan`'s purchase hook, beside
  the trial reminder), one for each day after the start up to the day
  before the trial's last day, never on the day the trial reminder shows
  (two in a day is too many), at the clock time the trial began kept
  between 3:30 and 7:30 pm. A 3-day trial gets one, a 7-day trial about
  four. Ids `sona-nudge-<yyyymmdd>`; what iOS holds is kept as `nudges`.
- **Taken back:** a day's, by that day's first counted rep (`_playedToday`,
  from `_goalCheck`, on a practice or game page: the child already played);
  all of them, by a purchase charged today or the daily check finding the
  trial paid, cancelled or ended. A trial whose end moved more than an hour
  gets them again. Home still writes nothing of it.
- Tapping it opens Sona (Home, today's story); it carries nothing.
  **Travis's and Rachel's:** the words, the hour window, one a day, and
  skipping the reminder's day. `notifytest` (4e) plays it on the fake phone.

**THE FREE-WEEK REPORT (TRIAL1, 30 Oct 2026)** (Travis, of "most of them
cancel": "a report showing which trial families play each day and who
pays"). /leads.html's "Free trials" section (`/api/founders/trials`,
`lib/trials.ts`): of the trials started in the last 90 days, how many
played on day 1, day 2, … (each day over only the trials that reached it),
how each ended (paid, cancelled, ended, still on free days), and, for the
finished ones, how many paid by how many days they played.
- **Kept per trial, under the anonymous family id only** (`fid()`, random,
  the id every usage beacon already carries; never a name, email, sound or
  count): `trial:<fid>` (start, length in days, one mark per day with play,
  outcome and its time), `trials:idx`, 120 days.
- **Fed by:** RevenueCat's webhook, which **alone starts a trial's row**
  (since 14 Nov 2026, Travis: "only RevenueCat"; server.md B6): it reads the
  `sona_fid` attribute the phone sets (`_rcEmail`, `setAttributes`,
  feature-checked) and records the start and how the trial went whether or
  not the family gave an email (a family who never opens Sona again is still
  counted). Paid stays paid; an end after a cancellation stays a
  cancellation; an older RevenueCat message never overrides a newer one.
  Then the phone, through `/api/track`'s allow-list (which also relays to
  PostHog): "played today" (once a local day, the first counted rep;
  `sona.played.v1` is this phone's, NO_EXPORT and NO_IMPORT) marks a day of
  a row RevenueCat started, and "free trial started" ({ days }, from
  `buyPlan`'s success, only for free days) only fills in the length of such
  a row (`trialDays`), never a new one. So a forged beacon cannot add a row,
  and a TestFlight or sandbox trial (which RevenueCat ignores) is not
  counted; a family whose RevenueCat record lacks `sona_fid` (a build whose
  plugin has no `setAttributes`) is not in the report, and a first-day play
  heard before RevenueCat's message (usually seconds) is missed.
  `/api/track` also drops, silently and still answering ok, a post from
  another site or with no Origin and any past 120 a minute from one address
  (an IPv6 /64 as one), and waits on PostHog 1.5 s at most.
- Day 1 is the first 24 hours from the start (no time zone is kept).
- **For Travis:** the privacy page says it; App Store Connect's App Privacy
  answers should list the device identifier as linked to purchases (it now
  goes to RevenueCat). Trials started before this build are not in it.
`trialstest` plays the store, the routes and the page.

`/leads.html` (private, behind `FOUNDER_KEY`) lists every captured email and
every clinician account, counts everyone since the "I'm a…" landing page
(25 Sep 2026) by what they chose, and says what the list answered for each
(a lead saved before 16 Oct 2026 shows Kit's answer), and each parent's
Premium in the app as RevenueCat last told it (RCHOOK1). It has no button: the
list fills itself, and the old "Send everyone to Kit" catch-up
(`/api/founders/kit-sync`) is gone with Kit.

## Daily story (STORY1): Home's big card
**Home leads with today's story** (22 Oct 2026; Travis chose both age
groups, today's painted clay look, and that the story is Premium). A story
day is one to two minutes of painted pictures Echo reads aloud, a new game
that fixes the story's problem, then a short happy ending and a sticker:
Pelly's letter (Pelly the pelican always pulls the wrong thing out of her
beak pouch first: a fish, a rubber duck, a banana; never "Penny", who is
the penguin of *Penny's Pebble Party*) → the problem → "Let's
go!" → the game → "See what happens!" → the ending → the sticker → a gold
star on Echo's helper map. Fourteen days are built, one a calendar day, in
order (a skipped one comes back after the others: CAL1, below):
- **Day 1, "The Lighthouse Sneeze":** Captain Wally the walrus sneezes the
  lamp out; the child is the light and finds seven lost boats in the fog
  (**Light the Way**, key `lighthouse`).
- **Day 2, "Grandpa Bear's Sleepy Toys":** the toys partied all night and ran
  out of wind; the child winds each one just right for the Toy Parade
  (**Wind-Up Toys**, key `windup`).
- **Day 3, "The Puzzle Bridge":** the storm broke the bridge to Blossom
  Island; the child fits the stones back for Grandma Tortoise's 100th
  birthday (**Puzzle Bridge**, key `bridge`).
- **Days 4-14 (22 Oct 2026), each around one of Codex's physical games**
  (Travis: "connect these adventures to the shared daily player and Days
  1-3"; then, of Codex's painted art, "this is way too ai", and he chose
  new story pictures in this clay look, with Echo, the games' own pictures
  kept): Day 4 "The Thirsty Waterwheel Garden" (`waterwheel`), 5 "The Little
  Island Postboat" (`postboat`), 6 "Breakfast at the Moonberry Bakery"
  (`bakery`), 7 "Tortoise's New Front Door" (`frontdoor`), 8 "The Glowworm
  Lantern Walk" (`lantern`), 9 "All Aboard for Snowdrop Valley"
  (`trainline`), 10 "The Hilltop Patchwork Kite" (`kite`), 11 "The Sandstone
  Nest Lift" (`nestlift`), 12 "The Lily-Pad Concert" (`concert`), 13 "Seeds
  Across the Rooftops" (`rooftops`), 14 "The Moving-Star Observatory"
  (`observatory`). See "Days 4-14: Codex's games in the story" below.

Each has a version for ages 3-4 (`Sona.playStyle() === "simple"`: the scenes
marked for both ages, the short lines, a six-word game on Days 1-3, five words
on Days 4-14) and one for 5-8 (eight scenes, four ending scenes, an eight-word
game; Days 1-3's has a twist at word 5, Days 4-14's no fixed one). The buddy a
child picked is in Days 1-3's games (Codex's eleven place none) and in 121 of
the 168 pictures (the others, a view out of a window, a letter, a chart, a
crowd's back, have no spot for it), laid over the painting in a pose that
already exists, never painted in and never under a finger.
- **Files.** (Days 4-14's own are under "Days 4-14: Codex's games in the
  story" below.) The day list is ONE copy in `sona.js`, `STORY_DAYS` (inside the
  QUEST1 block): id, game, page, hero, Home's title and line. (The same tag,
  STORY1, also marks the older episode engine: `sona.js`'s "the daily run is
  an EPISODE" block, `storytest` and the parked `story.html`; they are not
  this.) The scenes are
  `public/adventures.js` (`window.SonaAdventures`, loaded by the player
  alone). The player is `public/adventure.html` with
  `public/crafted-adventure.css`. Each game is a Say & Play game on the play
  hook: `public/<key>.js`, `public/<key>.css`, a hand-written
  `public/arcade-<key>.html`. Pictures: `public/assets/adventure/<id>/
  s01-s08.webp, e01-e04.webp` (800×1200), `public/assets/crafted/game/
  <key>-*.webp`, Home's `home-<hero>.webp` and the Arcade door's
  `home-arcade.webp`; made by `tools/art/gen-adventure.mjs` and
  `cut-adventure.py` from `adventure-prompts.json`. Every number a game or
  the player reads off a picture is in `design/adventure/art-notes.md`, and
  `design/adventure/review.html` shows every page with its line for Travis
  and Rachel. **Adding a story:** its line in `STORY_DAYS`, its scenes in
  `adventures.js` with the same buddy boxes in art-notes section 2
  (`adventuretest` holds them equal), its card colour in `crafted-home.css`
  (`homestorytest`), its game and pictures, and for a game on
  `story-game.html` its words in `daily-adventures/pages.js`; every child
  who finished the others meets it the next day.
- **THE STORY IS PREMIUM, BY THE BOOKS' RULE** (`Sona.storyOpen()`: Sona
  free, Premium from any source, or a trial; never the three-day
  demonstration window `gated()` honours; in the founders' preview, its
  "trial" plan). Where Sona can sell (`offerOnLock()`), a family without it
  still SEES the story (`storyShown()`) with a small "Premium" tag, and a tap
  opens the price at once, as a grey game's does: `/subscribe.html?from=
  adventure` ("Unlock today's story, and every game", today's story picture
  with Echo, no grown-ups check, never recorded, the X back Home; with every
  story finished, the plain offer). That includes a family who keeps the free
  version on a phone that can buy. **A phone that cannot buy, without
  Premium, never sees a locked story:** its card is the old game of the day
  (QUEST1), which borrows a game it can open. A wall nobody can pass is a
  broken app. Entitlement is read again on every page, never from an
  address: `gameAccess("adventure")` and `gameAccess` of any
  `STORY_DAYS` game (`lighthouse`, `windup`, `bridge`, `waterwheel`…) answer
  `storyOpen()` (tier `premium`), the engine's own check sends a
  locked story game to `/today.html` (`gameBounce`) before any mic or sound,
  and the player checks before any picture, sound or fetch.
- **One scheduler, QUEST1's.** `sona.quest.v1` (per child, in backups) keeps
  `i`, `last` and `done` and gains `f` (the stories finished, in the order
  they were finished; `s`, their count, is still written), `ls` (the last
  one), `fd` and `gd` (the days the last story and the last game day were
  finished), `a` (the day this child's calendar started, CAL1), `sv` (the
  day the stories first showed for this child, CAL1), `lk`
  ("story" or "game"), `got` (the stickers its finish gave) and `seen`
  ("<date>|<id>": today's intro reached "Let's go!"). A record from before
  `f` finished its `s` stories in order. Every save MERGES (a game day's
  write used to replace the record, and would wipe the stories).
  `questToday()` answers `kind: "story"` while a story is left and
  `storyShown()`, else the game of the day (`kind: "game"`).
- **A new story every day, played or not (CAL1, 28 Oct 2026)** (Travis:
  "every day that I look at my app, day one is still the one appearing as
  the daily adventure. I want it to be different every day. Even if they
  didn't do the daily practice. The day prior."; he chose "the next story,
  and a skipped one comes back"). Until then the card waited on a story
  until it was finished, so a child who never played saw Day 1 for good.
  Now (`_questOn` in sona.js) every child starts at Day 1 on the first day
  of their calendar; the day after a story is finished is the next story
  not finished yet, the day after that the one after, and so on round, so
  a story skipped comes back once the others have had their day (Day 1
  played, Days 2 and 3 skipped, Day 4 played: then Days 5 to 14, then 2,
  then 3). Still one a calendar day: a story finished today stays on the
  card, done, with tomorrow's dark, and a game day finished today keeps the
  story for tomorrow. **Where the calendar starts (`a`) and the stories'
  Day 1 (`sv`):** setup writes both as it sets a child up (`saveProfile`'s
  onboarded save, which the Speech Check and the pilot page make too), so a
  new family's first day is Day 1; for a child who has finished nothing it
  writes them afresh, so a brother or sister added in Settings (whom the
  next page may already have started) begins on the day setup finishes. A
  child set up before this build, or brought in by a backup without them,
  gets them from the first page that loads (`_questAnchors`, beside the
  free-era sweeps): a one-shot write, which may be Home's first load, so
  their first day on this build is their next story in order, never a jump
  over the days before it (a finish from before that day counts from the
  day before it, for the same reason). **The stories' Day 1 waits for a
  story to show:** on a phone that shows none (it cannot buy, and no
  Premium: the card is the game of the day) `sv` is not written, and the
  first page that shows a story writes it, so the first story a child ever
  sees is Day 1 whenever that comes (the review of 28 Oct 2026: counting
  from `a` made it Day 10 for a family whose Premium came nine days late).
  A game day finished holds the story as a story holds the game: the story
  count starts again from it (`gd`), so a game day finished the day the
  stories open keeps Day 1 for tomorrow. A day after today (a phone clock
  that was ahead) never counts, and the next page writes `a` and `sv` again
  as today, so the card never stands still waiting for the calendar. A
  backup that brings a child's profile but no quest record takes the slot's
  old record away (`importData`), so the restored child starts their own
  calendar and never inherits another child's. A child partway through the 14 days
  still meets every story first: a story never moves `i`, and after the
  last story the game of the day comes back on day `i` (the stories hold
  its place), then moves on one a day the same way. **A story round that
  began before midnight and ends after it** still finishes the story that
  was open when it began (`_questYesterday`: yesterday's story, while
  nothing has been finished since and the calendar had started): the card
  then shows that story done, its ending and sticker open, and today's
  story moves to tomorrow. Only a story: a game of the day is played from
  the Arcade too, so a round of it today is today's, never yesterday's.
- **The day is finished when the game's round ends** (the engine's end card,
  `questEnd(<key>)`), so the sticker is given before the ending is watched
  and closing the app in between loses nothing: ONE sticker
  (`awardNextSticker`), no coins, no banner (the ending's sticker card shows
  it, read from `storyEnding(id).got`), the event "adventure day done"
  `{ game }`. `storyEnding(id).ok` opens an ending only once that story is
  finished.
- **The game hands back to the story** (`sayplay.js`, `G.exit` and
  `G.again`): its end card's one teal button is "See what happens!" to
  `/adventure.html?part=end&story=<id>` (only an address of exactly that
  shape is taken), with no Play again. The ✕ during play still goes Home.
- **The player** (`adventure.html`). On the website it opens on a card (the
  story's picture, "Day N", its title, a teal "Tap to start"), because a page
  plays nothing until a tap; in the iPhone app the intro starts at once. Seen
  today: a teal "Keep going" (straight to the game) and a cream "Watch the
  story again". Each scene: the picture whole, a caption card over its foot
  (Echo, the line, a cream "Hear it", a teal Next). Echo starts the line as
  soon as it is ready and waits at most 2.5 s; Next glows when he is done;
  Next or a tap on the picture turns the page; taps wait 600 ms after a
  scene appears, so a double tap never skips one; nothing turns by itself.
  The right-arrow key turns a page too, but never leaves the last intro scene
  (only "Let's go!" does), so it cannot cut Echo off there.
  The last intro scene's big teal "Let's go!" stops the sound, writes
  `storySeen(id)` (the ONE thing the page writes) and opens the game. The
  ending opens on "Tap to see what happens", plays its scenes, then the
  sticker card ("You got 🐚 Shell!", one reward chime, no confetti under
  Reduce Motion) and "Back home". A cream Skip, top right, is for grown-ups
  and not behind the grown-ups check, as the books' is: to "Let's go!" in the
  intro, to the sticker card in the ending. Its events, "adventure opened"
  and "adventure ending watched", carry `{ game }` alone.
- **Echo's voice, one line at a time:** a recorded file when
  `/assets/adventure/voice/manifest.js` lists exactly that line (the file is
  named by FNV-1a of `TTS_CACHE_VERSION + "|" + line`, so a re-worded line has
  no file), else the live voice through the phone's shared cache
  (`SayIt.line`, `arcade-sayit.js`), else the browser's own voice, cut at
  9 s; in the app every one plays as media. **No line is recorded yet** (no
  manifest): every line plays in the live voice. `shiptest` checks a
  manifest when there is one. Sound off (a volume of 0): captions only,
  nothing fetched, Next live at once. Going to the background stops the line;
  coming back plays nothing until a tap.
- **Every story line keeps the rules** (`adventuretest`, and voicedoc's B9
  lists all 260): 120 characters at most, plain punctuation, no child's name,
  no speech sound named, nothing about how to talk (never louder, slowly,
  strong, stretch, "say it"), none of score, points, correct, wrong, miss,
  fail, charge, and the same line on every phone. **No story scene asks the
  child to speak:** that happens only in the game's word turn. "Ah-choo!",
  "Honk-shoo" and "Whoosh!" are story words, never targets.
- **The buddy's spot** on each picture is a box in `adventures.js`, copied
  from `design/adventure/art-notes.md` section 2; `adventuretest` holds the
  two equal, so a redrawn page's new box changes both. The player keeps it
  clear of the caption card, Echo's face and every button, and leaves it out
  where that would lift it more than half its height (on a 320×568 phone,
  Day 3's s04). The fox, every new family's buddy, has a peek drawn for the
  stories' thirteen peek spots (`buddy-fox-peek.webp`); Fruit Slice never asks
  for it, so a fox child's market is unchanged.
- **Three sayings a word in every story game** (Travis, 23 Oct 2026: "when
  a kid practices the daily adventure i want it to ask them to say the sound
  3 times not twice for every daily game"). One number, `STORY_SAY_TIMES`
  (3) in `sona.js`, which Days 1-3's pages and `story-game.html` (and the
  test host) pass to `SayPlay.start` as `sayTimes`: three dots, "Say it 3
  times", "2 more times!" after the first saying, "1 more time!" after the
  second, and only the third earns the move; a help pill asks three more.
  Every story page's words say "three times". A replay asks three too (the
  same page). The other Say & Play games keep two, Bubble Pop one.
- **What a story day earns:** the scenes nothing; the game one game rep for
  each saying Echo hears (24 for ages 5-8, 18 for 3-4 on Days 1-3 and 15 on
  Days 4-14, three more for each help pill), toward the daily goal and trophies like every game, never practice
  data; the day one sticker.
- **Not in the catalog, on purpose.** The story games are not in `GAME_ACTS`
  or `ACTIVITY_KEYS` (`Sona.gameKey("lighthouse") === ""`): on no shelf, in
  no picks row, in no setup grid, in no website game count, with no level
  and no Best. A finished story is not on Home again (its ending still opens
  by address), but **its game is** (FOUND1, below): Home's "Your games" row
  plays it again.
- **Departures from the spec, kept:** the player does not load `saycheck.js`
  (`SayCheck.say` cannot say when a line starts, which the 2.5 s rule needs,
  so the page plays `SayIt.line`'s bytes itself); Day 3's e02 is ages 5-8
  only; Skip lands on the "Let's go!" scene and plays its line; a tap on the
  last intro picture does nothing (only "Let's go!" starts the game); Day 1's
  s01 has the buddy left of Echo; Day 1's e01 is the game's own seven boats
  on an empty harbor, and Day 2's s07 is cut to the chart alone. Six pages
  were touched up after drawing (art-notes lists them): the parade's
  crocodile and jack-in-the-box laid in from their cast drawings, the helper
  map's stars moved onto the places helped, and the bridge painted out behind
  Day 3's first two pages (the storm broke it the night before).

**TALK1: DAY 1 TALKS IN THE CHILD'S OWN SOUND (31 Oct 2026)** (Travis, of
"people keep cancelling": "we just need to wow them in their first sessions
so the daily adventure is prob the one most choose and the day 1 has to be
aseosme. i htink peoploe were all getting the light house and it wqs
average. and i want the books in the daily adventrue to be unique depedning
on the target sound so they are practicing it throughout the story. use the
chatgpt api to make images"; then "go build the r one and the othe rpopular
sounds"). Day 1's slot is a TALKING STORY in the child's sound: no separate
game, every page asks one word in that sound, and the child's voice turns
the page.
- **Five stories** (`public/talk-stories.js`, `window.SonaTalkStories`; the
  day list is `STORY_TALK` in `sona.js`, beside `STORY_DAYS`): R "Robo's
  Rocket" (`robo`), S "Sandy's Sandcastle" (`sandy`), L "Lulu's Lantern
  Party" (`lulu`), Z "Zippy's Zoo Parade" (`zippy`), F "Fizz and the Sleepy
  Fireflies" (`fizz`), the "popular" sounds Travis named on 2 Oct 2026 ("r s
  l z f"). **And five more since 2 Nov 2026 (TALK2**, Travis: yes to
  "talking Day 1 stories for five more sounds: K, G, SH, CH and TH"): K
  "Kiki's Camping Night" (`kiki`, Kiki the kitten's tent blew down), G
  "Gus's Goose Chase" (`gus`, Gus the goat's geese waddled away), SH
  "Shelly's Shell Show" (`shelly`, the waves took Shelly the shark's
  shells), CH "Chip's Cherry Pie" (`chip`, a bird took Chip the chipmunk's
  cherries), TH "Theo's Big Show" (`theo`, Theo the bear's thunder drum is
  lost). Each place is new to the daily stories on purpose (K was first a
  kite and G a garden, too close to Day 10's kite and Day 4's garden). Each is Days 1-3's shape: Pelly's wrong thing first, the letter,
  the problem, the child's words fixing it, an ending, a gold star for the
  helper map; 8 + 4 pages for ages 5-8, 6 + 3 for 3-4.
- **The key words.** Every page has one `key`: a whole word in its line (both
  lines), lower case, starting with the story's sound before a vowel by its
  pronouncing entry (`tests/booklex.json`, the books' key rule; for R no
  second r-coloured sound), never twice in a story. Its sound's letters are
  orange in the line (`Sona.soundMark`), the word in a soft teal highlight.
  Every line keeps adventures.js's rules (120 characters, no name, no sound
  named, nothing about how to talk, no grade word), and none says "say".
- **Which child gets which** (`_talkDay()`): the first of the child's
  practice sounds (`rotSounds()`: homework first, then the family's picks)
  that has a talking story; none, the lighthouse as before (a child on P, B,
  M, N, T, D, V, J or the voiced TH). Setup's plan card names it as Day 1's book, after Fruit Slice, by the
  same rule before the profile is saved (`Sona.day1For(sounds)`, one helper
  `_talkFor` for both: "THE PLAN MOMENT", 31 Oct 2026); since that evening
  a new child plays Fruit Slice first and meets the story on Home. A Day 1 already finished stays what it was: the finish keeps its
  id (`t1` in `sona.quest.v1`), and a lighthouse finished before this build
  (index 0 done, no `t1`) is still the lighthouse. Index 0 of the record is
  still Day 1, so nothing else in the calendar (CAL1) moved. The story's id
  is its own game key (`STORY_KEYS`), opened by the story's rule
  (`storyOpen()`); `Sona.storyDay(id)` finds a story by id for this child.
  **`TALK_ON`** (`sona.js`) is the one off switch: false gives every child
  the lighthouse again (a talking Day 1 already finished stays). The suites
  that play the lighthouse as Day 1 set sessionStorage `sona.talkoff` for
  their tab (adventuretest, storycoretest, homestorytest, and every story
  game suite through `tests/_sayplaydevice.mjs`).
- **The player** (`adventure.html`, with `saycheck.js` and
  `talk-stories.js`): each page reads as before (Echo's line, the caption,
  "Hear it"); when he finishes, Echo asks "Can you say... <word>." (the
  books' word moment, SayCheck: a voice of the story's sound family, never
  "the word was right"), a bubble over the card shows the word and **three
  dots** (`STORY_SAY_TIMES`, the story games' number): the first two sayings
  only paint ("2 more times!", no voice, no chime, the mic opens again), the
  third cheers (the chime and confetti once the mic is closed, the word pops,
  the picture bumps) and the page turns. Each saying heard is one play rep
  (`gameRep`): 36 on a 5-8 Day 1 (it fills the default goal of 30 and opens
  the chest, which the lighthouse day's 24 did not), 27 on a 3-4 one. Never
  practice data. Silence never turns a page and is never a try (12 quiet
  seconds close the mic; a tap listens again); three tries of the other
  family turn the page kindly ("Great trying. Let's turn the page."); a
  grown-up's yes to the mic comes first, inside the story, with the books'
  words, and "Not now" or a refused mic reads the rest of the visit with
  Next; the grown-ups' Skip turns one page with no word said; a hidden page
  closes the mic, and coming back needs a tap. Nothing plays while the mic
  listens (Echo's line holds it shut, `SayCheck.hold`). A tap on the picture
  never turns a talking page.
- **It remembers its page** (audit 13 Nov 2026): each intro page shown
  writes today's place (`Sona.storyPlace(id, page)`, the quest record's
  `tp`, "<day>|<id>|<page>"), so a child who leaves at page 7 comes back the
  same day to "Keep going" (that page) with a cream "Start from the
  beginning". It only remembers a place: nothing is counted, and another day
  reads as page 1. The non-talking stories still write only `seen`.
- **The day:** the intro's last page, heard (or turned by Skip, or by Next
  with the mic off), finishes the day (`questEnd(<id>)`: one sticker) and
  the ending plays straight on, no game and no "Tap to see what happens";
  its last word opens the sticker card ("On Home to read again: <name>!").
  Home's "Your games" row then holds the story itself: its replay
  (`/adventure.html?again=1&story=<id>`, only once finished and open) tells
  the whole story again, every page asking, and finishes nothing.
- **Pictures:** `tools/art/adventure-prompts.json` has each story's prompts
  (`talk: true`, its own lineup, no buddy spot); `gen-adventure.mjs --only
  <id>` draws them and `cut-adventure.py <id>` cuts them, as Days 4-14's.
  **Drawn the same day** (31 Oct 2026, once Travis renewed the key): every
  page and each story's Home picture (`home-<id>.webp`), checked page by
  page against its line and key word. Fizz's s04 and s05 were drawn again
  so the fireflies sleep before the feather (the model still paints the
  paper lanterns softly lit before s06 says they twinkle on: left, as a
  nit). A picture that fails to load still shows its story's wash. No buddy
  is laid over these pictures. Home's card plays a 3-second clip of each
  since 4 Nov 2026 (TALKCLIP, under HOMEREEL1 below); the story's painted
  Home picture is what it falls back to.
- **For Rachel** (built on defaults until she answers; the PR lists every
  word): every key word and line; three sayings a page; a child is asked
  their sound's words whatever their age (the story games' rule, not the
  books' `soundNorm` rule: a 4-year-old on R is asked R words; setup no
  longer ticks R for anyone, since 13 Nov 2026: the sound picker starts
  empty and Continue waits for a tap); "xylophone"
  (Z, spelled with an x); "fireworks" for F; S's "seashell" left out on
  purpose (S then SH); a child the phone can't hear can finish Day 1 by a
  grown-up's Skip or "Not now" (the lighthouse day could not be finished
  without being heard).
- **For Travis:** the ten stories and their titles; that the talking story
  replaces the lighthouse for a child on R, S, L, Z, F, K, G, SH, CH or TH
  (the lighthouse stays for the rest); the next sounds (J, V, the voiced
  TH...); a Home clip for each.
- **For Rachel, TALK2's too:** every key word of the five new stories (the
  PR lists them), among them "color" (K before a vowel, with an R-coloured
  end), "cocoa", "gopher" and "theater"; that a 3-4 year old on K or G now
  meets a talking story where the lighthouse asked no K or G word on its
  pages; and that the voiced TH ("this", "that") still has no story.
`talkstorytest` plays it all.

**TALKMORE1: A TALKING STORY EVERY DAY AFTER THE FOURTEEN (25 Nov 2026)**
(Travis: "how would you improve the kids app though? i got lots of tokens
i need to start building", yes to "a new talking story every day, in the
child's own sound"). A child who finished the 14 daily stories got the game
of the day for good, though a child on a therapist's caseload uses Sona for
months. Now, after the 14, a child whose sound has later talking stories
meets one a day: Day 15, 16 and on, Day 1's player and rules (a word in
their sound on every page, three sayings).
- **The list is `STORY_TALK_MORE` in `sona.js`** (beside `STORY_TALK`), the
  pages in `talk-stories.js` after Day 1's. Twelve written: R "Rosie's
  Raft", "Ruby's Nest", "Rex's Radio Show", "Remi's Red Sleigh", "Rina's
  Rainbow Reef", "Ravi's Rain Cloud"; S "Sami's Soccer Game", "Cecil's
  Circus Socks", "Suki's Super Soup", "Sadie's Sailboat", "Sasha's
  Sunflowers", "Simon's Seesaw". **And one each for the other eight Day 1
  sounds (25 Nov 2026, the same night)**: L "Lola's Lemonade Stand", Z
  "Zola's Zeppelin", F "Felix's Fun Fair", K "Coco's Carousel", G "Gabby's
  Golf Game", SH "Shona's Shower Day", CH "Chico's Treasure Chest", TH
  "Thea's Thatched Roof". So every sound with a Day 1 story now has at least
  one after Day 14 (P, B, M, N, T, D, V, J and the voiced TH still have none).
  Every key keeps TALK1's rule (the sound before a vowel, by `booklex.json`;
  for R no second R).
- **Each is off until `ready: true`**: its pictures drawn and checked
  (`gen-adventure.mjs --only <id>`, `cut-adventure.py <id>`, prompts in
  `adventure-prompts.json`) AND Rachel has read its words. Not ready: never
  on Home, never opened by address (`gameAccess` "unknown"). All twelve ship
  `false`.
- **Whose:** the sound Day 1's slot reads (`_talkFor(rotSounds())`,
  homework first), so `TALK_ON` and `sona.talkoff` turn these off too; a
  sound with none (P, B, M... today) keeps the game of the day.
- **The calendar is CAL1's:** one a calendar day, the next one not finished
  after the last one finished, a skipped one comes back after the others;
  when every one is finished, the game of the day again. Finished ones are
  kept by id in `sona.quest.v1` (`x`, in order; `lx` the last; `lk` "talk"),
  never a day number, so a sound changed later never counts another sound's
  story. Each finished one is in Home's "Your games" (it replays the story)
  and gives one sticker. An older page reading `lk` "talk" sees a done game
  day: nothing lost.
- **The pictures are made in ChatGPT, by hand** (Travis, asked for his
  OpenAI key: "just give me the prompt to give to chatgpt").
  `tools/art/chatgpt-prompts.mjs` turns a story's entry in
  `adventure-prompts.json` into ONE ChatGPT message (four reference
  pictures attached once: Echo, the style sheet, Echo's cottage with Pelly,
  the helper map; then the style, the cast, the rules and 14 pictures, one
  at a time on "next": the cast, s01-s08, e01-e04, Home's card), the same
  words the API route would send (the same who-regexes and notes). The
  "Story Pictures" page (an artifact) carries a copy button per story and a
  box per picture: an upload goes to the artifact's asset store, indexed in
  its `pictures` collection (`<id>--<slot>`). Claude reads them back, looks
  at each against its line and key word, saves the good ones as
  `tools/art/out/adventure/<id>/<part>.png` (the cast as `cast.png`) and
  runs `cut-adventure.py <id>`. A picture model can still be used through
  `gen-adventure.mjs --only <id>` with an API key.
- **Not yet:** the pictures themselves, Home clips (the card shows the
  painted picture until one is filmed), Codex's native app (its exporter
  must add `STORY_TALK_MORE`), more sounds.
- **Rachel's:** every line and key word (`design/adventure/talk-review.html`
  shows them; the PR lists them). **Travis's:** the stories, their order,
  and turning each on.
`talkmoretest` plays the calendar; `talkstorytest` holds every line and key;
`voicedoc` lists them (C11b).

**Light the Way** (Day 1, `lighthouse.js`, `LIGHTHOUSE1`). A night sea under
a soft veil; the word, said three times, lights the lamp; the finger moves a
pool of light (drawn 56 px above a fingertip, or 0.8 of its radius if that is
less, so the finger never covers it; on a mouse pointer) and HOLDS it on the
lost boat: the boat's lantern blazes, it toots and chugs home. Ages 5-8:
tugboat, rowboat, sailboat (a barrel decoy), banana boat (a sleepy whale),
the teacup boat behind the cove rocks as a cloud covers the moon (the twist),
bathtub (a rubber duck), the ferry behind fog banks (a buoy), then a sweep
over the town lights twelve windows. Ages 3-4: five boats on a still, lighter
sea with no decoys and a big pool, then six windows. A decoy lit is a funny
reaction, a kind banner and one rung on the help ladder, nothing else. The
ladder climbs with seconds of the finger SEARCHING (4, 8, 12; ages 3-4: 2, 4,
6) or decoys lit (1, 2, 3), never with waiting, and at its top nearly any
sweep finds the boat; nothing is ever found without a finger. Help pill:
"Bright beam" (the pool doubles and the fog clears for 10 s). End card:
"Every boat is home!" / "You lit the way through the fog." The lit windows
are cut from `lighthouse-town-lit.webp`, identical to the sea outside them,
and `lighthousetest`'s art part reads the pictures' own pixels.

**Wind-Up Toys** (Day 2, `windup.js`, `WINDUP1`). The word pops the next
toy's key out; the finger draws circles round the brass dial, either way
(the winding is the angle swept round its centre, so a scribble does not
wind), and LETS GO at the star on the spring meter: under 30% is no try; too
little, the toy yawns and sits ("A little more winding!"); in the star it
wakes with its trick and marches to the parade line; too much, a dizzy spin
and the needle drops just under the star. Ages 5-8: bunny, frog, top,
crocodile, then the cuckoo pops (the twist) and the top shelf's elephant,
jack-in-the-box and hippo need more turns and a narrower star, then the
giant music box's crank (about four circles, no star). Ages 3-4: no star and
nothing to overdo; the meter only fills, and the toy wakes when it rings.
Two ladders climb side by side: misses (a wider star, then the key catches in
it, then any let-go past 30% wakes the toy) and seconds without a quarter
turn (arrows and a moving dot, then rubbing winds, then any drag winds); a
tap that stays on one spot counts at least half a second of those (audit 13
Nov 2026: a child who only poked the dial never saw the help).
Help pill: "Oil can" (every circle counts double and the star is wide for
10 s). One finger owns the dial: a circling finger keeps it, but a touch that
has not moved for 0.3 s gives way to a new one, with no try (a resting thumb
used to own it for as long as it stayed down), and the dial losing focus
drops an arrow-key hold. End card: "The parade is on!" / "You woke up every toy."

**Puzzle Bridge** (Day 3, `bridge.js`, `BRIDGE1`). The bridge is drawn by
the canvas, one sandstone body from the near bank to Blossom Island on
`bridge-canyon-wide.webp`, so a stone always fits its own hole. The word
calls a stone up out of the river, turned the wrong way; a tap (under 12 px
and 300 ms) turns it a quarter turn, anything else slides it, and a round
turn button does the same. The finger holding the stone keeps it: a second
finger or a palm is ignored until it lets go (it used to take the stone's
finger and leave the stone held for good, so the round could never end). On its hole the right way up it drops in and
glows; the wrong way up it bobs back ("Almost! Give it a turn."), a miss; a
drop anywhere else is not a miss. Ages 5-8: L, T, boot, arrow, step, hook,
half-moon, then the heart keystone at the top; from word 5 the river rises
and each stone swims a slow loop in the water. The camera follows the gap (a
hole at least 30% of the board's width) and pulls back to the whole bridge
for the finale. Ages 3-4: circle, square, triangle, star, moon, heart, the
right way round, two holes open at a time, a bounce back from the wrong one.
Ladder: misses or seconds of trying (a ghost of the stone in the hole, then
the hole glows and an arrow says which way and how many taps, then a drop
near the hole turns it into place). Ages 3-4 never turn a stone, so their
tap is a let-go, the same as a press (audit 13 Nov 2026: a three-year-old
who only tapped never got a stone in): from the second rung a tap near the
bridge slides it in. Help pill: "Calm river" (the river goes
glassy, the stone still, the ghost shows, 10 s). End card: "The bridge is
whole again!" / "Every stone is back where it belongs."

**What the three games keep** (each its own suite, and every Say & Play
rule): the word, said three times (two until 23 Oct 2026), earns each step
and the finger makes it;
silence earns nothing; the step counts 1.15 s after the cheer, on a live page
only; the help ladder resets with each word and never finishes a move by
itself; Echo's directions go through `api.instruct` from `STEP_LINES` (ages
5-8) and `LITTLE_LINES` (ages 3-4), with "Hear what to do"; the optional help
pill asks the word again through `api.practice()`, and silence or "Back to
the game" gives the move back with no power; every painted picture has a
drawn stand-in; Reduce Motion cuts or fades; keyboard play works; the game
file never touches storage, reps, coins or stickers; the game's own sounds
are media in the app. Words that fit the story (`GAME_WORDS`: boat, moon,
key, toy, rock…) are asked on words 1, 4 and 7 (1 and 4 for ages 3-4) when
the child's sound has one; homework words win.

**For Rachel** (built on defaults until she answers; the PR body lists every
line a child hears):
- What a story game asks: the child's own sound at the start of a word, said
  on its own, homework first; the story words on words 1, 4 and 7 (the
  `GAME_WORDS` table for `lighthouse`, `windup`, `bridge`; "river" left out on
  purpose).
- Three sayings a word for both ages since 23 Oct 2026, Travis's call (24 a
  day for 5-8, 18 for 3-4 on Days 1-3 and 15 on Days 4-14; it was two, and
  the other Say & Play games still ask two, Bubble Pop once). One number,
  `STORY_SAY_TIMES` in `sona.js`, changes every story game (and its words
  must follow: `storygametest` pins them).
- The day is light on speaking: 24 sayings (18 for ages 3-4, 15 on Days
  4-14) against a daily goal of 30 (setup's 5 minutes, the default; 60 or
  90 for 10 or 15 minutes); the story pictures ask for nothing.
- The games do not check the age a sound is usually learned: a four-year-old
  whose family picked R gets R words, as in Bubble Pop.
- A child the phone cannot hear cannot finish the day: only a heard voice
  moves the game, and there is no skip to the ending.
- "Heard" means a voice of the right kind, not the right word; nothing here
  is practice data or a grade.
- Day 3's "When they hear a word, up they float!" frames the word as calling
  the stones; every story line, each game's 14 directions and its two
  start-card lines are hers to read.
- What the pictures show a child: a sneeze and a walrus with a cold, toys
  asleep after a party, a bridge broken by a storm.

**For Travis** (defaults he did not pick, to judge on his phone):
- Day 2's finger move (the spec's alternative was cloud-sheep herding).
- A phone that cannot buy gets the game of the day; a family who keeps the
  free version on a phone that can buy sees the story locked.
- Once all 14 stories are finished the card is the game of the day again,
  "Today's adventure" with no day number. A skipped story comes back after
  the others (CAL1), but a finished one is told once: starting the stories
  again after all 14 would be one change in `_questOn()`, and is his call
  (today a finished story is never on Home again, and the game of the day
  goes on for good).
- **The helper map's stars (CAL1; reworded 29 Oct 2026, Travis: "keep
  going" to the offer).** Since stories come in any order, no line counts
  the stars any more: each ending's last line names the new star and,
  where it fits, its place ("A gold star for the bridge on our helper
  map!", "Another gold star for our helper map!"), never a number,
  "first" or "all" (Day 1's said "its first gold star", Day 14's "Fourteen
  gold stars … all shining bright"). The lines that leaned on an earlier
  story stand on their own: Day 2's Pelly "is here", not "is back", and
  its Captain Wally is "from the lighthouse" (his glasses joke from Day 1
  is gone); Day 3's Captain Wally is "from the lighthouse"; Day 6's
  Grandpa Bear is "from the toy shop"; Day 12's letter is from "Frog the
  drummer", not "our friend Frog"; Day 14's Pelly brings "a letter", not
  "another". Kept on purpose: Day 14's "Just like our adventures!" (ages
  5-8; by then a child has seen the other stories' cards) and every
  "Pelly" opener. `adventuretest` fails if a line counts the stars or says
  "is back with", "our friend", "another letter" or "with his glasses on"
  again. **What is left, Travis's and Rachel's:** the map PICTURES still
  show the Day number's stars (Day 7's shows seven), so a child who
  skipped days sees more stars than they earned, and a skipped Day 1
  finished last shows a map with one star. Showing only a child's own
  stars needs each map painted again without the stars laid on (the raw
  pictures are not in the repo, `tools/art/out/` is ignored), and the
  player laying stars on by `cut-adventure.py`'s `STARS` places; a
  separate job. Every new word is theirs to change.
- A finished story is not on Home again; its game is, in "Your games"
  (FOUND1).
- Under Reduce Motion both games hold still: Light the Way's boats stay on
  their spots (the teacup's peek is a cut) and Puzzle Bridge's stones do not
  swim.
- Every speed, hold time, pool and star size, help timing and sound level
  (`MEDIA_PEAK` 0.4 in each game, set without a phone to listen on); Light the
  Way's moon (moved low so the top bar never covers it) and its brass rail
  across a phone; Wind-Up Toys' Grandpa Bear half hidden behind a wide toy,
  the buddy's small drawn shelf and the cuckoo's drawn doors; Puzzle Bridge's
  hump, the ages 3-4 stones floating over the rail, the friends' size and the
  flood's darkness.
- Two pages to redraw first if anyone minds: Day 1's e02 (the rowboat's crew
  reads as bunnies) and Day 2's e01 (a bear in the crowd could be Grandpa
  Bear); and the night pages on a real phone in a dark room.
- Before "merge": play all three games on his phone, look at
  `design/adventure/review.html`, and listen to the recorded lines with Rachel
  once they exist.

**Days 4-14: Codex's games in the story** (22 Oct 2026). Codex built eleven
physical games (`public/daily-adventures/<key>.js` and `.css`,
`window.DailyAdventureGames[key]`, each with its own suite `daily-<key>test`
on its test host `tests/fixtures/daily-adventure.html`; Codex's record of
them is `design/daily-adventures/INTEGRATION.md`, the plan `STORY-PLAN.md`).
Claude joined them to the story:
- **One page for all eleven games, `public/story-game.html?story=<id>`.**
  `STORY_DAYS` gives each of Days 4-14 a `controller` (its key in
  `DailyAdventureGames`) and that page. Day 7's id is `frontdoor`, because
  Day 3 owns `bridge`; its controller is still Codex's `bridge`. The page asks
  `gameAccess()` before it puts the game's files on the page, so a family
  without the story, an unknown id or anything after `?story=<id>` goes Home
  before any file, mic or sound; it hands the game five moves for ages 3-4
  and eight for 5-8 (the games' contract: ages 3-4 say FIVE words a day here,
  six on Days 1-3); its end card's one button is "See what happens!" to the
  story's ending, with no Play again; the engine's end card finishes the day
  (`questEnd`). It writes nothing of its own.
- **One shell, one copy of the words.** The page's body is the test host's,
  element for element, and both load `public/daily-adventures/host.css`
  after the game's own sheet (the order every fit was measured in); every
  game's words (title, start card, help pill, banner, canvas label, end card)
  are `public/daily-adventures/pages.js`, which the page and the test host
  both read. `storygametest` holds the two bodies equal. The test host serves
  `sona.js` without any story day whose game is its key, so a game is still
  tested alone through the catalog gate it was verified on. A game relabels
  its own help pill while playing (pages.js's `helpText` is only its first
  paint).
- **The story around each game is Days 1-3's format, in `adventures.js`:**
  Pelly's letter (a new wrong thing every day: a striped sock, a teapot, a
  pinecone, a toothbrush, a carrot, a mitten, an umbrella, a wooden spoon, a
  sandwich, a pancake, a fluffy slipper), the problem, "Let's go!", the game,
  the ending, and a gold star (the map shows the Day number's worth: on
  Days 5-14 the model draws the whole map with the one star Echo
  presses (Day 4's was drawn with its four),
  and `cut-adventure.py`'s `STARS` lays the days before's stars on its
  places, the game's own glossy star, as Days 1-3's maps got theirs; since
  29 Oct 2026 the words name no number, see "The helper map's stars" under
  "For Travis"). Eight scenes and four endings for 5-8, six
  and three for 3-4, every line under the story-line rules. Pictures in
  `public/assets/adventure/<id>/`, Home's `home-<id>.webp`, drawn by
  `tools/art/gen-adventure.mjs` from `adventure-prompts.json` (a later story
  names its own `lineups` and `who`; every opening page is told it shows
  the problem, not the fix) and checked page by page before cutting.
  One cast across the run: Day 9's Frog is Day 12's drummer, Day 9's Badger
  is Day 6's Baker Badger off duty; Gardener Mouse (Day 4) and Mouse (Day 5)
  look different; Day 7's Tortoise is not Day 3's Grandma Tortoise.
- **Not used in the app:** Codex's three acts and endings in `stories.js`
  (its planning record, now `ready: true`) and the narration adapter
  `narration.js` (story cards that would stop a game at its 2nd and 6th
  word): no app page loads either; their suites still run. No story card
  interrupts a game.
- **No move a child can be stuck on** (audit 13 Nov 2026): Observatory's
  tray gear dropped on a full axle takes its place (the gear there goes back
  to the tray; only an empty axle took one, so a wrong size first blocked
  the right one for good), though an empty axle that catches the drop still
  comes first, and a gear dropped on its twin changes nothing; Lantern says
  which switch to close when a lamp already lit, a shared switch before the
  new lamp, or the power box, was switched off ("Close the switch for the
  first mushroom lamp again.", "Close the switch for the gathering lamps
  again.", "Close the power box switch.", and Echo once), and the job's own
  words come back once it is put right: a job still needs every lamp lit;
  Bakery's heat handle glows (pulsing; under Reduce Motion it glows and
  holds still) once a tray has sat in the oven untouched for the ladder's
  first rung of seconds. The new words are Rachel's and Travis's to change.
- **For Rachel:** every line a child hears, in the PR body; the eleven games'
  directions (`voicedoc` B7-B8, 126 lines: 11 in B7,
  115 in B8), among them a few to look at:
  Rooftops' "The gutter brings every missed seed back", Postboat's "Steer
  beside the right dock", Concert's "Your sounds are safe" (in a speech app),
  Nest Lift's "Hold Up to lift"; ages 3-4 say five words, not six; the games
  ask the child's own sound like every Say & Play game (no story words in
  `GAME_WORDS` for Days 4-14).
- **For Travis:** the two-week rotation (above); repeats only the games could
  change (two bridge days, 3 and 7; two new front doors, 5 and 7; "too big
  for the stairs" on 11 and 13); the games' own pictures stay Codex's painted
  look beside the clay story pages; every new character and joke the stories
  invented (each story's notes, in the PR).

**FOUND1: every story leaves its game behind** (23 Oct 2026; Travis asked
for "things to unlock so that kids want to be coming back every single day
... I want to unlock like games, like a mystery game", then "you can make
the executive decision and start going"). Four reviewers (kid pull,
simplicity, fairness to kids, reuse) each came back with this one idea:
- **Your games.** Under Home's two doors, once a story is finished: the
  games the child's finished stories left, newest first, each its story's
  Home picture and its game's `name` (`STORY_DAYS`, short: "Light the Way",
  "Waterwheel", "Bridge Builder"…); the one found today wears a teal "New!".
  A tap plays it again: `again`, the story's page with `?again=1` (Days 1-3's
  own pages) or `&again=1` (`story-game.html`). `Sona.storyFound()` is the
  list (read only; nothing new stored: finished stories are `f`, in the
  order they were finished, so the row's newest first is the last one found;
  per child, in backups); `Sona.storyReplay(id)` says whether one may be played, by the
  story's rule (`storyOpen()`). Without it there is no row at all, never a
  grey tile (a tap on one would open the price in front of a child).
- **A replay is a game like any other:** Play again and Back home, no
  hand-back to the story, and its round finishes nothing (`questEnd` answers
  only today's open story). Its page sends "story game replayed" `{ game }`
  in place of "game opened". A replay address for a story not finished yet
  goes Home before anything is put on the page: that game is still the
  story's surprise. A replay page brought back from the browser's cache
  reloads, so the checks run again for whichever child is on the phone now
  (its Play again would otherwise finish another child's story day). Still
  not in the catalog: no shelf, picks row, setup
  grid, website count, level or Best.
- **Tomorrow's game is the mystery:** a finished day's card still shows
  tomorrow's poster dark (HOMECLIP1: the first frame of tomorrow's game, or
  the story's picture before the poster lands), and now says "Come back tomorrow for Day N
  and a new game!" (only while `storyOpen()`: a story shown locked tomorrow
  brings no game, so that card says "Come back tomorrow for Day N!"). The
  same order for every child, never random, never bought.
- **The ending says where the game went:** the sticker card adds the game's
  Home picture and "New game on Home: <name>!" (read only).
- **The gift button** took the place of the reps count in the top corner and
  the Trophy Road card (see "Trophies, coins and the Trophy Road").
- **Executive calls, Travis's to change:** story games stay on Home; the
  reps count left Home for the ring (grown-ups lost a one-tap path to
  Progress: it is Grown-ups, then the Progress tab, where today's count now
  sits under the daily goal); the doors stay (the
  plan's one row with "All games" and "Books" as tiles was not built).
  **Not built yet:** new stories after Day 14 (about one a week, and holiday
  stories that show only in their month, whose games stay once found: a
  holiday-only game needs a line in the Terms, which promise Premium "every
  new game"), and the Arcade's own-age-first shelf with "More games".
- **For Rachel:** replaying a story game means more sayings of the child's
  sound (play, never practice data); whether that wants a limit is hers. A
  child the phone cannot hear can never finish a story, so never finds its
  game; whether a grown-up may finish it for them is hers too.
`homestorytest` (the row), `storycoretest` (the list and the replay rule),
`storygametest` (every replay page), `lighthousefittest`, `bridgefittest`
and `windupreplaytest` (a Days 1-3 replay played to its end card twice:
Play again starts a clean round and finishes nothing), `adventuretest` (the
ending's line), `roadtest` and `repweektest` (the gift button, and today's
count on Progress) play it.

`storycoretest` (the rules in `sona.js`, the offer, the hand-back),
`homestorytest` (Home), `adventuretest` (the player; run as
`adventureplaytest` and `adventurespotstest`, the buddy's spots at an iPad),
`storygametest` (Days
4-14's page and Day 4 played through), `lighthousetest` (run as
`lighthouseplaytest`, `lighthousehelptest`, `lighthousefittest`),
`winduptest` (and `windupreplaytest`) and `bridgetest` (run as
`bridgeplaytest`, `bridgelittletest`, `bridgefittest`) play it; `shiptest` checks every picture and the voice
manifest, `loadtest` the colours, and `node tools/voicedoc.mjs --check` every
line (B7-B9).

## Home: today's story, the Arcade and the Books
**Home leads with today's story; every game is one tap away in the Arcade**
(STORY1, 22 Oct 2026; Home was the silent Play library from 24 Sep 2026).
`today.html` is one page with two views, `#libraryApp[data-view="home" |
"arcade"]`: every block is built once on load, as before, and the view only
decides what shows (hidden on the view's wrapper, never by a block's own
`hidden`, which `paintQuest`, `paintFound` and the preview notice set
themselves), so there is still one copy of the game card, `launch()`, the
offer, the level sheet, the grown-ups check and "Home opens the offer once".
- **Home** (`/today.html`): the Play Map (PLAYMAP1, below): "Let's
  explore." (its first h1) beside Echo at the start of a trail, the day's
  card on the trail (`#questCard`, see "Daily story (STORY1)" and "The day's reel" below:
  a tall 3:4 clip of the game the child will play, with "Day N", the title,
  a 64 px teal play button and the hook line over its foot, a "Premium" tag
  top right without it; done: tomorrow's poster dark, "Day 1 done!" and
  "Come back tomorrow for Day 2 and a new game!" ("…for Day 2!" when
  tomorrow's story is shown locked), or "Come back tomorrow for a new
  adventure!"), two
  doors (`#homeDoors`: **Arcade**, `home-arcade.webp` and "All the games";
  **Books**, `home-books.webp` and its tag ("Free", "Included", "1 free
  book" or "Premium"), the one way to the bookshelf since the Arcade lost
  its Books card), then "Your games" (FOUND1, below; only once a story is
  finished).
- **The day's reel (HOMECLIP1, 28 Oct 2026)** (Travis: "a home screen
  refresh where the daily practice is taking up more of the screen so the
  games and books are lower and the daily practice is like a 3 second reel
  essentially of the game that the child will play"; he chose the game clip
  with the story's title over it). The card is the page's one big thing: a
  3:4 picture across the page (at most 480 px wide and centred on an iPad)
  holding one muted, looping, inline `<video>` of
  `/assets/home/reel/<game>.mp4`, where `<game>` is `questToday().game` (the
  story's own game on a story day, today's game on a game day), over its
  poster `<game>.webp` (the clip's first frame) in an `<img>`, over the
  picture the card had before (the story's painted Home picture or the
  game's Home card), then Echo on the story's colour. A warm dark gradient
  under the words keeps them readable. The video is shown only once it is
  really playing, so a missing file, a refused play (Low Power Mode) or a
  phone with no H.264 shows the poster, never a black frame. It never
  plays under Reduce Motion (also when that changes while Home is open), on
  a done day (tomorrow's poster, dark, with no video loaded), with the
  data saver on, on a hidden page or in the Arcade; it has no sound track
  and takes no tap (`pointer-events:none`: the card's tap is unchanged).
  The clips are real play, filmed frame by frame (HOMEREEL1, below). The Arcade door sets `history.scrollRestoration="manual"`,
  because with the taller card a child who scrolled to the doors came back
  from "‹ Home" halfway down the page; leaving the page (a game, the price)
  sets it back to "auto", so Back from a game opens the Arcade where the
  child was. **At midnight with Home in front** (an iPad left on it all
  night) Home reloads by itself just after twelve, as it does when it comes
  back to the front on a new day: since CAL1 the day's story moves on then,
  and a card left from yesterday would open today's story under
  yesterday's title. **Defaults Travis did not pick:** the
  dark gradient (not a cream one), the 480 px cap on an iPad, and the data
  saver showing the poster only. (Until 1 Nov 2026 the doors and the New!
  game fell below the first screen on smaller phones; Home is one screen
  now, "Home is one screen" below.)
  The top bar is the buddy, the gift button and Grown-ups. On a phone the doors are tiles with the
  picture as a 2:1 band on top (the Arcade picture's game things sit at its
  edges, so it is never cut to a square); on an iPad, rows with a 3:2
  picture. The card's tap stays exactly
  `card.onclick=function(){if(done)return;launch(game);}`; on a story day
  `game` is `{ kind: "story", key: "adventure", go: "/adventure.html", tier:
  "premium" }`, so `launch()` opens it, or opens the price where Sona sells.
- **The Play Map (PLAYMAP1, 31 Oct 2026)** (Travis, of a mock: "yes build
  play map with those changes"). Home is a little world on a soft mint
  board (`#homeMap`): Echo stands at the start of a dotted trail beside the
  heading **"Let's explore."**; the trail carries **one gold star for each
  story this child has finished** (`Sona.storyFound()`, read only, nothing
  stored: the one finished today a little bigger, with a glow; a long trail
  zigzags), dives into **today's card** under a "Today" flag, comes out
  under it and ends at **tomorrow, a dark pill with a lock** ("Tomorrow").
  The Arcade and Books doors come right under the board, then "Your games".
  Travis's changes to the mock, all kept: the story stays big (the card
  above, the trail's centrepiece, not the mock's small circle; its tap
  unchanged); the stars are real progress, never a count ("3 of 14"), a
  streak word or a timer; **no sound switch** (the mock had one: a child
  never changes their sound on Home, and Home does not show it); less
  empty space (since 1 Nov 2026 all of Home is one screen); the top
  bar as it was. The trail, its stars, two leaves and a cloud are drawn on
  the phone (`paintTrail`, last in every `fitHome`) from where Echo, the
  card, the flag and the pill landed, as inline SVG: aria-hidden, no tap,
  nothing moves, no new painted art, every colour in `crafted-home.css`.
  **Travis's to change:** the heading "Let's explore.", the trail's look
  (the mint board, the sand road and its dots, the leaves and the cloud),
  where the stars sit (between Echo and the flag, evenly) and the words
  "Today" and "Tomorrow"; the doors still say "Arcade" and "Books" (the
  mock said "Games": one word in `today.html`). **Defaults he did not
  pick:** a family whose stories are locked now (free days over) still
  sees the stars it earned (they open nothing); on a game day after Day 14
  the trail shows all fourteen. `homestorytest` ("the Play Map") pins it.
- **The Arcade** (`/today.html?view=arcade`): "‹ Home", then "Pick a game!",
  Today's picks (two games), the two shelves, the age note, Best tags, level
  badges, the locked note and the price on a grey tap. **Games only, one row
  on top** (Travis, 23 Oct 2026: "organize the arcade so that there are no
  books in there ... I like how arcade shows 2 games per row. Let's also do
  that for simple play ... depending on the age they choose, have those
  games appear first ... I only want either today's picks or limited time
  ... have 2 games listed there, and then go directly to either simple play
  or arcade"; he left the row to us):
  - **No books:** no Books card and no book in any row; the bookshelf is
    Home's Books door. `HOME_BOOKS` (the books the top rows could show) is
    gone from `sona.js`; the bookshelf keeps every book and its own
    limited-time ones (`Sona.seasonPick`).
  - **One row, Today's picks:** two games of the first shelf under it (the
    child's own age group, `playStyle()`, or Simple play while no age is
    set), one from each half of that shelf, new each day, stable
    for the day, read only, the same for a child whatever their name and
    different for a brother or sister (`activityLibrary().picks`,
    `Sona.homePicks`). If neither opens for a family, one is swapped for an
    open game. **What's new and Limited time are gone** (`activityLibrary()`
    has no `featured`): Limited time only ever held the Halloween books, and
    calling an everyday game "limited" would not be true. A real
    limited-time game, if one is ever made, needs a row again (Travis's
    call). The row is a two-column grid at every width, the shelves' wide
    pictures.
  - **The child's own age group's shelf first** (already so since 21 Sep
    2026): ages 2-4 Simple play then Arcade, 5 and up Arcade then Simple
    play, no age yet Simple play first; "For your child" on theirs.
  - **Simple play is two to a row, like Arcade** (it was all full-width
    rows): see "Coming soon games are hidden" for the count rule.
  - **For Rachel:** nothing a child says changes; the picks no longer bring
    up a book in the child's sound (a book word is play, never practice).
- **Moving between them.** The Arcade door pushes `?view=arcade` and switches
  at once, and for 500 ms after the Arcade door or "‹ Home" no tap on the
  page does anything (a double tap's second tap used to open whatever the new
  view put under the finger: a card in Today's picks, or the price); "‹ Home" goes back if it was pushed, else replaces the address;
  Back and Forward read the address again. `?locked=` opens the Arcade with
  its note. `activities.html` (old links) adds `view=arcade` unless the
  address has `view=` or `locked=`, keeping the rest of it. Titles: "Sona" on
  Home, "Sona — Play library" in the Arcade. **Every game's exit, the price's
  X, setup's end and `firstGameEnd` still go to plain `/today.html`, which is
  Home:** after any game a child lands on Home, not back in the Arcade
  (Travis's to change: a tab-only marker could return them).
- **Home is one screen: nothing scrolls up or down** (Travis, 1 Nov 2026,
  of a recording of Home sliding up and down on his phone: "I don't like
  how this homepage can scroll up and down. Just make it one ... flat
  screen ... There's nothing that makes being able to scroll up and down
  helpful"). The top bar, the board (heading, the day's card, tomorrow),
  the Arcade and Books doors and "Your games" are all on the screen, above
  the home bar, and the page does not move (`html.home-flat`: overflow
  hidden, set only while Home fits; the Arcade still scrolls). **The fit
  is measured, never guessed** (`fitHome`): the card's picture takes the
  room left, set in pixels, 3:4 at most. The card comes first: while it
  would be flatter than 4:3 the rest makes room one step at a time
  (`fit1`…`fit6`: "Your games" smaller, the board's head and foot, the
  doors' pictures to 5:2, the words on the card, "Your games"' heading
  read but not drawn, then the card's words higher on their shade). With every step taken the card may go flatter than
  4:3 as long as its words still sit on it (on a finished day, with no
  play button, a short strip on the smallest screens); on an iPad it
  narrows instead, staying 4:3. The trail's stars stay between the heading
  and the card on a short board head. One screen at 375×667 (an iPhone SE
  in the app), 390×844, 430×932, Travis's iPhone 16 Pro in the app, an
  iPhone SE on the website (375×553) on any day but one still to play with
  "Your games", 768×1024 and an iPad on its side, in every state. **A
  finished day's line can be two lines on the SE** ("Come back tomorrow for
  Day 12 and a new game!" always; Day 2's had half a pixel to spare, and
  GitHub's test browser wrapped it): the sixth step (`fit6`, 3 Nov 2026)
  lifts the card's words on their shade so the page still fits; without it
  Home scrolled there with the card back at 4:3. **The fit has a few pixels
  to spare, so the suites lay text out as an iPhone does** (every letter at
  its own fractional width, `tests/_env.mjs`: `--font-render-hinting=none`
  and an adopted `*{text-rendering:geometricPrecision}` sheet). CI's
  headless Chromium snapped letters to whole pixels, about 5% wider, so a
  game name in "Your games" wrapped there alone and `homestorytest` failed
  on main from 1 Nov to 3 Nov 2026 while every local run passed. **Only a screen too
  short for all of it scrolls**, with every step taken and nothing cut off,
  the card 4:3 (or as tall as its words need): a 4-inch phone (320×568)
  with "Your games", a long title, or the website's founding banner on a
  finished day (the banner alone fits since `fit6`), the SE on the website
  with "Your games" on a day still to play, a phone on its side. Every button at
  least 44 px. A turn or any change of window size re-fits while Home is
  one screen (nothing scrolls, so Safari's bars never fold away under a
  finger); a page that scrolls re-fits only on a new width, as before.
  **Travis's to know:** on a phone where "Your games" shows, the day's card
  is shorter than on a fresh day (about square on his phone), since
  everything shares one screen.

Setup finishes in the first game, Fruit Slice for every age since 31 Oct 2026
(see "The ask happens after the product proves itself" and "THE PLAN MOMENT,
THEN STRAIGHT INTO A GAME"; that morning it opened today's story), and every
visit after that opens on Home. **Home is silent and only reads:** on load, on coming back
to the front and between the views it writes nothing, sends nothing and
speaks nothing, and its source never says `questEnd`, comments included
(the one exception is sona.js's own: the first load that finds a set-up
child with no story calendar writes its first day, once, CAL1).
There is no old adventure-map Home or menu narration. Voice remains inside
deliberate game/practice sessions (setup's "Hear Echo", from 22 to 23 Oct
2026, is gone: setup makes no sound). Parent settings, progress, profiles,
earned coins (now visible on the Trophy Road, and spent in the Buddy Shop),
homework and entitlement sync remain available. Home's way to the Trophy
Road is the gift button in the top bar (read-only, FOUND1); the Arcade's cards carry a level badge on
their picture, and a level sheet opens only from a tap (see "Trophies, coins
and the Trophy Road" and "Levels inside games"). `homestorytest` pins Home;
`activitytest`, `fittest`, `homepickstest` and the rest play the Arcade.

**The fuller books** (Travis, 26 Sep 2026: "do one for each letter"): one
twelve-page story per sound, first on each sound's shelf in `library.html`.
Each puts its sound at the start of a word, before a vowel, on every page, and
nowhere else in the book (not mid-word, not at the end, not in a blend).
Spelling can't check that, so `readtest` checks every line against
`tests/booklex.json` (pronouncing-dictionary entries); a new word needs its
entry there (so does a six-page book's key word). The reader tints only the start of each book's listed `words`.
Every page is a picture in the crafted style: **all 19 fuller books were
redrawn on 1 Oct 2026** (Travis: "every design done by claude we will be done
with") as `cover.webp` + `p01..p12.webp` in `public/assets/books/<slug>/`.
They are made by `tools/art/` (README in each script's header):
`book-prompts.json` holds each book's character bible and one description per
page, built around that page's key word; `gen-books.mjs` draws a cover, a
character lineup, then every page as its own picture with the cover and lineup
attached (six pages on one sheet put 5-9 of 12 in the wrong place);
`cut-books.py` trims and sizes them; `wire-books.mjs` swaps a book in.
Every page was checked by eye against its line and key word; the pages the
check still questioned are listed on the review page (`tools/art/review/`)
for Travis and Rachel. **What a picture shows the child is Rachel's call**:
redraw a page through `gen-books.mjs --redo <slug>:pNN`, never by hand-editing
a prompt into a different word.
`tools/bookart/` (the old SVG builder) now builds no book — `handmade.mjs`
lists all 19 and `books1.mjs`/`books2.mjs` are empty — but stays because
`tools/gameart/` draws the parked games from its kit. The builder still never
draws over hand-made art and refuses a book name it doesn't build;
`tests/arttooltest.mjs` pins the lists against the shelf and every
book-picture path any page uses.
**The books are on** (Travis, 26 Sep 2026: "yes turn them on"), and **one is
free** (30 Sep 2026: "one book uh so like the letter r book ... to be free and
the rest is grayed out"). Home's Books door always opens `library.html` and
says "1 free book" to a family without Premium. On the shelf each book asks
`Sona.bookLocked(title)`: the books in `FREE_BOOKS` (Rory and the Rainbow) are
open in every pricing state, marked "Free" while others are locked; every
other book that is out is Premium and opens exactly when a Premium game does
(`booksOpen()`: Sona free, Premium from any source, or a trial; never the
three-day demonstration window `gated()` honours, or a new family would watch
the shelf lock under them), greyed and marked "Premium", and a tap opens the
plan screen at once where Sona can sell (4 Oct 2026, see "TRIAL FIRST"), or
elsewhere shows the grown-up message ("Ask a
grown-up to help open …", naming the free one) with the button to
`premium.html`, behind the grown-ups gate. `openBook()` refuses a locked book
too. A child whose own books are all locked or coming sees the free book first.
Rename Rory and the Rainbow and `FREE_BOOKS` must follow (`readtest` pins it).

**Every book that is made is live** (Travis, 1 Oct 2026: "if anything is
made ... let's just make it live", replacing the 9 Oct opening day). No book
in `STORIES` carries `opens`; the shelf's `opens` support stays, so a future
book can still wait for a day ("Coming Oct 9"). The six-page books (painted,
see below) sit after every twelve-page one in `STORIES`: they put the sound
anywhere in a word and are last in line to be redone. A limited-time book
carries `season` instead and is on the shelf only inside its window (Home's
Limited time row showed it too until 23 Oct 2026, when the Arcade lost its
books). **Halloween (October 2026) has one for six sounds**
(Travis, 2 Oct 2026: "take a popular book like the halloween and make a
version for other letter even just the popular ones like r s l z f"): Boo the
Bat (B, `anySound`), Rory the Rabbit (R), Sid the Seagull (S), Leon's
Trick-or-Treat Night (L), Zoe the Zebra (Z) and Finn the Fish (F), each
starring that sound's own hero under the same sound rule. A child sees the
one in their own sound; a child whose sounds have none sees Boo
(`Sona.seasonPick`, which the bookshelf asks; Home's Limited time row did too
until 23 Oct 2026); play mode and a child with no sounds yet see them all.
The Premium page and the plan screen say "new ones on the way" (the Arcade's
Books card did too until 23 Oct 2026; Home's Books door carries no line),
never "every week", "a book for every sound" or a weekday. `readtest` pins that nothing
waits; `landingtest` the website's count.

**The other sounds' books wait behind "More books"** (Travis, 1 Oct 2026: "it
displays the ones that are selected for the target letter and sound ... and
the other ones ... they're still there, but like closed up ... there's like a
button you can press to like drop down and then it shows the books for the
other letters ... a kid, like they might be like wanting to just do the
Halloween one"). They are closed, not gone, so a child meets their own first
(Travis, the same day: "less easy to find or less in your face ... the kids
just seeing books based on their letter/s"). The top shelf is chosen as
before: the child's own sounds' books, plus the limited-time book(s)
`Sona.seasonPick` gives them (in October the Halloween book in their own
sound, or Boo the Bat when their sounds have none; see "Every book that is
made is live"), and the free book first when their own have nothing to read.
**With more than one sound, the one practice is on now leads** (main's #184,
1 Oct 2026): a child on R and S whose practice is on S today
(`Sona.rotSound()`) sees the S books first, then the R ones. Only the order
moves, inside "readable, then Premium", so without Premium the free book
still leads; a homework sound that is not one of the child's own brings no
books up. (Home's What's new row followed the same rule until 23 Oct 2026,
when the Arcade lost its books.) Under the shelf sits one cream pill, "More
books (N)", N being how many books are behind it for this child, closed on every
load with nothing remembered; a tap opens "Books for other sounds", every
in-season book the top shelf left off, and a second tap closes it. **The other
sounds' Halloween books are behind it too**, so the Halloween one a child
"might be wanting to just do" is always one tap away, and the two shelves
together are the whole in-season list, each book once: 48 books in October
(42 and the six Halloween ones), so a child on R has 9 on top and 39 behind,
a child on K 3 on top (their two and Boo) and 45 behind; 42 the rest of the
year (8 and 34 for R). Play mode, or a child with no sounds picked, already
has the whole shelf, so the pill is not there. Behind it: readable first, then
Premium (nothing is "coming" since every book that is made is live), each
sound's books together in the order `STORIES` names the sounds. Both shelves
are built by one function (`addBook` in `library.html`), so a book there
opens, locks and asks for its word exactly as it would on top; never a second
copy of the button. **And never a second More books:** two sessions each built
one on 1 Oct 2026 (this pill, and a `<details>` drop-down under the same
shelf), and with both on the page every other book was there twice. The pill
is the one that stayed; `readtest` fails if a second control comes back.
The second shelf's buttons are made on the first open, because a cover on the
page is downloaded whether or not it shows. Menus stay silent: the page's tap
chime, no voice. **A double tap opens it once, and opens no book:** opening
slides the pill to the top of the screen and closing lets the page spring
back, so a second quick tap used to land on whatever had moved under the
finger: a book the child never picked or, without Premium, "Ask a grown-up to
help open …" for one, a push toward the plan screen nobody asked for. So for
700 ms after either tap nothing on the page takes a tap, the pill included
(`.wrap.settling`, lifted by a timer; scrolling and the keyboard still work).
The pill's colours are action.css's cream pill and nothing else: the page's
own rules for `#moreBtn` set its size and place only, and `readtest` fails on
a colour, border or shadow there. **What this changes for a child is Rachel's
to know:** a child on R can now open an S book, and it asks them to say that
book's words if they are old enough for that sound (`Sona.soundNorm` of the
BOOK's sound, not the child's). Still play, never practice data. `readtest`
pins both shelves; `booktest` the word moment from the second one.

**The six-page books are painted** (Codex, 28 Sep 2026, with ChatGPT's image
tool; brought over 29 Sep): one picture per book in `public/assets/books/painted/`
holding its six scenes, three across and two down, in reading order, plus a
small `-cover` copy of scene 1 that the shelf shows like any drawn cover, so a
book that isn't open yet never pulls the big picture. The full-screen reader
cuts page i's scene out of that picture on the phone (a canvas, once per book,
one book kept at a time, still one download) and shows it exactly as it shows
a drawn page: whole at full width, its own top and bottom rows carried out to
the screen's edges, the cream card over its foot. The title page is scene 1
(the small copy until the full-size cut is ready). While the picture is on its
way a page shows its wash and fills in; if it never comes, the old emoji
sticker, never a blank page. The art was drawn for those exact 78 sentences,
so `readtest` pins them (change a sentence and redraw its scene) and checks,
by comparing pixels, that each page shows its own scene. Codex's own
say-a-word-to-turn-the-page prototype was not brought over; the books
branch's version below was, and it is ON for the twelve-page books (Travis,
29 Sep 2026: "On now", after being told it changes what a child is asked to
say) **and, since 1 Oct 2026, for these thirteen too** (Travis: "It's doing
it on some of the books. But we want to make that something that is happening
on every book"). Each carries six `keys`, one a page, and no `words`. They
put the sound anywhere in a word and their sentences can't change, but a key
is the one word the child is asked to say, so the keys keep the twelve-page
rule: a whole word on its own page, lower-case, that starts with the book's
sound before a vowel by its `tests/booklex.json` entry. Where a page had such
a word it is the key ("she", not "milkshake"; "ruby", not "rooster"). Two
words can't, and `readtest` lists them by name so the next one is a decision:
**"bath"** on the TH book's fifth page, where no word starts with that sound
(the one key in the app that isn't start-of-word; the books stay
start-of-word whatever Word position is picked, and a book word is play), and **"rory"**, an R on both sides of "or", on a page
with nothing easier. A key the reader can't find fails silently (Echo asks,
nothing glows), so `readtest` runs every key of every book through the
reader's own highlighter. Nothing about the moment changed for them, the age
rule least of all: a child of 6 is not asked on the five R books, and a child
of 4 only on the K, G and F ones. **On a six-page line only the key word has
orange letters**, the same ones Echo's bubble shows (`tintKey`, through
`Sona.soundMark`): those lines used to colour every letter equal to the
sound's first letter, which on 21 of the 78 words put the orange on the wrong
letters ("[s]heep", "[c]hi[c]k", "ba[t]h", "ca[k]e", a plain "cow") beside a
bubble marking the right ones. `readtest` holds the lit word and the bubble to
the same letters in every book. **Rachel's review is still owed**: the
twelve-page words, Echo's lines and what counts as a try are listed in that
PR's body, and these 78 words, the two named ones and the line's colouring in
this one's.

**The app's look is the crafted world** (Codex, 28 Sep 2026: Travis's five
concept boards, in `design/crafted-world/references/`). Painted scenes and game
objects live in `public/assets/crafted/`, each surface's styles in
`public/crafted-*.css`, and `design/crafted-world/README.md` is the handoff.
Real controls and game objects stay HTML and canvas; a picture is never the
interface. New art in this style comes from an image model (Travis generates
it in ChatGPT); the twelve-page books are still the simpler drawings.

**Setup's game reel is real play, filmed (SETUPREEL1, 22 Oct 2026; three
clips of the sound power since 23 Oct 2026)** (Travis: "Do like a little clip
of a few games so that parents can see it"; then "rotate through fruit slice,
piano tiles, and Flappy Glide ... they're saying ... the letter R ... And then
the game slows down ... a 3-second of those three games"). The clips on
setup's "Practice through play." screen are
`public/assets/setup/reel/<key>.mp4`, each with a poster `<key>.webp` (its
first frame): slice, tiles, glide. Nothing in them is drawn or edited:
`tools/setupreel/record.mjs` (run by hand, never in the battery; its header
says how; its machinery, `tools/setupreel/kit.mjs`, is shared with Home's
recorder, HOMEREEL1) opens each game page as it is on `tools/appstore/capture.mjs`'s
fake phone, plays it with the page's own controls and the fake microphone,
and films one 1/30 s frame at a time on Playwright's virtual clock. **Each
clip shows the sound power, earned the way a child earns it:** about a
second of play, Echo's own mid-round ask (started by the page's own ask
clock, no tap), the fake mic saying "rrrr", the page's own check saying yes,
and then the game slowed (Super Slice, slow keys, the slow help) with the
finger still playing; every heart kept. The game slows about 1.3 s after the
sound is heard (the page's listening check and the mic's settle); the
tool reports both moments (`say` 1.0 s, `slow` about 2.3 s), which setup's
caption followed for a few hours on 23 Oct 2026 and no longer reads (the
game's own top bar says it). A clip is 4.0 s,
540×1080 (1:2, the whole game under the status bar, so setup can fill the
screen with it), H.264 High, no audio track (it can never make a sound), moov
first, tagged BT.709, at most 400 KB, its poster at most 80 KB. The tool stops
on a clip or poster over budget, a crop that leaves the screen, or the
child's name in the page's text in any frame (a word drawn on a canvas it
cannot see: check the sheets). `setupreeltest` holds the files, that `KEYS`
is its list and `REEL_ORDER` the same three, and that every game on it is
playable, never a Coming soon one. **A new game on the reel** is a scene in
`record.mjs`, its key in `KEYS` and in the test's `REEL`, and setup's
`REEL_ORDER`; run the tool alone (it is CPU heavy, port
9303) and look at every contact sheet in `tools/setupreel/out/sheets/` before
committing a clip. **Travis's calls:** the three games, the moments, the 4 s,
the crops. **Rachel's:** every clip is on R (since 23 Oct 2026 nothing on
setup says R is only an example), so a parent of a 2–4 year old sees R asked and earned, a sound not
asked of that age, and the clips show the reward a child earns by saying the
sound.

**Home's day card plays real play too (HOMEREEL1, 28 Oct 2026)** (Travis:
"the daily practice is like a 3 second reel essentially of the game that the
child will play"). The card's clips are `public/assets/home/reel/<game>.mp4`,
each with a poster `<game>.webp` (its first frame), one for every game the
card can hold: the fourteen story days' games (`STORY_DAYS`' `game`) and the
eleven games of the day (`QUEST_DAYS`). The story games' clips (about 3 to
3.5 s) are filmed by `tools/homereel/record.mjs`: one move of the game, a
word just heard (said three times, as every story game asks) and the finger
playing it to the moment it pays off (a boat found and tooting home, a toy
wound, a stone dropping into its hole), cut so the loop starts on the play;
never a start card, an end card, a wait for a word or the turn panel, and
Echo's mid-round asks held. The games of the day's clips (4 s) are the 3:4
ones setup's recorder filmed before setup went to 1:2 (in git at the commit
before 09d8f1b), copied in. A clip is 540×720 (3:4), H.264 High 4.0 (what
Home's `canPlayType('video/mp4; codecs="avc1.640028"')` asks), 2.5 to 4 s,
no audio track, moov first, tagged BT.709, at most 300 KB, its poster at
most 60 KB. Both recorders film through one machinery,
`tools/setupreel/kit.mjs` (the virtual clock, the fake phone, the crop, the
child's-name check, the encode and the budgets), so a Home clip is made
exactly as setup's are; each recorder gives it its frame, its budgets and
its scenes. `homereeltest` holds the files: every game either list can name
has its clip and poster, and the folder holds nothing else, so a new story
day or a new game of the day fails it until its clip is filmed. **A new
story day** is a scene in `tools/homereel/record.mjs` and a key in its
`KEYS`; run it alone (CPU heavy, port 9304) and look at every contact sheet
in `tools/homereel/out/sheets/` before committing a clip. **Travis's
calls:** which moment each clip shows, the crops, about 3 s a clip.
**Rachel's:** nothing here asks a child anything new; every clip is on R
and shows the reward a child earns by saying the word (the move itself).

**The talking Day 1 stories have their clips too (TALKCLIP, 4 Nov 2026)**
(Travis, yes to "make Home's Day 1 card move for the talking stories": "merge
and go"). A talking story is its own game key (`STORY_TALK`'s `id`, TALK1),
so Home already asked for `/assets/home/reel/<id>.mp4` on its day and, with
none, showed the painted picture still. Now each of the ten has one, filmed
by the same recorder (`talkScene` in `tools/homereel/record.mjs`): one page
of the real player, the child (the fake microphone, with the story's kind of
sound: `capture.mjs`'s `cfg.shape` "hiss" for S, Z, SH, CH, F and TH) saying
its key word three times, the three dots filling, the word's pop and the
page turning to the next picture, 3 s. The page is the fourth (Lulu's the
seventh: she is on her island until then), where the hero is on the page
with Echo. **What is staged for the frame, and only that:** on Home the
card's title, line and play button cover the clip's lower part, and a small
phone cuts its top and bottom off, so the player's caption box (its line,
Hear it and the mic), the ✕ and Skip, and the little Echo on the caption's
corner are hidden, the frame is the picture's lower 520 points down to its
foot, and the "Can you say <word>?" bubble with its dots is moved up, as it
is, to a fifth of the way down the frame (`TALK_ASK_AT`), where every
phone's card shows it. The picture, the bubble, its dots, the pop and the
page turn are the page's own. `homereeltest` now reads `STORY_TALK` too, so
a new talking story fails it until its clip is filmed (`KEYS` lists the
story days' games, then the talking stories). **Travis's calls:** the page
each clip shows, the bubble's place, hiding the caption. **Rachel's:**
nothing new is asked; each clip shows a child saying the page's key word
three times (the words she already has to review: rocket, log, feather,
sandcastle, zap, camp, goose, shells, cherries, thunder).

**A book page fills the screen, and the child says one word to turn it** (the
family's redesign brief, 28 Sep 2026). The picture fills the screen and the
page's words sit on a cream card over its bottom; the shelf shows each fuller
book's drawn cover. Pictures pick their fit once loaded: portrait art (taller
than 1.2x its width, the designer's coming 1024x1536 pages) covers the screen;
today's wide SVGs are shown whole at full width, their own top and bottom rows
stretched to the edges. `#bkStage .bkart.scene img` stays the only picture
`<img>`. On a short phone the picture makes room for Echo's question
(`roomForAsk`): it slides up under the top bar first, then shrinks only by
what is still missing; its box must never animate, because sona.css makes
transitions near-instant under Reduce Motion and a box mid-transition reports
where it WAS (that once collapsed the picture to nothing).
Every book has `keys`, one word per page (Travis, 1 Oct 2026: "we want to
make that something that is happening on every book"). A twelve-page book's
are the brief's list, and readtest holds each to that book's rule: the sound
starts the word, before a vowel. A six-page book's keep the same rule but for
two words listed by name (see "The six-page books are painted"). After Echo
reads a page the key word glows, Echo asks "Can you say... <word>." and the teal mic listens:
- **The check is Say & Play's**, copied into `public/saycheck.js`
  (`window.SayCheck`) because `sayplaytest` pins `sayplay.js`'s source as it
  stands. `tests/booktest.mjs` fails if a timing, the loudness bar or the
  sound-type test drifts between them: change one, change both.
- **Heard means "a voice of the right kind"**, never "the word was right" (the
  phone can't tell words on the web), so Echo says "I heard you!", never
  "correct". Then a small celebration, and the page turns itself.
- **Silence never turns the page and is never a try.** A quiet window closes
  the mic and waits for a tap on it; the tap only listens again. A try is a
  loud sound of the wrong kind for the book; after 3, Echo says a kind line and
  the page turns. A grown-up's small Skip turns it any time.
- **A book word is play, not practice.** No logAttempt, bumpReps, coins or
  stickers, and no clinical practice key changes. Each accepted key word adds
  one `gameRep` toward the daily goal, once per page. Skips, silence and the
  third-shape retry turn add none. It never means the word was pronounced right.
- **The phone is asked for the mic only from the grown-up's "Yes, use the
  mic" tap inside the book.** "Not now", or a refused or missing mic, means
  the book reads with Next for the rest of that visit; never a dead end.
- **No word moment for a child younger than `Sona.soundNorm(book.sound)`**
  (setup stores the top of the age band: 2-4 is 4, 5-6 is 6, 7+ is 8).
- **Every way off the moment closes the mic first**, and nothing plays while
  it is on, while it is being asked for, or within 200 ms of its close,
  including the book's own reading voice. Stopping speech ends the line in
  flight at once, so a page turned mid-load never holds the next page's mic.

**Say & Play** (Travis, 26 Sep 2026: "10 more games for ages 3-4 and 10
more games for ages 5-8 ... incorporating practice into it"): twenty games
where every word the child says moves the game one step, five words for 3-4
(Simple play) and eight for 5-8 (Arcade). One engine, `public/sayplay.js`;
each `arcade-<key>.html` is written by `node tools/gameart/build.mjs` from
`tools/gameart/little.mjs` and `big.mjs` (edit there and rebuild:
`sayplaytest` and `arttooltest` fail if a page drifts). The builder overwrites
only pages that carry its marker (`MARK` in `tools/gameart/page.mjs`); if any
target page lacks it, it writes nothing, so a key that collides with Hoops or
an older hand-written arcade page can't overwrite it. The start card's button
is a teal pill, "Let's play" beside the play triangle (the triangle stays for
a three-year-old who can't read). `node tools/gameart/cards.mjs` draws their
Home cards, except the hand-drawn ones listed in `PLAYED` in
`tools/gameart/games.mjs`; if a new card picture (say `balloon.webp`) lands for
a game it still draws, it refuses and writes nothing until that game is added
to `PLAYED`. Only a voice moves a game: no tap stands in for
talking, and the mic button only listens again (in a play game like Hoops
a finger plays the move, but only a move a word has earned). The mic keeps every quiet
rule the other games keep. A spoken move is play, never practice data (no
pass rate, no clinician sees it), but each saying Echo hears is one rep on the
week's count (Travis, 29 Sep 2026; see "The week's reps"). They open straight
from Home and never join the daily adventure.

**All twenty were parked as Coming soon** (Travis, 26 Sep 2026: "these games
are not good. they are essentially all the exact same but with a different
look ... if its basketball, we want them shooting a hoop", then "put the 20
games as coming soon. so show them but greyed out. except for old ones like
fruit slice and piano tiles that actually work. leave those"). The child only
talked and watched; nothing let them *play*. Each comes back **one at a
time**, rebuilt as a real game — what the child sees, what their finger does
and what saying the word does, agreed with Travis in plain words first, then
played by him on his phone — by taking `comingSoon` off its own line in
`GAME_ACTS`. Hoops, Soccer Goal and Dino Dig came back first; the other
seventeen, with Peekaboo, are the eighteen below, all open since 22 Oct 2026. Home lists
playable games before parked ones. `sayplaytest`
still plays the engine, on a copy of `sona.js` with the parking lifted, and
checks every parked page sends a typed address home before any mic or sound.

**The eighteen rebuilt by Codex, open since 22 Oct 2026** (Travis, 16 Oct 2026, to
Codex: build the Coming soon games one at a time, each with its own finger
play and a real reason to talk; then, to Claude: "i jsut want you to finihs
rhe job"). Race Car, Treasure Map, Robot Builder, Castle Builder, Space Trip,
Pizza Chef and Monster Makeover (5-8), and Balloon Party, Grow a Flower,
Rocket Blast, Build a Snowman, Choo-Choo Train, Puppy Bath, Bedtime Stars,
Birthday Cake, Surprise Boxes, Fish Tank and Peekaboo (3-4) are each a real
played game on `sayplay.js`'s play hook (`public/<game>.js`, a hand-written
`arcade-<key>.html`, its own suite `tests/<game>test.mjs`). **All eighteen
opened at once** (Travis, 22 Oct 2026: "turn on all 18 games and email about
them at 8am"), all Premium, on Home and on `parents.html`'s strip (29 games),
instead of one at a time after he played each. **Four are parked again since
5 Nov 2026** (Travis, after the game audit: "hide those 4"): Puppy Bath (its
Spray button aims itself), Surprise Boxes (the same five surprises in the
same order), Fish Tank (one move five times) and Monster Makeover (the
monster never changes). The strip says 25 games; their pages and suites
stay (the Say & Play harness plays a parked game's own page unparked), and
each comes back only rebuilt. `sayplaytest` and `activitytest` pin exactly
these four as parked. What every one holds:
- **The word (said two times) earns each step; the finger makes it.** No
  progress before the word, silence earns nothing, `api.done()` once a step.
- **Every round ends without speaking again** (the Hoops rule). Misses make
  the move easier, per step: ages 5-8 slower after one, still and glowing
  with a pointer after two, nearly anything works from the third; ages 3-4
  glow from the first miss and nearly anything works from the second. A long
  task (rubbing, stirring, tracing) steps up by time spent actively trying.
  No help ever finishes a move by itself.
- **An optional help word** (the teal pill: "Slow road", "Steady rope",
  "Calmer fish"…) asks for the same word again through `api.practice()` and
  earns a power on top. **It can always be left:** silence, a pause, or the
  "Back to the game" pill gives the earned move straight back with no power
  (`endHelp` in `sayplay.js`, added because Codex's version froze the game
  until the child spoke). `sayplaytest`'s "help ask" scenario pins it. The
  pill and "Back to the game" sit in the same place, so a tap within half a
  second of either switch on the very spot the switching tap touched does
  nothing (22 Oct 2026: a double tap on the pill asked and cancelled at
  once; `helpDoubleTap`): a tap elsewhere, a key and silence are never held
  back. `lighthousetest`'s help part plays it.
- **A cheer before the next word:** the step counts about 1.15 s after the
  success, so its chime is heard (a step finished mid-direction stops only
  Echo's voice, `stopVoice`).
- **Echo speaks short directions** through `api.instruct()` (only in play,
  never over the mic); `tools/voicedoc.mjs` lists every one.
- **Peekaboo moved off `simple-play.js`**, where a child could finish all
  five finds in silence: the word hides the picture, the doors swap, a tap
  finds it; a wrong door glows the right one.
- **For Rachel:** all eleven ages 3-4 games ask each word two times (Bubble
  Pop asks once; one setting, `sayTimes: 1`, changes it), and the help pill
  asks two more sayings, as often as the child likes; every direction
  Echo speaks; what counts as a miss. **For Travis:** the help timings, each
  game's pace, and that Fish Tank, Surprise Boxes and Peekaboo share Monster
  Makeover's painted room. The review and Codex's notes are in
  `design/coming-soon-games-2026-10-16.md` and
  `design/coming-soon-games/*-art-notes.txt`.

**The audit's rebuilds, one game at a time (group 3, Travis, 5-6 Nov
2026: "start group 3")**. The game audit of 5 Nov 2026 found most say-it
games easy to the point of automatic and the same every time. Its weak
games are rebuilt one at a time, closest to good first: Rocket Blast, Build
a Snowman, Robot Builder, Choo-Choo Train, Birthday Cake. Each rebuild is
agreed with Travis in plain words first and played by him on his phone (the
PR's Vercel preview) before it merges. **A rebuild changes the finger play,
never the talking:** the word, how many times, when the mic opens and what
counts stay the engine's, because changing those is group 2, which waits for
Rachel (each saying doing its own thing, words that fit the game, a word
said at a set moment).
- **Rocket Blast, rebuilt (6 Nov 2026, Travis: "yea" to the plan).**
  `public/rocket.js`, `arcade-rocket.html`, `rocket.css`.
  - **The child aims.** The word brings the rocket and nothing else. Until
    then it also switched on ten seconds of the bigger ring and the whole
    drawn flight path, so every launch landed. Now only the first bit of the
    path shows. One miss shows the whole path and a ghost rocket where to
    pull; two make any downward pull fly in, so every round still ends. The
    help pill ("Big ring") still gives ten seconds of the easy ring. No
    wind (an invisible push is no game for a three-year-old).
  - **Each trip is a little farther:** the first planet straight up and
    close, then farther and higher, off to one side and then the other
    (`COURSE`), the side and a little jitter new each round. The last
    planet sways slowly side to side; it holds still where it is from the
    first miss, and while the help pill's power lasts.
  - **The planets are a collection** (`ALL_PLANETS`, ten, each a painted
    friend with a face). **Three are in the game now** (Travis, 9 Nov 2026:
    "3 planets now"): the Bumpy, Purple and Ring planets Codex drew. The
    other seven (Strawberry, Snowy, Ocean, Flower, Candy, Cloud, Rainbow)
    carry `later: true` until their pictures exist: the OpenAI image account
    had no credits on 6-9 Nov 2026. To add one: draw it
    (`NODE_USE_ENV_PROXY=1 node tools/art/gen-sprites.mjs
    rocket-planet-<id>`, prompts in `tools/art/game-sprites.json`), cut it
    (`python3 tools/art/cut-planets.py <id>`), look at it, take `later` off
    its line. A child who has found every planet meets a new one on their
    next round. A first round is five planets the child has not found (with
    three planets, some visited twice, the repeats before the new ones);
    after that, four already found and one new one, the last and farthest;
    with all found, any five. A planet landed on is found for good at once;
    a record naming a planet still waiting is ignored. The top bar's row is this trip's planets, a dashed ring
    until each is reached; the start and end cards show every planet, found
    ones in colour (this trip's new ones ringed on the end card) and the
    rest dark shapes. **Never a count** (Dino Dig's rule). The end card says
    "You found the Snowy Planet!" for one new planet, "You found new
    planets!" for more, and "Five little space adventures!" for none.
  - **Each child's own:** `sona.rocket.v1` (`{ got: [ids] }`), on
    `PER_KID`, read and written by the page through `Sona.kkey`; `rocket.js`
    never touches storage. It rides in backups, like Dino Dig's. An unknown
    or doubled id in it is ignored. A collection, never practice data.
  - **Travis's to change:** the planets' names, the course (how far, how
    high, the sway's size and speed: `COURSE`, `DRIFT_SPEED`), one new
    planet a round. **For Rachel:** nothing a child says changes.
  `rocketblasttest` plays it (parts `main`, `struggle`, `planets`, `fit`).
- **Build a Snowman, rebuilt (9 Nov 2026, Travis: "yes build the snowman",
  then "merge the snowman").** `public/snowman.js`.
  - **No easy mode from the word.** The word brings the snowball or the
    pieces and nothing else. Until then it also switched on ten seconds of
    double-speed rolling and wider glowing spots, so the rolling and
    stacking nearly did themselves. The help pill ("Snowy help") still
    gives them, and the miss ladder still ends every step.
  - **Every snowman is different.** The dressing step goes one slot at a
    time, in a new order each round (`LOOKS`, `DRESS`): three hats to pick
    from (the Buddy Shop's own painted top hat, party hat and crown, so no
    new art), then the scarf or a bow tie (`hat-bow.webp`), then the twig
    arms. Each look sits by its own picture's measure (`s`, `b`). A third
    neck piece joins once it has a picture.
  - **Echo explains each kind of step once a visit** (`told`: the rolling,
    the face, the dressing): 3 lines a first snowman, where it was 5, none
    on Play again. "Hear what to do" still says the step's line on a tap.
    Step 5's line is "Pick a hat and a scarf, then add the twig arms."
  - **A see-through copy shows the move** (`demoKind`, `drawDemo`) until the
    child touches the step's piece: the snowball rolling back and forth,
    the grown ball lifting to its circle, a piece gliding to its spot. It
    stands still under Reduce Motion and gives way to the ladder's arrow.
    The plan said a pointing finger; the app has no finger picture, so the
    copy of the piece shows the move instead.
  - **Travis's to change:** the hats and neck pieces, the banners, how often
    Echo explains. **For Rachel:** nothing a child says changes; one of
    Echo's directions is reworded and he says his directions less often.
  `snowmantest` plays it (parts `rebuild`, `main`, `ladder`, `keyboard`,
  `fit`).
- **Robot Builder, rebuilt (10 Nov 2026, Travis: "yes" to the plan).**
  `public/robot.js`, `arcade-robot.html`, `robot.css`.
  - **The word opens the circuit and nothing else.** Until then it also
    switched on ten seconds of the blueprint, the pale lines that show how
    every wire should sit, so each puzzle solved itself. The Blueprint
    button's word still gives them, and the miss ladder still does (an
    outline, then the pale lines, then wires that snap right on a tap).
  - **A new puzzle every circuit.** The route is picked by chance among
    every way through the 3×3 board of that circuit's length (`LENGTHS`: 3,
    4, 5, 5, 6, 7, 8, 9 wires), from the left column to the right; the
    battery and the bulb sit where it starts and ends; it never repeats the
    route just before it. The first is always a straight row of three, the
    last uses all nine. Every route wire starts turned wrong (a straight one
    a quarter turn, so it never looks right already); the spare wires are
    random too. Until then the same eight hand-made routes came every round.
  - **Paint your robot.** The start card has four paint pots, Blue (picked
    to begin with), Purple, Pink and Green (`COATS`); every part comes out
    in that colour, the parts' own painted art turned round the colour wheel
    (`hue-rotate` on each part's picture; the drop shadow is never tinted),
    so no new art. No orange (orange means only the practice sound's
    letters). Kept for the visit, Build again included; never stored.
  - **Travis's to change:** the colours, the route lengths. **For Rachel:**
    nothing a child says changes.
  `robottest` plays it (the seeded routes, the paint pots and the start card
  at 320×568).
- **Choo-Choo Train, rebuilt (10 Nov 2026, Travis: "yes build the
  train").** `public/train.js`, `arcade-train.html`, `train.css`.
  - **The word starts the trip and nothing else.** Until then it also
    switched on ten seconds of Easy stops (a slower train, a wider stop and
    door), so the stopping nearly did itself. The Easy stops button's word
    still gives them, and the miss ladder still does.
  - **One message, and a picture to drive.** The banner at the top is the
    only words on the board and says what to do right now (`liveText`: "Hold
    Forward. Let go by our friend", "Let go now!", "Drag our friend into the
    door"…); a miss's kind words or "All aboard!" show first for 2 s
    (`NOTE_S`), giving way sooner when the child presses a drive button or
    the train comes to rest by the friend. The second bubble in the corner
    (`#trainStatus`), which often said something else, is gone. The drive
    button is the painted train and an arrow, no word: ages 3-4 cannot read
    "Forward". Echo's directions are unchanged.
  - **A new ride every round.** The five friends are picked by chance from
    the eleven buddies with a sitting picture (`BUDDY_BOX`, each drawn area
    measured from the picture), and the stops are a new distance apart
    (`FIRST` 0.7–0.95, `GAPS` 0.8–1.4 board widths), so the child judges
    when to let go. A trip never moves the train back past where it began
    (`lowEnd`), so a long gap no longer jumps the train ahead as a trip
    starts.
  - **Travis's to change:** the gaps, the banner's words, the drive
    button's picture. **For Rachel:** nothing a child says changes.
  `traintest` plays it (parts `rebuild`, `main`, `ladder`, `keyboard`,
  `fit`).
- **Birthday Cake, rebuilt (11 Nov 2026, Travis: "build the rest", the
  last of group 3).** `public/cake.js`, `arcade-cake.html`, `cake.css`.
  - **The word starts the step and nothing else.** Until then it also
    switched on ten seconds of cooking power (a faster spoon, a wider tin,
    a bigger icing tip, stronger magnets), so the steps nearly cooked
    themselves. The Cooking help pill's word still gives it, and the miss
    ladder still does.
  - **A new party every round** (`newParty`, never repeating the round
    before's buddy, fruit tray or swirl pattern): one of the eleven buddies
    with a sitting picture has a birthday and sits left of the tray row in
    the shop's party hat (`HAT_AT` sets it on each head); their age, 3, 4 or
    5, is how many candles go on; three of Fruit Slice's nine fruits are on
    the tray; the six swirls come in one of four patterns
    (`ICE_PATTERNS`); three of five icing colours (`ICE_COLORS`, never
    orange) sit in pots on the tray, and a tap fills the bag with one (a
    finished swirl keeps its colour). The start banner is "Bake a cake for
    <name>!" and the end card "Happy birthday, <name>!" (the page's
    `Cake.onParty`). No new art: a drawn party garland across the kitchen,
    a drawn metal tin and piped rosettes.
  - **The candles come from one box** (`#cakeCandles`, each its own
    colour), light as they go on, and the last one finishes the step. **The
    paper fan is gone:** in the finale the birthday buddy blows them out,
    one by one, with a puff of smoke.
  - **Echo explains each step once a visit** (`told`, as Build a Snowman
    does), in shorter lines; the opening line no longer mentions Cooking
    help. "Hear what to do" still says the step's line on a tap.
  - **Travis's to change:** the buddies, ages, fruit, patterns and colours,
    the banner and end card words. **For Rachel:** nothing a child says
    changes; Echo's five directions are reworded shorter and said once a
    visit.
  `caketest` plays it (parts `rebuild`, `main`, `struggle`, `help`,
  `keyboard`, `fit`).
- **The next batch (Travis, 11 Nov 2026: "start the next batch of games"):**
  Space Trip, Bedtime Stars, Pizza Chef, Treasure Map, Balloon Party, one at
  a time, the same way.
- **Space Trip, rebuilt (11 Nov 2026, Travis: "yes build space trip").**
  `public/space.js`, `arcade-space.html`, `space.css`.
  - **The word starts the flight and nothing else.** Until then it also
    switched on ten seconds of Easy flight (a lighter pull, gentler
    landings), so the first landings nearly did themselves. The Easy flight
    button's word still gives it, and the miss ladder still does. Its ten
    seconds now count down only while the rocket flies, never while it
    waits. The first two flights pull a little less (`GRAVITY`).
  - **A trip to eight planets, new every round** (`WORLDS`, `newTrip`): the
    Moon and the Mint, Candy, Ice, Purple, Sandy, Blue and Rainbow Planets,
    each the moon ground painted in its colour on the phone (no new art),
    its colour glowing up from the ground, and its own pull (0.85 to 1.15
    of the stage's; the first two flights never pull harder). A new order
    every round, never starting on the last round's first planet. Every pad
    sits somewhere new (the first near the middle, each next at least a
    fifth of the screen from the last); the rocks keep their place along the
    way from the start to the pad (`ROCKS`), so each stage is the challenge
    it was. A landing says "You landed on the Ice Planet!".
  - **A clean screen.** The "Ready to fly / Nice and gentle" box is gone:
    the pad, now a thick platform in a glow, has a beacon on each end that
    lights teal while the rocket is slow enough to land (and on the pad
    once landed). The top bar's dots are the trip's planets, each filling in
    its colour as it is landed on.
  - **Echo's opening words are shorter**: "Say each word two times to start
    a flight. Then land on each planet."
  - **The finale:** the eight planets of the trip come out across the sky
    in the order they were visited (all at once under Reduce Motion). The
    end card: "What a space trip!" / "Eight planets, landed by you."
  - **Travis's to change:** the planets, their colours and pulls, the
    words. **For Rachel:** nothing a child says changes.
  `spacetest` plays it (part `rebuild`, and the landings in `main`).
- **Bedtime Stars, rebuilt (11 Nov 2026, Travis: "yes build bedtime
  stars").** `public/stars.js`, `arcade-stars.html`, `stars.css`.
  - **The word starts the picture and nothing else.** Until then it also
    switched on ten seconds of a wide glowing path. The Glowing path
    button's word still gives it, and the miss ladder still does.
  - **Twelve pictures, five a round** (`ALL`, `plan`): tent, flag, kite
    (3-4 lines), house, boat, rocket, mountain, star (5), fish, heart, cat,
    crown (6-7). A round is two easy, two middle and one big, the fewest
    lines first, and a picture this child has never drawn comes before one
    they have. The fish is a real fish now (a body and a tail; it was a
    paper dart). Every point keeps clear of the box's edges, where the
    finished pictures wait.
  - **Each picture is a surprise.** Nothing names it before its last line:
    Echo no longer says "Let's make a kite", the banner says "Follow the
    stars. What will it be?", and the strip at the top shows a picture
    still to draw as a dim star. On its last line it lights up and its
    little details appear (the fish's eye, the cat's whiskers, a door).
  - **Echo says how to draw once a visit** (`HOWTO`, on the first picture
    and on "Hear what to do"); the help lines after a slip stay.
  - **The child's sky** (`sona.stars.v1`, a per-child key the page keeps
    through `Stars.setup`, as Rocket Blast's planets): every picture drawn
    is kept at once. The start and end cards show all twelve, the ones drawn
    in gold, the rest faint (this round's new ones ringed on the end card),
    named in the label, never counted. The end card says "You drew a
    heart!" for one new picture, "New pictures for your sky!" for more.
  - **Kept as it was:** finished pictures stay in the sky, and all five
    gather at the end.
  - **Travis's to change:** the pictures, the round's shape, the words.
    **For Rachel:** nothing a child says changes; Echo says one line less
    per picture.
  `bedtimestarstest` plays it (part `rebuild`, and every picture in `fit`).
- **Pizza Chef, rebuilt (11 Nov 2026, Travis: "yes build pizza chef").**
  `public/pizza.js`, `arcade-pizza.html`; `sayplay.js` now hands a play
  game's `onWord` the word too (`onWord(step, word)`; other games ignore
  it), and `crafted-words.js` gains `art(word)`, a word picture's sheet
  and crop for a canvas.
  - **The word starts the step and nothing else.** Until then it also
    switched on ten seconds of chef power (a stronger pin, a bigger spoon,
    wider spots, a slower oven, kinder cuts). The Chef power button's word
    still gives it, and the miss ladder still does.
  - **A different pizza every time** (`newPizza`): the toppings come in a
    new order and the nine glowing spots are the old ones turned, mirrored
    and shared out anew (`SPOTS`), so none ever crowds another.
  - **The silly topping.** The last topping step's word is the topping: its
    own picture, three on the pizza ("Add a silly topping!"), and the end
    card names it ("A rocket pizza!", "An apple pizza!"). A word with no
    picture is the third ordinary topping.
  - **Echo explains each kind of step once a visit** (`KIND`, `HOWTO`): the
    three topping steps are one kind ("Drag each topping to a glowing
    spot."); "Hear what to do" says the step's line any time.
  - **Echo's opening words are shorter:** "Say each word two times to start
    the next step. Then your hands make the pizza!"
  - **Travis's to change:** the toppings, the words, the end card's title.
    **For Rachel:** nothing a child says changes; the word's picture (already
    on the word panel) also lands on the pizza.
  `pizzatest` plays it (part `rebuild`; the main part's drops beside the
  spots find their place, since the spots move).
- **Treasure Map, rebuilt (11 Nov 2026, Travis: "yes build treasure
  map").** `public/treasure.js`, `arcade-treasure.html`, `treasure.css`.
  - **The word starts the sail and nothing else.** Until then it also
    switched on twelve seconds of calm seas, which drew the whole safe
    route on the map: every voyage was connect-the-dots. Now the child plans
    the route round the islands; the safe path shows only after a miss (the
    ladder, as before) or with the Calm seas button's own word.
  - **A new voyage every game** (`newVoyage`): the same eight harbours, in
    a new order, each next one of the three nearest still to visit, so the
    treasure X, the last of them, is somewhere new. The safe path from every
    harbour (and from round each ring, where a boat stops) to every other
    goes round the painted islands (`Treasure.pathFor`; the test checks all
    of them).
  - **The route sailed stays on the map** (`trail`): a dark red dotted line
    of each leg once its harbour is reached, so the finished map shows the
    child's whole way to the chest. A fresh route from the harbour wipes only
    that leg's line.
  - **No status words at the bottom** ("Draw from your boat", "A little
    current"): the banner at the top already says what to do.
  - **Travis's to change:** the line's look, the "three nearest" rule.
    **For Rachel:** nothing a child says changes.
  `treasuretest` plays it (part `rebuild`; the other parts sail one fixed
  voyage, by seed, so each run is the same).
- **Balloon Party, rebuilt (12 Nov 2026, Travis: "build it all!").**
  `public/balloon.js`, `arcade-balloon.html`.
  - **The word brings the balloon and nothing else.** Until then it also
    switched on ten seconds of big pumps and a big ring, so the pumping and
    the ring nearly did themselves (six plain pumps fill a balloon now, the
    six dots under it). The "Big pumps" button's word still gives that
    power, and the miss ladder still lands every balloon.
  - **A party for a buddy, new every round** (`newParty`, never repeating
    the round before's buddy, colours or ring order): one of the eleven
    buddies with a sitting picture sits on the grass by the picnic, above
    the pump, in the shop's party hat (cake.js's `BUDDY_BOX` and `HAT_AT`),
    and hops each time a balloon is tied (no hop under Reduce Motion). The
    banners name them ("Let's make a party for Miso!", "A balloon for
    Miso's party!") and so does the end card ("Happy party, Miso!", the
    page's `Balloon.onParty`).
  - **A new mix of colours, and a new ring order:** five of seven colours
    a round (`PALETTE`: red, yellow, green, blue, purple, and now pink and
    teal; never orange), the one red sprite recoloured on the phone as
    before, and the five rings of the garland fill in a new order.
  - **The last two rings sway gently** side to side (`SWAY` 0.05 of the
    width each way, about six seconds there and back), and hold still where
    they are from the first miss and while the help word's power lasts, as
    Rocket Blast's last planet does. A balloon is tied where its ring was.
    A ring at its biggest is kept on screen (`placeGoal`).
  - **Echo explains each step once a visit** (`told`, never reset by a new
    balloon or Play again): "Tap the pump" and "Now pull" are said once, not
    for every balloon. **A line asked for while Echo is still talking waits
    for the one before** (Peekaboo's line queue) and is said only if it is
    still true then; one that is not is saved for the next time it is (14
    Nov 2026: a child who filled the balloon while Echo was still explaining
    the pump never heard "Now pull" that visit, because SayPlay says nothing
    over a voice already speaking).
  - **Travis's to change:** the buddies, the colours, the sway's size and
    speed, the banner and end card words. **For Rachel:** nothing a child
    says changes; Echo says his three directions once a visit.
  `balloonpartytest` plays it (parts `rebuild`, `main`, `struggle`, `help`,
  `fit`).
- **The voice-line list is in the battery since 9 Nov 2026**
  (`voicedoctest` in `run-all`): `VOICE_SCRIPT.md` lists every line Echo can
  say with where it is said, so a change that moves such a line must run
  `node tools/voicedoc.mjs --write` and commit the list. The checker had
  been unable to read the six round games' sound-power line since 5 Nov
  2026 (a code comment inside that one-line script), unseen because it was
  out of the battery; the comment is now an HTML comment above it.

**Coming soon games are hidden** (Travis, 19 Oct 2026, "yes", to a funnel
expert's review: eighteen greyed cards cluttered Home and pushed parents
away). Home draws no parked game at all: no card, no "Coming soon" label, no
grey slot, on any shelf, in Today's picks, the daily adventure card or the
level sheet. A parked game's card comes back by itself the day its
`comingSoon` comes off. A typed address to one still bounces home with
"<Game> is coming soon" (and a `comingOn` day still labels that note). The
shelves count cards, never names (`crafted-home.css`), and both shelves
follow one rule (since 23 Oct 2026; the little kids' shelf was all wide rows
before): on a phone two to a row, the last card of an odd count a wide row;
on an iPad three to a row, one card left over a wide row and two sharing it.
`activitytest` and `sayplaytest` pin it. The paragraph just below is the
history before it.

**Every unfinished game says "Coming soon", with no day** (Travis, 15 Oct
2026: "put coming soon", the day before the first three were due). From 30
Sep to 15 Oct each parked game carried a day (`comingOn`; from 9 Oct three
games a Friday, 16 Oct to 20 Nov), and Home said "Coming Oct 16" until that
day. Now no parked game carries one: every card says "Coming soon", and each
shelf's parked games sit in catalog order. Bubble Pop, Soccer Goal and Dino
Dig came back early and are open. The day support stays, as the bookshelf
keeps `opens`: `comingOn: "2026-11-06"` on one game's line shows "Coming Nov
6" until that day on the family's calendar, then "Coming soon" again, and
sorts it first on its row. **A day is a label, never a switch:** `gameAccess`
never reads it, and only taking `comingSoon` off (after Travis has played the
rebuilt game) opens one. Putting days back is Travis's call. `activitytest`
pins that no parked game carries a day, the labels, the order, and that the
support still works.

**Hoops is the first one back, rebuilt to be played** (Travis, 26 Sep 2026:
"yes build hoops", to the plan: the hoop slides slowly side to side; say the
word and get a basketball; swipe it up to shoot; a miss bounces off and you
shoot again; eight words, eight baskets). `public/hoops.js` draws the court
on a canvas and flies the ball; `public/arcade-hoops.html` is written by
hand (the generator no longer makes it), and every word turn, the mic and
its quiet rules stay `sayplay.js`'s. What it keeps:
- **The word earns the ball; the finger shoots it.** No ball before the
  word, a swipe (or a tap) with no ball does nothing, and a miss never costs
  a word: the ball comes back. The step, and the dot, count on the basket.
  This is the engine's **play game** hook (`game.play`: `init`, `onWord`,
  `pause`, `resume`, `reset`, `finale`, calling back `api.done()`), so the
  next rebuilt game can use it too.
- **Every ball ends in a basket.** A swipe toward the hoop (where the child
  sees it; the ball is sent where it will be) with about the right strength
  goes in. After one miss the hoop slows and the window widens; after two it
  stops, glows, and an arrow points the way; from the third, any swipe up
  goes in. The hoop is still for the first two baskets and holds still while
  a word is said and while a basket is cheered.
- **Its sounds go through the engine** (`game.sounds`: swish, whoosh, clank,
  bounce, made on the phone), so each waits for a closed mic like a chime.
- **Nothing is practice data**, as in every Say & Play game.
Its gym wall, ball and (since 4 Oct 2026) backboard are painted
(`public/assets/crafted/game/`); the rim, net and floor stay drawn.
Its Home card, `public/assets/games/hoops.webp`, is a frame of the court
itself; its `PLAYED` entry in `tools/gameart/games.mjs` makes
`tools/gameart/cards.mjs` point `sp-hoops` at it and never draw a card over it.

**Soccer Goal is the second one back** (Travis, 1 Oct 2026: "go finish
soccer"), on the same play-game hook: `public/soccer.js` draws a little
stadium and flies the ball; `public/arcade-soccer.html` is written by hand.
Say the word and a ball rolls to the spot; swipe up to kick it past Bo, the
bear in goal, who slides along the goal line. Where the swipe points is where
the ball goes. What it keeps, as Hoops does:
- **The word earns the ball; the finger kicks it.** No ball before the word,
  a tap is not a kick, and a save or a wide kick never costs a word: the ball
  rolls back. The step counts on the goal.
- **Every ball ends in a goal.** Bo stands to one side for the first two
  balls (straight up scores), then slides from post to post. A kick just
  past a post is pulled in. After one miss he slows and reaches less, and the
  pull reaches further; after two he dozes off by one post, the open side glows and an arrow points
  to it; from the third, any swipe up goes in while he dives the wrong way.
  A really hard flick can go over the bar; a soft one still rolls in.
- **Its sounds** (kick, net, save, bounce, whoosh, roll) go through the
  engine, and **nothing is practice data**.
Home's wide card is the painted one (`public/assets/crafted/home-soccer.webp`,
from main's covers, 1 Oct 2026), and the website tile is cut from it; the
sticker is still a frame of the pitch (`public/assets/games/soccer.webp`,
through `PLAYED`), and painted art drops in at that name. Inside the game the stadium, Bo and the ball are
painted (4 Oct 2026, `tools/art/game-sprites.json`, cut to
`public/assets/crafted/game/soccer-*.webp`); the pitch, goal and net stay
drawn, because they move and carry the perspective. On Home the sixteen
big-kid games fill eight even rows of two on a phone (since the eighteen
rebuilt games opened on 22 Oct 2026), so no big-kid card is full-width there. `sayplaytest` plays a
whole game.

**Dino Dig is the third one back** (Travis, 1 Oct 2026: "go to the next game"),
on the same hook: `public/dino.js` draws a cliff with a dinosaur skeleton's
outline and a sand pit below it; `public/arcade-dino.html` is written by hand.
Say the word and a brush comes out; rub the sand in the pit with a finger to
uncover the bone; once most of it shows it pops out and flies onto the
skeleton. Eight words, eight bones, then the dinosaur's body fills in and it
roars. What it keeps:
- **The word earns the brush; the finger digs.** Rubbing before the word moves
  no sand, a tap alone digs up nothing, and the step counts when the bone lands.
- **Every bone comes out.** The brush is wide; after about four seconds the
  bone's spot glows, and after about eight, rubbing anywhere in the pit wears
  the sand over the bone away. It never digs by itself: the help needs a
  rubbing finger.
- **Its sounds** (brush, pop, whoosh, clack, roar) go through the engine, and
  **nothing is practice data**.
Home's wide card is the painted one (`public/assets/crafted/home-dino.webp`,
from main's covers), and the website tile is cut from it; the sticker is still
a frame of the woken dinosaur (`public/assets/games/dino.webp`), replaced by
painted art at that name. `sayplaytest` plays a whole dig.

**Dino Dig has four dinosaurs** (Travis, 1 Oct 2026: "i want to build different
types of dinosaurs to look for not just one"): T. rex, Triceratops,
Stegosaurus, Brontosaurus, dug in that order, a new one each finished round,
round again after the last. Each has its own skeleton outline, its own eight
bones and places in the pit, and its own body and colour when it wakes (data in
`DINOS` in `dino.js`, drawn from one small kit). Since 4 Oct 2026 the dig
site, the sand, the earth and each woken dinosaur are painted (`ART`,
`public/assets/crafted/game/dino-*.webp`); a painted dinosaur is fitted to its
skeleton's outline and its bones fade as it wakes, since a painting never
lines up bone for bone. The skeleton, its outline and the bones stay drawn.
The round is the child's (`sona.dino.v1`, one of `PER_KID`, kept by the page
through `Sona.kkey`; `dino.js` never touches storage): a brother or sister
starts at the T. rex, and one left half dug waits, from its first bone. The
start card shows the one to look for as a dashed outline ("Today: T. rex"),
the end card says "You found a T. rex!", and both show the row of four, found
ones filled in. **No count is ever shown** ("2 of 4" would read as a grade).
A collection, never practice data. `tests/dinotest.mjs` digs all four.

**The word is said two times** (Travis, 1 Oct 2026: "ask them to say it two
times. and if they say it once to have it say '1 more time'"). In the Say &
Play word games (`sayplay.js`: Hoops, Soccer Goal, Dino Dig and the parked
ones) a turn needs two sayings (the daily story's games three since 23 Oct
2026: `Sona.STORY_SAY_TIMES`, see "Daily story (STORY1)"; with three the
first saying shows "2 more times!"). It is one setting a game, `game.sayTimes`, and
two unless the game's page says otherwise. **Bubble Pop asks once**
(`sayTimes: 1` in `arcade-bubbles.html`): it is the littles' game, built on
main to be said once, and whether a three-year-old should say a word twice is
Rachel's call, so it stays at one until she says. With one there are no dots,
no "Say it 2 times" and no "1 more time!": one saying earns the bubbles, one
rep. `sayplaytest` pins which game asks how many times. With two:
- **Echo still says the word alone** ("Say... rabbit."). Hoops, Soccer Goal
  and Dino Dig first say a separate instruction: "Say each word two times
  to get a ball" (a brush in Dino Dig). It plays once per visit, before the
  first isolated word, never between the first and second saying. The start
  card and the two dots also explain it. Interrupted instructions cancel
  with the existing audio generation and replay before a resumed target.
- **Words that fit the game** are selected from existing painted bank
  entries (`GAME_WORDS`/`gameWords`), before a vowel with no blend, at turns
  1, 4 and 7 when available, without repeating a themed word. Other turns
  use the words of the place in a word the child practises (`Sona.playWords`;
  every theme is start-of-word, so themes come only at the start of a word,
  see "Word positions and the practice steps"). Named clinician homework always
  overrides themes. No new word, speech gate or practice outcome is added.
  `soundmarktest`, `soundmap`, `hwtest` and `sayplaytest` check the words,
  artwork and precedence; Rachel reviews the exact table in the PR.
- **The first saying only paints**: its dot is ticked and "1 more time!" shows
  in the same frame, with no voice and no chime, because the mic is still open.
  Only the second saying earns the move.
- **One word is one saying.** The second counts only after 200 ms under the
  loudness bar (`GAP_MS`) and never sooner than 450 ms after the first
  (`APART_MS`): "rock...et" has a hard stop in its middle.
- **A saying already heard belongs to the word**: the mic button, "Hear it" and
  a pause keep it. After one saying and 12 quiet seconds the mic closes and
  says "1 more time! Tap the mic". Silence never earns the move.
- **During play the word panel claims nothing** (5 Nov 2026, from the game
  audit). "Hear it" shows only while the word is asked (the turn and the "Tap
  the mic" nudge), hidden but keeping its place everywhere else, where it did
  nothing. In a play game (Hoops, Soccer Goal, Dino Dig) the heard word only
  earns the move, so the line beside "Swipe up to shoot!" praises the talking
  ("I heard you!", "Great talking!", "Nice talking!"), never a result ("You
  did it!" read as if the shot had gone in); the game says the result once
  the move is made. Those three lines are Rachel's to change.
- **Each saying heard is one rep** on the week's count (two a word); still
  never practice data. Whether two is right, whether the littles should say it
  twice too (Bubble Pop asks once; the other ten ages 3-4 games and Peekaboo
  ask twice as built), whether Echo should model the word again before the
  second, and whether both count as reps are Rachel's calls. **They opened
  asking twice on 22 Oct 2026, before she answered** (Travis: "turn on all 18
  games"); her answer is one setting a game (`sayTimes: 1`, as Bubble Pop's).
- **The wait a child feels is before the mic can hear, not after the word**
  (Echo's word, 250 ms of quiet, the mic opening, and on a game's first word
  450 ms to measure the room). Each is a guard: do not shorten them.

**Bubble Pop is rebuilt to be played** (Travis, 1 Oct 2026: "more like the
feed echo vibe ... we want to have more bubbles to pop", then "yeah B", the
plan called "Say it, and Echo blows bubbles"). It was one bubble at a time,
five taps a round, and a child never had to say anything. Now, for ages 3-4:
Echo holds a bubble wand; say the word and Echo blows six to eight bubbles;
pop them all; the gold one has the word's picture inside and drops it into
the basket; five words fill the basket, then Echo floats up inside one giant
bubble, and popping it ends the round (about 37 pops, where there were 5).
`public/bubbles.js` draws the sky on a canvas; `public/arcade-bubbles.html` is
written by hand; the word turn, the mic and its quiet rules are `sayplay.js`'s,
on the same play-game hook as Hoops. What it keeps:
- **The word blows the bubbles; the finger pops them.** No bubble before the
  word, so a tap on the empty sky pops nothing, and the step counts only when
  every bubble is popped and the picture is in the basket. A finger dragged
  across the sky pops what it crosses.
- **Every round ends.** Bubbles bob in place and never float away; a touch
  near one counts; left alone for about eight seconds the ones left glow and
  take a wider touch; after about fifteen, a touch anywhere pops the nearest,
  and once that help is on it stays on for that word (a beat between pops, so
  one dragged finger cannot empty the sky). A bubble never pops by itself. The
  giant one is the fifth step: the end card waits for its pop, and after six
  seconds a touch anywhere pops it.
- **One picture, not three.** The plan said "three picture cards, like Feed
  Echo's choices"; the child never picks a card here, so the two extra ones
  had no job. The asked word's picture is in the word panel, inside the gold
  bubble, then in the basket.
- **It is NOT a catalog `say` game.** It stays on the little kids' shelf with
  its own Home card, and stays in their old five-round adventure
  (`charge.html?daily=1`): the page banks a finished round and sends the end
  card's button back to it, as Feed Echo does. Adding `say: true` would list
  it twice on Home and point its sticker at one that does not exist.
- **In the iPhone app the pops are media**, as Piano Tiles' notes are: each
  sound is built once on the phone and played as a media element, because a
  pop comes seconds after the mic closes, when an iPhone plays Web Audio as a
  quiet phone call (and not at all with the ringer off). A browser keeps Web
  Audio. How loud they are on a real phone is `MEDIA_PEAK` in the page: it was
  set without a phone to listen on. A muted Sona (volume 0) plays none.
- **Its sky, wand, bubble and basket are painted** (4 Oct 2026,
  `public/assets/crafted/game/bubbles-*.webp`; the basket is
  `crafted-bubbles.css`'s background); the word pictures are Feed Echo's.
- **Nothing is practice data**; each heard word is one rep on the week's
  count, a pop is nothing. **For Rachel:** the ask is the engine's "Say...
  <word>." with words of the place in the word the child practises (see
  "Word positions and the practice steps"), and "heard" is a voice of the
  right broad kind, exactly as in Hoops.
`simple-play.js` now runs only its test fixture (Peekaboo moved to
`sayplay.js` on 16 Oct 2026), and the old engine's tests stay on it. `bubblestest` (its own suite: the three other played games already fill
most of a suite's five minutes) plays a whole round, the smallest phone, the
app's sounds, a slow microphone and a page hidden at the wrong moment.
**That last one was an engine bug every played game had:** a page hidden in
the quarter second after a move finished came back to no next word and no way
on. `sayplay.js` now calls that moment `step`, which `resume()` reads as "the
next word".

**Arcade lives and a real ending** (Travis, 4 Oct 2026, in the 5 Oct handoff:
"They need to be able to actually die or lose in the game ... say their target
sound to get a new life ... start easier and get progressively a little trickier").
This replaces the five round games' earlier promise of an automatic win. It
changes finger play, never what passes the speech check:
- Fruit Slice, Piano Tiles, Block Stacker, Sound Sprint, Flappy Glide and Rise
  Up start with three hearts. A real gameplay miss costs one. No miss opens the
  between-round say-it card. At zero hearts the round ends on a kind card,
  with Play again and Back home; it does not claim the finale was completed.
  A retry goes through the existing five-tries practice page.
- One accepted sound-power turn restores one heart, up to three, as well as
  earning that game's power. Tapping Echo, silence, an unrelated word and a
  cancelled ask restore nothing and count no rep. The Apple isolation verdict
  and the existing sound-shape fallback are unchanged. A heard power is one
  game rep; a heart or gameplay miss is never speech practice data.
- No heart is lost while Echo asks or listens, while the earned power is on,
  in a finale, or on a hidden page. Nearby misses are protected from emptying
  all three hearts at once. Losing a heart brings the next ask forward by
  about 1.5 seconds of eligible play, while respecting the longer quiet
  back-off after two unanswered asks; it never opens an always-on microphone.
- Echo explains the reward before the recorded sound and Go! The ordinary
  and heart-restoring reasons are each spoken once per visit, only marked
  said after a line finishes. Both download as the page loads. A slow or
  failed voice uses the existing bounded fallback, so play never freezes.
- The pace starts at the existing easy speed and rises within a capped range;
  a miss eases it. The sound power still slows motion to 55%. Exact pacing,
  grace windows and the heart lines are play defaults for Travis to hear and
  play on his phone. Rachel should review the frequency and wording of asks,
  and the effect on children the phone hears poorly.

**A new life only on a loss** (Travis, 8 Oct 2026: "lets only have the kiddo
say the sound to get a new life if they die or lose. it kept popping up in
piano tiles too much ... during the game they only say the sound to make the
game easier or slower ... i still want them to say the sound beforehand to
charge up"). This replaces two lines above and in "Echo asks, then listens":
a heard sound power no longer gives a heart back, and a lost heart no longer
brings Echo's next ask forward (that was what made him ask so often). In all
six round games (Rise Up since 14 Oct 2026):
- **Mid-round, Echo's ask earns the power only** (slow keys, Super Slice, the
  slow help), on its own clock: about six seconds in, then every 20 seconds
  of play, 40 after two quiet asks. He never mentions a heart mid-round.
- **At the last heart the round stops on the say-it card:** "Say “rrrr” for a
  new life!", three empty hearts, Echo's "For a new life, say", Rachel's
  take, "Go!", then the mic. Heard: all three hearts are back and play goes
  on from where it stopped (one rep, as any card; no confetti; it does not
  use up a between-round card). "I'm done playing", or a phone with no
  microphone: the kind end card, as before. Silence brings nothing back: the
  card waits. A child can earn a new life as often as they lose.
- **The charge-up is unchanged:** the "Say it 5 times" page still comes
  before every game, and the cards between rounds are as they were.
- One copy, `lifeOrEnd()` / `lifeTaken()` in `arcade-speech-help.js`. The
  line is fetched once a heart is gone, not at page load. All three hearts
  back (not one) and no limit on new lives are defaults Travis did not pick.
  **Rachel's to rule on:** a child who keeps losing is asked for the bare
  sound each time, and a child the phone hears poorly cannot get back in.
`tilestest`, `slicetest`, `stacktest`, `runtest`, `glidetest`, `risetest` play
the card; `arcadespeechhelptest` that a lost heart moves nothing and a power
gives none.

**The clinical success rule below still applies to speech-practice rounds:**
step the target down rather than end on failed speech. An arcade round may
end because of finger play; that is not a grade of the child's sound.

**Fruit Slice is a round now** (Travis, 27 Sep 2026, yes to: "three waves of
fruit, then one giant watermelon to finish. It always ends in a win. Missing is
OK... The talking moves to between waves"). The six first games are being made
solid one at a time, and this is the first:
- **A wave ends** when its fruit are sliced (6, 8, then 10; a golden fruit
  counts three) or after 45 seconds of play, whatever the count.
- **A missed ordinary fruit costs a heart** during active play, outside an
  ask or earned Super Slice, and only once the child has sliced their first
  fruit of the round (audit 13 Nov 2026: a child who had not touched the
  screen lost all three hearts in about 7.5 seconds). Until then a drawn
  fingertip swipes across a fruit in the air (`drawSwipeHint`). Misses ease the pace; Super Slice extras cost
  nothing. The board keeps moving until the last heart is gone.
- **The say-it card shows only between waves** ("Say “rrrr” for wave 2!";
  for a child on R it may ask a syllable or a short word, see "Games ask for
  more than the sound"), never after a miss. Its listening and quiet rules are the ones every arcade
  card shares (`micquietgamestest`); `crash()` is kept as the card's old name
  because those suites open it through it.
- **The fruit are thrown from the stand** at the bottom of the screen. The first
  five are the five the "Say it 5 times" page filled, in its order, and on that
  page each heard try now drops its fruit onto the counter.
- **Reaching the end of wave 3 opens the giant watermelon:** five swipes
  across it and it bursts. Its finale costs no hearts; a round that runs out
  earlier ends without claiming that win.
`tests/slicetest.mjs` plays a whole round.
The market has more open sky, with a smaller fox and Echo behind a low counter.

**Block Stacker is the same round, as a tower** (27 Sep 2026): it stands on the
five blocks the "Say it 5 times" page built; three floors of 5, 6 and 7 go on
top, with the say-it card between floors ("Say “rrrr” for floor 2!"). A missed
block tumbles off and a fresh one slides in, slower (and after two misses the
landing zone widens); a close drop snaps into place; no block is ever narrower
than 60% of the first (the old tower cut kids down to a sliver, and the card
handed the sliver back); a golden block makes the tower full width again. A
rocket on the top ends it: any tap launches it, and it goes by itself after a
few seconds. `tests/stacktest.mjs` plays a whole round.

**Piano Tiles is the same round, as songs** (27 Sep 2026): Twinkle Twinkle,
Mary Had a Little Lamb and Row, Row, Row Your Boat, each tile one note of the
tune in a lane by pitch, so tapping the tiles plays the song; the say-it card
between songs; then Ode to Joy as a grand finale whose tiles all wait on the
keys, so reaching it ends in a win. A tile that slips by costs a heart
outside an ask or earned slow keys; remaining tiles get a safe landing after
a miss so one fumble cannot empty the hearts. The first three tiles wait
on the keys until tapped; and a tile takes the song's fall time on every
screen (it was 2.2 s on a small iPhone and 0.5 s on a big iPad). One tap, one
note: `micquietgamestest` pins it: sound on plays at the one normal level, muted is silent.
**The notes are the music, and in the iPhone app they are media** (Travis, 1
Oct 2026: "there's no music with the tiles game. We want it to like play
little songs while you're playing"). Each tile was a thin beep through Web
Audio, which an iPhone's ring/silent switch silences and which a page that has
had the mic open plays as a quiet phone call, so on the phone the songs were
not there. Each note is now a piano note built on the phone (0.55 s, so the
mic's quiet window still holds), and the app plays it as a media element, one
kept per key, with the level in the samples (`MEDIA_PEAK`: an iPhone gives a
media element no volume). A refused element falls back to Web Audio, never to
silence. A browser keeps Web Audio at the level it had, so iPhone Safari with
the ringer off is still silent. The loudness in the app was set without a
phone to listen on: it is that one number.
`tests/tilestest.mjs` plays a whole round.
The painted notes are wide, rounded tiles that fill most of each lane.

**Every sound is Rachel's own voice** (Travis, 1 Oct 2026, of the L on Fruit
Slice's practice page: "it said the weirdest sound. But it didn't say the
actual one ... we need to either insert her voice right there or re-record";
R went first that morning, "use number 4"). The one-take sound that plays in
the letter's place ("…and make your [lll] sound, five times."), on every
say-it card and in every sound power (`/coach/say-echo/<S>-sound.wav`) is cut
by `tools/soundclips.mjs` from her July recordings in `/coach/say/`: her short
demo of the sound where it is clean, else the same sound inside her whole July
line ("… — p! p! p!"), whose room noise is 20–30 dB lower. They used to be her
takes re-voiced into Echo's voice, and the voice changer bent the very cue a
child copies: her L became an "ee", her R moved toward W (the "wabbit" error),
her N and Z took a vowel's shape and Z lost its hiss; v4 Turbo's F (used for
the voiceless sounds) came out voiced. All 19 now come from her, R still the
take Travis picked, levelled to Echo's words to the ear. `storytest` holds
every take to her recordings and checks each still sounds like its sound:
voiced sounds voiced, hisses hissing, the L not an "ee". A new take is a new
window in the tool's `TAKES`, read off a spectrogram; which take is the model
is Rachel's call. Piano Tiles plays the same one take (it played the
three-take re-voiced demo). Her whole lines stay re-voiced: practice plays
one only when the voice service is down.

**Piano slow keys** (Travis, 28 Sep 2026: “inside the game ... they say the sound to slow down the keys”). Since 3 Oct 2026 Echo asks for it by himself mid-song, and the song keeps going while he asks and listens (see "Echo asks, then listens"); a tap on Echo still asks at once. Its notes are silent from his first word until the mic closes. A voiced, family-checked attempt earns eight active gameplay seconds at 55% speed, including the arrival of new tiles. Native Apple recognition, when available, uses the existing isolation verdict to reject a clear unrelated word; unknown keeps the existing sound-shape fallback. Tapping, silence and timeout earn nothing. No ask in the Ode to Joy finale. Both microphone owners must close before music or navigation resumes. The between-song prompts remain. These in-game attempts are play, not SLP practice data. It runs on the shared helper (`arcade-speech-help.js`) since that day; `tests/tilesspeechtest.mjs` checks the mechanic and interruption cleanup.

**Sound-powered help across live games** (28 Sep 2026): Fruit Slice slows fruit motion and spawning, Block Stacker slows the moving block, Sound Sprint slows its course and progress, Flappy Glide slows hedges and their arrival while preserving balloon control, and Rise Up slows its falling blocks, its climb and its breeze, never the shield. Each uses `arcade-speech-help.js`/`.css`: Echo asks (by himself since 3 Oct 2026, see "Echo asks, then listens"; a tap still asks at once), the child hears the existing target recording, then a qualifying attempt earns eight active seconds at 55% speed. The scene keeps going during speech; only its sounds hold. Between-round prompts remain. Permission/native cleanup completes before resuming audio or navigating. No gameplay attempts enter practice records. Hoops already requires a word to earn each shot. `arcadespeechhelptest` drives the four new helpers. Books and parked games are outside this change.

**Echo asks, then listens: nobody taps for a sound power** (Travis, 3 Oct
2026: "I don't want them to have to tap echo to then say the sound ... I want
them to be able to just be playing the game and at any given point say the
sound to slow the game ... have 11 Labs voice maybe say that like mid game").
All six round games (Fruit Slice, Piano Tiles, Block Stacker, Sound Sprint,
Flappy Glide, Rise Up), from one copy in `arcade-speech-help.js`:
- **Echo asks by himself, mid-round:** all six pages first ask after about
  six seconds of play (`SLOW_HELP.first`); the shared fallback remains ten. Later asks wait 20 seconds of eligible
  play (`SLOW_ASK`), with a heart loss bringing the next forward by 1.5
  seconds. The first ask for each distinct reason in a visit is the game's
  line ("Super Slice! Say", "To slow the keys, say", or its heart reason),
  then Rachel's one take, then "Go!"; later asks for that same reason are her
  take and "Go!". Each reason is preloaded through `SayIt.line`. It is the
  say-it card's voice (`SayIt.voice`, through its `ask` hook): media in the
  app, Web Audio on the website, the mic only after "Go!" and its tail.
- **Never an ask the leg's end would cut off** (5 Nov 2026, from the game
  audit: Echo began, the wave or stretch ended under him, and the card asked
  again two seconds later). A due ask starts only with at least 5 s of the
  leg left (7 s before his first line of the visit); otherwise it waits and
  the leg's own card asks. Each page tells the helper how much is left
  (`SLOW_HELP.left`: exact in Sound Sprint and Rise Up, estimated from the
  leg's pace in the other four). The 5 s and 7 s are play defaults for
  Travis to feel on a phone.
- **The game keeps going.** Nothing holds, dims or waits, and the game's
  banners still show; Echo's button breathes while he asks and listens. Only
  the game's own sounds (its chimes, Piano Tiles' notes) stop, from his first
  word until the mic has closed, so nothing plays over him or into the mic.
- **He listens 8 seconds** (`SLOW_ASK.listen`). One heard sound earns the
  power at once, exactly as before (Super Slice ten seconds, the others eight
  at 55%), restores one missing heart up to three, and is one rep. Nothing
  heard: the mic closes quietly and play goes on. Two quiet asks in a row and the next waits 40 seconds
  (`SLOW_ASK.quiet`), so a child who isn't playing along isn't asked every
  20 seconds; a heard one goes back to 20.
- **Play time only.** No ask during a say-it card, a break, a finale, while
  the power is on, on a hidden page, or once the phone has refused the mic
  (then not again that visit). A round that ends while he asks ends his turn
  first, and that turn is not counted as a quiet one.
- **A tap on Echo still asks at once**, the same way: a shortcut, never
  needed. "Keep playing" is gone: there is nothing to cancel.
- **What Travis chose, and its cost.** A mic left open the whole game would
  make an iPhone play everything like a phone call (quieter, the side buttons
  moving call volume), so he chose this over that. The cost is about eleven
  quiet seconds (his ask and his listening) in every half minute or so of
  play: no swish, no piano notes. The timings are the numbers in `SLOW_ASK`,
  plus each page's earlier first ask.
- **Rachel's to rule on:** a child is now asked for the bare sound about
  every 20 seconds inside these games, on top of the cards between rounds;
  whether that is too often, and whether "Go!" belongs there. What counts is
  unchanged ("a voice of the right kind", Apple's check where it can; "taco"
  and "wow" still fail), and it is still play, never practice data.
`arcadespeechhelptest` plays the ask in all six games, with
`tilesspeechtest`, `superslicetest` and `micquietgamestest`; the six round
suites, `sayitcardtest` and `micquietgamestest` hold it so each plays just its
round (`micquietgamestest` then makes one ask due on purpose).

**Feed Echo needs the word** (Travis, 1 Oct 2026: "all that it does is ask you to click. we need to get the kid to have to say it!"). "Let's play" starts the round (so the first ask is heard on an iPhone), and a grown-up says yes to the mic first, the Say & Play way; "Not now" goes home, because Echo needs to hear the word to eat. Each turn the pictures wait, locked, until a voice burst of the right broad sound family is heard ("Echo heard you!", never "correct"); then the asked picture glows and a tap feeds it. A tap before the word wobbles and says "Say it first!"; silence never unlocks anything: after 8 seconds the mic closes and a mic button waits, which says the word again and listens again. The mic now opens straight after Echo's ask (and, since 2 Oct 2026, his "Go!"): it used to wait for `navigator.permissions` to say "granted", which the iPhone app's web view does not reliably say, so on the phone it never listened; a permissions question that has not answered within a second now means "ask the grown-up" (Say & Play too), never a Let's play that does nothing. Still play, never practice data: one rep per heard word. `feedtest` and `micquietgamestest` play it.

**Echo says the say-it card out loud, and "Go!" hands over the turn** (Travis,
2 Oct 2026: "when a game will pause and ask them to say the target sound, I
want the 11 Labs voice to say out loud ... to keep playing ... Most of these
kids can't read", and "i also wanna try to have the 11 labs voice say
"Go!""). Only Fruit Slice spoke its card; now all six round games do, from
one copy, `public/arcade-sayit.js` (`SayIt.voice`): "To keep playing, say",
Rachel's one take of the sound, then "Go!", and only then the mic, 250 ms
after his last word (`VOICE_TAIL_MS`, the tail every listening page keeps),
never into a sound. It can never look frozen: the two lines are asked for as
the page loads and kept in the phone's voice cache; a line still on its way
gets 2.5 s, a media element that never starts 4 s, her take 3 s, then the card
goes on without it; on the website the lines play through the page's own Web
Audio (a browser refuses an `<audio>` started between rounds), in the app as
media; a mic the phone has refused gets no ask at all. Fruit Slice's cards
that ask a syllable or a word (see "Games ask for more than the sound") say
Echo's one line for it in place of the first two, through the helper's
`ask` hook, then "Go!"; its step-back says "I have an idea. Let's try this
one.", her take, then "Go!". "Go!" also follows
every ask that hands a child the turn: the practice page's prompt, a tap on
Echo, the turtle and its two retry lines ("… five times. Go!", joined on as
one clip after the words, so the quiet before the mic still starts at its
end), every Say & Play word (Bubble Pop, Hoops, Soccer Goal, Dino Dig) and
Feed Echo's ask. Not the books (their ask is pinned); Peekaboo, open since 22
Oct 2026, asks through `sayplay.js` like the other Say & Play games.
"Go!" is ONE clip, `Sona.goClip`: this page's copy or the phone's saved one,
asked for on its own so every saved ask stays valid, never a wait on the
network after a visit's first ask (that one waits `GO_WAIT_MS`, 1.5 s, at
most), and never the browser's robot voice (no clip, no "Go!"). Known and
kept: the mic opens after "Go!", so a child who answers the instant they hear
it can be talking before the mic listens (`micquietgamestest` pins that a
word said over "Go!" is not heard; on the practice page the next of their
five tries is). The 24 Sep 2026 calm rule took "Go!" out for sounding jumpy;
it is back as Travis's try, and whether it stays is his ear and Rachel's
call (a turn cue): taking it out is one line in each place. What counts as
the child is unchanged by any of this. `sayitcardtest` plays the card in all
six games, `voicetest3`, `chargepacingtest`, `sayplaytest`, `feedtest`,
`micquietgamestest` and `iphonepolishtest` the "Go!".

**Hearing a child from further away: paused, numbers first** (Travis, 2 Oct
2026: "I have to say the word super close to the phone or else it won't seem
to hear it ... Sock.", then, about 13 hours of helper work later, stop and
ship only the safe parts). Every bar is as it was. What the work found: every
way of hearing a quieter voice also let quieter noise count (a fan, a tap or
shower, a clap, a machine's hum, Echo's own ring after "Go!"), because the
web pages hear loudness and rough sound shape only. A likely cause, still
unchecked on a phone, is not a bar at all: in the iPhone app, Apple's
listening check (SonaSpeech) sets the audio session to `.measurement` mode,
which turns off the phone's automatic gain (`SPEECH_PLUGIN.md` lists the
audio session as the known risk; a fix there needs an App Store build). So
measure before changing anything: say "sock" at arm's length on speaksona.com in
Safari, then in the app, then in the app with Speech Recognition off for Sona
(iPhone Settings, Privacy & Security; quit the app first). **The mic numbers**
show what the phone hears: five quick taps on "Account" in Settings (behind
the grown-ups check, because the app keeps its own storage) switch on a box
at the top of the practice page with the level now, the loudest moment of the
last two seconds, the bar, the room, each sound that cleared the bar (how loud,
counted or not), the frame rate and what the phone says it does to the mic.
It changes nothing that counts, never takes a tap, and nothing it shows is
saved or sent (`micquietpracticetest`, `familynavtest`).

**Super Slice: Fruit Slice's sound power** (Travis, 29 Sep 2026: "give them an
option to say the sound to slow the game down ... they go into some frenzy
mode or easy mode or beast mode when they say their target sounds ... one at
a time", then "1 time to get it slow mode is fine ... or just to say it and
hold"). Fruit Slice's help became a mode a child wants to earn, and the other
games copy it one at a time:
- **Echo asks mid-wave and the child says the sound once**, quick or held
  (since 3 Oct 2026 nobody taps: see "Echo asks, then listens"; a tap on
  him still asks at once). The fruit keep flying; the page's own sounds stop
  while he asks and listens (the mic may only open while nothing plays). The
  first ask in a visit Echo says "Super Slice! Say", then one take of
  Rachel's recorded sound (`{SND}-sound.wav`, as the say-it card does), then
  "Go!"; later asks play only the sound and "Go!". A heard try shows "Got
  it!" and ends the turn after the 550 ms Apple's recognizer gets. Silence
  and (on the iPhone) a clearly different word earn nothing. **"wow" for "rrrr" does not count**
  (Travis, 29 Sep 2026: "no wow should not count"): `hearVerdict` keeps
  failing it.
- **Ten seconds of Super Slice:** the fruit slow to 55%, the stand throws
  five at once (one golden), every toss after is two or three (it outranks
  the two-miss help), the swipe becomes a wide rainbow blade (it slices 34 px
  past a fruit's edge, not 16), and the screen edge glows gold. Its fruit are
  extras: they add to the row of fruit but never to the wave, and nothing
  dropped while it lasts breaks the row (see "Beat Your Best"). Time left
  when a wave ends waits through the break and carries into the next wave
  (a wave can still end while it is on: its 45 seconds, or the last ordinary
  fruit in the air); the giant watermelon ends it.
- **Every earned turn is a rep** on the week's count (see "The week's reps");
  still never practice data. The round still ends on the giant watermelon
  whether or not a child ever says a word. The retired names (STAR MODE,
  FRUIT FRENZY, SLOW-MO…) stay banned. `tests/superslicetest.mjs` plays it;
  Block Stacker, Sound Sprint, Flappy Glide and Rise Up keep the eight-second
  slow help (now with the same one-take sound) until each gets its own mode.

**Games ask for more than the sound: Fruit Slice first, R first** (Travis, 1
Oct 2026, by voice: "we need to add back the increase of complexity to the
sounds in the games and start with isolation then ree rah roh then rot. and
maybe have that be something to update in settings"). "Add back": in June the
old speech games asked for the level a child had earned; they were deleted in
August, and since then only the "Say it 5 times" page climbed. Every say-it
card between rounds said the bare sound. What is built is the first slice:
- **One reader, `Sona.gameAsk(sound, card)`** (and `gameTop`). Card 0 is the
  bare sound; cards 1 and 2 are the two cards between rounds. The steps: the
  sound alone ("rrrr"), then **one syllable a card** ("ree", "rah" or "roh",
  moving on one each calendar day, so nothing is stored; never three in a
  breath, which confused children in July), then **a short word** ("rot",
  Travis's word: it is in no word bank and has no picture, so only a text
  card may ask it).
- **How far a child's cards go:** one step past what they have earned on the
  practice page (so a new child gets a syllable on both cards, and the word
  after two clean practice rounds), or past where "Each day's practice starts
  with" starts the day, whichever is higher (a day that starts at words asks
  "rot" on both cards from the first round). (A grown-up could pick the
  cards' step in Settings until 22 Oct 2026; see "The game-card picker is
  gone" below.) Never below what the "Say it 5 times" page just asked: that page hands over
  the step it ended on and its item (`sona.boost.level`, `sona.boost.ask`),
  and a card repeats that syllable or word instead of adding a new target.
- **Two kinds of child never get the harder cards** (`Sona.gameHold` says
  which): **a child aged 2 to 4**, whatever was earned (Home shows a
  four-year-old Fruit Slice too), and **any child while Sona's sound is off**
  (only Echo's voice can model a syllable).
- **Switched on one sound at a time.** `gamecontent.js` holds three lists
  Rachel can read: `GAME_SYL_ON` (today `["R"]`), `GAME_SKIP` (never asked:
  "pee"; "gee", which Echo's voice reads "jee"; the quiet th's "thee", which
  it reads as the loud th) and `GAME_SHORT` (today `R: "rot"`). A sound goes
  into `GAME_SYL_ON` only after someone has **listened** to its lines on a
  phone. A sound that is not in it asks the bare sound exactly as before, so
  nothing changed for any child who is not on R.
- **An SLP's homework wins.** Its own words are the word card's words.
- **Every place in a word has its own cards** (22 Oct 2026, with every word
  position open; see "Word positions and the practice steps"). "ree" is a
  start-of-word R, so it is never asked of a child practising another place.
  That place's syllables are asked only once someone has listened to them in
  the card's one line (`GAME_POS_ON`, today `{ R: [] }`: none); until then the
  cards skip the syllable step: the sound, then a word of that place (the
  practice page's, the homework's, or `GAME_SHORT_AT`: R middle "zero", end
  "car", vocalic "bird", blends "tree"). Mixed asks the start-of-word ones.
- **Fruit Slice's card is the only one that does it.** It shows the ask with
  only the sound's letters orange and says it in ONE line of Echo's own voice
  ("To keep playing, say... ree."), because nothing past the bare sound is
  recorded. **A harder ask is never shown unless Echo says it.** His line
  starts downloading as the wave ends (about 2.6 seconds before the card),
  and the syllable is painted only once the line is in hand, just before it
  plays. Until then the card shows the bare sound; if the line has not come
  about three seconds after the card opens, or will not play, it stays on
  the bare sound and plays Rachel's recording. (The first cut painted "ree"
  and then waited up to seven seconds for a voice.) **A card nobody
  answers** for about eight seconds closes its mic and steps back to the bare
  sound ("I have an idea. Let's try this one.", then her recording), **and
  the next card that round does not climb**: it asks that same syllable or
  word again, never the next step. Echo's power button (Super Slice) still
  asks the bare sound: Travis wanted it quick, and Apple's listener would
  turn away a good "ree" it wrote down as "we".
- **Honest limits.** A card hears only "a voice of the right kind". It cannot
  tell "ree" from "rrrr" or "rot", so harder means what Echo asks, never what
  is checked, and Echo never says "correct". Nothing said in a game moves the
  earned level, and a heard card is exactly one game rep, never practice data.
- **The game-card picker is gone** (Travis, 22 Oct 2026: "simplify settings
  ... get rid of as much as we possibly can"). From 2 to 22 Oct Settings had
  "Between rounds in a game, Echo asks for" (Sona decides · Just the sound ·
  Sound, then syllables · Sound, syllables, word), saved per child as
  `profile.gameLevel`, a ceiling for the cards. Now every child's cards
  follow what they earned, and `getProfile()` drops a saved pick (the parent
  code's way), because a pick nobody can change would hold that child's
  cards at that step for good. **For Rachel:** a child
  aged 5 or more on R whose grown-up had picked "Just the sound" is asked a
  syllable ("ree") on Fruit Slice's cards at once (a new child's cards start
  one step past what they earned, which is a syllable), and one whose
  grown-up picked the word drops to syllables until the word is earned.
  Whether a grown-up should set the cards' step by hand is still her open
  call (below); this build has no control for the cards alone, but "Each
  day's practice starts with" (Settings, the same day) lifts them too, and
  that is hers to know.
- **Not built yet:** the other five round games (Piano Tiles, Block Stacker,
  Sound Sprint, Flappy Glide, Rise Up: Echo says their cards out loud, but
  they ask only the bare sound; each needs Fruit Slice's one line for the
  syllable or word, through the say-it helper's `ask` hook); the other 18 sounds; the
  picture games, which keep whole words. Travis plays Fruit Slice on his phone and
  hears "ree", "rah", "roh" and "rot" before any of that starts.
- **Rachel's calls, built on defaults until she answers:** which syllables
  and in what order; whether "rot" is the word (and the list for the other
  sounds); the pace (syllables from day one, the word once earned, the
  eight-second step back, and whether the card after a step back should
  repeat the same ask, as built, or go lower); Echo's computer voice
  modelling "ree" and "rot" rather than her own recordings; that a card asks
  for "rot" but cannot check it; whether a grown-up may set the step by hand
  (the picker went on 22 Oct 2026 with the Settings simplification; the
  question is still hers);
  what the cards ask under end-of-word homework; and whether a child aged 2
  to 4 should ever be asked a syllable (today: never).
`tests/gameasktest.mjs` holds the reader to these rules; `slicetest`,
`micquietgamestest` and `iphonepolishtest` play the card; `soundmap` pins the
three lists and `kidtest` that Settings has no picker and an old pick is
dropped.

**The week's reps** (Travis, 28-29 Sep 2026). Home's top corner showed today toward the daily goal, and a
tap on it opened the grown-ups check, then Progress, until 23 Oct 2026: it is the gift button's ring now
(FOUND1), with the number in its spoken label, and grown-ups read it on Progress (Grown-ups, then the
Progress tab: "Today: 12 of 30 reps." under the daily goal, "Today: 45 reps. Goal met." past it, every rep
counted, practice, games and books, as the goal counts them); Progress keeps sound practice apart from play. (Settings
kept an eight-week chart and the best week until 22 Oct 2026, when the
Settings simplification took the card out; the rep line and the daily goal
moved to Progress.) One count, `Sona.repWeeks`/`weekReps`:
the practice page's voiced tries (`outcomes().days[].tries`, only days since
tries were counted, 22 Sep 2026) **plus every sound a game asked for and
heard** (`Sona.gameRep`, Travis: "yeah count as reps"): the say-it card
between rounds, Echo's sound powers, each saying of a Hoops, Soccer Goal or
Dino Dig word (two a word), a story game's word (three a word), a Bubble Pop
word (said once), Feed Echo's heard
word and each accepted book key word (one a page).
Game reps live in their own per-child ledger (`sona.gamereps.v1`) and never
enter `outcomes()`, so no pass rate, clinician's note or shared progress
sees them: the hard rule "voice boosts never logged as SLP data" holds. Since
11 Oct 2026 they earn trophies and goal days (TROPHY1), a play currency that
never enters `outcomes()`.
Only a voiced try that passed the game's own check counts, once per ask;
silence never does. **Progress keeps practice apart:** its "tries" and
everything it hands a clinician (the summary, the card, "Free-play games are
not included") are the practice page's alone (`weekReps(offset, sound,
true)`), with a "Plus N said out loud in games and books" line so the week still adds
up to the week's whole count (`Sona.weekReps(0)`). `tests/repweektest.mjs` pins it.


**Sound Sprint is the same round, as a race** (27 Sep 2026): the park, the
beach and the forest, a checkpoint between each with the say-it card ("Say
“rrrr” to run to the beach!"), and a finish line that ends a completed race in a win; three lost hearts
can end it earlier. A rock is a tumble (a second off the road, ten metres back), never the
card; after two tumbles in a stretch the rocks thin out and the road slows.
The child taps the lane they want or swipes (a tap used to count only as the
left or right half of the screen). A golden coin is a coin magnet. The top
bar shows stars and the stretch; **the end card and the child's best count
stars** (5 Nov 2026; it counted metres, a number never on screen, and every
finished race is exactly 570 m, so a best could never go up). A best saved
in metres reads as no best (`BEST_COUNT` in sona.js stamps a changed count
on the record), so the next race is a first best. `tests/runtest.mjs` runs
a whole race.

**Sound Sprint opens on Echo's how-to-play** (Travis, 1 Oct 2026: "when a kid
is about to start playing sound sprint, we want the voice ... to say
instructions ... so that they have instruction on what to do"). A child's
first three races open on a start card: Echo waving, three pictures from the
race itself (the runner in the lanes, a rock and a cactus, a gold coin) and one
teal button, "Let's run!". An iPhone plays nothing on a new page until a tap,
so the tap is the button: Echo says "Tap a lane to move side to side. Dodge
the rocks and the cactus, and grab the gold coins!" (true to the race: there
is no gold star), the button becomes a cream "Skip", and the race starts the
moment he stops. The race is held behind the card (nothing moves, spawns or
counts; both clocks start with the race). Three races, counted per child
(`sona.sprintintro.v1`); a suite that needs the race running seeds it to 3.
The line plays as media inside the tap (`Sona.mediaPCM`), with the browser
voice as the fallback, and never leaves a dead end: sound off starts the race
at once, a voice that never comes starts it within seven seconds, and locking
the phone mid-line stops Echo and keeps the race held. No microphone, no rep,
no practice data. `tests/runtest.mjs` plays all of it.

**Flappy Glide is the same round, as a flight** (27 Sep 2026): three legs of
6, 7 and 8 gaps, a rest on a cloud between each with the say-it card ("Say
“rrrr” to fly on!"), and a fireworks landing for a completed flight; three lost hearts can
end it earlier. The review found it the hardest of the six (a steady tap every
half-second, hedges nearly back to back), so the balloon floats and sinks
slowly (a tap about every second holds it level), the gaps are wider and
further apart, and a hedge is a soft bounce back into the gap, never the card;
after two bumps in a leg the gaps open wider and the hedges slow. Stars in the
gaps can be caught. **Hold-to-rise**, the review's other idea, changes the
control, so it waits for Travis. `tests/glidetest.mjs` flies a whole flight.

**Rise Up is the sixth round game** (Travis, 9 Oct 2026: "lets build the game
rise up", after the hit phone game). A balloon floats up through the garden,
the clouds and the stars; toy blocks fall toward it, and the child drags a
round shield to push them out of the way. `public/rise.js` is the board (the
balloon, the shield, the blocks, their pushes and pictures; it never touches
storage, the mic or a sound) and `public/arcade-rise.html` is the round, its
hearts, the say-it card and the sound power, the way Flappy Glide's page is.
It is entered through its practice page (`/charge.html?game=arcade-rise.html`,
which fills Flappy Glide's balloon), is Premium, and is on the big kids'
shelf (a full-width row on a phone while it was the ninth and last, until the
eighteen rebuilt games opened on 22 Oct 2026). It is **not** in the old
five-game run (`adventure: false`, which `adventureGames()` skips) and not a
Say & Play game; it is day 11 of the daily adventure (QUEST1). What it keeps:
- **The finger only moves the shield, by as much as it moves**, from wherever
  it lands on the screen (an iPad's margins too); the shield never jumps to
  the finger, stays above the balloon so it can never cover it, and can never
  cost a heart: a block it pushed in the last 0.6 seconds bounces off the
  balloon for free. The newest finger down drives it, and a finger held down
  through the say-it card steers again the moment the card closes.
- **A round nobody steers never wins** (review, 9 Oct 2026: a shield left where it
  started kept the balloon safe through the garden and the clouds, and a
  round nobody touched reached the top, thanked for 70 pushes). The shield
  starts beside the balloon, not over it, so left alone it shelters nothing;
  a push is the shield moving INTO a block, and a block that only lands on a
  still shield slides off it, uncounted and with no grace. A round nobody
  touches runs out of hearts in the garden or the clouds; on the new-life
  card "I'm done playing" ends it on "What a climb!" with no count line. (A
  child who never steers but says the sound for every new life can still
  reach the top, as in every round game: the new lives have no limit.)
- **The round:** three stretches of play (Garden 28 s, Clouds 32 s, Stars
  36 s), the say-it card between them ("Say “rrrr” to rise higher!"), then the
  top: five clouds to push away, which drift off by themselves after ten
  seconds; then the shield glides aside and the balloon floats up to a big
  star. Reaching the top is a win.
- **Hearts are the shared rules:** a block on the balloon costs one, and it
  wobbles, never pops; none is lost while Echo asks or listens, while the
  power is on, in a rest, at the top, on a hidden page or within 1.5 seconds
  of the last, nor for 1.5 seconds after the screen turns (a turned iPad
  moves the balloon to the new board's height). The last heart stops the
  climb on the new-life card ("A new life only on a loss"): heard, all three
  hearts are back and the stretch goes on; "I'm done playing" ends on the
  kind card, which never claims the top. The first two groups of a round
  always miss, and so does the next after a lost heart.
- **The pace:** a block takes 3.4 seconds to cross the open sky at the start,
  and gets faster by stretch and by play, to at most 1.4 times that; a lost
  heart eases it, two in a stretch make the rest of it easier. From the clouds
  on, a slow breeze sways the balloon side to side (to 0.16 of the width in
  the clouds, 0.22 in the stars, every 8 seconds), and the blocks fall toward
  where it will be when they get there, so a shield parked over it isn't
  enough on its own: parked, it runs out of hearts in the clouds or the stars,
  while a child who follows the balloon can keep all three.
- **The sound power is the other round games'** (`arcade-speech-help.js`):
  Echo asks after about six seconds of play, then every twenty, "To slow the
  falling blocks, say", Rachel's take, "Go!". One heard sound: eight seconds
  at 55% (the shield never slows) and one rep, never a heart. Never practice
  data. In the iPhone app it listens through Sona's own microphone, as the
  other round games do.
- **The end card counts blocks pushed** ("You pushed 23 blocks out of the
  way!"): a block counts the first time the moving shield pushes it, or a
  block a push set moving knocks it, never one that only met a still shield.
  "Whoosh!" is three different blocks counted within 0.8 s of one push. It
  pays no coins (coins come from the chest and the road only). **Each
  child's best is blocks pushed** (Beat Your Best: "Your best: 23!", "A new
  best!", "3 away!" within 10, "New best!" once in play, Home's "Best" tag).
- **One level, and no buddy, for now.** Levels inside games and play as
  your buddy came after Rise Up was built: it plays Level 1 only (it is not
  in `PLAY_LEVEL_LINES`) until Travis has played it, and the balloon has no
  basket for a buddy to ride in. Both are his to ask for.
- **Its pictures are painted** (`tools/art/game-sprites.json`, cut by
  `tools/art/cut-rise.py`): three skies, the balloon, the shield, four blocks
  and Home's card; each has a drawn stand-in if it fails to load. Its sounds
  are Sona's chimes only, so in the app they play as media.
- **Travis plays it before it ships**; the speeds, the breeze, the finale and
  the words are his to change, and a spoken how-to (Sound Sprint has one) is
  his call. `tests/risetest.mjs` plays a whole climb, the new-life card, the
  best, a turned screen, and on a fake clock a round nobody touches and one
  with the shield parked over the balloon.

**Beat Your Best: each child's own best in a game** (Travis, 1-2 Oct 2026:
"whatever you think is best for kids you can do"). A game counts ONE real
thing the child's finger did and remembers that child's best. The win card
still says they won, then adds one line; the top button is "Play again"; and
Home's picture of the game carries a small "Best 17". All six round games
keep one (Fruit Slice and Piano Tiles a row, Block Stacker and Flappy Glide
their own counts, Sound Sprint stars since 5 Nov 2026, Rise Up blocks pushed); Hoops and Soccer Goal have none yet, and Dino
Dig gets no number. Level 1's best is `sona.bests.v1`; a game's Level 2 and 3
bests live in `sona.playlevel.v1` (see "Levels inside games"), so a best is
never measured against a level whose top it cannot reach.
- **What binds every game that gets one.** Every ending remains kind; a
  completed finale celebrates a win, and zero hearts ends the round without
  claiming completion. The number on screen never goes
  down during play. It counts the finger, never the voice: nothing grades
  speech, nothing is practice data, and nothing reaches Progress, the week's
  reps, coins, a clinician or the server. No child sees another child's.
  Never "score", "points" or "high score" to a child, and never "you
  missed": under the best is an invitation ("3 away!"). A game never played
  shows nothing. Saying the sound is the best way to go higher, because it
  earns the help (slow keys, Super Slice); the sound itself is never counted.
- **The store** is `Sona.gameBest(key)` and `Sona.gameBestOffer(key, n)` in
  `sona.js` (block `BESTS1`). `gameBest` answers a whole number from 1, or 0
  for a game never played. `gameBestOffer` keeps `n` only when it beats the
  best and answers `{ best, prev, isNew }`: `prev` 0 is a first ever round,
  matching the best is not new, and `best` is never below a valid `n` even
  when the phone cannot save. Only whole numbers 1 to 99,999 and real game
  keys count. One record per child, `sona.bests.v1` in `PER_KID` (`{ tiles:
  { n: 38, at: "2026-10-02" } }`): a brother or sister starts with none, it
  goes when the child is removed, and it rides in a backup. The old
  one-per-phone keys (`sona.best.<game>`) counted the hidden score: they are
  never read and not carried over. Pages ask for the store first
  (`CAN_BEST`), so an older cached `sona.js` still plays the game.
- **Home's tag** (`paintBest` in `today.html`, `.game-best` in
  `crafted-home.css`): a game the child can open shows "Best 17" with the
  app's small star, top left of its picture; the Free / Included badge keeps
  the bottom right. No tag for a game never played, a greyed Premium game or
  a Coming soon game. The card's spoken label adds "Your best: 17." Home
  reads the tags again when it comes back to the front.
- **In the game.** The top-left number is the longest row of this round
  (`rowBest`), not the row they are on, so it never drops; a broken row just
  starts again underneath it. "New best!" pops once a round, the moment the
  row passes the best the child came in with, never on a first ever round;
  the round's own banners wait for it. The best is kept the moment it is
  passed, at each wave or song end, when the phone is locked, on the ✕ and
  at the end.
- **The win card's line** (`bestLine()` in each page): first ever "14 fruit
  in a row. Your best: 14!"; beaten "17 fruit in a row. A new best!"; close
  under "14 fruit in a row. Your best: 17. 3 away!"; more than `AWAY_NEAR`
  (10) under, "5 fruit in a row. Your best: 38." with no gap (a big gap is a
  measure, not a dare); level "The same as your best!". One thing is "1
  fruit", never a row. A round that counted nothing keeps "Good try! Wanna go
  again?" and shows no line. The title carries no number, so the row is the
  only count on the card (Fruit Slice's early-stop title is "I saw the fruit
  fly! So fun!", no longer "I saw 12 fruits fly!").
- **"Play again" on top, "Back home" under it.** Another go is earned the
  way every turn is, back through that game's say-it-five-times page
  (`charge.html?game=…`). The game-to-game "WOOHOO! Next →" is gone from
  all six round games; `micquietgamestest` lists them in `PLAYS_AGAIN`. Fruit Slice
  still calls `Sona.firstGameEnd("slice")`, because asking spends the
  first-game mark.
- **Piano Tiles: notes in a row.** Tiles tapped with none slipping past and
  no wrong key (a tap on a key with no tile there). The row carries on from
  song to song; the top is every note of the four songs (`ROW_TOP`, 52), and
  a child there again is told "That is every note!". A second tap on the key
  just played, within `DOUBLE_MS` (300 ms), is a bounce and does nothing; any
  other empty key still ends the row, so mashing the keys can't build one.
  The row flash is "8 in a row!" and the gold one "GOLDEN NOTE!" with no
  "+3".
- **Fruit Slice: fruit in a row.** Fruit sliced without one hitting the
  ground. A golden fruit is one, the giant watermelon is one, and the row
  carries on from wave to wave. **Super Slice's fruit are extras** (the two
  rules Travis left to us): a fruit thrown while the power lasts adds to the
  row when sliced but never to the wave, so saying the sound no longer ends
  the wave sooner; and nothing that lands while the power lasts, and no
  extra ever, breaks the row or feeds the two-miss help. A wave's 45 seconds
  now count real seconds of play (`wavePlay`), not the clock Super Slice
  slows, so no round runs on: three waves of at most 45 seconds, then the
  giant. Every fifth fruit flashes the row ("5 in a row!"); the quick-slice
  "N COMBO!" and the "+3" are gone.
- **The old five-game run's card** (`?daily=1`; Home never opens it, a saved
  run or a typed address still can) banks the round and moves on as before;
  it says "Great round!" and "On to the next game…", never "+N points!".
- **Rachel's to rule on:** children will say the bare sound more often in a
  round, alone and quickly, because it is the best helper; whether that
  wants a limit. And a child the phone hears poorly earns less help, so
  their number may sit lower.
`tests/besttest.mjs` pins the store, the leaks and Home's tag; `tilestest`
and `slicetest` play each game's row and every line; `superslicetest` plays
the extras through the real earned turn.

**Trophies, coins and the Trophy Road (Travis, 9–11 Oct 2026: "a currency so
they can buy stuff like characters"; "motivated over weeks and months like
Clash Royale").** A child's practice now fills a road of gifts they can see.
- **Trophies follow the honest rep** (TROPHY1, `sona.trophy.v1`, per child):
  a practice try (a miss the same as a pass), an accepted game ask or an
  accepted book word. **A day at the goal is always 30 trophies, whatever the
  goal**: a family goal of 100 earns no more, a speech therapist's 10 a day no
  less (at the default goal of 30, one trophy a rep). They are never spent and
  never lost; the ledger pays only the difference from what today already
  paid, so nothing pays twice (a goal lowered on Progress that fills today
  pays the day at once, from reps already said). "Reset progress" leaves
  them. A child already on Sona started with what their reps since 21 Sep
  2026 earned; a restore that brings history but no trophy record counts
  them again from the history then on the phone. Silence, a
  tap, a page load, a best, a heart or an arcade score earns nothing.
- **Coins come from two places only** (COIN3, CHEST1): the **daily chest**
  (`sona.chest.v1`: once, on a day the daily goal is met; 10 coins, every
  fifth a Big Chest of 25 and a sticker; a skipped day piles up nothing) and
  **gifts on the road and the month's path**. The arcade end cards, the daily
  run, Coach Call, the story and the reps mint no longer pay coins; balances
  from before are kept (and now show). **Coins are never sold**: no coin
  product, ever, in `IAP_PRODUCTS`. The wallet refuses junk amounts.
- **The road** (ROAD1, `sona.road.v1`): numbered stops by lifetime trophies
  across five lands (Sunny Meadow, Beach Bay, Snowy Peak, Under the Sea,
  Starry Sky, then the Champion Trail's bonus stops every 150). The table is
  `ROAD_STOPS` in `sona.js`; stop 3 (150) and stop 10 (750) celebrate Level 2
  and Level 3, which the trophy count itself opens. An item a child already
  owns pays coins instead (`ROAD_ALT`: a buddy 100, a hat 50, a place 80).
  **The road's own items** (four buddies, Hops the frog at 750, Pebble the
  penguin at 1,350, Sunny the lion at 2,100, Luna the unicorn at 3,000; three
  hats, the Sun hat, the Star clip and Headphones; two places, Snow and Under
  the sea) are on their stops since their painted art landed (11 Oct 2026),
  and only there: never for coins. A road item joins a stop only with its art
  on disk. Before it landed, stops 6, 12, 15, 19 and 25 paid their item's
  worth in coins; **an item listed on a stop after a child opened it is still
  given, once** (`roadSettle`), and the coins already paid stay, with no
  coins a second time.
- **"October path"** (MONTH1): eight steps by this calendar month's trophies,
  named for the month, coins kept small and four stickers. **Only the road
  page settles a month** (`roadSettle()` on its load and when it comes back
  to the front, never Home): every
  ended month since `MONTH_SINCE` ("2026-10") hands its reached, unopened
  steps to the wallet once, and the page says so in one line ("Your October
  gifts are in your wallet!"), shown once. Nothing says "missed".
- **Nothing random, no timers, every gift shown before it opens.** A chest
  takes three taps ("Tap, tap!", "One more tap!") and shows each gift in turn.
  No countdown, no "ends in", no rarity word, and no money price (no $ or
  other currency) on any kid page; coin costs appear only in the Buddy Shop.
- **The road page** (`road.html`, `crafted-road.css`): the land and the
  child's buddy, the next gift filling up, "Open next" when gifts wait,
  today's chest, the month's path, the stops (from the lowest one waiting, so
  a child whose history passed twenty stops sees them all), "Game levels",
  and links to the Buddy Shop and the sticker book (which now shows no count:
  "Your stickers"). Silent but the tap and reward chimes. Its events ("chest
  opened", "road gift opened", "month gift opened") are sent by `sona.js` and
  carry nothing: no stop or step number (a stop is a lifetime trophy count),
  no coins.
- **Home's gift button** (`#giftBtn`, in the top bar since 23 Oct 2026,
  FOUND1; it replaced the Trophy Road card under the doors and the reps count
  in the corner): a ring filling toward today's goal (the goal is what opens
  today's chest) and a teal dot when the chest is ready or a gift waits; the
  words are in its label ("Trophy Road. 12 of 30 reps today. A gift is
  waiting."). Its picture is the road's own painted chest
  (`road-chest.webp`), never the drawn kit's orange gift: orange on a
  child's screen means only the practice sound's letters. It only reads
  `Sona.dayGoal()` and `Sona.roadState()`; a tap goes to the road, with no
  grown-ups check.
- **Test seeds may set `sona.trophy.v1` directly** (`{v:1, t, d, dn, m, mn}`)
  rather than replay weeks of reps. `trophytest` pins the economy (no browser);
  `roadtest` plays Home's gift button, the road page and the sticker book.
- **For Rachel:** a try counts toward the goal, and so earns trophies, even
  when Apple's listener heard a clearly different word ("taco"); whether it
  should is hers. **For Travis and Rachel:** a little one who only plays Feed
  Echo and Bubble Pop needs six rounds to open the chest at the default goal.

**The daily adventure (QUEST1, 13 Oct 2026)** (Travis: "go build the daily
adventure", a 14-day run of one game a day with a little story). **Since 22
Oct 2026 the stories come first** (STORY1, above): the same scheduler shows
Home's big card a story while one is left, for every child, and this game of
the day after the last one, or on a phone that cannot buy without Premium.
On a game day the card (`#questCard`, on the Play Map's trail) shows the
game's name, one line from Echo's world ("The wind blew Echo's tower down.
Help him build it back up!"), the game's clip over its poster (HOMECLIP1;
the game's own painted Home picture only until the poster lands) and the
teal play button. **The "Day N of 14" counter is gone**, so that after Day 3
of the story no child sees "Day 1 of 14"; the child's place in the 14 days
(`i`) is never moved by a story. A tap is that game card's own tap (`launch`:
access, the price, "Pick a level").
- **One list per age group** (`QUEST_DAYS` in `sona.js`): ages 5-8 the nine
  big-kid games (Rise Up on day 11 since 14 Oct 2026), never the same game
  two days running; ages 3-4 Feed Echo
  and Bubble Pop in turn (`playStyle()`). After day 14 it starts at day 1.
- **A round of today's game finishes the day**, won or lost, from the game's
  end card (`Sona.questEnd(key)`, in the six round games' `endRound`, Feed
  Echo's end and `sayplay.js`'s `showEnd`; `questtest` fails if a game on the
  list has no way to finish its day). Another game finishes nothing, and a
  day finishes once. The game is played exactly as it always is: the
  adventure only picks the game and says why.
- **The gift is a sticker, the next one** (`awardNextSticker`; two on days 7
  and 14), never coins (COIN3), with a quiet note for five seconds, no voice.
- **A new day is a new game day, played or not** (CAL1, 28 Oct 2026; until
  then it waited on its day until a quest was done): the day after a game
  day finished is the next of the 14, the day after that the one after,
  back to day 1 after day 14; with none finished it counts from the day
  before the child's calendar started (`a`, see STORY1's "A new story every
  day"). Never finished twice in a calendar day. A done game day
  shows "All done for today!" and "Come back tomorrow for a new adventure!"
  ("…for Day N and a new game!" when tomorrow is a story the child can
  open, "…for Day N!" when it is shown locked) with tomorrow's picture dark,
  never playable early. No timer, no countdown, nothing random.
- **A family without Premium is never sent to a locked game**: a day whose
  game this phone cannot open borrows the next open game in the list, with
  that game's own line (`QUEST_LINE`). A story is the one exception, on
  purpose: where Sona can sell, it is shown locked and its tap opens the
  price (STORY1).
- **Home only reads** (`questToday()`, which always answers a `kind`,
  "story" or "game"), as roadtest and trophytest require; the one write a
  Home load can make is sona.js's one-shot `a` for a child who has none
  (CAL1). Per child
  (`sona.quest.v1`, `PER_KID`); every save merges into the record, which also
  holds the stories' fields (STORY1). The event "adventure day done" carries
  the game key only.
- **Defaults Travis did not pick:** stickers rather than coins, restarting
  after 14, a lost round counting, the games' Home pictures rather than new
  art, and a calendar that starts on each child's first day with the CAL1
  build (not on the day the stories began). **For Rachel:** the 28 lines say
  nothing about how to talk; whether a story should ever name a sound is hers.
`tests/questtest.mjs` plays the game days, `storycoretest` the stories in
front of them.

**Levels inside games (LEVELS1, Travis, 9 Oct 2026: "kids see games and
levels but have to unlock them"; he chose levels inside games, not locked
games).** Every game opens exactly as before (access, Premium, the trial and
Coming soon are untouched); inside nine of them Level 2 opens at **150
trophies** (five goal days) and Level 3 at **750**, for every game at once,
per child (`sona.playlevel.v1`). Feed Echo keeps one level until Rachel says;
a parked game has none.
- **One tap still plays.** The first tap on a game after a new level opens
  shows "Pick a level" for that game, once (`playLevelAsk`); every tap after
  plays the level last picked. The road page's "Game levels" changes it. A
  card playing Level 2 or 3 carries a small numeral and pips. (A grown-up's
  "Level 1 only" in Settings went on 22 Oct 2026 with the Settings
  simplification; a cap saved before is ignored on read, since it rides in
  backups, and `setPlayLevelCap` is gone.)
- **Level 1 is today's game, byte for byte:** each page keeps its Level 1
  tables and best lines on their own lines and overrides after them.
- **Finger play only.** A level never changes what a child says or how often,
  the say-it card, the hearts, the sound powers, `CHARGE_NEED`, `ROT_LEN`,
  `SOUND_NORM` or the speech ladder. **Every help path reads Level 1's
  numbers**: once a help starts (the two-miss help, "every ball ends in a
  basket", where the hoop and Bo move as at Level 1 from the first miss, Dino
  Dig's glow and crumble, Bubble Pop's touch-anywhere, the safe landing), the
  game is no harder than Level 1. `levelstest` and
  `levelsplaytest` hold each help value equal at all three levels.
- **Bests per level:** Level 1's stays Beat Your Best's; Level 2 and 3 keep
  their own, so a best is never measured against a level whose top it cannot
  reach.
- **Never sold, never on a grey card:** Premium opens every game, not the
  levels inside them (the Terms say so). "level played" is sent by the game
  page, once a load at Level 2 or 3, never by Home.

**The Buddy Shop and the kept buddies (SHOP1, OWN1, 11 Oct 2026)** (Travis,
9 Oct 2026: "a currency so they can buy stuff like characters"). The buddy
screen (`customize.html`, reached from Home's buddy and the Trophy Road's
Buddy Shop link; Settings' Buddy & world card went on 22 Oct 2026) is the
Buddy Shop: buddies, hats and places.
- **Who keeps what.** `_keepBuddies()`, a one-shot sweep in
  `_keepFreeVersion`'s shape, runs right after it on load: a device already
  set up on its first load of this build is stamped `sona.buddyset.v1`
  "kept" **and every set-up child's `profile.owned` gets the whole legacy
  set** (`LEGACY_SET`: the eight buddies, seven hats and six places every
  family could pick on 11 Oct 2026); a device not set up yet is stamped
  "post" and a new family starts with the starters (Pip the fox, Miso the
  bunny, Bao the panda, no hat, the sky). The stamp is on `NO_IMPORT` (true of
  the device); the list rides in the profile, so a backup carries it to a new
  phone or into the iPhone app, which stamps "post" on its own first load.
  `importData` also writes the legacy set into every set-up child's profile
  when the backup says "kept" or carries no stamp at all (made before the
  shop): the Terms promise a backup never takes away an item a child already
  has. A backup stamped "post" brings only its own list. `addKid` writes
  the legacy set into a new child's profile on a kept device, as it copies
  `earlyAdopter`. It reads no other sweep's stamp. **Preserve it
  like the free-era sweeps: never clean it up, never re-run it.**
- **Ownership** is `Sona.owns(kind, id)`: a starter, what the child is
  wearing, the kept household's promise, or the child's own list. Every
  catalog entry carries `source` ("starter", "shop" or "road") and `cost`;
  the prices are the catalog's (buddies 100–150, hats 40–150, places 80–250,
  `sona.js`), never a page's. New items join only with their painted art; a
  kept household can buy only what came after the sweep (today the Flower
  crown, 150, and Candy land, 250). Every hat is painted (`OUTFITS[i].art`,
  `hat-<id>.webp`), each with its own place on the preview's badge
  (`#heroOutfit.painted` in `crafted-customize.css`); the page's drawn hats
  stay only for a phone holding an older `sona.js`.
- **Getting one.** A tap on anything not owned tries it on the preview;
  only "Get it", held for a second (a keyboard or switch press confirms at
  once), spends the coins (`Sona.buyItem`: the coins first, then the item,
  then it is worn), with "Oops? Give it back" for ten seconds
  (`Sona.undoBuy`, never more than the catalog price). A child without enough
  coins sees "Open chests to earn coins!"; a Trophy Road item shows its
  trophies and "Find it on the Trophy Road!". No dialogs, no voice, no price
  sign and no "buy" in a child's words; no confetti under Reduce Motion.
  `sona.js` sends "shop item got" (the kind, the item and its coin price,
  never a balance). "Reset progress" in Settings says it keeps trophies,
  buddies and stickers (it resets the practice steps and the coins).
- **Setup's hidden buddy step** offers only the buddies the family has (the
  starters on a new phone).
`trophytest` pins the sweep, the prices, buying and giving back (no
browser); `shoptest` plays the shop for a kept and a new family.

**Play as your buddy (BUDDY2, 11 Oct 2026)** (Travis, 9 Oct 2026: "a
currency so they can buy stuff like characters, and they actually BE the
character in the game"). The buddy a child picked is in eight of the ten
games, in painted poses, and every placement keeps that game's rules.
- **One list of pictures:** `BUDDY_ART` in `sona.js` (block BUDDY2, beside
  `CHARACTERS`), read through `Sona.buddySprite(id, pose)` and
  `Sona.buddyId()` ("leo" or anything unknown is the fox). The poses: **run**
  (seen from behind, Sound Sprint; the fox's is the crop of
  `fox-runner.webp` at 390, 205, 480, 840, every other buddy's a file already
  cut to that 480x840 frame), **rest** and **cheer** (standing, like Echo's
  welcome and cheer, swapped the way his are), **peek** (over Fruit Slice's
  counter) and **sit** (on Block Stacker's bench). How each was drawn, cut and
  checked, and the placement numbers, are in
  `design/crafted-world/buddies-v3.md`. A buddy, or a pose, ships only with
  its painted art (no stand-ins).
- **The fallback order:** the pose, then its fallback pose (cheer and sit
  fall back to rest), then the round badge clipped to a circle, then the flat
  sticker (with `xmlns` added), then a plain dot. `crafted-buddies.js` holds
  the page helpers: `image`, `drawCircle`, `svgSrc`, and `stand` for a buddy
  beside Echo (it fetches and holds the cheer picture as the page opens; a
  cheer that won't load leaves the buddy standing, never its badge). A
  picture that won't load falls to the next: a runner to the badge (on the
  start card too), a peek to the badge on the same ledge, a badge for the
  rocket's porthole to the old rocket. Every caller checks a helper exists
  first, so a phone holding an older file still plays.
- **Where it is:** Sound Sprint runs as the buddy's runner (and the start
  card's lane shows it); Flappy Glide carries its badge in the basket,
  clipped round, the fox's too; Fruit Slice: it peeks over the counter where
  the fox did; Block Stacker: it sits on the bench where the fox sat and rides
  in the finale rocket, its badge clipped into the porthole; Hoops, Soccer
  Goal and Dino Dig: it stands opposite Echo and hops with him; Feed Echo: it
  watches beside Echo, behind the plate, and hops on each right feed (Echo is
  still the one fed). Every buddy picture is decoration: `alt=""`,
  `aria-hidden`, no finger, never on a playable part.
- **A fox child keeps today's Fruit Slice and Block Stacker pictures.** The
  fox is painted into `fruit-stand.webp` and `stack-workshop-v2.webp`, and
  Echo into `stack-rocket-v2.webp`: for the fox nothing changes, not a picture
  and not a rule that applies. Any other buddy gets the same scene without the
  fox (`fruit-stand-v2.webp`, `stack-workshop-v3.webp`, `stack-rocket-v3.webp`
  with an empty porthole: identical outside the fox's box, so the ledge and
  the fruit wells hold) through `body.buddy-scene`; a scene that will not load
  puts the old one back.
- **The engines' Echo cheer block never runs on the buddy.** `hoops.js`,
  `soccer.js` and `dino.js` swap Echo's own pictures on a basket, goal or
  bone; the buddy has its own `cheerBuddy`, with the pictures the page hands
  over through `setBuddy({rest, cheer})` (paths only; the engines still read
  no storage).
- **Bubble Pop and Piano Tiles are unchanged:** Echo floats up in Bubble
  Pop's giant bubble, and nothing may sit on the piano's lanes. Hats in games,
  places as game skies and buddies in the parked games are later.
`tests/buddyplaytest.mjs` plays every placement for a fox and a dragon child,
the fallbacks, the cheer swap, and the fit at 320 and 390 px.

**The Practice Board (BOARD1, BOARD2; Travis, 9 Oct 2026: "a board of every
kid in Sona … days practiced"). DARK UNTIL TRAVIS'S GO.** Built in full on 11
Oct 2026 and switched off: the server is `lib/board.ts` and nine routes under
`app/api/board/`, the phone's half is block BOARD2 in `sona.js`, the Settings
card and `board.html`. **`BOARD_LIVE = false` in `public/sona.js` and in
`lib/board.ts`**, pinned equal by `boardapitest`. While it is off a family
sees nothing new and the phone sends nothing but a deletion still owed: the
Settings card is hidden (except "Remove {Name} from the Practice Board" while
an entry is still on the phone), the road's board link is hidden, `board.html`
says "The Practice Board is off.", and every route but `leave`, `remove` and
`admin` answers 503 (`{off:true}`; the email's confirm link, a page saying
it is off right now). It was built before a lawyer looked (the
lead's call; the spec asked for one first): the lawyer's answer on the consent
method still comes before the go, and a stronger method than the email (a
card check, say) changes the request shapes, the keys, the privacy text and
the tests first. Whether to switch it on is Travis's, after that.
- **What it is.** One monthly board of the Sona kids whose grown-up turned it
  on, counting **goal days**: a day with the daily goal's stamp
  (`sona.goaldays.v1`) and at least `BOARD_MIN_REPS` (10) reps, so practice,
  games and books all count, as Progress already tells parents (the 10 is
  Rachel's to confirm). The top ten places and the child's own entry; ties
  share a place, and a tie too long to list is one line ("+38 more kids with
  11 days"). Other children's counts are a snapshot taken once a UTC day, so
  nobody can watch when another child practiced; the child's own count is
  live. A sun a day on the child's own card, medals for 1-3; never totals,
  arrows, "behind", streaks or red. **Nicknames are the server's**
  ("Brave Fox 42": 32 adjectives, 32 animals, 86 numbers; `NICK_BLOCK` for
  any pair a reviewer rejects). A child never types anything, and a nickname
  is never shown beside a real name.
- **Turning it on: one email for the household, with a code.** Settings ›
  Practice Board › Learn more (Settings is behind the grown-ups check) asks
  once per phone "Did a speech therapist or a school send you to Sona?" (the
  answer stays on the phone, `sona.boardask.v1`; "Yes" keeps the board off),
  then a sheet with a box per child who may join and an email box. The server
  keeps a pending request (48 hours) and a hash of a confirm secret that only
  the email carries; it hands the address to Resend once and keeps only a
  one-day scrambled form (an HMAC with the day inside), at most two emails an
  address a day (a "+tag", and Gmail's dots, are the same address; one past
  its two never counts toward the rest) and 300 a day in all. The email's
  confirm link needs a button
  press (a mail scanner's GET confirms nothing), the phone's own `pend` can
  never confirm, and the email's **remove link** deletes the entries from any
  device, even after the phone is lost. "Finish" (also tried when Settings
  comes back to the front) claims the members: one atomic script, safe to
  repeat. Nothing on the phone says "on" before the server has answered.
  **It does not prove a parent:** a child who can read, on an iPad with the
  grown-up's Mail open, could tap the button. It raises the bar above the four
  number words; that is all.
- **Who can't** (`boardAllowed(slot)`, read for the child the line is about):
  "off"; "clinic" (a clinician's link on the phone, `sona.slp`, `sona.slpok`,
  `sona.slpunlock` or `sona.slpticket`; an SLP profile; this child sharing
  progress; or "Yes" to the therapist question); "many" (more than four
  children on the phone); "young" (not a whole age of 5 or more: ages 3 and 4
  never see it, Rachel's to confirm). Checked at join, at every send and at
  every view; a child who stops being allowed leaves by themselves.
- **The server counts, never the phone.** The phone says only "this child met
  the goal so many seconds ago" (`{token, ago, tz, buddy}`); the server works
  out the day by its own clock, in the time zone the family joined from, and
  counts it once (a `SET NX` inside the day script). **The server can't prove
  a child spoke (no audio ever leaves the phone); it can promise each day
  once, a day late at most, never early.** Only today and yesterday, nothing
  before joining, and never more days this month than have passed since
  joining (the ceiling). The time zone moves at most 2 hours from where the
  family joined, at most once in 20 hours, and only on a counted day. A phone
  clock change, a pasted backup or backdating adds nothing; someone scripting
  the routes could mark one day per real day, which at most ties a child who
  met the goal every day; a forged backup can make one real rep finish
  today's goal day on that phone.
- **Keys.** On the phone: `sona.board.v1` and `sona.boardcache.v1` per child
  (`PER_KID`); `sona.boardpend.v1`, `sona.boardleave.v1` (deletions still to
  send) and `sona.boardask.v1` for the phone. All five are on `NO_EXPORT` and
  `NO_IMPORT`: a backup never carries a board entry (the Move box says to turn
  it off on the old phone first). On the server, the prefix is `board:` in
  production and `board-pv:` everywhere else (`boardEnv()` fails closed to
  production), so a preview sharing production's Upstash never touches the
  real board: `pend:` 48 hours; `mem:`, `nick:` and `rid:` (the remove link's
  record) 100 days from joining, started again only by a counted day;
  `m:<month>` until 8 days after the month ends; snapshots and per-day
  counters 2 days; ticks 3 days; the scrambled address 1 day; the daily join
  count 15 days (no one in it). The board's rate-limit buckets hold an HMAC
  of the address, never the address, for an hour at most. Every write is one Lua
  script that first checks its key still exists and sets its own time limit;
  a KV error answers 503 `{retry}`, never "already done", and the phone keeps
  what it owes. Nothing stores a name, age, sound, audio, fid, childId,
  clinician code, address or raw IP, and no key starts with `reps:`.
- **Deleting always works, live, paused or off:** "Turn off" in Settings,
  removing the child, a restore that changes which child sits in a slot,
  becoming ineligible, the email's remove link, and founder removal
  (`/api/board/admin`, behind `FOUNDER_KEY`, for an email to
  privacy@speaksona.com). The phone queues a deletion first, then sends it
  from Settings, the road page, the board page and (at most once a minute)
  every rep on a practice or game page; never from Home, which calls nothing
  of the board. `BOARD_PAUSE=1` stops only `start`, `claim`, `view` and
  `nick`: days still count and deletions still happen. "Reset progress" does
  not touch the board.
- **Never the clinician side.** `slp.html`, `app/api/slp/**`, `sendProgress`,
  `/api/homework`, `/api/pilot` and `reps:<week>` gain nothing, and
  `/api/reps` stays 410 (the dashboard rule above: no leaderboard there).
  Events: "board turned on", "board turned off", "board viewed", with no
  props; never a token, nickname, days or place.
- **The words already true in both states:** the privacy page's "The Practice
  Board (only if a grown-up turns it on)" ("Sona may offer…"), Progress's
  line under the sharing buttons (kept out of "How scoring works", whose
  "Reviewed by Rachel" covers only what she reviewed), the parents' "What's
  stored" answer and the clinician setup step all speak of it as something
  Sona may offer, never as something a family can turn on today
  (`boardapitest` holds them to that). The
  clinician's step says only that it stays off on any phone holding their
  link: none of their families can be on it.
- **How to turn it on** (its own PR, only on Travis's go, after a lawyer has
  named the consent method):
  1. flip `BOARD_LIVE` to `true` in **both** `public/sona.js` and
     `lib/board.ts` (`boardapitest` fails if they differ);
  2. set `BOARD_SECRET` in Vercel (a long random value; without it every
     route answers 503). To rotate it later, move the old value to
     `BOARD_SECRET_PREV`, so no phone's token stops working;
  3. add the Terms' "Practice Board" section and the for-slps "What's stored"
     board line ("…You never see the board and it never appears in your
     dashboard…"), both written in the spec (§14.4, §14.5);
  4. NATIVE.md and App Store Connect: App Privacy *Identifiers → User ID*
     (the random board number) and *Usage Data → Product Interaction* (goal
     days, board on only), purpose App Functionality, not tracking ("linked to
     the user" is Travis's call; the careful answer is yes); re-answer the
     age-rating questions (no user-generated content, no chat: the server
     makes the nicknames); the review note "Off by default; a grown-up
     confirms by email; server-assigned nicknames; no free text";
  5. check that Resend's open and click tracking are off for the sending
     domain (the email promises no tracking pixel; a Resend setting, not
     code), and note "Resend open and click tracking" in NATIVE.md;
  6. run `boardapitest` (its go-live pin then requires the privacy, Terms,
     for-slps and NATIVE.md copy), `boardtest` and the full battery.
  To try it before then: on localhost, `sessionStorage` `sona.boardpreview.v1`
  = "1" turns the phone's half on, and `BOARD_FORCE_LIVE=1` turns a local or
  preview server's on (never production's, and only under `board-pv:`).
`boardapitest` plays every route against an in-memory Upstash (or a real
Redis, with `BOARD_REDIS_SERVER`); `boardtest` plays the phone's half, the
Settings card and `board.html`.

Peekaboo is open since 22 Oct 2026, a Premium game on Home with the other
seventeen rebuilt games (it had no card from 19 Oct); since 16 Oct 2026 it is
a played game on `sayplay.js` (see "The eighteen rebuilt by Codex"), and
`simple-play.js` remains in the repo for its tests. **Bubble Pop is back** (Travis, 30 Sep
2026), free, the second game for ages 3-4 beside Feed Echo (rebuilt on 1 Oct
2026; see "Bubble Pop is rebuilt to be played"): a Home card beside Feed
Echo's at the head of the little kids' shelf (two to a row since 23 Oct 2026,
`crafted-home.css`), no release date so never tagged New, and a website tile
cut from that painted card (`/assets/site/games/bubbles.webp`). The adventure
(`story.html`) and chapter readers are still parked: their engines and tests
stay, but no public menu opens them, and the bookshelf hides its adventure tile.
The existing practice, honest-rep, rotation and earned arcade-turn rules
still apply after a child chooses an available game.

## The look: the family's redesign brief (28 Sep 2026)
The family sent a brief for a designer (ChatGPT) to redraw the whole app as
"a crafted little world" of soft clay toys. **The new art has not arrived.**
Build behaviour and layout so each picture drops in later; never invent art
to stand in for it. What was buildable was built on 28 Sep:
- **Teal, cream and orange.** Main buttons and the mic are teal; second
  choices are cream pills; no bright green button anywhere (the family named
  the green GO). The tokens live once, in `public/action.css`; `sona.css`,
  `sayplay.css` and `simple-play.css` `@import` it first, and the books,
  chapter/story pages, Feed Echo, Hoops and the Say & Play pages link it. The
  crafted pages (the six round games and the practice page `charge.html`)
  take their colours from `public/crafted-*.css` instead (see "The app's look
  is the crafted world"); where a crafted sheet repaints one of our rules, the
  crafted one wins, and our rule must add nothing that shows through (a teal
  text-shadow under the crafted cream "Share this week" button once did). Never paste the hex values into a page: a page that loses
  the tokens shows white text on nothing, and the values will change when the
  designer's STYLE.md arrives. `tests/loadtest.mjs` section 5 accepts either
  teal and bans, over both, Duolingo green and orange on a kid button or mic,
  pressed or not. It judges teal by hue and cream as a light warm colour, so a
  new value from the designer needs no test edit; for a crafted page it asks
  the browser what a child sees, at rest and pressed.
- **Orange means only the practice sound's letters** (the r in "rabbit").
  Show a practice word through `Sona.soundMark(text, sound, pos)`: escaped
  HTML with the letters that make the sound in `<b class="snd">`. When it
  can't prove which letters make the sound it colours the whole word, because
  a cue on the wrong letter is worse than none; a doubled letter is one sound.
  Which letters count is Rachel's call. `tests/soundmarktest.mjs` runs every
  bank word; `SOUNDMARK_TABLE=<file>` writes her review table.
- **The practice page is the crafted one** (`crafted-games.css` /
  `crafted-practice.css`). The target in Echo's bubble (`#bTarget`) marks only
  the practice sound's letters through `Sona.soundMark`, in the crafted
  practice orange, the rest of the word in the bubble's ink; a bare sound like
  "rrrr" is orange whole, and in a sentence only the practice word is marked.
  `paintCard()` stays self-contained (`voicetest3` runs its source), and the
  mic stays a status (`role=img` DIV).
- **The six round games wear the crafted cards.** The say-it card keeps the
  round's own title ("Say “rrrr” for wave 2!"); only its quoted sound's
  letters are orange (`Sona.soundMark`). A miss never opens it
  (`micquietgamestest`). The end card's count names real things, never the
  score (a golden fruit or tile scores 3 and the giant's cuts score 5): Fruit
  Slice counts fruit in a row and Piano Tiles notes in a row, each beside the
  child's own best in that same thing (see "Beat Your Best"; the old "Best"
  was the hidden score, which is why it was taken off). Block Stacker (blocks
  in a row), Sound Sprint (stars) and Flappy Glide (gaps in a row) count
  their own thing beside that child's best too.
- **Say & Play and Feed Echo** show the word with only the sound's letters
  orange (`Sona.soundMark`) beside the crafted picture. Feed's ask keeps ONE
  `<b>`, the word itself, with the letters in a `<span class="snd">` inside it,
  because `craftedarttest` reads the asked word by `#bMain b`.

- **Echo's clay poses** (Travis's ChatGPT art, 29 Sep 2026; originals in
  `design/crafted-world/echo-2026-09-29/`). Six 512px transparent WebPs in
  `public/assets/crafted/`, one per thing Echo is doing: `echo-welcome`
  (resting, headers, brand marks), `echo-talk` (he is speaking: reading a
  page, modelling the word, an instruction), `echo-wave` (asking the child to
  have a go: "Can you say…?"), `echo-listen` (the mic is open), `echo-think`
  ("Almost!", a gentle try-again, can't hear you, paused) and `echo-cheer` (a
  heard word, a page turned, every end card). A page that swaps poses keeps
  its preloads in a variable (an unheld `new Image()` is thrown away and the
  swap loads late) and falls back to `echo-welcome.webp` on error. The old
  flat `/coach/echo/*.svg` remain only on parked or clinician pages.

## Talking to Sona: messages, never calls
**No call requests** (Travis, 30 Sep 2026: "I don't want request to call to be
an option. Rachel doesn't want to talk to people on the phone"). "Talk to us"
(`talk.html`, the grown-ups' tab) and "Talk to Rachel" (the clinician
dashboard) take written feedback only: no call tab, no "I'd love to talk"
link, no time or time zone asked. Both routes (`/api/family/feedback`,
`/api/slp/feedback`) refuse `kind: "call"` in words ("We don't take call
requests. Send us a message, and we'll reply by email.") and keep nothing, so
a page left open from before can't book one either. Old call requests still
show on `/leads.html`. A limited "ask Rachel" chat (WhatsApp, or messages in
the app) is a later idea, not built; it is Rachel's to shape.

## Hard rules
- Merges to main/prod only on Travis's explicit go ("merge").
- **No audio ever leaves the device.** There is no cloud scorer: every verdict
  is decided on the phone from the spectral shape of what was said. **Nothing
  is saved either** (since 5 Nov 2026; until then one clip a day was kept in
  local IndexedDB so a parent could listen back). The consent copy says
  exactly this, and it is true because there is no mechanism to break it, not
  because a checkbox is off. Its short form, the grown-ups line on every mic
  ask but setup's (Travis took it off setup's microphone step on 31 Oct 2026)
  (`MIC_PROMISE`), is "audio is never uploaded or saved." Still never "never
  recorded": the practice page holds a try in memory while it listens. `mictest` pins the
  mechanism's absence: no route but the two founder clip tools (`isolate`,
  `voice-change`) accepts a file, and no family page posts to one. Both
  answer only to `FOUNDER_KEY` in the `x-founder-key` header, compared in
  constant time, on every deployment, previews included (`founderKey` in
  `lib/founder.ts`, since 14 Nov 2026: a preview used to leave them open,
  spending the ElevenLabs key), and voice-change refuses a voice id that is
  not 10 to 40 letters and digits. The daily job's manual run and the
  founder's read of `/api/feedback` take the key the same way, never `?key=`. `/api/stt` was deleted on 25 Sep 2026 for exactly this.
  **Nor the browser's own speech-to-text** (22 Oct 2026): the Web Speech
  API's `SpeechRecognition` looks local and is not (Chrome sends the audio
  to Google, Safari to Apple). The Speech Check and the parked story reader
  used it, so in a browser a child's words left the phone; both now judge
  from voicing alone, `lib/speech.ts` is gone, and `mictest` fails if any
  page uses it again. The iPhone app's on-device check is SonaSpeech, which
  never uses Apple's servers. **For Rachel:** without it the Speech Check
  hears only whether each word was said, never how, so its results now say
  "Heard it" per word and "We heard <Name> say N of M words … it can't tell
  which sounds need practice", with no "on track", "ready to practice" or
  age verdict (its old paths stay in the code, unreachable). It is `noindex`
  and nothing links to it. Whether it stays, and what its results may say,
  is hers.
  **The parked pages send no name either** (14 Nov 2026, core.md B3-B5):
  `story.html` asks no server for a story (`/api/story`, which put the
  child's name into an AI prompt, is deleted; it plays its built-in pages
  and keeps the name on screen only), `coach-call.html` calls every child
  "friend" and never reads the profile's name (each line goes to
  `/api/tts`), and the Speech Check's pixel tag carries
  `data-autoconfig="off"` (it has a "Child's first name" box), as setup's and
  the clinician page's do (`planwordstest` holds the list to those three).
  `/api/chat`, `/api/coach`, `/api/heygen/*` and `/api/pair`, which nothing
  called, are deleted too (`shiptest`).
- **Echo's voice has a spending cap (TTSBUDGET1, 14 Nov 2026, audit server.md
  B1).** `/api/tts` (the one route that pays ElevenLabs by the character)
  refuses another website's page (a foreign Origin or Sec-Fetch-Site; a
  request with neither is allowed, so the iPhone app never loses Echo), 60
  requests a minute per IP (an IPv6 /64 as one), a body over 4 KB and a line
  over 200 characters (413, never cut; `ttsroutetest` holds every line in
  `VOICE_SCRIPT.md` under it), and speaks any voice but Echo's or
  `ELEVENLABS_VOICE_ID` in that voice. Characters are charged only when the
  vendor is really asked (a server cache hit is free): **`TTS_IP_HOURLY_CHARS`**
  (default 15,000 an IP an hour) and **`TTS_DAILY_CHARS`** (default 200,000 a
  UTC day for everyone, Travis's number). Over either, a 503 like a vendor
  outage, so every page plays the phone's own voice until it resets, with one
  log line ("tts: daily character budget reached"). `spendBudget` in
  `lib/rateLimit.ts` counts (one script, no partial charge; in memory when the
  store is down). For Travis: also set a spend cap or turn off overage in
  ElevenLabs. For Rachel: over the cap, the word a child copies is the phone's
  voice (as on any vendor outage).
- No silence counted as reps; voice boosts never logged as SLP data.
- Never rewrite pushed git history. Push after every verified milestone.
- A child's name never leaves the device to any CRM, ad pixel or analytics
  payload. Progress leaves only with a grown-up's explicit consent, and
  never as audio.
- Run the full battery (`node tests/run-all.mjs`) before every push.

## Clinical rules (Rachel owns these)
The app must not teach a child something an SLP would have to undo. These
are enforced in code and pinned by tests — change them only on Rachel's say-so.

- **One target, said in isolation, before anything else.** Never glue a
  carrier phrase onto a practice word. "a rain" and "one robot" shipped once
  because a rotating carrier was applied blindly to the whole word bank; a
  child was being shown ungrammatical English to imitate. Sentences may be
  sentences; single words stay single words.
- **Silence is never a rep.** A rep requires detected voicing. A round that
  advances on a timer teaches a child that not talking works.
- **End every speech-practice round on a success.** Step the target down
  rather than let a child fail out of speaking — the last thing they do is
  the thing they remember. An arcade round can end at zero gameplay hearts
  under Travis's 4 Oct rule; it never marks the child's speech as a loss.
- **Developmental order is real.** Sounds are gated by `SOUND_NORM` (the age
  a sound is typically acquired). Do not offer a 4-year-old /r/ drills
  because the parent picked it.
- **Nothing in the app is an evaluation.** No grades, no diagnosis, no
  "score" a parent could mistake for an assessment. Parent-facing summaries
  carry the practice-snapshot hedge and Rachel's byline.
- **What the accuracy number now means — Rachel to confirm.** With the cloud
  scorer gone, pass/fail comes from an on-device spectral check: it asks "did
  that sound like this sound", not "was that word correct". Any percentage
  shown to a parent or an SLP is built on that narrower signal. Rachel decides
  whether it should still be shown as a percentage, softened, or dropped.
- **Apple's listening check: in the ballpark, never "taco"** (Travis, 28 Sep
  2026: "I just don't want kids saying taco and getting a correct score. We
  want them to be in the ballpark"). In the iPhone app the practice page asks
  Apple's on-device recognizer what was said (SonaSpeech, never Apple's
  servers) and `hearVerdict` in sona.js decides. Pass: the word or a close
  try (each sound's typical errors, `HEAR_SUBS`: "wabbit", "wed", "cah"; or a
  letter or two off with the sound intact: "rainy", "parrot" for carrot), and
  nothing else. A different word does not count, even one starting with the
  sound (Travis: "ideally the exact / close word"; not "run" for rain). On a
  bare-sound round only a short sound or mostly the sound itself counts
  ("Er", "Rrrr"), never a word that merely has it. Fail: clear words that
  are none of those ("taco", "poop", "fridge", "Here is a taco", "sock" for
  rock). Unknown, handed to the sound-shape check: nothing clear (filler like
  "uh", or only the sentence's own words). A grown-up's "say rabbit" and a sentence's other
  words ("Here is a") are set aside first. The plugin was written in August
  but never reached the app until `scripts/install-ios-speech.py`; the website
  cannot use it and still judges by sound shape. The arcade slowdown turns
  now use it when available; older checkpoint and Feed/Hoops checks remain
  sound-shape based. Which errors count as close (`HEAR_SUBS`) is Rachel's call;
  `heartest` pins the rules.
- **Cueing** — TODO, Rachel to specify. Her highest-value ask was the
  "sssoup" prompt: model the target sound stretched and attached to the word
  rather than saying the word cold. Needs her exact wording and which sounds
  it applies to (stretchers vs. poppers) before it ships.
- **Auditory bombardment warm-up** — TODO, Rachel to specify. Hearing the
  target sound many times before producing it. Needs: how many exposures,
  where in the flow, and whether the child responds or only listens.
- **Speech-rate control** — TODO, Rachel to specify. Slowing the model so a
  child has time to plan the motor movement. Needs her target rate and
  whether it changes by age or ladder rung.

- **A double tap never zooms the app** (Travis, 30 Sep 2026: "i double tapped
  the screen and it zoomed in"). Two locks, because an iPhone has two browsers:
  every kid page's viewport meta carries `maximum-scale=1, user-scalable=no`
  (the iOS app's web view obeys it), and since Safari ignores that, sona.js puts
  `*{touch-action:manipulation}` first in <head> on every page that loads it,
  except the clinician dashboard. Settings, Progress, Subscribe, Premium and
  Talk to us keep pinch zoom for parents. A page's own `touch-action:none`
  (Hoops' court, Fruit Slice's board) still wins. `tests/zoomtest.mjs` pins it;
  a new grown-up page that should keep pinch zoom goes in its `GROWNUP` list.
- **Grown-ups goes straight to Settings** (Travis, 30 Sep 2026: "when they
  click parents and put in code i want it to go straight to settings"). Home's
  Grown-ups button opens the grown-up check, then Settings, whose tab bar is
  Progress · Settings · Talk to us. The old three-door pop-up is gone; its plan
  and trial lines now live in Settings > Account.

- **Settings is the minimum** (Travis, 22 Oct 2026: "simplify settings.
  It's too busy. Let's get rid of as much as we possibly can, including like
  we want the minimum viable features"; it was already "short" on 30 Sep).
  Top to bottom: **Your family** (switch, add, remove a child); **one card
  for the child picked** (name, age, sounds to practice, current target
  sound, Word position, "Each day's practice starts with", and "Reset
  progress" last). See "Word positions and the practice steps" for the two
  new pickers. The "Sound is off in Sona." line appears while muted.
  **Weekly progress report** (WEEKLY1, 23 Oct 2026) shows an email box and
  Turn on when off, and the destination and Turn off when on. **Sharing
  with your speech therapist** (13 Nov 2026, clinician audit B1) shows only
  while the child picked is sharing (`Sona.slpSharing()`), with pilot.html's
  reviewed "Stop sharing with your speech therapist" and its confirm word
  for word (`Sona.slpStopSharing()`: `/api/pilot/forget`, then
  `slpShare:false` and the homework cleared; consent and the ticket stay, as
  they carry access). Allowed under "the minimum" because it withdraws a
  consent join.html and the privacy page promise can be withdrawn here; it
  is a removal, not a preference, and hidden for nearly every family. The
  Practice
  Board card appears while live or owed, followed by **Account** (the plan
  line with See Premium and Restore, then
  Privacy · Terms); the clinician's "Open dashboard →" only for a
  clinician in a browser; and **"Moving to a new phone?"** at the foot.
  Gone from it: the week-by-week reps card (the daily goal and the rep line
  moved to Progress, beside the days-a-week buttons, with today's count
  under the daily goal; Home's corner is the gift button, to the Trophy
  Road), the game-card picker and the "Level 1 only" picker (saved
  values are ignored, so nobody is stuck: see each one's section), the Buddy
  & world card (the shop is Home's), the play-mode note, the age line, the
  page's subtitle, the divider, "Help" (the Talk to us tab is the same
  page), the backup's "Download file", and the clinician's code, key and
  message (the dashboard has them). **The "Founder key" link shows only
  after the five taps on "Account"** (the mic-numbers taps), on that visit;
  a founder still sees "Founder access ✓". Before adding a control back,
  ask whether a parent needs it here; a saved value with no control left
  must be ignored on read, never left to stick.
  - Reps in one line, on Progress since 22 Oct 2026: "A rep is one time
    <name> says their sound or word out loud, in practice, a game or a
    book. Silence never counts." (`repweektest`.)
  - No volume slider: the phone's side buttons set the level ("why can't we
    just use our phones to adjust volume on the side of our iphone?").
    `getProfile()` plays any saved level above zero at the one normal level,
    0.8; a volume of 0 stays muted, and only then Settings shows "Sound is off
    in Sona." with "Turn sound on". Never bring back a level control: a saved
    level nobody can change is how families got stuck at 30% once.
  - No parent code: the grown-ups check is always four number words (it stays
    for Settings, Progress and Talk to us). Apple wants a check before a buy
    screen only in its Kids category, which Sona is not in, so since 4 Oct
    2026 the offer a grey game or book opens skips it (see "TRIAL FIRST").
  - Focus-sound buttons show a grey "by ~Ny" and nothing else. Nothing in the
    code gates a sound by age, despite "Developmental order is real" below;
    building a real gate is Rachel's call.
  - Backup & restore sits behind a closed "Moving to a new phone?" link at the
    foot of Settings (`#moveBox`, same ids inside). It is still the only way
    practice, and a clinician's link, reaches a new phone or the iPhone app.
- **Practice syllables never spell "gay" or "poo"** (Travis, 30 Sep 2026):
  `syllables()` in `gamecontent.js` swaps them for "guy" and "pie". `soundmap`
  checks a NEVER_SAY list; add to it, never drop a syllable.
- **The word position drives every step and the games** (Travis, 30 Sep and
  22 Oct 2026). Every position is open to families again; the 1 Oct closing
  ("not built yet") is over. See "Word positions and the practice steps"
  below for the rules, the switches and Rachel's calls (`posladdertest`,
  `progtest`, `hwtest`, `kidtest`). Settings' picker hides itself only while
  `FAMILY_POSITIONS` opens a single position (then one line says which).
- **Child slots are never reused, and a removed child takes their saved tries**
  (`addKid` high-water mark, `removeKid` deletes that slot's clips; a page that
  leaves right after either waits on `Sona.clipsSettled()`).
- **Removing a child deletes every per-child key, the first child's too** (13
  Nov 2026, core audit B1): slot "" owns the plain keys, which removeKid used
  to keep (name, age, the grown-up's email, every try, in every backup code).
  The household's promises are carried out first: a free-era mark only that
  child held goes onto the others, an "ff-" code only in their pilot record
  becomes `sona.founding.v1`. `addKid` also clears every `PER_KID` key of the
  slot it hands out (a restore with a lower `hi` left another child's
  history there). Phones that removed a first child before this build still
  hold those leftovers: a one-time cleanup is Travis's call, not built.
- **"Undo last restore" puts the phone back** (B2): `Sona.undoImport` drops
  every "sona." key the snapshot lacks, then writes it, so a child the restore
  added goes again. It never drops a `NO_IMPORT` key (`NO_EXPORT` is inside
  it) or the clinician link (`sona.slp`, `slpok`, `slpticket`): an Undo
  neither grants nor takes away access. The snapshot still never expires.
- **A grown-up's no stops sharing** (clinician audit B1, B5): `sendProgress`
  and `syncHomework` send nothing while `slpShare === false`; Progress offers
  "Send progress to my SLP" only while `Sona.slpSharing()`; "No thanks" on
  join.html, on a phone already sharing with that clinician, also asks their
  dashboard to forget the child (Travis's call: today it deletes). join.html's
  consent line says "Never any audio: it is never uploaded or saved." (B11).
  `kidtest`, `betatest`, `slpcode`, `slpapi`.
- **After a quiet or turned-down try, Echo says it again, once** (audit 13 Nov
  2026; built on defaults, Rachel's to change). On the "Say it 5 times" page,
  "Try again" on the quiet card plays Echo's short line (the one a tap on him
  plays) before the mic reopens. In the word games (`sayplay.js`, every game
  built on it) and Feed Echo, the first quiet window or turned-down try of
  each word makes Echo say "Say... <word>." and "Go!" again (what "Hear it" or
  the mic button plays) and listen once more; the second waits on the mic
  button, as before, so a child the phone cannot hear is not asked on a loop.
  No new words, nothing on a timer, and silence still moves nothing.
- **A step win needs the whole round** (audit 13 Nov 2026; Rachel's to
  change). The practice page's 20-second cap ends a round with however many
  tries it heard; only a round with every try it asked for (`reps>=NEED`)
  that passes counts toward moving up a step (`Sona.rungWin`). A part-round
  still opens the game and still fills the jar, as before.

## Word positions and the practice steps (22 Oct 2026)
Travis, 22 Oct 2026: "a full, in-depth, thorough build-out of word positions
… Rachel talks about the importance of not just saying the sound of the
letter R, but to progress where we're doing re, ra, ru, and then we're doing a
full word and applying that to each letter … build that so it works in the
games … I'm not sure if only some need to do the progression, or if all of
them do. But let's at least just build it in so it's an option that can be
selected."

On 9 Nov 2026 Travis confirmed Rachel's approval of the family position
picker, the games following the chosen position and the starting-step picker.
The new syllable models still need their separate listening review.

- **Every position is open.** Settings' Word position (Beginning, Middle,
  End, Vocalic R, Blends, Mixed) saves `profile.wordPosition`, per child. The
  old `profile.practicePosition` (picks from before 1 Oct, pilot links) is
  never read again, so nobody's place changes without a grown-up choosing it.
  `FAMILY_POSITIONS` is still the switch that would grey one out. A speech
  therapist's homework names its own position, for its own sounds only, and
  under homework Settings shows it locked ("Set by the speech therapist's
  homework: …"); saving anything else never writes it over the family's pick.
- **A place each sound really has** (`Sona.soundPos`): vocalic R is R's;
  blends are R's, S's and L's (the picker says "tr, st, bl"); another sound
  picked there practises the start of words, and Settings says so ("Only R
  has vocalic R. S practices the start of words."), greying out a choice none
  of the child's sounds has. TH (v) has no start-of-word word a picture can
  show, so it practises anywhere in a word.
- **Ages 2 to 4 are never given vocalic R or blends from a grown-up's pick**
  (cluster reduction is typical to about 4, vocalic R comes around 7): they
  practise the start of words instead, and R at the end of a word, which IS
  vocalic R, is held the same way; their Mixed leaves those words out.
  Settings greys the two out ("· not for ages 2–4") and says why; the saved
  pick is kept for when they turn five. A speech therapist's homework still
  names its own place, Mixed included.
- **Each place climbs on its own:** the sound alone, that place's syllables,
  its words, sentences built on them, one step a round, one step past what
  was earned (the same rule as before). The start of a word keeps
  `g.stage[sound]`; other places live in `g.stageAt` ("R.m"), wins "R.m.2",
  inside the same progress record (reset, backup and removal treat it the
  same). The sound alone is shared (passed at one place, passed at all); R at
  the end of a word and vocalic R are one climb ("R.v"). A record from before
  this build (no `g.posV`) reads its old climb for the place of the homework
  it was made under, until its first new write copies it there: a child on
  Mixed homework is not sent back to the sound. A step with nothing in it is
  skipped, never asked (`Sona.ladderSteps`): that closed a bug where the
  fifth round asked the empty "talking" step, fell back to "rrrr", and two
  clean "rrrr"s marked a sound Mastered. In the compact Progress screen,
  each sound's row shows the current position and the next available step.
  For example, once the sound is earned at the end of a word, the row says
  "End · Words" while the new syllables are off. It shows "All steps done"
  after the last step. The daily practice climb keeps its original position
  in `run.pos`. Explicit homework words can still replace the bank, and games
  read the current position when they open.
- **"Each day's practice starts with"** (`profile.ladderStart`: the sound,
  syllables, words or sentences). Default: the sound, every step, as before.
  A later start skips the steps below it (they count as the child's for the
  stretch); a step down can still go below it (end on a success); a day that
  starts above the sound puts the mouth cue on its first round. Homework
  always starts at the sound, and Settings locks it.
- **Syllables at every place** (`gamecontent.js`, tables Rachel can read):
  middle `SYL_MID` ("ah-rah", hyphen kept so a voice reads two beats), end
  `SYL_END` (spelled as English endings: "ope", "oak", "ace", "edge"), vocalic
  R `SYL_VOC` (ar, or, air, ear, ire; Echo is given "are", "ore"; no "er"),
  blends `SYL_BLEND` (R trah, free, grew…; S **spa** never "spee", which said
  without its s is "pee", ski, snoo, smoh, stay; L blah…). Left out on
  purpose: "oss", "ohss" and "ahz" (each can sound like a rude word), and
  ends with no English spelling. **Asked only once someone has listened**:
  `SYL_POS_ON` ships EMPTY (nothing switched on yet); every place but the
  start of a word skips the syllable step, sound → words. `/listen.html` (grown-ups, linked
  from nowhere) plays every syllable in the practice page's own line, so
  Travis or Rachel can listen and switch a place on (one entry). `soundmap`
  holds every table to the never-say list (also as a blend said without its
  sound) and to the listening switches.
- **Sentences are English.** `SENT_FORM` says how every bank word sits in a
  sentence ("an egg", "milk", "Here are grapes", "the sun", "my mom", and no
  sentence at all for "think", "happy", the numbers); `posladdertest` fails on
  a bank word missing from it. The five frames are unchanged for a word you
  count. Echo is given a sentence without its full stop.
- **A step down stays on target** (`Sona.stepDown`): a sentence to its own
  word; a word to a syllable at its own place (R's vowel + R words by
  `STEP_SYL`: bear → air, four → or; an "er" word such as bird to the sound
  alone; others the syllable sharing the most letters, rabbit → rah), or to
  the sound alone where the place has no syllables switched on; a syllable to
  the sound alone.
- **The games follow the place.** Hoops, Soccer Goal, Dino Dig, Bubble Pop,
  Feed Echo and every sayplay.js game ask that place's words
  (`Sona.playWords`; `GAMES_FOLLOW_POS` is the one switch back), their few
  short picture words taken evenly from every place under Mixed
  (`Sona.playPool`: the shortest ten of all were never a middle word); the
  start-of-word themes only at the start of a word; Feed Echo's wrong pictures
  never carry the practice sound (`Sona.hasSound`) and are never a word of its
  own bank. Fruit Slice's cards: see "Games ask for more than the sound"
  (a place with no card syllables goes from the sound to its word, as the
  practice page does; the place comes from the homework's own words when it
  names some, `Sona.sylPos`). The books stay start-of-word.
- **Listening and booking.** A try at the sound alone or a syllable is never
  booked as a word place (the clinician's pass rate by position counts words
  and sentences only). A start-of-word syllable is judged exactly as before.
  At another place a syllable has its own rule (`_hearPlace`), because Apple
  writes a made-up syllable as whatever words it can, so its spelling is weak
  evidence either way. Pass: EVERY word heard (filler aside) is part of a try
  that is exactly the target, its usual-error form or a word `HEAR_ALIKE`
  lists, joined with a vowel's h dropped ("Ah rah", "Ara", "ah wah" for
  ah-rah; "are" for ar; five tries in one listen; a letter is read as its
  name, "E, C" for ee-see); never a run picked out of a longer phrase, or a
  grown-up's "is he" would spell "ice". Fail: every word is exactly ANOTHER
  syllable of that place ("or" or "er" for ar, "free" for trah), or no word
  carries the sound or its usual error ("taco", "is a" for ar; "way" for
  play: a blend keeps its other letter). Anything else is unknown and the
  shape check decides, as it did before Apple's listener: a word with the
  sound in it ("Oh row" for oh-roh, "Itchy" for ee-chee, "two" for oo-too,
  "Year" for ear, a grown-up's "the" for athe; "rabbit" for ah-rah too; an R
  or L melted into the vowel at the end, "E" for ear; a blend with its sound
  but not its other letter, "Three" for free). A try with its sound melted
  away is never a pass here ("ah" or "owe" is a vowel), nor a usual error
  spelled like another sound's syllable ("Ache" for age is K's). A grown-up's "say" sets aside only the words that spell the target
  ("say Ara" one, "say ah rah" two), and is never the "say" of "ay-say". A
  blend word said without its sound fails ("top" for stop). Not built yet: a child
  who pauses at a middle syllable's hyphen ("ah … rah") is counted two tries
  (each voiced burst is a try); look at that before switching Middle on. The
  website's shape check no longer fails a practice word for the hiss of its
  OTHER letters ("star", "chair"; a sentence by its practice word, never by
  "the" or "see" around it; a soft c or g only where it is surely soft, so
  "tiger", "girl" and "grew" are judged as ever), nor an S blend for its
  voiced ones ("snake", "smile"; "stop" and "ski" are judged as ever).
- **Clinical follow-ups:** review the new syllable tables, listening rule
  and `HEAR_ALIKE` before enabling any new syllable. Rachel can refine
  whether R's end and vocalic R share a climb, first-round and step-down cues,
  the age restrictions, and the sentence forms. The existing medial T bank
  includes water, letter and button (often a flap or glottal stop in American
  English). The medial V bank includes gloves, where V is in a final cluster.
  Family Middle and Mixed skip those four words until Rachel reviews the
  bank. Clinician assignments keep their existing pools and named words.
`tests/posladdertest.mjs` holds these rules; `kidtest` the Settings pickers;
`progtest`, `hwtest`, `gameasktest`, `heartest` and `soundmap` the rest.

## Code conventions
- `public/` is static ES5 — no build step, no framework, no bundler. It ships
  to the live site and the iOS shell reads that same site, so a web change is
  a shipped app change with no App Store review.
- `sona.js` is the single source of truth for state, entitlement and content.
  Pages read it; they don't reimplement it. One switch, honoured everywhere —
  when a rule lives in two places it drifts, and drifted rules are how the
  paywall and the free-mode copy ended up contradicting each other.
- Per-child data routes through `load()`/`save()` or `Sona.kkey()`. Anything
  in `PER_KID` that bypasses them is a promise the code doesn't keep.
- Entitlement is never granted from a URL parameter or an unverified page
  load. If a link unlocks something, a server verified it first.
- **In the iPhone app, Echo's voice plays as media, never Web Audio**
  (Travis, 1 Oct 2026: "Sounds not working again on books", with the
  phone-call volume slider on screen). After a page has had the mic open, an
  iPhone plays Web Audio as a call: quiet, and the volume buttons move call
  volume. Web Audio is also silenced by the ring/silent switch. So a voice line
  goes through `Sona.mediaPCM(bytes, {volume})` when `Sona.voiceAsMedia()`
  says so (the app), and falls back to the browser voice when it reports
  "failed". The practice page, Fruit Slice, Feed Echo, the books, the Say &
  Play games and Bubble Pop all do; a new page that speaks does too. The
  browser keeps Web Audio, where a tap unlocks it. `iphonepolishtest` pins it.
  A media element plays through the ring/silent switch, so **on Sona's own mic
  the page turns that off** (15 Oct 2026, "Everything off": see "Sona's own
  microphone in the app" below): Echo's media voice is silent on a silenced
  phone. An App Store build without the plugin plays through it as before.
- **So do Sona's chimes** (2 Oct 2026): the "heard you" chime rings the moment
  the mic closes, exactly when Web Audio is a quiet phone call. `Sona.sfx`
  decides, once, for every page: in the app each chime is written down from
  its own recipe as a short recording and played as a media element (one
  element a chime, the level in the samples, `CHIME_MEDIA` in `sona.js`, set
  without a phone to listen on); a refused element falls back to Web Audio,
  never to silence; a muted Sona plays none; the browser keeps Web Audio. When
  a chime may ring is still each page's own rule (never over a mic). Piano
  Tiles' notes and Bubble Pop's pops are media in their own pages. **Still Web
  Audio in the app:** the sounds Hoops, Soccer Goal, Dino Dig and Fruit Slice
  make themselves (the swish, the kick, the roar, the splat).
- **Sona's own microphone in the app: no phone-call audio** (Travis, 12 Oct
  2026: the volume buttons moving "call volume" and sounds playing with the
  phone on silent, "yeah start building it now"). While a web page captures,
  WebKit switches the whole app to call audio (PlayAndRecord + VideoChat +
  voice processing), and no page setting can stop it. So in an app build
  whose SonaSpeech plugin has `micOpen`, the native side owns the mic
  (AVAudioEngine, `.playAndRecord` + mode `.default`, no hands-free
  Bluetooth) and streams PCM to the page; the NATIVE MIC block in `sona.js`
  (`Sona.micOpen`, `micProbe`, `micSource`, `micRecorder`, `micDeaf`,
  `micStats`) feeds it through an AudioWorklet into the very analysers every
  listening page already reads. Every page keeps its literal getUserMedia as
  the fallback: browsers, every App Store build before this plugin, a refused
  worklet, and `NATIVE_MIC_ON = false` (the website kill switch; one phone:
  `localStorage "sona.nativemic" = "off"`) all listen exactly as before.
  **Every bar is unchanged**, but the sound reaching it is not: no automatic
  gain, no noise suppression. A one-number boost (`NATIVE_MIC_GAIN`, ×1.0)
  exists for the phone test, and changing it is Rachel's call, as is
  `micDeaf`: frames from a paused or starved native mic never set a room
  floor. The plugin ships through `scripts/install-ios-speech.py`, so it
  needs a new App Store build; SPEECH_PLUGIN.md holds the phone checklist
  and the numbers to send back. `nativemictest` (with `tests/_nativemic.mjs`,
  a fake phone) plays the app path, `micquietgamesowntest` and
  `repguardowntest` the quiet rules on it, and `heartest` pins the Swift.
  **On silent, nothing plays** (Travis, 15 Oct 2026, asked "When the iPhone
  is on silent, what should Sona do?", picked "Everything off": "nothing
  plays, Echo included, like most iPhone games"). On Sona's own mic every
  page sets
  `navigator.audioSession.type` to `"transient-solo"` as it loads
  (`AUDIO_SESSION_TYPE` in `sona.js`, THE SILENT SWITCH): Echo's voice,
  Rachel's sound, "Go!", the chimes, the notes, the pops and the games' own
  sounds all follow the switch, and a parent's music still pauses when Echo
  talks. Never `"ambient"`: it mixes, so Spotify would play into the open
  mic. WebKit refuses its own mic while the type is set, so every way to it
  (the phone's "not now", a fault, the off switch, a page's own getUserMedia
  line, a parked page) sets `"auto"` first, for the rest of that page, and a
  page on the off switch writes `"auto"` as it loads (WebKit holds an earlier
  page's setting across page loads). A browser and an App Store build
  without the plugin are never touched. The plugin's `sessionOff()` now
  leaves the app's session `.ambient` (it was `.playback`), so the robot
  fallback voice follows the switch too, but only from the next App Store
  build; the page half is a web deploy. **To take it out, set
  `AUDIO_SESSION_TYPE` to `"auto"`**: every page then writes `"auto"` as it
  loads, which also clears the setting a family's open app still holds.
  **Never revert this block, and never roll speaksona.com back to a
  deployment from before it (Vercel's Instant Rollback included), while an
  app build with `micOpen` is in families' hands.** WebKit keeps
  `"transient-solo"` for as long as the app stays open, and code without the
  block never gives it back, so WebKit refuses its own mic (every fallback,
  and every listen once `NATIVE_MIC_ON` is `false`) until the family closes
  the app fully and opens it again. The off switch works only on code that
  has this block (`nativemictest` plays it, and `"auto"`). **For Rachel:** a
  child on a silenced phone hears no Echo and no sound to copy until a
  grown-up flips the switch, and nothing on screen says why.
- Comments explain *why*, especially where the obvious implementation is
  wrong. Match the surrounding density.


**Daily rep goals and weekly goal days** (Travis handoff, 5 Oct 2026).
Home uses the shared read-only `dayGoal()` count: today's practice tries plus
accepted game and book asks. **The default is 30 reps a day at every age**
(Travis, that evening: "we'll just set the default to thirty reps per day.
Right now it's set to fifty", which it was for ages 5–8; "if they say three
days per week, that will make their goal ninety reps a week"), and 4 days a
week for a family never asked. Setup asks the minutes a day (22 Oct 2026: 5,
10 or 15, saved as 30, 60 or 90 reps a day) and no longer the days; on
Progress grown-ups choose 3, 4, 5 or every day and a daily number (in
Settings until 22 Oct 2026), and a number picked there is kept. **"Every day" is 7 again**: for a few hours on 5
Oct a saved 7 read as 5. An
active clinician assignment keeps precedence over the family's daily number.
These are product defaults, not a research-established treatment dose.

`sona.goaldays.v1` is per child, backed up and removed with that child. It
stamps a day once when a real counted rep reaches the goal. Raising the goal
later cannot erase it. A DOM-only status appears once that day, for four
seconds, without audio, confetti, a focus change or any interception of play.
An invisible page stamps without displaying it. Opening Home earns nothing.
Monday–Sunday goal stamps feed the weekly goal streak, with earlier practice
days (before 5 Oct 2026) preserving existing weeks. An unfinished week does not
break the prior completed-week streak. `momWeek().days/done` remain actual
practice days for the clinical summary; `.metDays/.goalDone` serve the goal.
Game and book reps remain outside outcomes, clinician summaries, shared
progress and homework reports. They earn trophies (TROPHY1), and a goal day
they complete can count on the Practice Board if a grown-up turned it on
(BOARD2; the board ships switched off). Progress, under the daily goal,
explicitly explains the homework report's practice-only count. No child name enters goal analytics.
`dailygoaltest`, `repweektest`, `momweek` and `booktest` pin the boundaries.

Rachel's follow-up review belongs in the development record, not a warning
flow or an approval screen for families:

| Review question | Product behavior shipping |
|---|---|
| Daily default |30 at every age, adjustable; setup's 5 / 10 / 15 minutes are 30 / 60 / 90|
| What a rep means |Voiced practice try, accepted game ask or accepted book word; no silence|
| Homework and play |Home includes play toward the displayed goal; clinician report stays practice-only|
| Weekly target |4 days by default (setup no longer asks); Progress 3, 4, 5 or every day; earned-day stamps|
| Book check limitations |One accepted word is a play rep, without a clinical correctness claim|
