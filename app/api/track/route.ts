import { foreignOrigin } from "@/lib/origin";
import { NextRequest, NextResponse } from "next/server";
import { kvConfigured } from "@/lib/slpAuth";
import { rateLimit } from "@/lib/rateLimit";
import { trialDays, trialPlayed } from "@/lib/trials";

/**
 * First-party telemetry relay for KID pages (COPPA posture).
 *
 * Kid-facing pages ship ZERO third-party scripts (progtest enforces it), so
 * practice events arrive here as a same-origin beacon and the SERVER forwards
 * them to PostHog. Hard whitelist on event names and properties; identity is
 * the anonymous family id (random device-minted, never a name/email); no body
 * is stored, nothing else is read. Always answers ok — telemetry must never
 * break practice.
 *
 * Since 14 Nov 2026 (server.md B6): a post another site sent (its Origin or
 * Sec-Fetch-Site says so) is dropped silently; one with neither header is
 * kept (a phone's background beacon may carry none); so
 * is a post past 120 a minute from one address (an IPv6 /64 as one); PostHog
 * gets 1.5 s at most; and the phone's "free trial started" only fills in a
 * trial row RevenueCat already started, never a new one (lib/trials.ts).
 */
export const runtime = "nodejs";

const PH_KEY = "phc_xRPqirD2PznnvZrpeuLDwo7LtYegHsF2xWsDNLEEXdkw"; // publishable client token
const PH_HOST = "https://us.i.posthog.com";
// The daily dashboard's whole vocabulary. Adding here is a deliberate act —
// anything not listed is silently dropped, which is the COPPA posture: the
// relay can only ever say LESS than the page asked it to.
const EVENTS = new Set([
  "practice started", "practice completed",
  "rep goal met",         // daily rep target reached, no child details or rep counts
  "day goal done",        // the outcome proxy: a family finished all 5 rounds
  "slp code redeemed",    // which SLPs actually send families
  "family logged in",     // the same, through a login the SLP made (code only)
  // The conversion funnel, added 18 Sep 2026. Without these the relay could
  // see a child practice and never see whether that turned into anything:
  "plan moment shown",    // the ask, fired once on the first completed run
  "trial started",        // the in-app 3-day clock begins — NOT a purchase
  "purchase completed",   // money committed (Apple or Stripe)
  "demo started",         // …and the other half of that rate
  "recap viewed",         // the parent read what their child did
  "offer dismissed",      // they said no, deliberately — which is not the same
                          // as never arriving, and the two were indistinguishable
  "demo completed",       // the free demonstration finished — the step the
                          // offer is supposed to follow, so without it the
                          // funnel cannot tell a family who saw the product
                          // from one who bounced before it started
  // Levels inside games (11 Oct 2026, LEVELS1): sent by a game page once per
  // load at Level 2 or 3, never by Home. It carries the game and the level
  // (2 or 3) and nothing else: no trophy count, no name, no age.
  "level played",
  "game opened",          // a game page opened for play (game key only): the
                          // games that skip the practice page are seen here
  // The Trophy Road (11 Oct 2026, CHEST1 / ROAD1 / MONTH1): sent by sona.js
  // when a child opens the day's chest, a road gift or a month gift, never by
  // Home. They carry nothing: no stop or step number (a stop is a lifetime
  // trophy count), no coins, no name.
  "chest opened",
  "adventure day done",   // QUEST1: today's daily-adventure quest finished (game key only)
  // The daily story (22 Oct 2026, STORY1): sent by adventure.html, the
  // story's own page, never by Home. Each carries the story's game key only.
  "adventure opened",          // the story's intro started
  "adventure ending watched",  // the story's last ending scene showed
  // FOUND1 (23 Oct 2026): a found story game played again from Home's row,
  // sent by that game's page (the story's game key only), never by Home.
  "story game replayed",
  "road gift opened",
  "month gift opened",
  // The Buddy Shop (11 Oct 2026, SHOP1): sent by sona.js when a child gets a
  // buddy, hat or place with coins. It carries the kind, the catalog id and
  // its price in coins (coins are never sold): no balance, no name.
  "shop item got",
  // The Practice Board (11 Oct 2026, BOARD2; built dark until Travis's go):
  // sent by sona.js when a grown-up's link puts children on the board, when
  // one leaves it, and when the board page shows it. They carry nothing: no
  // token, nickname, days or place.
  "board turned on",
  "board turned off",
  "board viewed",
  // The free-week report (30 Oct 2026, TRIAL1, lib/trials.ts): "free trial
  // started" from a purchase whose free days really began ({ days }: how
  // long they are), and "played today" once a local day on a phone's first
  // counted rep (nothing else). The server also keeps, per trial, which of
  // its days had play, for /leads.html; no name, sound or count.
  "free trial started",
  "played today",
  // Once per child on this phone, from the practice page. That page is not
  // allowed to load the PostHog script, so this one event comes through here.
  // app_opened, onboarding_finished, paywall_shown and purchase go out from
  // analytics.js on the pages that already load it.
  "first_practice_done",
  // Native Swift family app (platform ios-native). Same allow-list posture:
  // a step name or a catalog choice, never a child's name, age or words.
  "app_opened",
  "session ended",
  "onboarding started",
  "setup step",
  "onboarding choice",
  "onboarding completed",
  "onboarding_finished",
  "game started",
  "game completed",
  "paywall shown",
  "plan offered",
  "plan selected",
  "paywall dismissed",
  "purchase started",
  "purchase completed",
]);
// `plan` and `surface` join the list for the events above, and `level` (2 or
// 3) for "level played". Still no name, no age, no email, no word a child
// said — an unlisted key is dropped silently, which is the whole point of an
// allow-list. `kind`, `item` and `cost` are the Buddy Shop's ("characters",
// "dragon", 150): a catalog entry and its coin price, never a balance.
const PROPS = new Set(["sound", "game", "duration_seconds", "attempts_count", "code", "plan", "surface", "source", "level", "kind", "item", "cost", "days", "platform", "setup_step", "question", "choice", "environment", "app_version", "app_build", "session_id", "price", "trial", "trial_days", "offering", "package", "product"]);
const NATIVE_STEPS = new Set(["welcome", "name", "rachel", "interests", "therapy", "sounds", "demo", "minutes", "moment", "companion", "updates", "ready", "remind"]);
// The speech-therapy yes/no answer is not collected: the app keeps it on the phone.
const NATIVE_QUESTIONS = new Set(["interests", "sounds", "minutes", "moment", "companion", "updates", "mode"]);
const NATIVE_CHOICES = new Set(["dinosaurs", "music", "sports", "food", "3", "5", "10", "beforeSchool", "afterSchool", "afterDinner", "flexible", "me", "grownup", "sibling", "turns", "given", "skipped", "speech", "play", "R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T", "D", "K", "G", "F", "V", "Z", "SH", "CH", "J"]);
const NATIVE_GAMES = new Set(["slice", "bubbles", "peekaboo", "tiles", "stack", "run", "sprint", "glide", "rise", "hoops", "soccer", "dino", "feed", "racecar", "treasure", "space", "balloon", "flower", "rocket", "snowman", "train", "stars", "cake", "robot", "castle", "pizza"]);
const NATIVE_SOUNDS = new Set(["R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T", "D", "K", "G", "F", "V", "Z", "SH", "CH", "J"]);
const NATIVE_SURFACES = new Set(["setup", "rewalk", "arcade", "practice", "daily", "home", "store"]);
const NATIVE_PLANS = new Set(["annual", "weekly", "monthly", "lifetime"]);
const NATIVE_TRIALS = new Set(["none", "free"]);
const NATIVE_PRICE = /^[\p{L}\p{N}\p{Sc}\p{Zs}.,+\-'٫٬]{1,40}$/u;
const NATIVE_STORE_ID = /^[A-Za-z0-9._$-]{1,40}$/;

export async function POST(req: NextRequest) {
  try {
    if (foreignOrigin(req)) return NextResponse.json({ ok: true });
    // replaytest.mjs opens setup at this fake ad click. Parent pages talk to
    // PostHog directly, so this is only a backstop if a test post reaches here.
    // A real Facebook click id is never this string.
    if (/[?&]fbclid=XYZ123(?:&|$)/.test(req.headers.get("referer") || "")) return NextResponse.json({ ok: true });
    const limited = await rateLimit(req, { key: "track", limit: 120, windowSec: 60, v6prefix: true });
    if (limited) return NextResponse.json({ ok: true });
    const raw = await req.text(); // sendBeacon posts text/plain
    if (!raw || raw.length > 2000) return NextResponse.json({ ok: true });
    const b = JSON.parse(raw) as { e?: string; p?: Record<string, unknown>; fid?: string };
    const event = String(b.e || "");
    const fid = String(b.fid || "");
    if (!EVENTS.has(event) || !/^[A-Za-z0-9_-]{8,40}$/.test(fid)) return NextResponse.json({ ok: true });
    const incoming = b.p || {};
    const nativeApp = incoming.source === "family-ios" || incoming.platform === "ios-native";
    const props: Record<string, unknown> = nativeApp
      ? { native: true, platform: "ios-native", source: "family-ios" }
      : { native: true, source: "kid-page-relay" };
    for (const k of Object.keys(incoming)) {
      if (!PROPS.has(k)) continue;
      const v = incoming[k];
      if (typeof v === "number" && isFinite(v)) props[k] = Math.max(0, Math.min(100000, Math.round(v)));
      else if (typeof v === "string") props[k] = v.slice(0, 40);
    }
    if (nativeApp) {
      props.platform = "ios-native";
      props.source = "family-ios";
      if (props.environment !== "debug" && props.environment !== "production") delete props.environment;
      if (typeof props.setup_step === "string" && !NATIVE_STEPS.has(props.setup_step)) delete props.setup_step;
      if (typeof props.question === "string" && !NATIVE_QUESTIONS.has(props.question)) delete props.question;
      if (typeof props.choice === "string" && !NATIVE_CHOICES.has(props.choice)) delete props.choice;
      if (typeof props.game === "string" && !NATIVE_GAMES.has(props.game)) delete props.game;
      if (typeof props.sound === "string" && !NATIVE_SOUNDS.has(props.sound)) delete props.sound;
      if (typeof props.surface === "string" && !NATIVE_SURFACES.has(props.surface)) delete props.surface;
      if (typeof props.plan === "string" && !NATIVE_PLANS.has(props.plan)) delete props.plan;
      if (typeof props.trial === "string" && !NATIVE_TRIALS.has(props.trial)) delete props.trial;
      if (typeof props.price === "string" && (!NATIVE_PRICE.test(props.price) || !/\p{N}/u.test(props.price))) delete props.price;
      if (typeof props.trial_days === "number") props.trial_days = Math.max(0, Math.min(366, Math.round(props.trial_days)));
      else delete props.trial_days;
      if (typeof props.session_id === "string" && !/^[A-Za-z0-9_-]{8,40}$/.test(props.session_id)) delete props.session_id;
      if (typeof props.app_version === "string" && !/^[A-Za-z0-9._-]{1,40}$/.test(props.app_version)) delete props.app_version;
      if (typeof props.app_build === "string" && !/^[A-Za-z0-9._-]{1,40}$/.test(props.app_build)) delete props.app_build;
      for (const key of ["offering", "package", "product"] as const) {
        if (typeof props[key] === "string" && !NATIVE_STORE_ID.test(props[key])) delete props[key];
      }
    } else if (props.platform !== "ios" && props.platform !== "web") {
      // platform is only the two words the web shell is allowed to claim.
      // Native Swift events take the branch above and keep ios-native.
      delete props.platform;
    }
    // TRIAL1: the free-week report's own record (never waits long: the store
    // answers or the beacon goes on without it). Only RevenueCat starts a
    // row; the phone fills in its length and its days of play.
    if (kvConfigured() && (event === "free trial started" || event === "played today")) {
      const now = Date.now();
      try {
        if (event === "free trial started") await trialDays(fid, Number(props.days) || 0);
        else await trialPlayed(fid, now);
      } catch { /* the report can miss a day; the beacon still goes */ }
    }
    const ctrl = new AbortController();
    const to = setTimeout(() => ctrl.abort(), 1500);
    await fetch(`${PH_HOST}/capture/`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ api_key: PH_KEY, event, distinct_id: fid, properties: props }),
      signal: ctrl.signal,
    }).catch(() => {});
    clearTimeout(to);
  } catch {
    // swallow everything — this endpoint can never matter more than practice
  }
  return NextResponse.json({ ok: true });
}
