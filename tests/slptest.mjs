// SLP1: the clinician's dashboard is built around ONE problem — carryover.
// A child goes home, practices, and the clinician can see that it happened
// and paste it into a note. What this suite defends, with a mock API and a
// real browser (the page is static ES5; nothing here needs KV):
//   - the first screen is live: who practiced this week, without a click
//   - the register: pass rate, practice, homework — never accuracy, score,
//     adherence, therapy, treatment, diagnosis, and no credential in an
//     example name
//   - one family door: every generated link is join.html?slp=&k= (+&inv=)
//   - the caseload sorts oldest-practiced first, and under SMALL_N attempts
//     a pass rate is "too few to read", never a percentage
//   - Copy note writes exactly the template a school SLP asked for
//   - remove really removes (the route is called, the row is gone) and the
//     dialog promises only what the routes deliver
//   - an invite carries initials, never a child's name, and its message
//     names nobody
//   - assign from the child page posts the assignment for that child
//   - every verified account has a free dashboard, incl. every linked family
//   - a parent's email typed into Add a child goes to the invite route once,
//     only when typed, and the page says whether the email really went
//   - (17 Nov 2026, SLPCLEAN1) Session games first; Community, Affiliate
//     partnerships and the homework draft are gone and their old addresses
//     land somewhere real; the top bar's "Add a family" makes a login and
//     emails it, sending no child's name
//   - legacy plan links cannot start a checkout, and the clinic owner and
//     member controls stay available
import { createServer } from "http";
import { readFileSync, existsSync } from "fs";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const MIME = { html: "text/html", js: "text/javascript", svg: "image/svg+xml", css: "text/css", png: "image/png", webp: "image/webp" };
const PORT = 8161;
const HTML = process.env.SLP_TEST_HTML || ROOT + "/slp.html";

// ── fixture: five children, one pending invite ──
const day = (n) => { const d = new Date(); d.setDate(d.getDate() - n); return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); };
const days = (pairs) => { const o = {}; pairs.forEach(([n, a, p]) => { o[day(n)] = { a, p }; }); return o; };
function fixture() {
  return {
    kids: [
      { childId: "c1", child: "Mia", age: "6", focus: "R", goal: "20", sessions: 14, streak: 4, at: new Date().toISOString(),
        outcomes: { R: { attempts: 160, passes: 104, firstAt: day(40), lastAt: day(0), days: days([[0,12,9],[1,10,7],[3,15,10],[4,9,6],[6,14,9],[8,11,8],[9,13,9],[12,10,6],[15,12,8],[18,9,5],[22,10,7],[25,12,8],[30,11,7],[33,12,8]]), byPos: { i: { a: 70, p: 52 }, m: { a: 60, p: 36 }, f: { a: 30, p: 16 } } },
                    S: { attempts: 15, passes: 12, firstAt: day(9), lastAt: day(2), days: days([[2,15,12]]), byPos: { i: { a: 15, p: 12 } } } },
        meta: { joinedAt: day(40) }, hw: { status: "active", days: { [day(0)]: 18, [day(1)]: 22, [day(3)]: 25, [day(4)]: 9 }, hw: { id: "hw1", title: "R in the middle of words", note: "Two minutes after breakfast is plenty.", sounds: ["R"], pos: "m", repsPerDay: 20, words: null, start: day(5), due: day(-2), by: "Rachel K" } } },
      { childId: "c2", child: "Leo", age: "4", focus: "K", goal: "20", sessions: 3, streak: 0, at: day(9) + "T10:00:00Z",
        outcomes: { K: { attempts: 25, passes: 12, firstAt: day(12), lastAt: day(9), days: days([[9,25,12]]) } },
        meta: {}, hw: { status: "missed", days: { [day(10)]: 5 }, hw: { id: "hw2", title: "K at the start", note: "", sounds: ["K"], pos: "i", repsPerDay: 20, words: ["cat", "key", "kite"], start: day(14), due: day(7), by: "Rachel K" } } },
      { childId: "c3", child: "Ava", age: "7", focus: "TH", goal: "20", sessions: 0, streak: 0, at: day(30) + "T10:00:00Z", outcomes: {}, meta: { joinedAt: day(30) }, hw: { status: "none", hw: null, days: {} } },
      { childId: "c4", child: "Sam", age: "8", focus: "S, L", goal: "20", sessions: 6, streak: 2, at: day(1) + "T10:00:00Z",
        outcomes: { S: { attempts: 44, passes: 37, firstAt: day(20), lastAt: day(1), days: days([[1,14,12],[2,10,9],[5,20,16]]), byPos: { i: { a: 24, p: 21 }, f: { a: 20, p: 16 } } } }, meta: {}, hw: { status: "none", hw: null, days: {} } },
      { childId: "c5", child: "Zoe", age: "5", focus: "L", goal: "20", sessions: 2, streak: 1, at: day(2) + "T10:00:00Z",
        outcomes: { L: { attempts: 19, passes: 15, firstAt: day(6), lastAt: day(2), days: days([[2,9,7],[6,10,8]]) } }, meta: {}, hw: { status: "none", hw: null, days: {} } },
      { childId: "c6", synced: false, meta: { joinedAt: day(0), invitedAt: day(4) }, outcomes: {}, hw: { status: "none", hw: null, days: {} } },
    ],
    invites: [{ token: "ABCDEFGHJK23", label: "M.K.", age: "5", sounds: ["S"], pos: "i", repsPerDay: 20, note: "", createdAt: day(3) + "T10:00:00Z", expiresAt: day(-27) + "T10:00:00Z" }],
  };
}

// ── mock API: the shapes the routes answer with, and a log of every write ──
let DATA = fixture();
const log = [];
// Accept stale replies from older servers without inheriting a paywall.
const SELF_OFF = { active: false, eligible: false, source: "none", periodEnd: null, cancelAtPeriodEnd: false, canRequest: false, workEmail: true, approved: false, requested: false };
const SELF_ON = { ...SELF_OFF, active: true, eligible: true, source: "work-email" };
const PRO_OFF = { active: false, status: "none", trialEnd: null, periodEnd: null, cancelAtPeriodEnd: false, trialAvailable: true, offer: true, name: "Sona Pro", price: "$19.99", per: "a month", trialDays: 14 };
const CLINIC_OFF = { name: "Sona Clinic", price: "$99", per: "a month", trialDays: 14, seats: 25, role: null, active: false, status: "none", trialEnd: null, periodEnd: null, cancelAtPeriodEnd: false, trialAvailable: true, offer: true };
const PLAN_NONE = { ok: true, active: false, source: "none", periodEnd: null, cancelAtPeriodEnd: false, self: SELF_OFF, pro: PRO_OFF, clinic: CLINIC_OFF, dashboard: { open: true }, grandfathered: false };
const PRO_ON = { ...PRO_OFF, active: true, status: "active", periodEnd: 1822000000, trialAvailable: false, offer: false };
const PLAN_PRO = { ...PLAN_NONE, active: true, source: "pro", periodEnd: 1822000000, self: { ...SELF_ON, source: "pro" }, pro: PRO_ON, clinic: { ...CLINIC_OFF, trialAvailable: false } };
// A clinician on someone else's Sona Clinic: covered, nothing to sell.
const PLAN_MEMBER = { ...PLAN_NONE, active: true, source: "clinic", self: { ...SELF_ON, source: "clinic" }, pro: { ...PRO_OFF, offer: false }, clinic: { ...CLINIC_OFF, role: "member", active: true, status: "active", periodEnd: 1822000000, offer: false, ownerName: "Dana Lee", practiceName: "Bright Steps" } };
let PLAN = PLAN_NONE;
// The owner of a live Sona Clinic, and GET /api/slp/team's answer for them:
// one row per seat, the owner first, then by name, two numbers each.
const PLAN_OWNER = { ...PLAN_NONE, active: true, source: "clinic", self: { ...SELF_ON, source: "clinic" }, pro: { ...PRO_OFF, trialAvailable: false, offer: false }, clinic: { ...CLINIC_OFF, role: "owner", active: true, status: "active", periodEnd: 1822000000, trialAvailable: false, offer: false } };
const TEAM_OWNER = { ok: true, role: "owner", active: true, seats: 25, used: 3, rows: [
  { email: "rachel@example.com", name: "Rachel K", state: "active", children: 6, practicedWeek: 3, linkReady: true, you: true },
  { email: "ann@brightsteps.example", name: "Ann Baker", state: "active", children: 2, practicedWeek: 1, linkReady: true },
  { email: "new@brightsteps.example", name: "", state: "invited", children: null, practicedWeek: null, linkReady: false },
] };
let TEAM = { ok: true, role: null };
let NEW_ACCT = false;
let missingFamilyKey = false, familyKeyResponse = 200;
const acct = { ok: true, email: "rachel@example.com", code: "rachel-k4", familyKey: "ABCD2345", name: "Rachel K", clinic: "Bright Steps", onboarded: true };
const srv = createServer((req, res) => {
  const u = new URL(req.url, "http://x");
  const json = (o, code = 200) => { res.writeHead(code, { "content-type": "application/json" }); res.end(JSON.stringify(o)); };
  let body = ""; req.on("data", (c) => (body += c));
  req.on("end", () => {
    let b = {}; try { b = body ? JSON.parse(body) : {}; } catch (e) {}
    if (u.pathname.startsWith("/api/")) log.push({ m: req.method, p: u.pathname + u.search, b });
    if (u.pathname === "/api/slp/auth/me") return json(NEW_ACCT ? { ...acct, code: "", familyKey: "", name: "", clinic: "", onboarded: false } : missingFamilyKey ? { ...acct, familyKey: "" } : acct);
    if (u.pathname === "/api/slp/account") {
      if (req.method === "POST" && b.ensureFamilyKey) {
        if (familyKeyResponse !== 200) return json({ ok: false }, familyKeyResponse);
        missingFamilyKey = false;
      }
      return json(req.method === "POST" && b.rotateKey ? { ...acct, familyKey: "ROTATED99" } : acct);
    }
    if (u.pathname === "/api/slp" && req.method === "GET") return json({ ok: true, configured: true, kids: DATA.kids, invites: DATA.invites });
    if (u.pathname === "/api/slp/homework") return json({ ok: true, hw: b.hw || null });
    if (u.pathname === "/api/slp/child" && req.method === "DELETE") { DATA.kids = DATA.kids.filter((k) => k.childId !== b.childId); return json({ ok: true, removed: b.childId }); }
    // PLAN "down": the plan read fails (the store or Stripe), as a 503
    if (u.pathname === "/api/slp/plan" && req.method === "GET") return PLAN === "down" ? json({ ok: false, error: "Couldn't check your plan just now." }, 503) : json(PLAN);
    if (u.pathname === "/api/slp/invite" && req.method === "POST") {
      const inv = { token: "NEWTOKEN1234", label: b.label, age: b.age, sounds: b.sounds, pos: b.pos, repsPerDay: b.repsPerDay, note: b.note, createdAt: new Date().toISOString(), expiresAt: day(-30) }; DATA.invites.push(inv);
      // the route's reply: emailed, plus its own reason when the send failed
      const mail = !b.parentEmail ? { emailed: false } : /bounce/.test(b.parentEmail) ? { emailed: false, emailError: "That's 30 emails today, the daily limit. Copy the link and send it yourself." } : { emailed: true };
      return json({ ok: true, invite: inv, link: "http://localhost:" + PORT + "/join.html?slp=RACHEL-K4&k=ABCD2345&inv=NEWTOKEN1234", ...mail });
    }
    // ADD A FAMILY (SLPCLEAN1): the route's own shape, an invite with its login
    if (u.pathname === "/api/slp/family" && req.method === "POST") {
      const inv = { token: "FAMTOKEN2345", label: b.label || "New family", age: b.age || "", sounds: b.sounds || [], pos: "mix", repsPerDay: 20, note: "", createdAt: new Date().toISOString(), expiresAt: day(-30), login: { user: "otter4827", own: false } }; DATA.invites.push(inv);
      const mail = !b.parentEmail ? { emailed: false } : /bounce/.test(b.parentEmail || "") ? { emailed: false, emailError: "That's 30 emails today, the daily limit." } : { emailed: true };
      return json({ ok: true, invite: inv, link: "http://localhost:" + PORT + "/join.html?slp=RACHEL-K4&k=ABCD2345&inv=FAMTOKEN2345", user: "otter4827", password: "k7mpqx2a", ...mail });
    }
    if (u.pathname === "/api/slp/team" && req.method === "GET") return json(TEAM);
    if (u.pathname === "/api/slp/invite" && req.method === "DELETE") { DATA.invites = DATA.invites.filter((i) => i.token !== b.token); return json({ ok: true }); }
    if (u.pathname.startsWith("/api/")) return json({ ok: true });
    const p = u.pathname === "/slp.html" ? HTML : ROOT + u.pathname;
    if (!existsSync(p)) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { "content-type": MIME[p.split(".").pop()] || "application/octet-stream" });
    res.end(readFileSync(p));
  });
});
await new Promise((r) => srv.listen(PORT, r));

const browser = await chromium.launch(launchOpts());
let fails = 0, checks = 0;
const ok = (n, p, extra) => { checks++; if (!p) fails++; console.log((p ? "PASS " : "FAIL ") + n + (p ? "" : "  → " + (extra || ""))); };
const U = (h) => "http://localhost:" + PORT + "/slp.html" + (h || "");
async function open(hash) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const pg = await ctx.newPage();
  const errs = []; pg.on("pageerror", (e) => errs.push(String(e)));
  // the clipboard and confirm() are captured, not exercised
  await pg.addInitScript(() => {
    window.__copied = []; window.__confirms = [];
    Object.defineProperty(navigator, "clipboard", { value: { writeText: (t) => { window.__copied.push(t); return Promise.resolve(); } } });
    window.confirm = (m) => { window.__confirms.push(m); return true; };
  });
  await pg.goto(U(hash)); await pg.waitForTimeout(900);
  return { ctx, pg, errs };
}

// ── 1. the first screen is live, without a click ──
{
  const { ctx, pg, errs } = await open("#today");
  const txt = await pg.evaluate(() => document.getElementById("todayBody").textContent);
  ok("Today labels its rolling practice window as the last 7 days", /3 of 6 children practiced (?:in the )?last 7 days/i.test(txt), txt.slice(0, 240));
  const cards = pg.locator("#todayBody .card");
  const groups = await pg.locator("#todayBody .card h2").allTextContents();
  // Today focuses on the caseload's practice over the last seven days.
  ok("Today never sells: no price and no Premium card", !/\$\d|Premium/.test(txt), txt.slice(0, 240));
  ok("Today keeps three useful groups and pending invites", groups.length === 4 && /Gone quiet/.test(groups[0]) && /Homework ending .*or missed/.test(groups[1]) && /practiced.*last 7 days/i.test(groups[2]) && /Invited, not joined yet/.test(groups[3]), groups.join("|"));
  const quiet = cards.filter({has:pg.locator("h2",{hasText:"Gone quiet"})});
  const quietText = await quiet.textContent();
  ok("quiet rows show the practice fact without duplicating missed homework", /Ava/.test(quietText) && /no practice yet/.test(quietText) && !/Leo/.test(quietText), quietText);
  const hw = cards.filter({has:pg.locator("h2",{hasText:/Homework ending/})});
  const hwText = await hw.textContent();
  ok("missed homework keeps both facts on one actionable row", /Leo/.test(hwText) && /missed/i.test(hwText) && /no practice for 9 days/.test(hwText) && /Mia/.test(hwText) && /Re-assign/.test(hwText), hwText);
  const noteBtns = await pg.locator("#todayBody [data-note]").count();
  ok("practiced rows keep Copy note", noteBtns === 3, String(noteBtns));
  const checkin = quiet.getByRole("button",{name:"Copy check-in message",exact:true});
  ok("quiet children with a target offer a parent check-in", await checkin.count() === 1);
  if(await checkin.count()) {
    await checkin.click();
    const message = await pg.evaluate(() => window.__copied[0] || "");
    ok("check-in copies a parent message without practice statistics", /Sona/.test(message) && !/\d+ of \d+|%|streak/i.test(message), message);
  }
  const chooseSound = quiet.getByRole("button",{name:/Set their sound/});
  ok("unnamed family offers a sound selection", await chooseSound.count() === 1);
  if(await chooseSound.count()) {
    await chooseSound.click();await pg.waitForTimeout(100);
    ok("Set their sound opens this family's homework without assigning", await pg.locator("#quickHomework").isVisible() && await pg.evaluate(() => location.hash) === "#child/c6/homework" && !log.some(l=>l.m==="POST"&&l.p==="/api/slp/homework"));
  }
  ok("no pageerrors", errs.length === 0, errs.join(" | "));
  const badCalls = log.filter((l) => /\/api\/slp\?code=/.test(l.p));
  ok("the page never passes the clinic code in a query string", badCalls.length === 0, JSON.stringify(badCalls));
  await ctx.close();
}

// ── 2. the register, with comments stripped ──
{
  const src = readFileSync(HTML, "utf8")
    .replace(/<!--[\s\S]*?-->/g, "").replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|[^:])\/\/[^\n]*/g, "$1");
  const hits = src.match(/\b(accuracy|score|scores|adherence|therapy|treatment|diagnos\w*|CCC)\b/gi) || [];
  ok("never accuracy / score / adherence / therapy / treatment / diagnosis / CCC anywhere a clinician reads", hits.length === 0, hits.join(", "));
  ok("pass rate is defined on the page as what it is", /did that sound like this sound/.test(src));
  ok("the composer keeps the parent's-eye preview (hwtest pins it too)", /What the family sees/.test(src) && /pvTitle/.test(src));
  ok("the note-to-parent field says what must not go in it", /nothing you wouldn't write on a fridge note/.test(src));
  ok("the print view hides the norm warning and the missed badge", /@media print[\s\S]*?\.warn, \.pill\.missed/.test(src));
  ok("SMALL_N is one constant", /var SMALL_N=20;/.test(src));
}

// ── 3. one family door ──
{
  const { ctx, pg } = await open("#invite");
  if(await pg.locator("#generalInvite summary").count())await pg.locator("#generalInvite summary").click();
  ok("general family link and message share the invite panel", await pg.locator("#invComposer #famLink").isVisible() && await pg.locator("#invComposer #snip").isVisible());
  const link = await pg.evaluate(() => document.getElementById("famLink").value);
  ok("the caseload link is join.html?slp=CODE&k=KEY", /\/join\.html\?slp=RACHEL-K4&k=ABCD2345$/.test(link), link);
  const snip = await pg.evaluate(() => document.getElementById("snip").value);
  ok("the ready message says free, never pilot or trial", /free/i.test(snip) && !/pilot|trial/i.test(snip), snip);
  const inv = await pg.evaluate(() => inviteLink("TOK"));
  ok("a per-child link is the same door plus &inv=", /\/join\.html\?slp=RACHEL-K4&k=ABCD2345&inv=TOK$/.test(inv), inv);
  ok("no generated link points at pilot.html", !/pilot\.html/.test(link + inv + snip));
  await ctx.close();
}

// An older clinician account may have a code and never have received a key.
{
  missingFamilyKey = true;
  familyKeyResponse = 503;
  log.length = 0;
  const { ctx, pg, errs } = await open("#invite");
  await Promise.all([
    pg.waitForResponse((res) => res.url().endsWith("/api/slp/account") && res.request().method() === "POST", { timeout: 2500 }).catch(() => {}),
    pg.locator("#generalInvite summary").click(),
  ]);
  await pg.locator("#familyLinkRetry").waitFor({ timeout: 2500 }).catch(() => {});
  const request = () => log.filter((entry) => entry.m === "POST" && entry.p === "/api/slp/account");
  ok("an incomplete account requests a missing key without rotating it", request().length === 1 &&
    JSON.stringify(request()[0].b) === '{"ensureFamilyKey":true}');
  ok("a failed key request exposes no incomplete family link or message",
    (await pg.locator("#famLink").inputValue()) === "" && (await pg.locator("#snip").inputValue()) === "" &&
    await pg.locator("#copyLink").isDisabled() && await pg.locator("#copySnip").isDisabled());
  if (await pg.locator("#familyLinkRetry").isVisible()) {
    familyKeyResponse = 200;
    await pg.locator("#familyLinkRetry").click();
    await pg.locator("#copyLink:enabled").waitFor({ timeout: 2500 }).catch(() => {});
    await pg.locator("#copyLink").click({ timeout: 2500 }).catch(() => {});
    await pg.locator("#copySnip").click({ timeout: 2500 }).catch(() => {});
  }
  const copied = await pg.evaluate(() => window.__copied);
  ok("retry lets a clinician copy the complete link and the message containing it",
    request().length === 2 && /\/join\.html\?slp=RACHEL-K4&k=ABCD2345$/.test(copied[0] || "") &&
    (copied[1] || "").includes(copied[0]) && errs.length === 0);
  await ctx.close();
  missingFamilyKey = false;
  familyKeyResponse = 200;
}

// ── 4. the caseload: oldest-practiced first, and the small-n rule ──
{
  const { ctx, pg } = await open("#caseload");
  const rows = await pg.evaluate(() => [...document.querySelectorAll("#clTable tbody tr")].map((r) => ({ name: r.querySelector(".name").textContent, rate: r.children[5].textContent.trim() })));
  ok("rows sort by last practiced, the never-practiced children first", /^(Ava,New family|New family,Ava),Leo,Zoe,Sam,Mia$/.test(rows.map((r) => r.name).join(",")), rows.map((r) => r.name).join(","));
  // The invite carried initials; the claim threw them away; the name only
  // exists once the family types it. "Child" would read as a bug.
  ok("a family who tapped the link but has not practiced is named as that, not as a nameless Child",
    rows.some((r) => r.name === "New family") && !rows.some((r) => r.name === "Child"), rows.map((r) => r.name).join(","));
  const zoe = rows.find((r) => r.name === "Zoe"), sam = rows.find((r) => r.name === "Sam"), ava = rows.find((r) => r.name === "Ava");
  ok("19 attempts is too few to read — no percentage", /too few to read/.test(zoe.rate) && !/%/.test(zoe.rate), zoe.rate);
  ok("44 attempts shows the pass rate with its n", /84%/.test(sam.rate) && /n=44/.test(sam.rate), sam.rate);
  ok("no practice shows nothing, not 0%", ava.rate === "—", ava.rate);
  const btns = await pg.evaluate(() => document.querySelectorAll("#clTable [data-note]").length);
  ok("Copy note sits on every row", btns === 6, String(btns));
  // the note itself: the fixed template, from the current homework window
  await pg.evaluate(() => { [...document.querySelectorAll("#clTable tr")].find((r) => /Mia/.test(r.textContent)).querySelector("[data-note]").click(); });
  const note = await pg.evaluate(() => window.__copied[0] || "");
  ok("Copy note preserves the factual window, practice summary and qualification",
    /^Between \w+ \d+ and \w+ \d+, Mia practiced on 5 of 6 days \(15 tries a day\)\. R in the middle of words: 70% pass rate over 46 attempts\./.test(note) && /A practice snapshot from at-home listening on the family's device; not an evaluation\.$/.test(note), note);
  ok("progress note includes supported position rates with attempt counts", /(?:Beginning|beginning)[^%]*74% \(n=70\)/.test(note) && /[Mm]iddle[^%]*60% \(n=60\)/.test(note) && /[Ee]nd[^%]*53% \(n=30\)/.test(note), note);
  ok("…with no age and no score in it", !/age|score/i.test(note), note);
  await pg.evaluate(() => { [...document.querySelectorAll("#clTable tr")].find((r) => /Zoe/.test(r.textContent)).querySelector("[data-note]").click(); });
  const zn = await pg.evaluate(() => window.__copied[1] || "");
  ok("under SMALL_N the note says too few, never a percentage", /L: too few attempts to read yet \(19\)\./.test(zn) && !/%/.test(zn), zn);
  await ctx.close();
}

// ── 5. the child page: the note reads the homework window, and remove really removes ──
{
  DATA = fixture(); log.length = 0;
  const { ctx, pg } = await open("#child/c1");
  const head = await pg.evaluate(() => document.getElementById("chName").textContent + " · " + document.getElementById("chAvg").textContent);
  ok("the child page opens by deep link", /Mia, age 6/.test(head), head);
  ok("…and shows a weighted pass rate on the target for the last 14 days, with n", /68% \(n=94\)/.test(head), head);
  const sub = await pg.evaluate(() => document.getElementById("chNoteSub").textContent);
  ok("the note says which window it covers", /Covers the current homework window/.test(sub), sub);
  ok("remove is available on Overview", await pg.locator("#chRemove").isVisible());
  await pg.evaluate(()=>location.hash="#child/c1/homework");await pg.waitForTimeout(80);
  ok("remove is hidden on homework", !await pg.locator("#chRemove").isVisible());
  await pg.evaluate(()=>location.hash="#child/c1");await pg.waitForTimeout(80);
  await pg.locator("#chRemove").click();
  await pg.waitForTimeout(700);
  const confirmMsg = await pg.evaluate(() => window.__confirms[0] || "");
  ok("the remove dialog promises only what the route delivers", /nothing on their device is deleted/.test(confirmMsg) && /stops sending you updates/.test(confirmMsg) && /Copy the progress note first/.test(confirmMsg), confirmMsg);
  const del = log.find((l) => l.m === "DELETE" && l.p === "/api/slp/child");
  ok("remove calls DELETE /api/slp/child with the child id", !!del && del.b.childId === "c1", JSON.stringify(del));
  const gone = await pg.evaluate(() => location.hash + " " + document.getElementById("clTable").textContent);
  ok("…and the caseload no longer lists them", /^#caseload/.test(gone) && !/Mia/.test(gone), gone.slice(0, 80));
  await ctx.close();
}

// ── 6. assign from the child page ──
{
  DATA = fixture(); log.length = 0;
  const { ctx, pg } = await open("#child/c3");
  await pg.evaluate(() => document.getElementById("chAssignBtn").click()); await pg.waitForTimeout(200);
  const shown = await pg.evaluate(() => document.getElementById("composer").style.display !== "none" && document.getElementById("hwHeading").textContent);
  ok("Assign opens the composer for this child", /New homework for Ava/.test(String(shown)), String(shown));
  await pg.evaluate(() => { document.getElementById("hwTitle").value = "TH at the start"; document.getElementById("hwSave").click(); });
  await pg.waitForTimeout(600);
  const post = log.find((l) => l.m === "POST" && l.p === "/api/slp/homework");
  ok("…and saving posts the assignment for that child, prefilled with their target", !!post && post.b.childId === "c3" && post.b.hw.sounds.join() === "TH" && post.b.hw.title === "TH at the start", JSON.stringify(post && post.b));
  await ctx.close();
}

// ── 7. an invite carries initials, never a name ──
{
  DATA = fixture(); log.length = 0;
  const { ctx, pg } = await open("#caseload");
  await pg.evaluate(() => document.getElementById("clAdd").click()); await pg.waitForTimeout(200);
  const label = await pg.evaluate(() => document.querySelector('label[for="invName"]').textContent);
  ok("the field asks for initials or a nickname, not a name", /Initials or a nickname/.test(label) && /not their name/.test(label), label);
  await pg.evaluate(() => { document.getElementById("invName").value = "M.K."; [...document.querySelectorAll("#invSounds button")].find((b) => b.textContent.trim().startsWith("S")).click(); document.getElementById("invCreate").click(); });
  await pg.waitForTimeout(600);
  const post = log.find((l) => l.m === "POST" && l.p === "/api/slp/invite");
  ok("the invite posts a label and never a child field", !!post && post.b.label === "M.K." && !("child" in post.b), JSON.stringify(post && post.b));
  ok("…and a blank parent's email sends no address at all", !!post && !("parentEmail" in post.b), JSON.stringify(post && post.b));
  ok("…nor claims an email went", await pg.evaluate(() => document.getElementById("invEmailed").hidden));
  const msg = await pg.evaluate(() => document.getElementById("invMsg").value);
  ok("the ready message names nobody and carries the per-child link", !/M\.K\./.test(msg) && /join\.html\?slp=RACHEL-K4&k=ABCD2345&inv=NEWTOKEN1234/.test(msg) && !/pilot|trial/i.test(msg), msg);
  const pend = await pg.evaluate(() => document.getElementById("invList").textContent);
  ok("pending invites say when they delete themselves", /deletes itself/.test(pend) && /M\.K\./.test(pend), pend.slice(0, 160));
  await ctx.close();
}

// The family invitation always includes full access, even with a stale
// plan response or when the optional team and own-phone details fail.
{
  const src = readFileSync(HTML, "utf8");
  ok("no purchase, referral or locked cards remain in the dashboard", !/id="(?:page-locked|page-applock|page-refer|setPlan|setManage|planReturn)"|href="\/plans|Sona Pro|free trial|checkout|\/api\/slp\/referral/i.test(src));
  ok("family messages make no permanent promise", !/free forever/i.test(src.replace(/<!--([\s\S]*?)-->/g, "")));

  for (const [label, plan] of [["old response", PLAN_NONE], ["metadata unavailable", "down"], ["Sona Pro", PLAN_PRO], ["a clinician on a Sona Clinic plan", PLAN_MEMBER], ["a yearly plan still renewing", { ...PLAN_NONE, active: true, source: "paid", periodEnd: 1822000000 }], ["grandfathered", { ...PLAN_NONE, active: true, source: "grandfathered", grandfathered: true }]]) {
    PLAN = plan; DATA = fixture(); log.length = 0;
    const { ctx, pg } = await open("#invite");
    await pg.waitForTimeout(200);
    const snip = await pg.evaluate(() => document.getElementById("snip").value);
    const settings = await pg.evaluate(() => { location.hash = "#settings"; return new Promise((r) => setTimeout(() => r(document.getElementById("page-settings").innerText), 150)); });
    ok(label + ": the caseload message includes every game for free", /free for your family/.test(snip) && /Premium is included/.test(snip) && /every game/.test(snip), snip);
    ok(label + ": Settings promises free access", settings.includes("Free for you and every family you work with."), settings);
    ok(label + ": no pilot, trial or promise of permanent access", !/pilot|trial|forever/i.test(snip + settings), snip);
    ok(label + ": no write on page load", !log.some((l) => l.m !== "GET"), JSON.stringify(log));
    await ctx.close();
  }
  PLAN = PLAN_NONE;
}

// No checkout on any page, including bookmarks and a stale paid offer.
{
  const SELLS = /\$\s?\d|\bfree trial\b|Start my free trial|Sona Pro|Manage billing|Get Sona Clinic|Sona Clinic|\ba month\b|\bper month\b|checkout|Subscribe/i;
  const seen = (pg) => pg.evaluate(() => {
    const out = []; const walk = (el) => { const cs = getComputedStyle(el); if (cs.display === "none" || cs.visibility === "hidden" || el.hidden) return; for (const n of el.childNodes) { if (n.nodeType === 3) out.push(n.textContent); else if (n.nodeType === 1) walk(n); } };
    walk(document.body); return out.join(" ").replace(/\s+/g, " ");
  });
  for (const [label, plan] of [["nothing on yet", PLAN_NONE], ["Sona Pro on", PLAN_PRO], ["the trial already used", { ...PLAN_NONE, pro: { ...PRO_OFF, trialAvailable: false } }]]) {
    PLAN = plan; DATA = fixture(); log.length = 0;
    const { ctx, pg, errs } = await open("#play");
    const hits = [];
    for (const hash of ["#play", "#today", "#caseload", "#child/c1", "#settings", "#feedback", "#premium", "#add-family"]) {
      if (hash === "#add-family") { await pg.evaluate(() => { location.hash = "#today"; }); await pg.waitForTimeout(120); await pg.click("#addFamilyTop"); await pg.waitForTimeout(200); }
      else { await pg.evaluate((h) => { location.hash = h; }, hash); await pg.waitForTimeout(150); }
      const t = await seen(pg), hit = t.match(SELLS);
      if (hit) hits.push(hash + ": " + t.slice(Math.max(0, hit.index - 50), hit.index + 50));
    }
    ok(`${label}: no price, offer, trial button or plan card anywhere in the dashboard (every page, the Add a family panel, the menu)`, hits.length === 0, hits);
    ok(`${label}: no Your plan in the menu and no offer in the top bar`, !(await pg.locator('.nav-item[data-page="premium"]').count()) && !(await pg.locator("#premiumTop").count()) && !(await pg.locator("#page-premium").count()));
    ok(`${label}: …and nothing asks for a checkout`, !log.some((l) => l.m === "POST" && l.p === "/api/slp/plan"), JSON.stringify(log.filter((l) => l.m !== "GET")));
    ok(`${label}: no page errors`, errs.length === 0, errs.join(" | "));
    await ctx.close();
  }
  {
    PLAN = PLAN_NONE; DATA = fixture();
    const { ctx, pg } = await open("#premium");
    const st = await pg.evaluate(() => ({ hash: location.hash, active: [...document.querySelectorAll(".page.active")].map((p) => p.id).join() }));
    ok("the plan page's old address (#premium, where Stripe and its billing page return) opens Settings on an open dashboard", st.hash === "#settings" && st.active === "page-settings", JSON.stringify(st));
    ok("Settings has no link to plans", !(await pg.locator('a[href^="/plans"]').count()));
    await ctx.close();
  }
  PLAN = PLAN_NONE; DATA = fixture();
  for (const width of [390, 360]) {
    const ctx = await browser.newContext({ viewport: { width, height: 800 } });
    const pg = await ctx.newPage();
    await pg.goto(U("#play")); await pg.waitForTimeout(900);
    const fit = await pg.evaluate(() => { const r = (id) => document.getElementById(id).getBoundingClientRect(); const d = r("downloadApp"), c = r("addFamilyTop"); return { over: document.documentElement.scrollWidth - innerWidth, row: Math.abs(d.top - c.top) < 2, inside: [d, c].every((q) => q.left >= 0 && q.right <= innerWidth && q.width > 0) }; });
    ok(`${width}px phone: the top bar is Download the app and Add a family, side by side, nothing off the screen`, fit.over <= 0 && fit.row && fit.inside, JSON.stringify(fit));
    await ctx.close();
  }
}

// Legacy URLs and stale browser state must never claim an old transaction,
// ask for payment or block a signed-in clinician.
{
  for (const [name, plan, address, expected, fresh] of [
    ["new account", "down", "?start=trial", "play", true],
    ["stale offer", { ...PLAN_NONE, dashboard: { open: false } }, "?start=trial#caseload", "caseload"],
    ["old payment link", PLAN_PRO, "?plan_session=cs_test_oldsession0001#premium", "settings"],
    ["old locked bookmark", PLAN_NONE, "#locked", "play"],
    ["old app bookmark", PLAN_NONE, "#applock", "play"],
    ["old referral bookmark", PLAN_NONE, "#refer", "play"],
    ["metadata unavailable", "down", "#today", "today"],
  ]) {
    PLAN = plan; NEW_ACCT = !!fresh; DATA = fixture(); log.length = 0;
    const ctx = await browser.newContext();
    await ctx.addInitScript(() => localStorage.setItem("sona.slp.wantplan", JSON.stringify({ plan: "pro", at: Date.now() })));
    const pg = await ctx.newPage();
    const errors = [];
    pg.on("pageerror", e => errors.push(String(e)));
    await pg.goto(U(address));
    await pg.locator(".page.active").first().waitFor({ timeout: 4000 }).catch(() => {});
    const state = await pg.evaluate(() => ({
      shown: document.querySelector(".page.active")?.id, query: location.search,
      choice: localStorage.getItem("sona.slp.wantplan")
    }));
    ok(name + ": dashboard works with no checkout redirect or stale offer", state.shown === "page-" + expected && !state.query && !state.choice, JSON.stringify(state));
    ok(name + ": no checkout or referral request", !log.some(l => l.m !== "GET" || /session=|referral|checkout|portal/.test(l.p)) && !errors.length, JSON.stringify({ log, errors }));
    if (fresh) {
      await pg.evaluate(() => location.hash = "#settings");
      await pg.waitForTimeout(100);
      ok("an account with no family code can still delete itself", await pg.locator("#deleteOpen").isVisible());
    }
    await ctx.close();
  }
  PLAN = PLAN_NONE; NEW_ACCT = false;
}

// ── 10. a parent's email: typed only if the clinician wants, used once ──
{
  DATA = fixture(); log.length = 0;
  const { ctx, pg } = await open("#caseload");
  await pg.evaluate(() => document.getElementById("clAdd").click()); await pg.waitForTimeout(200);
  const help = await pg.evaluate(() => document.getElementById("invComposer").innerText);
  ok("the composer offers an optional parent's email and says what happens to it",
    /Parent's email/.test(help) && /\(optional\)/.test(help) && /We'll email them the link once\. Sona doesn't keep their address\./.test(help) && !/GoHighLevel/.test(help), help.slice(0, 200));
  ok("…and the browser is not invited to fill in the clinician's own address",
    await pg.evaluate(() => document.getElementById("invParentEmail").getAttribute("autocomplete") === "off" && document.getElementById("invParentEmail").type === "email"));

  // a typo is caught before an invite exists
  await pg.evaluate(() => { document.getElementById("invName").value = "J.T."; document.getElementById("invParentEmail").value = "not-an-email"; document.getElementById("invCreate").click(); });
  await pg.waitForTimeout(200);
  ok("a malformed email is refused in the composer, before any invite is made",
    !log.some((l) => l.m === "POST" && l.p === "/api/slp/invite") && /doesn't look right/.test(await pg.evaluate(() => document.getElementById("invErr").textContent)));

  await pg.evaluate(() => { document.getElementById("invParentEmail").value = "  parent@example.com "; document.getElementById("invCreate").click(); });
  await pg.waitForTimeout(600);
  const post = log.find((l) => l.m === "POST" && l.p === "/api/slp/invite");
  ok("the address goes with the invite, trimmed, as parentEmail", !!post && post.b.parentEmail === "parent@example.com" && post.b.label === "J.T.", JSON.stringify(post && post.b));
  ok("…to that one route and nowhere else", log.filter((l) => JSON.stringify(l).includes("parent@example.com")).length === 1, JSON.stringify(log.map((l) => l.p)));
  ok("…and the page says it was emailed", /Emailed to the parent/.test(await pg.evaluate(() => document.getElementById("invEmailed").textContent)) && !(await pg.evaluate(() => document.getElementById("invEmailed").hidden)));
  ok("…then lets go of the address", await pg.evaluate(() => document.getElementById("invParentEmail").value === ""));
  const msg = await pg.evaluate(() => document.getElementById("invMsg").value);
  ok("…while the ready message still carries the link to send by hand", /inv=NEWTOKEN1234/.test(msg) && !/parent@example\.com/.test(msg), msg);

  // a send that did not go says so, in the route's own words
  log.length = 0;
  await pg.evaluate(() => { document.getElementById("invName").value = "A.B."; document.getElementById("invParentEmail").value = "bounce@example.com"; document.getElementById("invCreate").click(); });
  await pg.waitForTimeout(600);
  const said = await pg.evaluate(() => ({ t: document.getElementById("invEmailed").textContent, bad: document.getElementById("invEmailed").classList.contains("bad") }));
  ok("an email that did not go shows the route's reason, never 'Emailed'", said.bad && /daily limit\. Copy the link and send it yourself/.test(said.t) && !/Emailed to the parent/.test(said.t), JSON.stringify(said));
  await ctx.close();
}

// ── 11. the dashboard after SLPCLEAN1 (Travis, 17 Nov 2026: "a clean white,
//        simple look ... remove unnecessary features") ──
{
  PLAN = PLAN_NONE; DATA = fixture(); log.length = 0;
  const { ctx, pg, errs } = await open("");
  const st = await pg.evaluate(() => ({
    nav: [...document.querySelectorAll(".sidebar nav .nav-item:not([hidden])")].map((a) => a.dataset.page),
    team: !!document.querySelector('.sidebar nav .nav-item[data-page="team"][hidden]'),
    plan: !!document.querySelector('.nav-item[data-page="premium"]'),
    active: [...document.querySelectorAll(".page.active")].map((p) => p.id).join(),
    crumb: document.getElementById("pageCrumb").textContent,
  }));
  ok("the menu shows Session games first, then Today, Caseload, Creator Program and Settings", JSON.stringify(st.nav) === JSON.stringify(["play", "today", "caseload", "creator", "settings"]) && !st.plan, st.nav.join(",") + " " + st.plan);
  ok("…and Your clinic waits, hidden, for a Sona Clinic owner", st.team, JSON.stringify(st));
  ok("…and a visit with no address lands on Session games", st.active === "page-play" && st.crumb === "Session games", JSON.stringify(st));
  for (const [from, to] of [["#plan", "#play"], ["#plan-day", "#play"], ["#homework-draft", "#play"], ["#community", "#today"], ["#affiliate", "#today"]]) {
    await pg.evaluate((h) => { location.hash = h; }, from); await pg.waitForTimeout(150);
    const at = await pg.evaluate(() => ({ hash: location.hash, active: [...document.querySelectorAll(".page.active")].map((p) => p.id).join() }));
    ok(`the old address ${from} lands on ${to}, never a dead end`, at.hash === to && at.active === "page-" + to.slice(1), JSON.stringify(at));
  }
  await pg.evaluate(() => { location.hash = "#nowhere"; }); await pg.waitForTimeout(150);
  ok("an unknown address opens Session games", await pg.evaluate(() => document.getElementById("page-play").classList.contains("active")));
  const gone = await pg.evaluate(() => ["page-community", "page-affiliate", "page-homework-draft", "page-plan-day", "page-plan", "planText", "sessionPlanner", "copyAppLink"].filter((id) => document.getElementById(id)));
  const src = readFileSync(HTML, "utf8");
  ok("Community, Affiliate partnerships, the homework draft, the old planners, Plan activities and Copy app link are gone from the page", gone.length === 0 && !/\/api\/slp\/(community|homework\/draft|sessions\/plan|activities)/.test(src), gone.join(","));
  ok("…and the page never asks the community route for anything", !log.some((l) => /community/.test(l.p)), JSON.stringify(log.map((l) => l.p)));
  await pg.evaluate(() => { location.hash = "#settings"; }); await pg.waitForTimeout(150);
  ok("Talk to Rachel is one link in Settings, not a menu item", !(await pg.locator('.nav-item[data-page="feedback"]').count()) && await pg.locator('#page-settings a[href="#feedback"]').isVisible() && /Talk to Rachel/.test(await pg.locator('#page-settings a[href="#feedback"]').innerText()));
  await pg.locator('#page-settings a[href="#feedback"]').click(); await pg.waitForTimeout(150);
  ok("…which opens the message form, with Settings still lit in the menu", await pg.locator("#page-feedback").isVisible() && await pg.evaluate(() => document.querySelector('.nav-item[data-page="settings"]').classList.contains("active")));
  await pg.evaluate(() => { location.hash = "#today"; }); await pg.waitForTimeout(150);
  const look = await pg.evaluate(() => {
    const bg = (el) => getComputedStyle(el).backgroundColor;
    return { body: bg(document.body), side: bg(document.getElementById("sidebar")), cards: [...document.querySelectorAll("#todayBody .card")].map(bg),
      tiles: [...document.querySelectorAll(".nav-item .icon")].map(bg), icons: [...new Set([...document.querySelectorAll(".nav-item .icon")].map((el) => getComputedStyle(el).color))],
      mascots: document.querySelectorAll(".heading-echo, .page-header .eyebrow").length,
      echoes: [...document.querySelectorAll('#page-today img[src^="/assets/crafted/echo-"], #page-today img[src*="echo-logo"]')].filter((el) => el.getBoundingClientRect().width > 0).map((el) => el.getAttribute("src")),
      fonts: !!document.querySelector('head link[rel="stylesheet"][href="/fonts.css"]'), h1: getComputedStyle(document.getElementById("todayHi")).fontFamily,
      avatars: [...new Set([...document.querySelectorAll(".person-avatar")].map(bg))] };
  });
  const WHITE = "rgb(255, 255, 255)", CLEAR = "rgba(0, 0, 0, 0)";
  ok("the look is white: the page, the sidebar and every Today card (the week's summary too)", look.body === WHITE && look.side === WHITE && look.cards.length >= 4 && look.cards.every((c) => c === WHITE), JSON.stringify(look));
  ok("…with no coloured tile behind a menu icon, no eyebrow in a heading, and one avatar colour for every child", look.tiles.every((c) => c === CLEAR) && look.mascots === 0 && look.avatars.length === 1, JSON.stringify(look));
  // A little more life (SLPLIFE1, Travis, 18 Nov 2026: "this is too dull and
  // lifeless"): teal menu icons, the brand's rounded type on page titles
  // (self-hosted, /fonts.css), and Echo waving hello once on Today, never more.
  ok("…the menu icons are teal, all of them", JSON.stringify(look.icons) === JSON.stringify(["rgb(14, 124, 134)"]), JSON.stringify(look.icons));
  ok("…the page titles use the brand's Baloo 2, loaded from /fonts.css", look.fonts && /^"?Baloo 2"?/.test(look.h1), JSON.stringify({ fonts: look.fonts, h1: look.h1 }));
  ok("…and Today has one Echo at most, waving beside the greeting", look.echoes.length === 1 && look.echoes[0] === "/assets/crafted/echo-wave.webp", JSON.stringify(look.echoes));
  // Orange means only the practice sound's letters in the kids' app, so no
  // text on the dashboard is orange (a bright, saturated hue of 15-45
  // degrees; the avatars' dark butter ink is brown, not orange).
  for (const h of ["#today", "#caseload", "#play", "#settings"]) {
    await pg.evaluate((x) => { location.hash = x; }, h); await pg.waitForTimeout(150);
    const orange = await pg.evaluate(() => {
      const hue = (c) => { const m = c.match(/\d+(\.\d+)?/g); if (!m) return null; const [r, g, b] = m.slice(0, 3).map(Number), a = m.length > 3 ? Number(m[3]) : 1; if (a === 0) return null;
        const mx = Math.max(r, g, b), mn = Math.min(r, g, b); if (mx - mn < 60 || mx < 180) return null; let H; if (mx === r) H = ((g - b) / (mx - mn)) % 6; else if (mx === g) H = (b - r) / (mx - mn) + 2; else H = (r - g) / (mx - mn) + 4; H *= 60; if (H < 0) H += 360; return H; };
      return [...document.querySelectorAll("body *")].filter((el) => { if (!el.getClientRects().length || !/\S/.test([...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join(""))) return false;
        const H = hue(getComputedStyle(el).color); return H !== null && H >= 15 && H <= 45; }).map((el) => el.tagName + "." + el.className + ": " + el.textContent.trim().slice(0, 30));
    });
    ok(`…and no text on ${h} is orange`, orange.length === 0, JSON.stringify(orange));
  }
  await pg.evaluate(() => { location.hash = "#today"; }); await pg.waitForTimeout(150);
  // "a little more life" (Travis, same day): the real logo top left, a teal
  // bar on the lit menu item, and a greeting with the clinician's OWN name.
  const life = await pg.evaluate(() => {
    const logo = document.querySelector(".sidebar .brand img"), bar = document.querySelector(".mobile-bar .brand img");
    const lit = getComputedStyle(document.querySelector('.nav-item[data-page="today"]'), "::before");
    return { side: logo.getAttribute("src"), sideAlt: logo.getAttribute("alt"), h: logo.getBoundingClientRect().height, loaded: logo.complete && logo.naturalWidth > 0,
      bar: bar.getAttribute("src"), barAlt: bar.getAttribute("alt"), litBar: lit.content !== "none" && lit.backgroundColor, hi: document.getElementById("todayHi").textContent };
  });
  ok("the logo top left is Echo's own (alt empty beside the word Sona), about 38 px tall, in the sidebar and the phone bar",
    life.side === "/assets/brand/echo-logo.webp" && life.sideAlt === "" && life.h >= 34 && life.h <= 42 && life.loaded && life.bar === life.side && life.barAlt === "", JSON.stringify(life));
  ok("…the lit menu item carries a teal bar", life.litBar === "rgb(14, 124, 134)", JSON.stringify(life));
  ok("…and Today greets the clinician by their own first name, never a child's", /^Good (morning|afternoon|evening), Rachel$/.test(life.hi), life.hi);
  ok("no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();
}

// ── 12. Add a family (Travis, 17 Nov 2026: "top right, instead of copy app
//        link ... automatically create a custom login username password for
//        a parent with their email ... super easily share") ──
{
  const famText = (pg) => pg.evaluate(() => document.getElementById("famDialog").innerText);
  for (const hash of ["#play", "#today", "#caseload", "#child/c1", "#settings"]) {
    PLAN = PLAN_NONE; DATA = fixture();
    const { ctx, pg } = await open(hash);
    ok(`${hash}: the top bar offers Add a family, and no Copy app link`, await pg.locator("#addFamilyTop").isVisible() && (await pg.locator("#addFamilyTop").innerText()).trim() === "Add a family" && !(await pg.locator("#copyAppLink").count()));
    await ctx.close();
  }
  PLAN = PLAN_NONE; DATA = fixture(); log.length = 0;
  let { ctx, pg, errs } = await open("#today");
  await pg.click("#addFamilyTop"); await pg.waitForTimeout(200);
  const form = await famText(pg);
  ok("it opens a panel: the parent's email, initials or a nickname (not a name), age, sounds, and one button",
    await pg.evaluate(() => document.getElementById("famDialog").open) && /Parent's email/.test(form) && /initials or a nickname/i.test(form) && /not their name/.test(form) &&
    /Age/.test(form) && /Target sound/.test(form) && (await pg.locator("#famGo").innerText()).trim() === "Create login" && await pg.evaluate(() => document.activeElement && document.activeElement.id === "famEmail"), form.slice(0, 300));
  ok("…and, with stale plan data, still no trial line, price or button to buy (18 Nov 2026: the dashboard sells nothing)",
    !(await pg.locator("#famPro").count()) && !/trial|\$\d|Sona Pro/i.test(form) && !(await pg.locator("#famGo").isDisabled()), form);

  await pg.fill("#famEmail", "not-an-email"); await pg.click("#famGo"); await pg.waitForTimeout(150);
  ok("a wrong-looking email: nothing is sent", !log.some((l) => l.p === "/api/slp/family") && /doesn't look right/.test(await pg.locator("#famErr").innerText()));
  await pg.fill("#famEmail", "  parent@example.com ");
  await pg.fill("#famLabel", "MK");
  await pg.selectOption("#famAge", "6");
  await pg.evaluate(() => [...document.querySelectorAll("#famSounds button")].find((b) => b.textContent.trim() === "R").click());
  await pg.click("#famGo");
  await pg.waitForSelector("#famDone:not([hidden])");
  const post = log.find((l) => l.m === "POST" && l.p === "/api/slp/family");
  ok("one POST: the parent's email, trimmed, with only the initials, age and sound given", !!post && JSON.stringify(post.b) === JSON.stringify({ parentEmail: "parent@example.com", label: "MK", age: "6", sounds: ["R"] }), JSON.stringify(post && post.b));
  ok("…never a child's name or anything from the caseload", !!post && !/Mia|Leo|Ava|Sam|Zoe|child/i.test(JSON.stringify(post.b)), JSON.stringify(post && post.b));
  ok("…and the address goes to that one route and nowhere else", log.filter((l) => JSON.stringify(l).includes("parent@example.com")).length === 1, JSON.stringify(log.map((l) => l.p)));
  const done = await famText(pg);
  const big = await pg.evaluate(() => parseFloat(getComputedStyle(document.getElementById("famUser")).fontSize));
  ok("the panel says where it went, and shows the username and password in big, readable text",
    /Sent to parent@example\.com\./.test(done) && (await pg.locator("#famUser").innerText()) === "otter4827" && (await pg.locator("#famPass").innerText()) === "k7mpqx2a" && big >= 20, done.slice(0, 300) + " " + big);
  const msg = await pg.locator("#famMsg").inputValue();
  ok("…with a ready-to-send message: the App Store, Log in, the username and password, and the web link",
    msg.includes("https://apps.apple.com/us/app/sona-speech/id6785755867") && /tap Log in/.test(msg) && msg.includes("Username: otter4827") && msg.includes("Password: k7mpqx2a") &&
    /inv=FAMTOKEN2345/.test(msg) && /free for your family/.test(msg) && !/pilot|trial|forever|unlimited/i.test(msg) && !/MK|parent@example/.test(msg), msg);
  await pg.click("#famCopy"); await pg.waitForTimeout(100);
  ok("Copy message copies exactly that", (await pg.evaluate(() => window.__copied.slice(-1)[0])) === msg);
  ok("…and the panel lets go of the parent's address", (await pg.inputValue("#famEmail")) === "");
  ok("Text it is for phones: not offered on a laptop", !(await pg.locator("#famText").isVisible()));
  ok("the new family waits in the list with its login", await pg.evaluate(() => typeof INVITES !== "undefined" && INVITES.some((i) => i.token === "FAMTOKEN2345")));
  await pg.click("#famAnother"); await pg.waitForTimeout(100);
  ok("Add another family starts a clean form", await pg.locator("#famForm").isVisible() && (await pg.inputValue("#famLabel")) === "" && !(await pg.locator("#famSounds button.on").count()));
  ok("another family clears the previous password and share message",!(await pg.inputValue("#famMsg")) && !(await pg.locator("#famPass").textContent()) && !(await pg.getAttribute("#famText","href")));
  if(await pg.locator("#famPractice").count()){
    await pg.locator("#famPractice summary").click();
    await pg.selectOption("#famReps","30");
    await pg.locator("#famInterests").getByRole("button",{name:"Dinosaurs"}).click();
    await pg.click("#famGo");await pg.waitForSelector("#famDone:not([hidden])");
    const body=log.filter(l=>l.p==="/api/slp/family").at(-1).b;
    ok("copy-only login includes the chosen goal and interests, without an invented sound",!body.parentEmail&&body.useFamilySounds===true&&body.repsPerDay===30&&body.interests?.join()==="dinosaurs"&&!body.sounds?.length);
    ok("copy-only success explains how to share without claiming email",/copy/i.test(await pg.locator("#famSent").innerText())&&!/sent to|didn't go out/i.test(await pg.locator("#famSent").innerText()));
    await pg.click("#famAnother");
    const nextFamilyStartsFresh = await pg.locator("#famGamesAll").isChecked() &&
      await pg.inputValue("#famPos") === "mix" && await pg.inputValue("#famReps") === "0" &&
      await pg.locator("#famInterests [aria-pressed=true]").count() === 0;
    ok("another family starts with all games, mixed position and its own goal and interests", nextFamilyStartsFresh);
    await pg.fill("#famEmail", "guardian@example.invalid");
    await pg.locator("#famSounds").getByRole("button", { name: "S", exact: true }).click();
    await pg.selectOption("#famPos", "f");
    await pg.locator("#famPractice summary").click();
    await pg.selectOption("#famReps", "30");
    await pg.locator("#famInterests").getByRole("button", { name: "Space" }).click();
    await pg.check("#famGamesPick");
    await pg.locator('#famGameGrid [data-game="slice"]').click();
    await pg.click("#famGo");
    await pg.waitForSelector("#famDone:not([hidden])");
    const selected = log.filter(l => l.p === "/api/slp/family").at(-1).b;
    ok("one family login sends its final S, 30 a day, Space interest and Fruit Slice game together",
      selected.parentEmail === "guardian@example.invalid" && selected.sounds?.join() === "S" &&
      selected.pos === "f" && selected.repsPerDay === 30 && selected.interests?.join() === "space" &&
      selected.games?.join() === "slice" && !selected.useFamilySounds, JSON.stringify(selected));
    await pg.click("#famAnother");
    ok("starting the next login clears its predecessor’s picked games, word position and interests",
      await pg.locator("#famGamesAll").isChecked() && !await pg.locator("#famGameGrid").isVisible() &&
      await pg.locator("#famGameGrid [aria-pressed=true], #famInterests [aria-pressed=true]").count() === 0 &&
      await pg.inputValue("#famPos") === "mix" && await pg.inputValue("#famReps") === "0");
  }else ok("Add a family supports optional practice preferences",false);
  await pg.keyboard.press("Escape"); await pg.waitForTimeout(100);
  ok("Escape closes the panel and hands focus back to the button", !(await pg.evaluate(() => document.getElementById("famDialog").open)) && await pg.evaluate(() => document.activeElement && document.activeElement.id === "addFamilyTop"));
  ok("no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();

  // an email that did not go: said plainly, and the copy and text options stay
  ({ ctx, pg, errs } = await open("#caseload"));
  await pg.click("#addFamilyTop"); await pg.waitForTimeout(150);
  await pg.fill("#famEmail", "bounce@example.com"); await pg.click("#famGo");
  await pg.waitForSelector("#famDone:not([hidden])");
  const bad = await pg.evaluate(() => ({ t: document.getElementById("famSent").textContent, bad: document.getElementById("famSent").classList.contains("bad"), msg: document.getElementById("famMsg").value }));
  ok("an email that did not go says so in plain words, never 'Sent', and the message is still there to copy",
    bad.bad && /daily limit/.test(bad.t) && /Copy the message below or text it instead/.test(bad.t) && !/Sent to/.test(bad.t) && /Username: otter4827/.test(bad.msg), JSON.stringify(bad));
  ok("…with no initials given, the post carries the email alone", JSON.stringify(log.filter((l) => l.p === "/api/slp/family").slice(-1)[0].b) === JSON.stringify({ parentEmail: "bounce@example.com" }));
  await ctx.close();

  // on a phone: Text it, as an sms: link carrying the message
  {
    const pctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
    const ppg = await pctx.newPage();
    await ppg.addInitScript(() => { window.__copied = []; Object.defineProperty(navigator, "clipboard", { value: { writeText: (t) => { window.__copied.push(t); return Promise.resolve(); } } }); });
    await ppg.goto(U("#play")); await ppg.waitForTimeout(900);
    const fits = await ppg.evaluate(() => { const r = document.getElementById("addFamilyTop").getBoundingClientRect(); return r.width > 0 && r.left >= 0 && r.right <= innerWidth; });
    ok("390px phone: Add a family is in the top bar, on screen", fits);
    await ppg.click("#addFamilyTop"); await ppg.waitForTimeout(150);
    const panel = await ppg.evaluate(() => { const r = document.getElementById("famDialog").getBoundingClientRect(); return { l: r.left, r: r.right, w: innerWidth, over: document.documentElement.scrollWidth - innerWidth }; });
    ok("…its panel fits the phone", panel.l >= 0 && panel.r <= panel.w && panel.over <= 0, JSON.stringify(panel));
    await ppg.fill("#famEmail", "parent@example.com"); await ppg.click("#famGo");
    await ppg.waitForSelector("#famDone:not([hidden])");
    const href = await ppg.getAttribute("#famText", "href");
    ok("…and Text it opens the phone's messages with the whole message", await ppg.locator("#famText").isVisible() && /^sms:/.test(href) && decodeURIComponent(href).includes("Username: otter4827") && decodeURIComponent(href).includes("Password: k7mpqx2a"), href);
    await pctx.close();
  }

  // covered (Sona Pro on): the same panel
  PLAN = PLAN_PRO; DATA = fixture();
  ({ ctx, pg } = await open("#today"));
  await pg.click("#addFamilyTop"); await pg.waitForTimeout(200);
  ok("with Sona Pro on, the panel is the same, with nothing to offer", !/trial|\$\d/i.test(await famText(pg)));
  await ctx.close();
  PLAN = PLAN_NONE;
}

// ── 8. the empty caseload invites, it does not show three empty groups ──
{
  DATA = { kids: [], invites: [] };
  const { ctx, pg } = await open("#today");
  const txt = await pg.evaluate(() => document.getElementById("todayBody").textContent);
  ok("a new clinician is invited to send their first child home", /Send your first child home/.test(txt) && !/Gone quiet/.test(txt), txt.slice(0, 120));
  await ctx.close();
  DATA = fixture();
}

// ── 13. the clinician community is gone (Travis, 17 Nov 2026) ──
// No menu item, no page, no request to its old route; an old bookmark lands
// on Today. Account deletion still scrubs old posts (slpapptest pins that).
{
  PLAN = PLAN_NONE; DATA = fixture(); log.length = 0;
  const { ctx, pg, errs } = await open("#community");
  const st = await pg.evaluate(() => ({ active: [...document.querySelectorAll(".page.active")].map((p) => p.id).join(), hash: location.hash,
    nav: !!document.querySelector('[data-page="community"]'), page: !!document.getElementById("page-community"), menu: document.querySelector(".sidebar nav").innerText }));
  ok("an old #community link opens Today, with no community page or menu item left", st.active === "page-today" && !st.nav && !st.page && !/communit/i.test(st.menu), JSON.stringify(st));
  ok("…and nothing asks the community's old route", !log.some((l) => /\/api\/slp\/community/.test(l.p)), JSON.stringify(log.map((l) => l.p)));
  ok("…with no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();
  const src = readFileSync(HTML, "utf8");
  ok("the page holds no community code: no /api/slp/community, no #page-community, no Block", !/\/api\/slp\/community|page-community|data-community|COMMUNITY_/.test(src));
}

// ── 14. Sona Clinic: the owner's Your clinic, and a member's line and Leave
//        (17 Nov 2026; kept drastically simple in SLPCLEAN1's look) ──
{
  PLAN = PLAN_OWNER; TEAM = TEAM_OWNER; DATA = fixture(); log.length = 0;
  const { ctx, pg, errs } = await open("#team");
  const st = await pg.evaluate(() => ({ nav: [...document.querySelectorAll(".sidebar nav .nav-item:not([hidden])")].map((a) => a.dataset.page),
    active: [...document.querySelectorAll(".page.active")].map((p) => p.id).join(), crumb: document.getElementById("pageCrumb").textContent,
    rows: [...document.querySelectorAll("#teamList .team-row")].map((r) => r.innerText.replace(/\s+/g, " ").trim()), text: document.getElementById("page-team").innerText }));
  ok("a Sona Clinic owner has Your clinic in the menu, before Settings, and it opens", JSON.stringify(st.nav) === JSON.stringify(["play", "today", "caseload", "creator", "team", "settings"]) && st.active === "page-team" && st.crumb === "Your clinic", JSON.stringify(st));
  ok("…one plain row per clinician, in the server's order: the owner (You), then by name, an invite last",
    st.rows.length === 3 && /^Rachel K You 6 children · 3 practiced in the last 7 days$/.test(st.rows[0]) && /^Ann Baker 2 children · 1 practiced in the last 7 days Remove$/.test(st.rows[1]) &&
    /^new@brightsteps\.example Invited Resend Remove$/.test(st.rows[2]), JSON.stringify(st.rows));
  ok("…with the seats used, and nothing about a child: no name, sound, pass rate or percentage", /3 of 25 clinicians/.test(st.text) && !/Mia|Leo|Ava|%|pass rate/i.test(st.text), st.text);
  await pg.fill("#teamEmail", " Bo@BrightSteps.example "); await pg.click("#teamAdd"); await pg.waitForTimeout(250);
  const add = log.filter((l) => l.m === "POST" && l.p === "/api/slp/team");
  ok("Send invite posts add once, the address trimmed and lower-cased", add.length === 1 && JSON.stringify(add[0].b) === JSON.stringify({ action: "add", email: "bo@brightsteps.example" }), JSON.stringify(add));
  ok("…with no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();
}
{
  const PLAN_MEMBER2 = PLAN_MEMBER;
  PLAN = PLAN_MEMBER2; TEAM = { ok: true, role: "member" }; DATA = fixture(); log.length = 0;
  const { ctx, pg, errs } = await open("#settings");
  const card = await pg.evaluate(() => { const c = document.getElementById("setTeam"); return { shown: !c.hidden, text: c.innerText.replace(/\s+/g, " ").trim(), plan: !!document.getElementById("setPlan") }; });
  ok("a member's Settings names the clinic and offers Leave, with no plan card", card.shown && card.text === "You're in Dana Lee's clinic. Leave" && !card.plan, JSON.stringify(card));
  ok("…and Your clinic is not in their menu", !(await pg.locator('.nav-item[data-page="team"]').isVisible()));
  await pg.click("#setTeamLeave"); await pg.waitForTimeout(250);
  const leave = log.filter((l) => l.m === "POST" && l.p === "/api/slp/team");
  ok("Leave asks first, then posts leave once", leave.length === 1 && JSON.stringify(leave[0].b) === JSON.stringify({ action: "leave" }) && /Leave your clinic\?/.test(await pg.evaluate(() => window.__confirms.slice(-1)[0] || "")), JSON.stringify(leave));
  ok("…with no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();
  PLAN = PLAN_NONE; TEAM = { ok: true, role: null };
}

// ── 15. Session games without the name box (Travis, 18 Nov 2026: "you can
//        take out the dont type a childs name box") ──
// At most one small muted line under "What do they love?"; the page still
// refuses to send a caseload child's name it finds there.
{
  PLAN = PLAN_NONE; DATA = fixture(); log.length = 0;
  const { ctx, pg, errs } = await open("#play");
  const st = await pg.evaluate(() => { const h = document.getElementById("playNote"), page = document.getElementById("page-play");
    return { box: !!page.querySelector(".ai-note"), warn: /Don't type a child's name/i.test(page.innerText), hint: h && h.textContent, cls: h && h.className, size: h && parseFloat(getComputedStyle(h).fontSize),
      color: h && getComputedStyle(h).color, desc: document.getElementById("playLoves").getAttribute("aria-describedby"),
      below: h && h.getBoundingClientRect().top >= document.getElementById("playLoves").getBoundingClientRect().bottom }; });
  ok("Session games: the grey name box is gone, and so are its words", !st.box && !st.warn, JSON.stringify(st));
  ok("…leaving one small muted line under the box, “No names, please.”, read with it", st.hint === "No names, please." && st.size <= 13.5 && st.color === "rgb(100, 106, 118)" && st.below && /playNote/.test(st.desc), JSON.stringify(st));
  await pg.selectOption("#playAge", "5-6"); await pg.fill("#playLoves", "Mia loves trains"); await pg.click("#playGo"); await pg.waitForTimeout(200);
  ok("…and a caseload child's name typed there is still refused, never sent", !log.some((l) => l.p === "/api/slp/games/pick") && /Take out “Mia” first/.test(await pg.locator("#playErr").innerText()));
  ok("…with no page errors", errs.length === 0, errs.join(" | "));
  await ctx.close();
}

await browser.close(); srv.close();
console.log(JSON.stringify({checks, failures:fails}));
process.exit(fails ? 1 : 0);
