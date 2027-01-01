// Runs every suite in order; exits nonzero if any fails.
// Locally: `node tests/run-all.mjs` (needs playwright — see _env.mjs).
import { spawnSync } from "child_process";
import { writeSync } from "fs";
import { fileURLToPath } from "url";
import path from "path";

const dir = path.dirname(fileURLToPath(import.meta.url));
const SUITES = [
  "studiotest.mjs", // Topic matching, authoring, moderation and guided content
  "studioWorldGuidedtest.mjs", // Personalized game routes and creation controls
  "studioBlueprinttest.mjs",
  "studioCopilottest.mjs",
  "studioAccesstest.mjs", // Separate parent & SLP creation rights
  "studioSharingtest.mjs", // Signed drafts, family login binding and removal
  "studioDashboardtest.mjs", // Scoped creation, review and publication
  "studioMotiontest.mjs", // Programmed trajectories and tones
  "studioScripttest.mjs", // Bounded game language, solver, art and coloring
  "studioOriginalApitest.mjs", // Model, review, usage limits and signed delivery
  "studioImagineParitytest.mjs", // Deterministic private scene generation
  "studioImagineApitest.mjs", // Signed Studio drafts from strict design choices
  "studioImagineDashboardtest.mjs", // Clinician edits and family handoff
  "studioOriginalDashboardtest.mjs", // Per-family authorship and revisions
  "studioPlaytesttest.mjs", // Author-side diagnostics, reachability and visual reuse
  "studioAuthortest.mjs", // Private staging writer and export
  "studioJobstest.mjs", // Durable generation worker, rights and retries
  "studioReadinesstest.mjs",
  "studioRetryGuidancetest.mjs",
  "studioBenchmarktest.mjs", // Capped, resumable staging trials
  "studioCoststest.mjs", // Aggregate ledger and interactive cost estimates
  "syntaxtest.mjs",// SYNTAX1: every inline script parses — a broken block kills its whole page
  "domaintest.mjs", // APPHOST1: the app moves to app.speaksona.com and each phone's Sona moves with it, once, from www (never overwriting, never from another site)
  "freetest.mjs",  // FREE1: Sona is free — the two switches agree and no door takes money
  "telemetrytest.mjs", // TELE1: the funnel is measurable, and carries nothing about a child
  "chartertest.mjs",   // CHARTER1: $59.99 for the first 50 families, then $99.99 — true by construction
  "shiptest.mjs",      // SHIP1: what reaches the phone — the header that makes a deploy visible, without re-downloading the app every page
  "landingtest.mjs", // LANDING1: speaksona.com's Start free pop-up: who they are, the lead, then the App Store
  "bfmailtest.mjs", // BFMAIL1: an SLP opt-in during Black Friday gets one email about the deal, once, with a real unsubscribe
  "nurturetest.mjs", // NURTURE1: a new sign-up gets the welcome now and the 5-minute email tomorrow, once each, with a real unsubscribe
  "mailtest.mjs", // MAIL1: every email goes through lib/mail: GoHighLevel (upsert, then send; a 429 once more; email DND on unsubscribe) when set, else Resend as before
  "contactstest.mjs", // CONTACTS1: every grown-up's email joins Resend's contacts in its segment; nobody is re-subscribed; unsubscribes go both ways; Kit's leavers first
  "replaytest.mjs", // REPLAY1: PostHog session recording only on four grown-up screens on speaksona.com, played with the real recorder: no name, no address, nothing typed, never the speech therapy question or its answer, nothing past the hand-off
  "reporttest.mjs", // REPORT1: the weekly progress report: only a household that asked sends a few numbers a child (never a name or a voice), never from Home; Monday's email from Rachel, once a week
  "weeklytest.mjs", // WEEKLY1: the Monday email: every parent on the list once a week after their three welcome emails, never one who left or a speech therapist or a household already getting the real report; the example is the real report's lines; Settings' switch turns the real one on and off
  "stripehooktest.mjs", // STRIPEHOOK1: Stripe tells GoHighLevel about Sona Pro: only a signed event, only a Pro subscription, start/converted/renewed/cancelled/resumed/payment problem/ended once each, the clinician's own email and nothing about money
  "rcwebhooktest.mjs", // RCHOOK1: RevenueCat tells Sona when a parent's Premium starts, renews, is cancelled or ends: only RevenueCat's own header gets in, the sales emails stop for a buyer, "Your free days end soon" and "We miss you at Sona" go once to an address on Sona's list, and Kit is gone
  "launchtest.mjs", // LAUNCH1: the family app is locked until launch day (Friday 2 Oct), one email box, a team door, open by itself
  "soundmap.mjs",  // every sound is scorable + the daily ring can actually fill
  "storytest.mjs", // STORY1: episode beats, chapter pacing, cliffhanger
  "kidtest.mjs",   // KIDS1: per-child progress, switching, family-wide entitlement
  "slpcode.mjs",   // CODES1: SLP family credential — verified redemption, honest gate
  "slpapi.mjs",    // SLPAPI1: the clinician's roster — invites ahead of the family, removal, meta the device can't overwrite
  "referraltest.mjs", // REFER1/CHAT1: refer 3 paying SLPs and your own Sona Pro is free (never a family, only a new account takes a code) and the dashboard chat button (keyboard dictation, no speech API)
  "partnerguardtest.mjs", // Family links disable public checkout in either order
  "partnerinvoicetest.mjs", // Paid parent invoices, including renewals
  "partnerdashboardtest.mjs", // Separate links in the browser, never in the app
  "partnerparenttest.mjs", // Public-content checkout and client exclusions
  "familylogintest.mjs", // FAMLOGIN1: a login the clinician makes, typed into the app: the link's access and walls, never consent, the password once and only hashed, the family's own password, Log in on the first screen
  "childgamestest.mjs", // CHILDGAMES1: the games a therapist picks for a child: hidden on Home, never sold, never access, gone with a grown-up's no
  "slpapptest.mjs", // SLPAPP1: the clinicians' own app: sign-in by the emailed code, the dashboard there selling nothing, Delete my account (code kept closed, syncs dropped, old community posts scrubbed), the /slps loop
  "caseloadtest.mjs", // CASELOAD1: the clinician's plans ($59.99 for you, $59.99 more for the caseload) — who is covered, grandfathering, own phone, parent invites
  "practiceplantest.mjs", // the app's practice plan: a note becomes a sound, a place and Sona's own words, nothing else
  "ttsroutetest.mjs", // voice provider, delivery cache, safe fallback and request deadline
  "voiceclienttest.mjs", // actual playback source, old-cache refresh and complete spoken turns
  "chargepacingtest.mjs", // listen/model/child-turn handoff and replay ordering
  "readtest.mjs",  // books never go silent: browser-voice fallback when TTS dies
  "booktest.mjs",  // BOOKS2: full-screen pages; say the key word to turn the page — Say & Play's check, a quiet mic, silence never turns it, no practice data
  "targetsoundtest.mjs", // A chosen sound stays per child, drives the bookshelf, and keeps assigned homework first
  "arttooltest.mjs", // ART2: the book and game art tools never draw over hand-made art
  "setupreeltest.mjs", // SETUPREEL1: setup's game reel: a clip and a poster for every game on the list (never Coming soon), H.264 with no audio track, moov first, 540 x 720, under 300 KB and 60 KB
  "homereeltest.mjs", // HOMEREEL1: Home's card clips: a clip and a poster for every story day's game and every game of the day (read from sona.js), H.264 High 4.0 with no audio track, moov first, 540 x 720, under 300 KB and 60 KB, the poster its first frame
  "soundmarktest.mjs", // SNDMARK1: only the practice sound's letters are orange, for every bank word
  "gameasktest.mjs", // GAMEASK1: what a game's say-it card asks for: the sound, then one syllable, then a short word; what was earned (an old Settings pick is dropped), the practice page's floor, homework; it only reads
  "posladdertest.mjs", // POSLADDER1: every word position open, each with its own climb (sound, its syllables, its words, its sentences), "Each day's practice starts with", English sentences, the games' words; new syllables only once listened to
  "trophytest.mjs", // TROPHY1/COIN3: trophies follow the honest rep, a day at the goal is 30 whatever the goal, never spent or lost; coins no longer minted, a hardened wallet, never sold
  "boardapitest.mjs", // BOARDAPI1: the Practice Board server, built dark: fails closed, the phone never confirms itself, a day counts once and never early, deletion always works, nothing about a child kept
  "momweek.mjs",   // parent weekly goal + streak math + the three UIs
  "dailygoaltest.mjs", // daily rep goals, quiet once-a-day celebration, and weekly goal-day streaks
  "repweektest.mjs", // REPWEEKS1: the reps in Home's gift button and on Progress — one count everywhere
  "besttest.mjs", // BESTS1: each child's own best in a game — per child, only ever up, never practice data or shared; Home's "Best 17" tag
  "nativefamilytest.mjs", // native family entry; clinician routes stay browser-only
  "onboardingtest.mjs", // reviewed setup, permission and explicit handoff
  "setupscreenstest.mjs", // SETUPNEW1: setup's new screens: a live hello, the reel full screen with its heading faded away (posters where clips cannot play), the problem before and after, no sound at all, Rachel on her own, minutes as the daily goal, the reminder ask only where it can be kept
  "setupsteadytest.mjs", // STEADY1: setup's name step holds still while the iPhone keyboard comes and goes, a name is typed and an age picked
  "iphonepolishtest.mjs", // spoken revive, cancellation and native audio format
  "progressreviewtest.mjs", // honest parent counts, local clips and explicit sharing
  "repguardtest.mjs", // non-speech evidence cannot create practice
  "repguardowntest.mjs", // the same non-speech and loud rooms on Sona's own mic in the iPhone app: never a try
  "speechevidencetest.mjs", // SPEECHEV1: that rule in room noise, at 30fps, for held/quiet sounds and early answers
  "betatest.mjs",  // onboarding flow + beta pulse + founding banner
  "calltest.mjs",  // Coach Call script variants + weekly cap (dev-gated)
  "packtest.mjs",  // call memory, wins card, buddy sprites, adventure tile
  "voicetest3.mjs",// TTS line composition + syllable card rotation
  "progtest.mjs",  // sound rotation + ladder cap + daily goal ring
  "shapetest.mjs", // sound-shape gate vs real recorded sounds
  "gatecheck.mjs", // parent-gate hardening on adult-only pages
  "familynavtest.mjs", // FAMILYNAV1: one grown-ups bar, identical and in the same place on every grown-up page
  "talktest.mjs",  // Talk to us: feedback only (no calls), reply-only email, nothing about the child
  "familyfeedbackapi.mjs", // the family feedback route: same-origin, capped, stored or delivered, never the lead/pilot hooks
  "fittest.mjs",   // device-matrix fit: SE→Pro Max, zoomed display, landscape
  "zoomtest.mjs",  // ZOOM1: a double tap never zooms the app; grown-up pages keep pinch, game boards keep none
  "day1.mjs", // the day: one story, then three games
  "homesessiontest.mjs", // one age-appropriate Home session, current goals and resume precedence
  "homepickstest.mjs", // Today's picks: two games of the first shelf's group, stable for the day, read only, never a book
  "shoptest.mjs", // SHOP1/OWN1: the Buddy Shop; a kept household owns everything, a new family gets the rest with coins (hold "Get it", give it back), road items show their trophies
  "roadtest.mjs", // ROAD1/LEVELS1 on Home and the road: one tap still plays, "Pick a level" once per game when a level opens, the level badge, an old "Level 1 only" ignored; Home only reads
  "questtest.mjs", // QUEST1: the 14-day daily adventure; Home only reads, a round of today's game finishes the day once, a sticker never coins, a new day is the next game day played or not (CAL1), ages 3-4 get their own
  "talkstorytest.mjs", // TALK1: Day 1 talks in the child's own sound: five stories (R, S, L, Z, F), every page's word starting with its sound before a vowel, Day 1's slot by the child's sounds (a Day 1 finished stays what it was), the player's word moment (three sayings, silence never turns a page, Not now reads on with Next), the day finished on the intro's last word, the replay
  "talkmoretest.mjs", // TALKMORE1: later talking stories after the 14 days, one a day in the child's own sound (homework first), each off until ready (pictures drawn, Rachel's reading); kept by id, a skipped one comes back, then the game of the day; nothing changes for a child before Day 14 or without one
  "storycoretest.mjs", // STORY1: the daily story's rules in sona.js: the fourteen stories come before the game of the day for every child, a new story every calendar day played or not with a skipped one coming back (CAL1), Premium by the books' rule (never the demonstration window, never a locked card on a phone that cannot buy), one sticker a finished day, the offer a locked card opens, a story's game hands back to its story
  "homestorytest.mjs", // Play Map: original portrait story and action, real completed days, locked tomorrow, no child sound picker/video, doors, earned games, access/routes/history and quiet behavior
  "compacthometest.mjs", // Entire Home, including doors and found games, fits supported phones and iPads; Arcade still scrolls
  // adventuretest is run in two parts (its wrappers set ADVENTURE_PART): whole,
  // with fourteen stories, it took about 290 s of the 300 a suite gets.
  "adventureplaytest.mjs", // STORY1: the story's player: entitlement before any sound, the website waits for a tap, the app plays as media, ages 3-4's scenes, sound off, Skip, "Let's go!", the ending and its sticker, the buddy on its painted spot at a phone, nothing written but seen
  "adventurespotstest.mjs", // STORY1: the buddy on every story's painted pages at an iPad, on its spot, in its pose, clear of the card, Echo and every button
  "storygametest.mjs", // STORY1 Days 4-14: the page that plays Codex's eleven games inside the story: the games' test host's shell and words, entitlement before any file, mic or sound, both ages for every game, and Day 4 played from "Let's go!" to its sticker
  "daily-contenttest.mjs", // All eleven new days require real controllers, both age paths, short story acts and actual setting/earned-ending art
  "daily-waterwheeltest.mjs", // Day 4: real water routes, gates and split flow; speech widens joins, with honest progress and safe interruptions
  "daily-postboattest.mjs", // Day 5: steer, dock, transfer parcels and tow a separate raft; speech calms water without delivering for the child
  "daily-bakerytest.mjs", // Day 6: catch ingredients, stir, shape, bake and sort real batches; speech steadies pours and widens useful heat
  "daily-bridgetest.mjs", // Day 7: winch, rotate and lower supported bridge pieces, then steer both carts to the real door; speech steadies loads
  "daily-lanterntest.mjs", // Day 8: true supply/bulb/return circuits, manual switches and short repair; speech traces live paths and widens real catches
  "daily-trainlinetest.mjs", // Day 9: join rail ends, route and stop a real train, transfer pictured passengers and return the crew; speech widens joins and slows travel
  "daily-kitetest.mjs", // Day 10: fit pictures, continuously sew, thread front/back, swap real tail weights and steer balanced flight; speech steadies cloth and calms gusts
  "daily-nestlifttest.mjs", // Day 11: choose real counterweight sums, wind and brake the loaded lift, hand over each bundle and slide the quilt into its room; speech damps actual sway
  "daily-concerttest.mjs", // Day 12: strike and pluck real owned instruments, play timed phrases, arrange and conduct an earned concert; speech slows beats and widens the actual window
  "daily-rooftopstest.mjs", // Day 13: load, aim and launch real seeds, bank off the awning and grow every planter; speech calms actual drift without planting for the child
  "daily-observatorytest.mjs", // Day 14: true gear meshes transmit signed ratios to the sun, moon and stars; real motor work, idler correction and speech-assisted valid catches
  "daily-narrationtest.mjs", // Three spoken story acts and an ending earned through actual play, using the existing quiet audio owner
  "daily-directionstest.mjs", // Real rapid tool/rail/cart transitions retain essential owned directions; paused or finished tasks cannot leak stale cues
  "daily-storyendingtest.mjs", // A real narrated railway finish waits for the owned home cue before every ending sentence and the child's Continue
  "daily-previewtest.mjs", // Local review serves the real speech/story game, returns safely, stays loopback-only and leaves production access untouched
  "activitytest.mjs", // play library: age suggestions, game routes, safe browsing and fit
  "freemiumtest.mjs", // local Premium preview: parent gate, session trial, free games and route boundaries
  "websalestest.mjs", // WEBSALES1: families no longer pay on the website — the trial page and Settings in both states of the switch, and never a price flash
  "pausetest.mjs", // interruptions preserve one practice flow and release local device resources
  "completiontest.mjs", // adventure recap, honest history, finish routes and prompt volume
  "simpleplaytest.mjs", // Peekaboo (the simple-play engine; Bubble Pop left it on 1 Oct 2026): deliberate play, honest voice feedback, safe interruption
  "feedtest.mjs",  // Feed Echo: littles tap-and-say loop, growth, deck placement
  "iaptest.mjs",   // Apple IAP rail: native paywall, purchase/restore, web untouched
  "trialfirsttest.mjs", // trial first: the price before the first game, nothing free where Sona can sell
  "homeoffertest.mjs", // HOMEOFFER1: a family locked out who never saw the free days on this phone gets the plan screen once from Home; never again, never for anyone who keeps the free version or already saw it
  "planwordstest.mjs", // PLANWORDS1: the store answer (monthly only, eligibility, late answers) and every sentence the iPhone price card may show
  "pricescreentest.mjs", // PRICE1: the one-plan iPhone price card in every store state: no typed figure, no reminder words, never a dead end
  "setupbuytest.mjs", // SETUPBUY1: a new family end to end: setup, the price, a purchase, then the microphone, the hand-off and the first game
  "freeplaytest.mjs", // FREEPLAY1: one free Fruit Slice round before the price (built switched off)
  "heartest.mjs",  // HEAR1: on-device recognition verdicts — poopoo fails, unknown never does
  "wordturntest.mjs", // one local transcript per saying, no answer hint or stale native session
  "practicewordchecktest.mjs", // random words cannot earn native practice reps; each word is checked separately
  "wordgametest.mjs", // Say & Play and Feed Echo require a fresh verified word on the iPhone
  "arcadewordchecktest.mjs", // all round-game checkpoint/life cards reject clear unrelated words
  "trialstest.mjs", // TRIAL1: the free-week report: a trial's start, its days with play and how it ended, under the anonymous id only; /api/track, /api/revenuecat, /api/founders/trials and /leads.html
  "notifytest.mjs", // NOTIFY1 and NUDGE1: one local reminder the day before the free trial ends: only on a build that can, only once allowed, armed by a trial purchase or the daily check, taken back when no trial is on, never a name, nothing leaves the phone
  "loadtest.mjs",  // LOAD1: per-game loading scenes, ticket pill, ghost reveals
  "mictest.mjs",   // MIC1: a declined mic is never a dead end; the consent copy is true
  "hwtest.mjs",    // HW1: SLP homework replaces what the app would have picked
  "pauseaudiotest.mjs", // interrupted playback and native starts cannot outlive their practice phase
  "micquietpracticetest.mjs", // the practice screen never plays a sound into a live mic (no iPhone call mode)
  "loudroomtest.mjs", // a room too loud to be a room is never a try, in any window of an attempt
  "micquietgamestest.mjs", // the eight games never play a sound into a live mic; STAR MODE is gone
  "micquietgamesowntest.mjs", // the same quiet rules on Sona's own mic in the iPhone app: the card, a lock mid-ask, the background, a refusal
  "nativemictest.mjs", // NATIVEMIC1: in the iPhone app the mic is Sona's own (no phone-call audio): same child, same answer, every exit closes it, nothing plays into it, no audio leaves
  "slicetest.mjs", // SLICE2: Fruit Slice is a round: three waves, the say-it card between them, a giant watermelon win; the child's own best is fruit in a row (Beat Your Best)
  "superslicetest.mjs", // SUPERSLICE1: say the sound once, quick or held, mid-wave for ten seconds of Super Slice; its fruit are extras and its drops are free; a rep on the week's count, never practice data
  "stacktest.mjs", // STACK2: Block Stacker is a round: three floors on the practice page's five, a rocket to the moon
  "arcadespeechhelptest.mjs", // spoken help changes live game motion and preserves quiet, local microphones
  "tilesspeechtest.mjs", // a spoken sound earns temporary slower keys; quiet mic and native verdict
  "tilestest.mjs", // TILES2: Piano Tiles is a round: three songs a child knows, the same speed on every screen, a finale that waits
  "runtest.mjs", // RUN2: Sound Sprint is a race: park, beach, forest, a checkpoint card between, a finish line that always wins; a child's first three races open on Echo's how-to-play card
  "glidetest.mjs", // GLIDE2: Flappy Glide is a flight: three legs, a cloud rest card between, a fireworks landing; the balloon floats
  "risetest.mjs", // RISE1: Rise Up: drag a shield to push falling blocks off a rising balloon; three stretches, the say-it card between, five clouds at the top
  "sayitcardtest.mjs", // SAYIT1: the six round games' say-it card speaks (ask, Rachel's take, "Go!") before it listens, and is never frozen; a child answering right on "Go!" is heard
  "firstgametest.mjs", // FIRST1: setup goes straight to the first game; its end card is the one offer; Home greys the rest
  "sayplaytest.mjs", // SAYPLAY1: the twenty Say & Play games: only a voice moves them, quiet mic, no practice data
  "wordpictest.mjs", // WORDPIC1: every Say & Play game, and the daily adventure's, shows the word's picture, not an empty box
  "playgamestest.mjs", // PLAYGAMES1: Hoops, Soccer Goal and Dino Dig played through: the word earns the move, every round ends on a win
  "racecartest.mjs", // real steering, brakes, speech slow-road powers, eight pit stops, fit and interruption safety
  "flowertest.mjs", // FLOWER1: actual poured drops grow a plant, speech widens the shower, progress survives help
  "castletest.mjs", // CASTLE1: real crane and lowering controls, speech steadies the rope, eight architectural placements
  "pizzatest.mjs", // PIZZA2: rolling, real coverage, topping drags on moving spots, the word as the last topping, controlled baking, cuts; the word starts the step and nothing else
  "spacetest.mjs", // SPACE2: real thrust, steering and soft touchdowns on eight planets; the word brings the flight and nothing else
  "monstertest.mjs", // MONSTER1: real salon gestures, persistent styling and speech-assisted tools
  "rocketblasttest.mjs", // ROCKET1: pull-and-release physics, five real planet arrivals, speech-widened landing rings
  "snowmantest.mjs", // SNOWMAN1: real snow rolling and stacking, the child's own hat and neck, Echo once a visit, the see-through demo
  "voicedoctest.mjs", // VOICEDOC1: every line Echo can say is in VOICE_SCRIPT.md and the checker can still read each page (it was out of the battery, so a moved line broke it unseen, 5-9 Nov 2026)
  "traintest.mjs", // TRAIN1: held driving, real station stops and hand-placed passengers, speech-slowed travel
  "puppytest.mjs", // PUPPY1: moving fur patches washed only by real water particles, speech-steadied puppy
  "bedtimestarstest.mjs", // STARS2: continuous constellation tracing; five of twelve surprise pictures a round, kept for the child; the word starts the picture and nothing else
  "peekabootest.mjs", // PEEK1: Peekaboo on the Say & Play engine: the word hides the picture, a wrong door glows the right one, silence never finds it
  "fishtanktest.mjs", // FISHTANK1: hand-released sinking food, moving mouth catches and speech-calmed swimming
  "giftstest.mjs", // GIFTS1: five physical unwrapping mechanisms and speech-assisted handles
  "caketest.mjs", // CAKE2: real circular mixing, caught batter, piping in picked colours, custom fruit, a new birthday buddy and their candles every round
  "balloonpartytest.mjs", // BALLOON2: the word brings only the balloon; a buddy's party, new colours and ring order every round, the last two rings sway
  "robottest.mjs", // ROBOT1: rotate real circuits, speech blueprints, eight assembled parts
  "treasuretest.mjs", // TREASURE2: drawn sailing routes, solid islands, a new voyage every game and the route kept on the map; the word starts the sail and nothing else
  "dinotest.mjs", // DINOS1: Dino Dig's four dinosaurs: each dug to its own finale, in order, per child, round again after the last
  "bubblestest.mjs", // BUBBLES1: Bubble Pop played through: the word blows the bubbles, the finger pops them, the pops are media in the app, every round ends on a win
  // The three story games (STORY1). lighthousetest and bridgetest are run in
  // parts (their wrappers set LIGHTHOUSE_PART / BRIDGE_PART), each well under
  // the five minutes a suite gets: whole, Light the Way took about 260 s and
  // Puzzle Bridge about 400 s on a busy machine (22 Oct 2026).
  "lighthouseplaytest.mjs", // LIGHTHOUSE1: Light the Way (Day 1) played through: the word lights the lamp, the finger holds the light on each lost boat, the town's windows last, the end card hands to the story; a locked phone goes Home before any mic
  "lighthousehelptest.mjs", // LIGHTHOUSE1: Light the Way's help ladder for both ages: seconds searching or decoys lit, never waiting; every boat comes home with no more speaking
  "lighthousefittest.mjs", // LIGHTHOUSE1: Light the Way at four sizes: no scroll, the light above the finger, every boat and window on the visible sea; played again from Home's row, Play again starts a clean round (FOUND1)
  "winduptest.mjs", // WINDUP1: Wind-Up Toys (Day 2): the word pops the key, the finger winds and lets go at the star (ages 3-4: wind until it rings), every toy wakes, the end hands to the story
  "windupreplaytest.mjs", // WINDUP1 / FOUND1: Wind-Up Toys played again from Home's row: Play again starts a clean round (no toy awake, no parade, the cuckoo shut) played to its own end card, Back home goes Home, the story record untouched
  "bridgeplaytest.mjs", // BRIDGE1: Puzzle Bridge (Day 3) for ages 5-8: the word calls a stone, a tap turns it, a drag slides it, the river rises, every stone fits, the end hands to the story
  "bridgelittletest.mjs", // BRIDGE1: Puzzle Bridge for ages 3-4 (the same shape, a bounce back from the wrong hole), Calm river, Reduce Motion (nothing slides)
  "bridgefittest.mjs", // BRIDGE1: Puzzle Bridge's buddy, the fit from 320 px to an iPad, the drawn stand-ins and keyboard play; played again from Home's row, Play again starts a clean round (FOUND1)
  "buddyplaytest.mjs", // BUDDY2: the child plays as their own buddy in eight games; a fox child keeps today's Fruit Slice and Block Stacker pictures; the engines cheer the buddy's own pictures, never Echo's
  "levelstest.mjs", // LEVELS1 in the five round games: Level 1 is today's game, a level changes only the finger's part, every help reads Level 1's numbers, each level keeps its own best
  "levelsplaytest.mjs", // LEVELS1 in Bubble Pop, Hoops, Soccer Goal and Dino Dig: the page hands the level to the engine, the help is Level 1's, the start card names it; Feed Echo keeps one
  "slptest.mjs",   // SLP1: the clinician dashboard — live Today, honest register, one door, real remove, the note
  "boardtest.mjs", // BOARD2: the Practice Board's phone half, built dark: nothing shows while off, a grown-up's email turns it on, a goal day goes once with 10 reps, Home sends nothing, deletion always works
  "sessiongamestest.mjs", // SLPPRO1: Session games: the AI picks Sona's own games (the catalog held to sona.js), read strictly, never a caseload name; Play now's server yes; game ideas
  "sessplaytest.mjs",      // SESSPLAY1: a game played in a clinician's session: set to the child's sound, every game open in the tab, the family's storage untouched, nothing sent, back to Session games
  "slpworkflowtest.mjs", // quick homework, child navigation, feedback/call UI and failure recovery
  "slpreviewlisttest.mjs",
  "slpfamilyhandouttest.mjs",
  "slparchiveworkflowtest.mjs",
  // slpcommunityapi.mjs and slpcommunitytest.mjs went with the clinician
  // community (Travis, 17 Nov 2026: removed from the dashboard); the delete
  // of an account still scrubs its old posts, pinned in slpapptest.
  "slpfeedbacktest.mjs", // authenticated feedback, call requests refused; confirmed receipt only
  "slpdesigntest.mjs", // SLP workspace: filters, failure recovery, bulk assignments, mobile layout
  "craftedarttest.mjs", // every Feed word has loadable, usable illustrated artwork
  "arttest.mjs",   // ART1: every sticker renders, fits its box and stays in the safe band
];

// The failed suites are named again at the very end: CI's log runs to about
// 7,000 lines, and a tool that can read only its last few thousand could see
// "1 SUITE(S) FAILED" but not which one (PR #166, 29 Sep 2026).
// Their FAIL lines are repeated there too (22 Oct 2026): the log now runs to
// about 17,500 lines and the same tool reaches only the last 5,000, so a
// suite that failed early named itself but not what failed in it. Each suite's
// output is echoed whole as it ends (a suite's own lines are not interleaved
// with another's, and nothing else changes for a reader of the full log).
// Every line goes out with writeSync, waiting out a full pipe (22 Oct 2026).
// GitHub's runner hands Node a non-blocking pipe: a big suite's output written
// with process.stdout.write was taken in part, the rest queued for the event
// loop, and spawnSync never lets the loop run, so the queue (every later
// suite, and the list of failures) was dropped when the run exited. The log
// on #234 stopped mid-word at suite 69 of 126.
const pause = new Int32Array(new SharedArrayBuffer(4));
function say(fd, text) {
  const buf = Buffer.from(text, "utf8");
  for (let off = 0, tries = 0; off < buf.length;) {
    try { off += writeSync(fd, buf, off, buf.length - off); tries = 0; }
    catch (e) { if (e.code !== "EAGAIN" || ++tries > 3000) throw e; Atomics.wait(pause, 0, 0, 10); }
  }
}
const bad = [], fails = {};
for (const s of SUITES) {
  say(1, "\n━━━ " + s + " ━━━\n");
  const r = spawnSync(process.execPath, [path.join(dir, s)], { stdio: ["inherit", "pipe", "pipe"], timeout: 300000, maxBuffer: 256 * 1024 * 1024, encoding: "utf8" });
  say(1, r.stdout || "");
  say(2, r.stderr || "");
  if (r.status !== 0) {
    bad.push(s + (r.signal ? " (" + r.signal + ")" : ""));
    const lines = ((r.stdout || "") + "\n" + (r.stderr || "")).split("\n").filter((l) => /^\s*(FAIL|✗|Error|TypeError|ReferenceError|AssertionError)/.test(l) || /FAILURES? \//.test(l) || /\d+ failures?\b/i.test(l));
    fails[s] = lines.slice(0, 60).map((l) => l.length > 700 ? l.slice(0, 700) + " …" : l);
    say(1, "SUITE FAILED: " + bad[bad.length - 1] + "\n");
    say(1, "  process: " + JSON.stringify({ status: r.status, signal: r.signal, error: r.error ? { code: r.error.code || null, message: r.error.message } : null }) + "\n");
  }
}
let tail = "";
for (const s of Object.keys(fails)) tail += "\n── what failed in " + s + " ──\n" + fails[s].join("\n") + "\n";
say(1, tail + (bad.length ? "\n" + bad.length + " SUITE(S) FAILED: " + bad.join(", ") : "\nALL SUITES GREEN") + "\n");
process.exit(bad.length ? 1 : 0);
