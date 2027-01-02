// TELE1: the funnel is measurable, and it still carries nothing about a child.
//
// Sona sends events through TWO paths and both are allow-listed, which is the
// COPPA posture — an unlisted key is dropped silently. That silence is also
// the failure mode this suite exists for: an event fired from the app but
// missing from /api/track's EVENTS set vanishes with no error anywhere, and
// looks exactly like "nobody did that thing". The funnel would read as broken
// product rather than broken instrumentation.
//
//   sona.js track()  ->  POST /api/track  ->  PostHog   (kid pages; no pixel)
//   SonaAnalytics    ->  posthog.capture  ->  PostHog   (parent pages, native too)
import { readFileSync, readdirSync } from "fs";
import { ROOT } from "./_env.mjs";

const APP = ROOT + "/..";
const sona = readFileSync(ROOT + "/sona.js", "utf8");
const relay = readFileSync(APP + "/app/api/track/route.ts", "utf8");
const analytics = readFileSync(ROOT + "/analytics.js", "utf8");

let fails = 0;
const ok = (n, p, extra) => { if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + (extra || ""))); };

// ── 1. every event the app fires through the relay is allow-listed there ──
{
  // EVERY file that can reach the relay, not the two that did when this was
  // written. The scan used to read sona.js and charge.html only, and its
  // pattern excluded dotted calls to avoid catching SonaAnalytics.track (the
  // direct-to-PostHog path, allow-listed separately below). But `Sona.track`
  // is dotted AND is the relay — so a relay event fired from any other page
  // was invisible to this check twice over, which is precisely the silence
  // the suite exists to break.
  const relayed = new Set(), viaS = new Set(), picked = new Set();
  const files = ["sona.js", ...readdirSync(ROOT).filter((f) => f.endsWith(".html"))];
  for (const f of files) {
    const src = readFileSync(ROOT + "/" + f, "utf8");
    for (const m of src.matchAll(/(?:^|[^.\w])(?:track|tele)\(\s*"([^"]+)"/g)) relayed.add(m[1]);
    for (const m of src.matchAll(/\bSona\.track\(\s*"([^"]+)"/g)) relayed.add(m[1]);
    // a page's own short name for the app (var S = window.Sona) is the relay
    // too, and a call can pick its name (FOUND1's replay pages:
    // track(replay ? "story game replayed" : "game opened", …)): both names
    if (/\bS\s*=\s*window\.Sona\b/.test(src)) for (const m of src.matchAll(/(?:^|[^.\w])S\.track\(\s*"([^"]+)"/g)) { relayed.add(m[1]); viaS.add(m[1]); }
    for (const m of src.matchAll(/(?:^|[^.\w])(?:(?:Sona|S)\.)?(?:track|tele)\(\s*[\w.]+\s*\?\s*"([^"]+)"\s*:\s*"([^"]+)"/g)) { relayed.add(m[1]); relayed.add(m[2]); picked.add(m[1]); picked.add(m[2]); }
  }
  ok("the scan looks at every page that can reach the relay, not a fixed pair",
    files.length > 10, files.length + " files");
  ok("…including a page's own S.track and a call that picks its name (the replay pages' \"story game replayed\")",
    viaS.has("story finished") && picked.has("story game replayed") && picked.has("game opened"), JSON.stringify({ viaS: [...viaS], picked: [...picked] }));
  const allowed = (relay.match(/const EVENTS = new Set\(\[([\s\S]*?)\]\)/) || ["", ""])[1];
  // Named, so the next one is a decision: an event a PARKED page fires that
  // was never allow-listed. Listing it here keeps it out of PostHog, as it
  // has always been; un-parking its page means adding it to EVENTS.
  const PARKED = { "story finished": "chapter.html, the parked chapter reader (no menu opens it)" };
  for (const [ev, why] of Object.entries(PARKED)) {
    ok(`a parked page's event, named: "${ev}" (${why}) is still fired there and still not in EVENTS`,
      relayed.has(ev) && !allowed.includes(`"${ev}"`), "fixed or gone: take it off PARKED");
    relayed.delete(ev);
  }
  for (const ev of [...relayed].sort()) {
    ok(`relay accepts "${ev}"`, allowed.includes(`"${ev}"`),
      "fired by the app but not in EVENTS — /api/track drops it silently, so it looks like nobody did it");
  }
  // the host is a constant and the path a template, so match the pair
  ok("…and the relay actually forwards them to PostHog",
    /PH_HOST = "https:\/\/[a-z]+\.i\.posthog\.com"/.test(relay) && /\$\{PH_HOST\}\/capture\//.test(relay),
    "an allow-listed event that reaches no sink is the same as no event");
}

// ── 2. the conversion funnel has every step ──
// Without all four, a number is unreadable: practice with no ask, an ask with
// no trial, or a trial with no purchase each leave a hole you cannot tell from
// a product failure.
{
  const everywhere = ["sona.js", "charge.html", "subscribe.html", "today.html"]
    .map((f) => readFileSync(ROOT + "/" + f, "utf8")).join("\n") +
    readFileSync(APP + "/app/subscribe/success/page.tsx", "utf8");
  for (const [step, ev] of [
    ["a child practices", "practice completed"],
    ["the ask is shown", "plan moment shown"],
    ["the trial clock starts", "trial started"],
    ["money is committed", "purchase completed"],
  ]) {
    ok(`the funnel can see: ${step}`, everywhere.includes(`"${ev}"`), `no "${ev}" event is fired anywhere`);
  }
}

// ── 3. the two trial-ish moments must never share a name ──
// The Apple and Stripe success handlers both used to fire "trial started",
// which is also what the in-app 3-day clock is called. One name, two funnel
// steps, and every number built on either becomes meaningless.
{
  const paid = readFileSync(ROOT + "/subscribe.html", "utf8") +
               readFileSync(APP + "/app/subscribe/success/page.tsx", "utf8");
  ok("a completed purchase is not reported as a trial start",
    !/track\((?:[^)]*\?)?\s*"trial started"/.test(paid),
    "the purchase handlers must say 'purchase completed' — sona.js owns 'trial started'");
  ok("…and the trial clock reports itself from where it actually starts",
    /function startTrial[\s\S]{0,700}track\("trial started"/.test(sona),
    "reporting it from onboarding missed every trial started in the iOS shell, where sonaTrack is a no-op");
  ok("…exactly once, guarded by the same check that creates the trial",
    /if \(!t \|\| !t\.start\) \{[\s\S]{0,900}track\("trial started"/.test(sona));
}

// ── 4. nothing about a child rides along ──
// This is the rule the whole allow-list exists to keep. Both lists are checked
// because a key added to one is invisible in the other.
{
  const props = (relay.match(/const PROPS = new Set\(\[([\s\S]*?)\]\)/) || ["", ""])[1];
  const allowed = (analytics.match(/var ALLOWED = \{([\s\S]*?)\};/) || ["", ""])[1];
  for (const [list, name] of [[props, "the relay's PROPS"], [allowed, "analytics.js ALLOWED"]]) {
    ok(`${name} carries no child identity`,
      !/child|name|age|email|word|transcript|clip|audio/i.test(list.replace(/"package"/g, "")), list.trim().slice(0, 120));
  }
  ok("the relay still drops unlisted keys rather than passing them through",
    /if \(!PROPS\.has\(k\)\) continue;/.test(relay),
    "an allow-list that warns instead of dropping is a deny-list with extra steps");
  ok("the relay drops the replay-test click id and does not drop a real ad click",
    /fbclid=XYZ123\(\?:&\|\$\)/.test(relay) && /req\.headers\.get\("referer"\)/.test(relay));
  const nativeEvents = (relay.match(/const EVENTS = new Set\(\[([\s\S]*?)\]\)/) || ["", ""])[1];
  for (const ev of ["app_opened", "session ended", "onboarding started", "setup step", "onboarding choice", "onboarding completed", "game started", "game completed", "paywall shown", "plan offered", "plan selected", "paywall dismissed", "purchase started", "purchase completed"]) {
    ok(`relay accepts native event "${ev}"`, nativeEvents.includes(`"${ev}"`),
      "the native app fires it, so a missing allow-list entry looks like nobody opened the app");
  }
  ok("native paywall counts accept monthly with a free trial, and a storefront price",
    /NATIVE_PLANS/.test(relay) && /"monthly"/.test(relay) && /NATIVE_TRIALS/.test(relay) && /"free"/.test(relay)
    && /"price"/.test(props) && /"trial_days"/.test(props));
  ok("native paywall counts accept the offering, package and product",
    /"offering"/.test(props) && /"package"/.test(props) && /"product"/.test(props) && /NATIVE_STORE_ID/.test(relay));
  ok("native paywall counts still drop a receipt, transaction or customer id",
    !/"receipt"|"transaction"|"customer_id"|"revenuecat"/.test(props));
  ok("native Swift events keep platform ios-native, distinct from the web shell's ios",
    /platform: "ios-native"/.test(relay) && /incoming\.platform === "ios-native"/.test(relay));
  ok("native choice values are a fixed catalog, not free text",
    /NATIVE_CHOICES/.test(relay) && /beforeSchool/.test(relay));
  const nativeQuestions = (relay.match(/const NATIVE_QUESTIONS = new Set\(\[[\s\S]*?\]\)/) || [""])[0];
  const nativeChoices = (relay.match(/const NATIVE_CHOICES = new Set\(\[[\s\S]*?\]\)/) || [""])[0];
  ok("the relay does not accept the speech-therapy answer",
    nativeQuestions.length > 0 && nativeChoices.length > 0
    && !/"therapy"/.test(nativeQuestions) && !/"t_yes"|"t_none"|"t_no"/.test(nativeChoices),
    "the therapy yes/no answer stays on the phone");
  ok("native onboarding uses setup_step, not the banned trophy-road step key",
    /"setup_step"/.test(props) && !/"step"/.test(props));
  ok("identity is the anonymous family id, never a name",
    /ph\.identify\(window\.Sona\.fid\(\)\)/.test(analytics) && /never a name or email/.test(analytics));
  ok("platform, product, price and trial are allowed and still not a child",
    /product_id: 1, price: 1, trial: 1/.test(analytics) && /"platform"/.test(props) &&
    !/child|name|age|email/.test("platform product_id price trial"));
}


// ── 4. the ad pixel: on the page that buys the traffic, nowhere near a child ──
{
  const slps = readFileSync(ROOT + "/for-slps.html", "utf8");

  // THE REGRESSION THIS EXISTS FOR. The root used to be the Next page, which
  // loads pixel.js from app/layout.tsx. Rewriting / to this static page took
  // the pixel off the landing page silently — no error, no missing file, just
  // a live campaign with no PageView and no conversion, optimising on who taps
  // an ad instead of on who turns out to be a clinician. Money, spent wrong,
  // with nothing anywhere saying so.
  const slpPixel = (slps.match(/<script\b[^>]*\bsrc="\/pixel\.js"[^>]*>/) || [""])[0];
  ok("the page the ad points at loads the pixel",
    !!slpPixel,
    "a campaign with no PageView and no Lead optimises on clicks, not on sign-ups");
  ok("the clinician form disables Meta automatic form capture", /\bdata-autoconfig="off"/.test(slpPixel));
  // The Speech Check has a "Child's first name" box: Meta's automatic form
  // reading must never see it (core.md B5, website.md B6).
  const checkPixel = (readFileSync(ROOT + "/check.html", "utf8").match(/<script\b[^>]*\bsrc="\/pixel\.js"[^>]*>/) || [""])[0];
  ok("the Speech Check's pixel tag turns Meta's automatic form reading off", !!checkPixel && /\bdata-autoconfig="off"/.test(checkPixel));
  // The form asks no role or work setting since 14 Nov 2026, so neither can
  // reach PostHog (they were ph-no-capture fields until then).
  ok("the clinician form holds no role or work setting to capture", !/id="fRole"|id="fWorkSetting"/.test(slps));

  ok("the free dashboard page fires no sales events or extra Leads", !/sonaTrack\(|toStripe\(/.test(slps));
  // THE ROOT IS THE PARENT PAGE NOW (26 Sep 2026), and the parent ads land on
  // it: the same regression, the same rule. PageView on load, Lead only once
  // the server said yes, and no CompleteRegistration — a parent has no account.
  const parents = readFileSync(ROOT + "/parents.html", "utf8");
  ok("the parent page, where the parent ads land, loads the pixel", /<script src="\/pixel\.js"><\/script>/.test(parents));
  const pgo = parents.slice(parents.indexOf("function go()"));
  ok("…and fires Lead only after the server accepted the sign-up",
    pgo.indexOf("if (!j || !j.ok)") > 0 && pgo.indexOf('sonaTrack("Lead")') > pgo.indexOf("if (!j || !j.ok)"));
  ok("…with no parameters, and never CompleteRegistration", /sonaTrack\("Lead"\); \} catch/.test(pgo) && !/CompleteRegistration/.test(parents));
  ok("…and the ad's own click id rides along with the lead", /"fbclid"/.test(parents) && /utm_content/.test(parents) && /\}, attrib\)\)/.test(parents));

  // The auth request forwards the signed SLP lead. Only accepted mail fires Lead.
  const start = readFileSync(ROOT + "/start.html", "utf8");
  const startPixel = (start.match(/<script\b[^>]*\bsrc="\/pixel\.js"[^>]*>/) || [""])[0];
  ok("the opt-in at /, where the clinician ads land, loads the pixel with Meta's form reading off",
    !!startPixel && /\bdata-autoconfig="off"/.test(startPixel));
  const sgo = start.slice(start.indexOf("function go()"));
  const success = sgo.indexOf("if (res.ok && j && j.ok === true && j.sent === true) {");
  ok("…and fires Lead only after the email was sent, with no parameters", success > 0 &&
    sgo.indexOf('sonaTrack("Lead")') > success && /sonaTrack\("Lead"\); \} catch/.test(sgo) && !/CompleteRegistration/.test(start));
  ok("…and keeps credentials out of storage, the URL and the pixel", !/sessionStorage|localStorage|assign\([^)]*email/.test(start) &&
    /"fbclid"/.test(start) && /utm_content/.test(start) && /location\.replace\(dashboardOrigin \+ "\/slps"\)/.test(start));

  for (const page of ["bf.html", "discount.html"]) {
    ok(page + " only redirects without a tracking pixel", !/pixel\.js|sonaTrack/.test(readFileSync(ROOT + "/" + page, "utf8")));
  }
  // WHERE THE PIXEL MAY LOAD, as an allow-list. A deny-list would mean every
  // new page is tracked until someone remembers to exclude it, and the pages
  // that come next are a child's. These four are the grown-up marketing
  // funnel; every other page — the practice screens, the clinician's caseload,
  // the family's redemption link — carries or is one keystroke from a child's
  // identity and gets no ad tracking at all.
  const MARKETING = new Set(["check.html", "subscribe.html", "onboarding.html", "for-slps.html", "start.html", "parents.html", "try.html"]);
  const pages = readdirSync(ROOT).filter((f) => f.endsWith(".html"));
  const strays = pages.filter((f) => !MARKETING.has(f) && /pixel\.js/.test(readFileSync(ROOT + "/" + f, "utf8")));
  ok("no page outside the grown-up marketing funnel loads the ad pixel", strays.length === 0, strays.join(", "));
  for (const f of ["slp.html", "join.html", "today.html", "charge.html", "pilot.html"]) {
    ok(`…named explicitly, because it is the one that would hurt: ${f}`,
      !/pixel\.js/.test(readFileSync(ROOT + "/" + f, "utf8")));
  }

  // The pixel gets the FACT, never the person. Meta learns that a sign-up
  // happened; who signed up stays on our side, where they knowingly gave it.
  const calls = [];
  for (const f of pages) {
    const src = readFileSync(ROOT + "/" + f, "utf8");
    for (const m of src.matchAll(/sonaTrack\(([^)]*)\)/g)) if (m[1].trim()) calls.push(f + ": " + m[1]);
  }
  ok("some page actually fires a conversion", calls.length > 0);
  ok("no pixel event carries a name, a child, an age or an email",
    !calls.some((c) => /\b(name|child|kid|age|email|word|transcript)\b/i.test(c)),
    calls.filter((c) => /\b(name|child|kid|age|email|word|transcript)\b/i.test(c)).join(" | "));
  ok("no pixel event carries the clinician's work setting or role", !calls.some(c => /\b(workSetting|clinicianRole)\b/.test(c)));
}

// ── 5. which ad produced which clinician ──
{
  const req = readFileSync(APP + "/lib/slpLead.ts", "utf8");
  const slps = readFileSync(ROOT + "/start.html", "utf8");

  ok("the landing page captures the ad's own click id, not just utm_source",
    /"fbclid"/.test(slps) && /utm_campaign/.test(slps) && /utm_content/.test(slps),
    "several creatives run at once; 'an SLP signed up' is only useful with which ad");
  ok("…and they ride along with the opt-in", /attrib: attrib/.test(slps) && /role: "slp", \.\.\.attrib/.test(req) && req.includes("/api/lead"));

  // ALLOW-LIST, the lesson /api/lead's safeLead already paid for: these
  // arrive from a query string a stranger controls, and a deny-list is how
  // `name: child` once reached a marketing payload.
  ok("what reaches the CRM is an allow-list, not everything that was posted",
    /const ATTRIB_KEYS = \[/.test(req) && /function safeAttrib/.test(req) &&
    /for \(const k of ATTRIB_KEYS\)/.test(req));
  ok("…and the allow-list holds no field that could name a person",
    !/\b(child|kid|age|transcript|word)\b/.test(req.slice(req.indexOf("const ATTRIB_KEYS"), req.indexOf("function safeAttrib"))));
  ok("work setting and clinician role are excluded from the signup attribution allow-list",
    !/\b(workSetting|clinicianRole)\b/.test(req.slice(req.indexOf("const ATTRIB_KEYS"), req.indexOf("function safeAttrib"))));
}

console.log(fails ? fails + " FAILURES" : "ALL GREEN");
process.exit(fails ? 1 : 0);
