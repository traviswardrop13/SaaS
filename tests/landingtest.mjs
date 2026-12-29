// LANDING1: speaksona.com's forms, driven in a real browser against fake
// routes, so what is posted, and where the visitor ends up, is what is checked.
//
// Clinicians can open a free dashboard from /plans or an old promotion.
// The parent page at /for-parents keeps its one email and its family app
// destination.
import { createServer } from "http";
import { readFileSync, existsSync } from "fs";
import nextConfig from "../next.config.js";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const FOR_SLPS = process.env.FOR_SLPS_TEST_HTML || ROOT + "/for-slps.html";
const rewrites = new Map((await nextConfig.rewrites()).map(rule => [rule.source, rule.destination]));
const oldClinicianUrl = (await nextConfig.redirects()).find(rule => rule.source === "/for-slps");
const MIME = { html: "text/html", js: "text/javascript", css: "text/css", png: "image/png", jpg: "image/jpeg", webp: "image/webp", svg: "image/svg+xml", woff2: "font/woff2", webmanifest: "application/manifest+json" };
let fails = 0;
const ok = (name, cond, detail) => { if (!cond) fails++; console.log((cond ? "PASS " : "FAIL ") + name + (cond || detail === undefined ? "" : "  → " + (typeof detail === "string" ? detail : JSON.stringify(detail)))); };

// What the fake routes answer, and what they were sent. charterReply null
// means /api/charter does not answer at all.
let signupReply = { ok: true, sent: true, code: true }, codeReply = { ok: true, fresh: true };
let posts = [], leadReply = { ok: true, captured: true }, charterReply = null;
const srv = createServer((req, res) => {
  const u = new URL(req.url, "http://x");
  if (req.method === "POST" && ["/api/lead", "/api/slp/auth/request", "/api/slp/auth/code", "/api/slp/checkout", "/api/slp/checkout/done", "/api/slp/plan"].includes(u.pathname)) {
    let body = "";
    req.on("data", (c) => (body += c));
    req.on("end", () => {
      posts.push({ path: u.pathname, body: JSON.parse(body || "{}") });
      const reply = u.pathname === "/api/lead" ? leadReply :
        u.pathname === "/api/slp/auth/request" ? signupReply :
        u.pathname === "/api/slp/auth/code" ? codeReply : { ok: false, status: 410 };
      res.writeHead(reply.ok ? 200 : (reply.status || 400), { "content-type": "application/json" });
      res.end(JSON.stringify(reply));
    });
    return;
  }
  if (u.pathname === "/api/charter" && charterReply) { res.writeHead(200, { "content-type": "application/json" }); res.end(JSON.stringify(charterReply)); return; }
  if (u.pathname.startsWith("/api/")) { res.writeHead(404); res.end("{}"); return; }
  if (u.pathname === oldClinicianUrl?.source) {
    res.writeHead(oldClinicianUrl.permanent ? 308 : 307, { location: oldClinicianUrl.destination + u.search });
    res.end();
    return;
  }
  const route = rewrites.get(u.pathname) || u.pathname;
  const p = route === "/for-slps.html" ? FOR_SLPS : ROOT + route;
  if (!existsSync(p)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "content-type": MIME[p.split(".").pop()] || "application/octet-stream" });
  res.end(readFileSync(p));
});
await new Promise((r) => srv.listen(8163, "127.0.0.1", r));
const origin = "http://127.0.0.1:8163";
const browser = await chromium.launch(launchOpts());

async function fresh(opts = {}) {
  const context = await browser.newContext({ viewport: opts.viewport || { width: 390, height: 844 }, userAgent: opts.ua, reducedMotion: opts.reducedMotion });
  // Nothing leaves for the real internet; the App Store answers with a stub.
  await context.route("**/*", (route) => {
    const url = route.request().url();
    if (url.startsWith(origin)) return route.continue();
    if (url.startsWith("https://apps.apple.com/")) return route.fulfill({ status: 200, contentType: "text/html", body: "<title>App Store</title>" });
    return route.abort();
  });
  await context.addInitScript(() => {
    window.__track = [];
    Object.defineProperty(window, "sonaTrack", { configurable: true, get: () => (e) => window.__track.push(e), set() {} });
  });
  if (opts.watch) await context.addInitScript(watchLeaving);
  if (opts.init) await context.addInitScript(opts.init);
  // A set clock (BF1): the page's Date.now starts at opts.now and runs on.
  // The clinicians' pages run after Black Friday unless a test says when,
  // so their ordinary words hold whatever day this suite runs.
  const now = opts.now !== undefined ? opts.now : /^\/for-parents/.test(opts.path || "/") ? null : "2026-12-15T19:00:00Z";
  if (now) await context.addInitScript((t) => { const T = Date.parse(t), real = Date.now, start = real(); Date.now = () => T + (real() - start); }, now);
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  await page.goto(origin + (opts.path || "/") + "?utm_source=fb&utm_campaign=launch&fbclid=abc123" + (opts.query || ""));
  return { context, page, errors };
}
// WHAT THE VISITOR SEES AS THE PAGE LEAVES (4 Oct 2026). Nothing can be read
// from a page whose navigation is pending: every call into it hangs until the
// next page has arrived, and by then the answer is gone. So the page's own
// "navigate" event is caught instead. It notes the form, the panel and the
// button at that instant, and how long after the server's yes it came, then
// cancels the navigation. The page is left showing, which is also what
// happens when an iPhone opens the App Store over Safari.
function watchLeaving(once = false) {
  window.__left = [];
  const realFetch = window.fetch;
  window.fetch = function (u) {
    return realFetch.apply(this, arguments).then((r) => { if (String(u).indexOf("/api/lead") >= 0) window.__yesAt = performance.now(); return r; });
  };
  window.navigation.addEventListener("navigate", (e) => {
    const to = new URL(e.destination.url);
    if (to.origin === location.origin && to.pathname === location.pathname) return;
    const g = (id) => document.getElementById(id), shown = (el) => !!el && !!(el.offsetWidth || el.offsetHeight);
    window.__left.push({
      to: e.destination.url, ms: Math.round(performance.now() - (window.__yesAt || 0)),
      form: shown(g("signup")), panel: shown(g("sent")), getApp: shown(g("nextGo")),
      btn: g("fGo").textContent, off: g("fGo").disabled, track: (window.__track || []).slice(),
    });
    e.preventDefault();
  }, { once });
}
async function fill(page, email) {
  await page.fill("#fEmail", email);
}
// WAIT FOR THE SCROLL, DON'T GUESS IT (25 Sep 2026): a fixed 700 ms wait
// turned main red on GitHub's slower runner, on a page that worked.
const settles = (page, fn) => page.waitForFunction(fn, null, { timeout: 5000, polling: 50 }).then(() => true, () => false);
const leftFor = (page, path, ms) => page.waitForURL((u) => !String(u).startsWith(origin + path + "?"), { timeout: ms }).then(() => true, () => false);

// ════════════════════════ /for-parents: the family page ════════════════════════
const PARENTS = readFileSync(ROOT + "/parents.html", "utf8");
const P_READY = /var APP_READY = true;/.test(PARENTS);
const P_NOTE = (PARENTS.match(/var LAUNCH_NOTE = "([^"]+)";/) || [])[1];
ok("the parent page carries the launch note", !!P_NOTE);

// ── what a parent sees, and the one form ──
{
  const { context, page, errors } = await fresh({ path: "/for-parents" });
  // Travis's own line (4 Oct 2026: "I want to make the website say speech
  // practice kids love"); it was the parent ads' "…kids ask for."
  ok("/for-parents serves the parent page: 'Speech practice kids love.'", (await page.textContent("h1")) === "Speech practice kids love.");
  ok("its form is an email box and one button: no 'I'm a…', no name",
    await page.isVisible("#fEmail") && (await page.$("#fRole")) === null && (await page.$("#fName")) === null &&
    (await page.$$("#signup input")).length === 1 && (await page.$$("#signup button")).length === 1);
  ok("the hero shows the new Echo and both game screens", await page.evaluate(() => {
    const s = document.querySelector(".stage");
    return !!s && !!s.querySelector('img[src="/assets/site/echo.webp"]') && !!s.querySelector('img[src="/assets/site/hero-slice.webp"]') && !!s.querySelector('img[src="/assets/site/hero-piano.webp"]');
  }));
  ok("…and Echo's bubble says a sound", /^[a-z]+!$/.test((await page.textContent("#bubble")).trim()));
  // A PARENT PAGE HAS NO SIGN IN (26 Sep 2026). From 22 Oct 2026 no way to
  // the clinician page at all; from 12 Nov 2026 (Travis: findable, "a small
  // 'For speech therapists' link") exactly one, in the footer.
  ok("the header has no Sign in: the logo and one Start free", await page.evaluate(() => {
    const h = document.querySelector("header");
    return h.querySelectorAll("a").length === 1 && !/sign in/i.test(h.textContent) && !!h.querySelector("#topGo");
  }));
  ok("…and that button waits until the hero's own form has scrolled away", !(await page.isVisible("#topGo")));
  ok("the one link to the clinician page is the footer's 'For speech therapists'", await page.evaluate(() => {
    const all = [...document.querySelectorAll('a[href^="/slp"], footer a[href="/"]')];
    return all.length === 1 && all[0].closest("footer") && all[0].textContent === "For speech therapists" && all[0].getAttribute("href") === "/slp";
  }));
  ok("…and nothing else on the page speaks to clinicians", await page.evaluate(() => {
    const main = document.querySelector("main").innerText;
    // 29 Sep 2026: Rachel's byline now reads "MS, CF-SLP" (Travis) — her credential, not copy aimed at clinicians.
    return !/caseload|dashboard|(?<!CF-)\bSLPA?\b|clinician/i.test(main);
  }));
  const fit = await page.evaluate(() => { const r = document.getElementById("signup").getBoundingClientRect(); return { l: r.left, r: r.right, w: innerWidth, overflow: document.documentElement.scrollWidth > innerWidth || document.body.scrollWidth > innerWidth }; });
  ok("on a phone the form fits the screen, and nothing on the page scrolls sideways", fit.l >= 0 && fit.r <= fit.w && !fit.overflow, fit);

  // THE ORDER (Travis, 4 Oct 2026): the games and books "passing across the
  // screen I want that a lot higher up on the website and I also want
  // Rachel's bio higher up". They were fifth and seventh; they are second and
  // third, straight after the hero.
  const order = await page.evaluate(() => [].map.call(document.querySelectorAll("main > section"), (sec) => sec.id || sec.className));
  ok("the sections run hero, the games and books, Rachel, then the rest", order.join(" ") === "hero library rachel familiar game how homework safe faqs final", order.join(" "));
  // The hero's wave is the next section rising into it. Moving a section
  // changes which colours meet there, and a wave left in the old one is a
  // stripe of the wrong colour across the top of the page.
  const seam = await page.evaluate(() => {
    const next = document.querySelector(".hero").nextElementSibling;
    return { next: next.id, wave: getComputedStyle(document.querySelector(".hero .wave path")).fill, under: getComputedStyle(next).backgroundColor };
  });
  ok("…and the hero's wave is the colour of the section under it", seam.next === "library" && seam.wave === seam.under, seam);
  // THE STRIPS ARE NEAR THE TOP NOW. The tiles that start on screen are not
  // left to lazy loading; the remaining book covers still are;
  // every tile keeps its box while its picture loads, so nothing moves; and
  // the heading over them does not wait for a scroll, which on a laptop left
  // the first screenful ending in an empty dark band.
  const strips = await page.evaluate(() => [].map.call(document.querySelectorAll(".strip"), (strip) => {
    const t = strip.querySelector(".track"), kids = [].slice.call(t.children), own = kids.filter((k) => !k.hasAttribute("aria-hidden"));
    const step = kids[1].offsetLeft - kids[0].offsetLeft, starts = own.filter((k, i) => i * step < innerWidth);
    const how = (k) => k.querySelector("img").getAttribute("loading");
    return {
      slides: getComputedStyle(t).animationName === "slide",
      // half the doubled track is exactly one run of tiles, so the loop has no hitch
      whole: kids[kids.length / 2].offsetLeft - kids[0].offsetLeft === t.scrollWidth / 2,
      starts: starts.length, eager: starts.every((k) => how(k) === "eager"), lazy: own.filter((k) => how(k) === "lazy").length,
      boxed: kids.every((k) => { const i = k.querySelector("img"); return i.offsetWidth === 150 && i.offsetHeight === 150 && !!i.getAttribute("width") && !!i.getAttribute("height"); }),
    };
  }));
  ok("both strips slide, and each loop comes round on a whole run of tiles", strips.length === 2 && strips.every((st) => st.slides && st.whole), strips);
  ok("the tiles that start on screen are fetched at once, and every tile keeps its box while its picture loads", strips.length === 2 && strips.every((st) => st.starts > 0 && st.eager && st.boxed), strips);
  ok("…and the covers further along stay lazy", strips.length === 2 && strips[1].lazy > 10, strips);
  ok("the library's heading is simply there: it does not wait for a scroll",
    await page.evaluate(() => { const els = document.querySelectorAll("#library .wrap > *"); return els.length === 3 && [].every.call(els, (el) => !el.classList.contains("rv") && getComputedStyle(el).opacity === "1"); }));

  posts = [];
  await page.click("#fGo");
  ok("no email: asked for a valid one, nothing sent", /valid email/.test(await page.textContent("#fErr")) && posts.length === 0);
  await fill(page, "not-an-email");
  await page.click("#fGo");
  ok("a bad email: asked for a valid one, nothing sent", /valid email/.test(await page.textContent("#fErr")) && posts.length === 0);

  // ONE FORM, ONE PLACE: both other Start free buttons come back to it.
  await page.evaluate(() => { document.activeElement.blur(); window.scrollTo(0, document.body.scrollHeight); });
  await page.click("#finalGo");
  ok("the closing Start free comes back to the same form", await settles(page, () => { const r = document.getElementById("signup").getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight && document.activeElement && document.activeElement.id === "fEmail"; }));
  await page.evaluate(() => { document.activeElement.blur(); window.scrollTo(0, 2400); });
  ok("once the hero is gone, the header's Start free shows", await settles(page, () => { const b = document.getElementById("topGo"); return getComputedStyle(b).visibility === "visible"; }));
  await page.click("#topGo");
  ok("…and it comes back to the same form", await settles(page, () => { const r = document.getElementById("signup").getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight && document.activeElement && document.activeElement.id === "fEmail"; }));
  ok("no page errors", errors.length === 0, errors);
  await context.close();
}
// The smallest phones still fit.
{
  const { context, page } = await fresh({ path: "/for-parents", viewport: { width: 320, height: 640 } });
  const w = await page.evaluate(() => ({ d: document.documentElement.scrollWidth, b: document.body.scrollWidth, w: innerWidth }));
  ok("at 320 px wide nothing scrolls sideways", w.d <= w.w && w.b <= w.w, w);
  await context.close();
}

// ── a parent signs up: /api/lead, their email and "parent", then thanked ──
{
  const { context, page, errors } = await fresh({ path: "/for-parents" });
  posts = []; leadReply = { ok: true, captured: true };
  await fill(page, "dana@example.com");
  await page.click("#fGo");
  await page.waitForTimeout(300);
  const p = posts[0] || { body: {} };
  ok("parent page: one post, to /api/lead", posts.length === 1 && p.path === "/api/lead", posts);
  ok("parent page: it carries the email and 'parent', and no name of anyone",
    p.body.role === "parent" && p.body.email === "dana@example.com" && !("name" in p.body) && !("own_name" in p.body) && !("child" in p.body) && !("age" in p.body), p.body);
  ok("parent page: …and which ad brought them", p.body.utm_source === "fb" && p.body.utm_campaign === "launch" && p.body.fbclid === "abc123" && p.body.source === "fb" && p.body.landing === "/for-parents", p.body);
  if (!P_READY) {
    ok("parent page: …and asks for the welcome email", p.body.welcome === true, p.body);
    ok("parent page: thanked with the launch note, and nothing to tap to leave",
      (await page.textContent("#sentT")) === "You're on the list!" && (await page.textContent("#sentMsg")) === P_NOTE && !(await page.isVisible("#nextGo")));
    ok("parent page: and it stays on the page: no App Store, no web app", !(await leftFor(page, "/for-parents", 2500)), page.url());
    // The date Travis emailed the list (30 Sep 2026), the same as the lock's.
    ok("parent page: the launch pill and the phones answer say it launches Friday, October 2",
      await page.isVisible("text=Coming to iPhone and iPad Friday, October 2") && /launches Friday, October 2/.test(await page.evaluate(() => document.getElementById("a7").textContent.replace(/\s+/g, " ")) || ""));
  } else {
    ok("parent page: then it goes to the App Store listing", await page.waitForURL(/apps\.apple\.com/, { timeout: 5000 }).then(() => true, () => false));
  }
  ok("parent page: no page errors", errors.length === 0, errors);
  await context.close();
}
// The Lead fires only after the server said yes. (The page is watched, so it
// is still there to be asked once it has left for the App Store.)
{
  const { context, page } = await fresh({ path: "/for-parents", watch: true });
  posts = []; leadReply = { ok: false, error: "A valid email is required." };
  await fill(page, "dana@example.com");
  await page.click("#fGo");
  await page.waitForTimeout(400);
  ok("parent page: a refused lead shows the server's reason and stays put", /valid email is required/.test(await page.textContent("#fErr")) && /127\.0\.0\.1/.test(page.url()));
  ok("parent page: …and fires no Lead, and the button is back to Start free", (await page.evaluate(() => window.__track.length)) === 0 &&
    (await page.textContent("#fGo")) === "Start free" && !(await page.isDisabled("#fGo")) && (await page.evaluate(() => window.__left.length)) === 0);
  leadReply = { ok: true, captured: true };
  await page.click("#fGo");
  await page.waitForTimeout(500);
  ok("parent page: an accepted lead fires Lead once, with no parameters", JSON.stringify(await page.evaluate(() => window.__track)) === '["Lead"]');
  await context.close();
}

// STRAIGHT TO THE APP STORE (Travis, 4 Oct 2026: "when somebody puts in their
// email for a second it says there's a button to like press to go to the app
// store before it goes to the app store can you just make it happen without
// like delaying I just want it to go immediately to the app store"). Until
// then the page swapped to a "You're in" panel with a Get the app button and
// left 900 ms later. Now nothing comes between the server's yes and the App
// Store: the form stays, its button says where they are going, and the panel
// is only what they find when they come back.
const ANDROID = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36";
if (P_READY) {
  const { context, page, errors } = await fresh({ path: "/for-parents", watch: true });
  posts = []; leadReply = { ok: true, captured: true };
  await fill(page, "dana@example.com");
  await page.click("#fGo");
  const went = await settles(page, () => window.__left.length === 1);
  const at = (await page.evaluate(() => window.__left[0])) || {};
  ok("parent page: the server's yes sends the page to the App Store listing", went && /^https:\/\/apps\.apple\.com\/us\/app\/sona-speech\//.test(at.to || ""), at);
  ok("parent page: …with the Lead already fired, once", JSON.stringify(at.track) === '["Lead"]', at);
  ok("parent page: …and no panel and no Get the app button on the way: the form is still there as the page leaves", at.form === true && at.panel === false && at.getApp === false, at);
  ok("parent page: …its button switched off and reading 'Opening the App Store…'", at.off === true && at.btn === "Opening the App Store…", at);
  ok("parent page: …at once (" + at.ms + " ms after the yes), not after the old 900", at.ms >= 0 && at.ms < 600, at);
  // The page is still showing, as it is when an iPhone opens the App Store
  // over Safari. "You're in" and Get the app arrive two seconds on.
  ok("parent page: just after leaving, there is still no panel", !(await page.isVisible("#sent")) && !(await page.isVisible("#nextGo")));
  ok("parent page: if the page is still showing two seconds on, 'You're in' and Get the app are there",
    (await page.waitForFunction(() => !document.getElementById("sent").hidden, null, { timeout: 5000 }).then(() => true, () => false)) &&
    (await page.textContent("#sentT")) === "You're in" && await page.isVisible("#nextGo") && (await page.textContent("#nextGo")) === "Get the app" && !(await page.isVisible("#signup")));
  await page.click("#nextGo");
  ok("parent page: …and Get the app goes to the same listing", await settles(page, () => window.__left.length === 2 && window.__left[1].to === window.__left[0].to));
  ok("parent page: still one post and one Lead", posts.length === 1 && JSON.stringify(await page.evaluate(() => window.__track)) === '["Lead"]', posts);
  ok("parent page: no page errors", errors.length === 0, errors);
  await context.close();
}
// They come back from the App Store. The page was hidden (or put away) after
// it left, and that is when the panel is swapped in, so it is what they find.
if (P_READY) for (const [what, fire] of [
  ["hidden and shown again", () => document.dispatchEvent(new Event("visibilitychange"))],
  ["put away and brought back", () => window.dispatchEvent(new Event("pagehide"))],
]) {
  const { context, page } = await fresh({ path: "/for-parents", watch: true });
  leadReply = { ok: true, captured: true };
  await fill(page, "dana@example.com");
  await page.click("#fGo");
  const went = await settles(page, () => window.__left.length === 1);
  const early = await page.isVisible("#sent");
  await page.evaluate(fire);
  ok("parent page: " + what + " after leaving, the visitor finds 'You're in' and Get the app",
    went && !early && await page.isVisible("#sent") && await page.isVisible("#nextGo") && (await page.textContent("#sentT")) === "You're in" && !(await page.isVisible("#signup")));
  await context.close();
}
// …and a page that has not left takes no notice of being hidden.
{
  const { context, page } = await fresh({ path: "/for-parents", watch: true });
  await fill(page, "dana@example.com");
  await page.evaluate(() => { document.dispatchEvent(new Event("visibilitychange")); window.dispatchEvent(new Event("pagehide")); });
  ok("parent page: before a sign-up, switching away and back shows no panel", !(await page.isVisible("#sent")) && await page.isVisible("#signup"));
  await context.close();
}
// Android leaves for the web app the same way, and its button says so.
if (P_READY) {
  const { context, page } = await fresh({ path: "/for-parents", ua: ANDROID, watch: true });
  leadReply = { ok: true, captured: true };
  await fill(page, "lee@example.com");
  await page.click("#fGo");
  const went = await settles(page, () => window.__left.length === 1);
  const at = (await page.evaluate(() => window.__left[0])) || {};
  ok("parent page, Android: the yes sends it to the web app's setup, the button reading 'Opening Sona…', with no panel on the way",
    went && /\/onboarding\.html$/.test(at.to || "") && at.btn === "Opening Sona…" && at.off === true && at.form === true && at.panel === false && at.getApp === false, at);
  await context.close();
}
// Android: the same as everyone while the app is not ready.
{
  const { context, page, errors } = await fresh({ path: "/for-parents", ua: ANDROID });
  posts = []; leadReply = { ok: true, captured: true };
  await fill(page, "lee@example.com");
  await page.click("#fGo");
  if (P_READY) ok("parent page, Android: after the lead, the web app's setup, not the App Store", await page.waitForURL(/\/onboarding\.html/, { timeout: 5000 }).then(() => true, () => false));
  else ok("parent page, Android: thanked like everyone, and stays", (await page.waitForFunction(() => document.getElementById("sentT").textContent === "You're on the list!", null, { timeout: 3000 }).then(() => true, () => false)) && !(await leftFor(page, "/for-parents", 1500)));
  ok("parent page, Android: no page errors", errors.length === 0, errors);
  await context.close();
}

// ── WHAT IT COSTS, FROM THE SWITCH: /api/charter says whether Sona is free ──
// The page never quotes a dollar figure, whatever the route says.
for (const [label, reply, want] of [
  // (trial first, 3 Oct 2026: no answer promises free games, which a new
  // family in the iPhone app no longer has)
  ["no answer", null, /^Sona is free to download, and the app shows its price before you pay anything\.$/],
  ["free right now", { ok: true, free: true }, /^Right now, all of Sona is free: daily practice, every game and every book, with no card\.$/],
  ["priced", { ok: true, free: false, price: 59.99, standard: 99.99, left: 12, cap: 50 }, /^Sona is free to download\. Sona Premium opens every game and every book, and the app shows its price before you pay anything\.$/],
  // the website not selling to families (the route's real answer in that
  // state): an Android parent is sent to the web version, so the answer says
  // where Premium is bought
  ["the website not selling", { ok: true, free: false, webSales: false, cap: 50, taken: 0, left: 0, open: false, source: "off" }, /^Sona is free to download\. Sona Premium opens every game and every book\. You buy it in the Sona app on iPhone and iPad, which shows its price before you pay anything\.$/],
]) {
  charterReply = reply;
  const { context, page, errors } = await fresh({ path: "/for-parents" });
  const shown = await settles(page, () => document.getElementById("costText").textContent !== "") && await page.waitForFunction((re) => new RegExp(re).test(document.getElementById("costText").textContent), want.source, { timeout: 3000 }).then(() => true, () => false);
  ok("the cost answer, " + label + ": " + (await page.textContent("#costText")), shown);
  ok("…and no dollar figure anywhere on the page", !/\$\s?\d/.test(await page.evaluate(() => document.body.innerText)));
  ok("…no page errors", errors.length === 0, errors);
  await context.close();
}
charterReply = null;

// ── reduced motion: everything is simply there, and nothing moves ──
{
  const { context, page, errors } = await fresh({ path: "/for-parents", reducedMotion: "reduce" });
  const still = await page.evaluate(() => {
    const rv = [].slice.call(document.querySelectorAll(".rv"));
    const tracks = [].slice.call(document.querySelectorAll(".strip .track"));
    return {
      shown: rv.length > 5 && rv.every((el) => el.classList.contains("in") && getComputedStyle(el).opacity === "1"),
      strips: tracks.length === 2 && tracks.every((t) => getComputedStyle(t).animationName === "none"),
      echo: getComputedStyle(document.querySelector(".echo-wrap")).animationName === "none",
      // with no loop there is no second copy of each list
      copies: document.querySelectorAll('.strip [aria-hidden="true"]').length === 0,
    };
  });
  ok("reduced motion: every section is shown at once", still.shown, still);
  ok("reduced motion: the game and book strips hold still, one copy each", still.strips && still.copies, still);
  ok("reduced motion: Echo holds still", still.echo, still);
  ok("reduced motion: no page errors", errors.length === 0, errors);
  await context.close();
}

// ═════════════════ the root: the clinicians' opt-in (GHLEXIT1, 24 Nov 2026) ═════════════════
{
  ok("/ is the opt-in (start.html), and /plans and /checkout the plans page (for-slps.html)",
    rewrites.get("/") === "/start.html" && rewrites.get("/plans") === "/for-slps.html" && rewrites.get("/checkout") === "/for-slps.html");
  const { context, page, errors } = await fresh();
  ok("/ offers just the email opt-in with the correct free access and attribution", await page.evaluate(() =>
    document.querySelector("main h1")?.textContent.trim() === "Sona is free for SLPs." &&
    document.querySelector("main .lede")?.textContent.trim() === "Your dashboard and unlimited family accounts. Kids say their sound to play 25 games and 36 books. See who practiced at home." &&
    document.body.innerText.includes("Built with Rachel, MS, CF-SLP.") &&
    document.querySelector('label[for="oEmail"]')?.textContent.trim() === "Your work email" &&
    document.getElementById("oEmail").placeholder === "you@yourclinic.org" &&
    document.getElementById("oGo").textContent.trim() === "Get my free dashboard" &&
    !/trial|Sona Pro|checkout|\$\d|countdown/i.test(document.body.innerText)
  ) && await page.locator("input:visible").count() === 1 && await page.locator("button:visible").count() === 1);
  for (const width of [320, 390, 1280]) {
    await page.setViewportSize({ width, height: 844 });
    ok("/ fits at " + width, await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth &&
      document.querySelector("#oGo").getBoundingClientRect().bottom <= innerHeight));
  }
  await page.setViewportSize({ width: 390, height: 844 });
  const pixel = await page.evaluate(() => (window.fbq?.queue || []).map(args => Array.from(args)));
  const init = pixel.findIndex(args => args[0] === "init");
  const quiet = pixel.findIndex(args => args[0] === "set" && args[1] === "autoConfig" && args[2] === false);
  ok("/: Meta automatic form capture is off before init and PageView is retained", quiet >= 0 && quiet < init &&
    pixel.some(args => args[0] === "track" && args[1] === "PageView"), pixel);
  posts = [];
  await page.click("#oGo");
  ok("/: no email, no request or Lead", /valid email/.test(await page.textContent("#oErr")) && !posts.length &&
    (await page.evaluate(() => window.__track.length)) === 0);
  await page.fill("#oEmail", "sam@clinic.org");
  for (const reply of [{ ok: false, error: "A valid email is required." }, { ok: true, sent: false }, { ok: false, status: 429 }]) {
    posts = [];
    signupReply = reply;
    await page.click("#oGo");
    ok("/: no false confirmation or Lead on refusal, unsent mail or rate limit", await settles(page, () =>
      document.getElementById("oErr").textContent && !document.getElementById("oGo").disabled) &&
      posts.length === 1 && await page.evaluate(() => !window.__track.length && !document.body.innerText.includes("Check your email.")) &&
      new URL(page.url()).pathname === "/");
  }
  signupReply = { ok: true, sent: true, code: true };
  posts = [];
  await page.evaluate(() => {
    window.__track = [];
    Object.defineProperty(window, "sonaTrack", { get: () => (...args) => window.__track.push(args) });
    const f = document.querySelector("#optin");
    f.requestSubmit(); f.requestSubmit();
  });
  await page.waitForSelector("#oCode");
  ok("/: one signup sends the campaign and fires one parameter-free Lead on success",
    posts.length === 1 && posts[0].path === "/api/slp/auth/request" && posts[0].body.email === "sam@clinic.org" &&
    posts[0].body.flow === "free-dashboard" && posts[0].body.wantCode === true && posts[0].body.source === "fb" &&
    posts[0].body.attrib?.utm_campaign === "launch" && posts[0].body.attrib?.fbclid === "abc123" &&
    await page.evaluate(() => JSON.stringify(window.__track) === '[["Lead"]]'), posts);
  ok("/: exact confirmation stays on page, no email stored or redirected", await page.evaluate(() =>
    location.pathname === "/" && !location.href.includes("sam") && !sessionStorage.getItem("sona.optin.email") &&
    document.body.innerText.includes("Check your email. Your dashboard link is on its way.")));
  await page.route(origin + "/slps", route => route.fulfill({ contentType: "text/html", body: "<title>Dashboard</title>" }));
  codeReply = { ok: false, error: "Try again." };
  await page.fill("#oCode", "008080");
  await page.click("#verify");
  ok("a wrong code can be retried without sending another email", await settles(page, () =>
    document.getElementById("codeErr").textContent && !document.getElementById("verify").disabled) &&
    posts.length === 2 && posts[1].path === "/api/slp/auth/code");
  codeReply = { ok: true, fresh: true };
  await page.fill("#oCode", "012 345");
  await page.click("#verify");
  await page.waitForURL(origin + "/slps");
  ok("a formatted leading-zero code opens the dashboard directly", posts.length === 3 &&
    posts[2].body.email === "sam@clinic.org" && posts[2].body.code === "012345" && posts[2].path === "/api/slp/auth/code");
  posts = [];
  await page.goto(origin + "/slp-login.html");
  await page.fill("#email", "sam@clinic.org");
  await page.click("#send");
  await page.waitForSelector("#code");
  ok("requesting a sign-in code does not sign the therapist in or start a purchase",
    page.url() === origin + "/slp-login.html" && posts.length === 1 &&
    posts[0].path === "/api/slp/auth/request" && posts[0].body.email === "sam@clinic.org" &&
    posts[0].body.wantCode === true && !posts[0].body.flow, posts);
  // Both code forms now go straight to the same clean dashboard address.
  await page.fill("#code", "123456");
  ok("a fresh code sign-in opens the dashboard directly without a trial or other query",
    await page.waitForURL(origin + "/slps", { timeout: 5000 }).then(() => true, () => false) &&
    posts.length === 2 && posts[1].path === "/api/slp/auth/code", { url: page.url(), posts });
  ok("/: no page errors", errors.length === 0, errors);
  await context.close();
}
{
  const { context, page, errors } = await fresh({ path: "/creators", viewport: { width: 320, height: 740 } });
  ok("the creator page is public, phone-friendly and indexable", rewrites.get("/creators") === "/creators.html" &&
    await page.evaluate(() => document.querySelector('link[rel="canonical"]')?.href === "https://www.speaksona.com/creators" &&
      !document.querySelector('meta[name="robots"][content*="noindex"]') && document.documentElement.scrollWidth <= innerWidth &&
      document.body.innerText.includes("Creator Program") && !window.fbq));
  const application = "https://docs.google.com/forms/d/e/1FAIpQLSdsarxdJ-h3kwr5xb7pLTH_HYlXoCL4hBs8SaTdByfAhoWPIA/viewform";
  ok("the page links to the correct application and does not promise instant approval", await page.evaluate(url => {
    const link = document.querySelector("#apply");
    return [document.querySelector(".lede").textContent, document.querySelector('meta[name="description"]').content,
      document.querySelector('meta[property="og:description"]').content].every(text =>
      /apply/i.test(text) && !/instant|\$\d|within a week/i.test(text)) &&
      link.textContent.trim() === "Apply" && link.target === "_blank" && link.relList.contains("noopener") && link.relList.contains("noreferrer") && link.href === url;
  }, application));
  await context.route(application, route => route.fulfill({ contentType: "text/html", body: "<title>Application</title>" }));
  const [form] = await Promise.all([context.waitForEvent("page", { timeout: 5000 }), page.click("#apply")]);
  await form.waitForURL(application);
  ok("Apply opens the form in a new tab without passing the dashboard session", new URL(page.url()).pathname === "/creators" &&
    await form.evaluate(() => !window.opener && !document.referrer));
  ok("/creators: no page errors", errors.length === 0, errors);
  await context.close();
}
// Model the public domains as separate hosts. An auth cookie on www cannot
// sign in to app. Fake all network traffic and inspect the browser cookie jar.
{
  const context = await browser.newContext();
  const page = await context.newPage();
  const www = "https://www.speaksona.com", app = "https://app.speaksona.com";
  let host = "";
  await context.route("**/*", route => {
    const req = route.request(), url = new URL(req.url());
    if (req.url() === www + "/slp") return route.fulfill({ path: ROOT + "/start.html" });
    if (url.origin === app && ["/api/slp/auth/request", "/api/slp/auth/code"].includes(url.pathname)) {
      const headers = { "Access-Control-Allow-Origin": www, "Access-Control-Allow-Credentials": "true",
        "Access-Control-Allow-Methods": "POST", "Access-Control-Allow-Headers": "Content-Type" };
      if (req.method() === "OPTIONS") return route.fulfill({ status: 204, headers });
      if (url.pathname === "/api/slp/auth/request") return route.fulfill({ headers, json: { ok: true, sent: true, code: true } });
      host = url.origin;
      return route.fulfill({ headers: { ...headers, "Set-Cookie": "slp_session=example; Secure; HttpOnly; SameSite=Lax; Path=/" }, json: { ok: true } });
    }
    if (url.pathname === "/slps") return route.fulfill({ contentType: "text/html", body: "<title>Dashboard</title>" });
    return route.abort();
  });
  await page.goto(www + "/slp");
  await page.fill("#oEmail","sam@clinic.org");
  await page.click("#oGo");
  await page.fill("#oCode", "012345");
  await page.click("#verify");
  await page.waitForURL("**/slps", { timeout: 5000 }).catch(() => {});
  ok("www sign-in opens app with its own host-only session", host === app && page.url() === app + "/slps" &&
    (await context.cookies(app)).some(c => c.name === "slp_session") &&
    !(await context.cookies(www)).some(c => c.name === "slp_session"), { host, url: page.url() });
  await context.close();
}
// speaksona.com itself opens the App Store (Travis, 29 Dec 2026), but an old
// iPhone app that opens that address on launch must still land in Sona.
{
  const APP_STORE = "https://apps.apple.com/us/app/sona-speech/id6785755867";
  const rule = (await nextConfig.rewrites()).find(r => r.source === "/" && r.has);
  const host = new RegExp("^" + rule?.has?.[0]?.value + "$");
  ok("only speaksona.com and www open the App Store page", rule?.destination === "/app-store.html" &&
    ["speaksona.com", "www.speaksona.com"].every(h => host.test(h)) &&
    !["app.speaksona.com", "speaksonaxcom", "sona-git-x.vercel.app", "localhost"].some(h => host.test(h)));
  const www = "https://www.speaksona.com";
  for (const [name, ua, native, target] of [
    ["an iPhone browser", "iPhone", false, APP_STORE],
    ["a computer", undefined, false, APP_STORE],
    ["the family iPhone app", "iPhone", true, www + "/today.html"],
    ["the clinicians' iPhone app", "iPhone SonaSLPApp/1", true, www + "/slp.html"],
  ]) {
    const context = await browser.newContext({ userAgent: ua });
    if (native) await context.addInitScript(() => { window.Capacitor = { isNativePlatform: () => true }; });
    const page = await context.newPage(), left = [];
    await context.route("**/*", route => {
      const url = route.request().url();
      if (route.request().isNavigationRequest() && !url.startsWith(www + "/?")) left.push(url);
      if (url.startsWith(www + "/?")) return route.fulfill({ path: ROOT + "/app-store.html" });
      return route.fulfill({ contentType: "text/html", body: "<title>There</title>" });
    });
    await page.goto(www + "/?utm_source=tiktok", { waitUntil: "commit" });
    await page.waitForURL(target, { timeout: 5000 }).catch(() => {});
    ok("speaksona.com on " + name + " goes to " + target, page.url() === target && left.length === 1, left);
    await context.close();
  }
}
// Both iPhone shells may open the marketing root on launch.
for (const slp of [false, true]) {
  const context = await browser.newContext({ userAgent: slp ? "iPhone SonaSLPApp/1" : "iPhone" });
  await context.addInitScript(() => { window.Capacitor = { isNativePlatform: () => true }; });
  const page = await context.newPage();
  const target = slp ? "/slp.html" : "/today.html";
  const requests = [];
  await page.route("**/*", route => {
    const url = new URL(route.request().url());
    if (url.origin !== origin) return route.abort();
    if (url.pathname === "/") return route.continue();
    if (url.pathname.startsWith("/api/")) requests.push(url.pathname);
    return route.fulfill({ contentType: "text/html", body: "<title>App</title>" });
  });
  await page.goto(origin + "/", { waitUntil: "commit" });
  await page.waitForURL(origin + target);
  ok("iPhone shell opens " + target + " without contacting signup", !requests.length);
  await context.close();
}
// ── the old clinician address lands on the opt-in, campaign kept ──
{
  const { context, page, errors } = await fresh({ path: "/for-slps" });
  const url = new URL(page.url());
  ok("/for-slps: lands on the opt-in at /slp with the campaign parameters", url.pathname === "/slp" &&
    url.searchParams.get("utm_campaign") === "launch" && url.searchParams.get("fbclid") === "abc123" &&
    (await page.textContent("#oGo")).trim() === "Get my free dashboard", url.href);
  ok("/for-slps: no page errors", errors.length === 0, errors);
  await context.close();
}

// Retired campaign links, even during their old offer windows, lead to the same free dashboard.
for (const path of ["/plans", "/checkout", "/blackfriday", "/blackfriday/plans", "/discount", "/bf.html", "/discount.html"]) {
  posts = [];
  const { context, page, errors } = await fresh({ path, viewport: { width: 320, height: 740 },
    now: path.includes("discount") ? "2026-12-12T19:00:00Z" : "2026-11-27T19:00:00Z",
    query: "&paid=cs_test_old&start=trial&plan=pro&bf=1" });
  await page.waitForSelector("#fGo", { timeout: 2000 }).catch(() => {});
  const state = await page.evaluate(() => ({
    free: document.body.innerText.includes("Free for you and every family you work with."),
    sales: /\$[0-9]|Sona Pro\b|Sona Clinic|trial|checkout|Stripe/i.test(document.body.innerText),
    actions: ["#fGo", "#finalGo", ".signin"].map(id => document.querySelector(id)?.getAttribute("href")),
    overflow: document.documentElement.scrollWidth > innerWidth,
  }));
  ok(path + " gives an unpriced route to the dashboard and sign-in, even with an old sale query",
    state.free && !state.sales && !state.overflow && state.actions.join() === "/slps,/slps,/slp-login.html" &&
    !posts.length && !errors.length, { state, posts, errors });
  await context.close();
}
{
  const { context, page, errors } = await fresh({ path: "/plans" });
  const pixel = await page.evaluate(() => (window.fbq?.queue || []).map(args => Array.from(args)));
  const init = pixel.findIndex(args => args[0] === "init");
  const quiet = pixel.findIndex(args => args[0] === "set" && args[1] === "autoConfig" && args[2] === false);
  ok("Meta automatic form capture is off before init and PageView is retained", quiet >= 0 && quiet < init &&
    pixel.some(args => args[0] === "track" && args[1] === "PageView"), pixel);
  ok("the clinician hero shows Echo and Fruit Slice without sample caseload data", await page.evaluate(() => {
    const hero = document.querySelector(".hero-r");
    return !!hero && !!hero.querySelector('img.mascot[src="/assets/site/echo.webp"]') &&
      !!hero.querySelector('.hero-game img[src="/assets/site/slice.webp"]') && !/Your caseload this week|\d+%/.test(hero.textContent);
  }));
  ok("the plans page points parents to /for-parents and keeps no consent line of its own", await page.evaluate(() =>
    !document.querySelector(".consent, #mNext, .hnote") && document.querySelector('a[href="/for-parents"]') !== null));
  ok("…no page errors", errors.length === 0, errors);
  await context.close();
}
{
  const { context, page, errors } = await fresh({ path: "/plans", viewport: { width: 1280, height: 900 } });
  // THE GAMES AND BOOKS STRIPS (25 Nov 2026), in place of "Home practice is
  // the hard part": right after the hero, both sliding, each loop a whole
  // run of tiles, and "What you can do" next with an icon on every card.
  const lib = await page.evaluate(() => [].map.call(document.querySelectorAll("#library .strip"), (strip) => {
    const t = strip.querySelector(".track"), kids = [].slice.call(t.children);
    return { slides: getComputedStyle(t).animationName === "lib-slide", whole: kids[kids.length / 2].offsetLeft - kids[0].offsetLeft === t.scrollWidth / 2,
      boxed: kids.every((k) => k.querySelector("img").offsetWidth === 112),
      dir: getComputedStyle(t).animationDirection === (strip.classList.contains("rev") ? "reverse" : "normal"),
      // Pixels a second, not seconds a loop: the two strips are different
      // lengths, so only the speed says which is slower.
      label: strip.getAttribute("aria-label"), pace: t.scrollWidth / 2 / parseFloat(getComputedStyle(t).animationDuration) };
  }));
  // The games slide at half the books' pace (Travis, 25 Nov 2026: "can you
  // have the games going across the screeen slower"): 18 px a second, 36.
  const paceOf = (label) => (lib.find((s) => s.label === label) || {}).pace;
  ok("/plans: the games slide at half the books' pace, 18 px a second to their 36",
    Math.abs(paceOf("Sona's games") - 18) < 1 && Math.abs(paceOf("Sona's picture books") - 36) < 1, lib.map((s) => [s.label, s.pace]));
  // Light and dark take turns (Travis, 25 Nov 2026: "put the what Sona can
  // do part ... above the section that has the carousel ... the every other
  // vibe"): the hero, What you can do, the games and books, home practice.
  const order = await page.evaluate(() => { const l = document.getElementById("library"), h = document.getElementById("how"); return [h.previousElementSibling && h.previousElementSibling.className, l.previousElementSibling && l.previousElementSibling.id, l.nextElementSibling && l.nextElementSibling.id]; });
  ok("/plans: What you can do under the hero, then the games and books, each loop a whole run of tiles, the books the other way, then home practice", lib.length === 2 && lib.every((s) => s.slides && s.whole && s.boxed && s.dir) &&
    /hero-band/.test(order[0] || "") && order[1] === "how" && order[2] === "home-practice" && !(await page.evaluate(() => /Home practice is the hard part/.test(document.body.innerText))), [lib, order]);
  await page.hover("#library .strip.rev");
  ok("…and a pointer on a strip pauses it", await page.evaluate(() => getComputedStyle(document.querySelector("#library .strip.rev .track")).animationPlayState === "paused"));
  ok("…and every \"What you can do\" card has its icon", await page.evaluate(() => [].every.call(document.querySelectorAll("#how .workflow-step"), (c) => !!c.querySelector(".w-ico svg")) && document.querySelectorAll("#how .workflow-step").length === 4));
  ok("…no page errors", errors.length === 0, errors);
  await context.close();
}
{
  // reduced motion: the strips hold still, one copy each
  const { context, page, errors } = await fresh({ path: "/plans", reducedMotion: "reduce" });
  const still = await page.evaluate(() => ({ still: [].every.call(document.querySelectorAll("#library .track"), (t) => getComputedStyle(t).animationName === "none"),
    copies: document.querySelectorAll('#library [aria-hidden="true"]').length }));
  ok("/plans under reduced motion: the strips hold still, one copy each", still.still && still.copies === 0, still);
  ok("…no page errors", errors.length === 0, errors);
  await context.close();
}

// ── the queued books all open on one day (27 Sep, 1 Oct 2026) ──
// The page counts only the books the shelf has opened and tags the rest with
// their day, worked out on the visitor's own calendar, so a parent is never
// promised a book their child can't open yet.
// Every finished book is open. The seven new/expanded fuller books bring the
// parent strip to 36 year-round covers; seasonal books remain off that strip.
for (const [when, count, first] of [["2026-10-01T09:00:00", 36, null]]   /* every book live since 1 Oct 2026 */) {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, reducedMotion: "reduce" });
  await context.route("**/*", (route) => (route.request().url().startsWith(origin) ? route.continue() : route.abort()));
  const page = await context.newPage(); const errors = []; page.on("pageerror", (e) => errors.push(e.message));
  await page.clock.setFixedTime(new Date(when));
  await page.goto(origin + "/for-parents");
  const got = await page.evaluate(() => ({ n: document.getElementById("bookCount").textContent,
    tags: [...document.querySelectorAll(".tile.b:not([aria-hidden]) .soon-tag")].map((t) => t.textContent),
    openTiles: document.querySelectorAll(".tile.b:not([aria-hidden]):not(.soon)").length }));
  ok("on " + when.slice(0, 10) + " the site counts " + count + " open books and tags the rest with their day",
    got.n === String(count) && got.openTiles === count && got.tags.length === 36 - count && (first ? got.tags.every((t) => t === first) : true), got);
  ok("…with no page errors", errors.length === 0, errors);
  await context.close();
}

// ── speaksona.com/try, the ad's bridge page (Travis, 9 Oct 2026) ──
// A headline, a sub-headline, Echo between two game screens and one button to
// the App Store. No email box and nothing posted; the tap tells the pixel the
// fact (ViewContent), and an Android phone gets the web app.
{
  const cfg = readFileSync(ROOT + "/../next.config.js", "utf8");
  ok("/try is rewritten to the bridge page", /source: "\/try", destination: "\/try\.html"/.test(cfg));
  for (const [ua, want] of [[null, "https://apps.apple.com/us/app/sona-speech/id6785755867"], ["Mozilla/5.0 (Linux; Android 14) Mobile", origin + "/onboarding.html"]]) {
    const context = await browser.newContext({ viewport: { width: 375, height: 667 }, ...(ua ? { userAgent: ua } : {}) });
    await context.route("**/*", (route) => (route.request().url().startsWith(origin) ? route.continue() : route.abort()));
    const page = await context.newPage(); const errors = []; page.on("pageerror", (e) => errors.push(e.message));
    await page.addInitScript(() => { window.__ev = []; Object.defineProperty(window, "sonaTrack", { configurable: true, set() {}, get() { return (e, p) => window.__ev.push([e, p]); } }); });
    const before = posts.length;
    await page.goto(origin + "/try");
    const got = await page.evaluate(() => ({ h1: document.querySelector("h1").textContent, inputs: document.querySelectorAll("input,form").length,
      href: document.getElementById("go").href, btnBottom: document.getElementById("go").getBoundingClientRect().bottom,
      rachel: /Built with Rachel, a pediatric speech-language pathologist in her clinical fellowship\./.test(document.body.textContent),
      robots: document.querySelector('meta[name="robots"]').content, pixel: !!document.querySelector('script[src="/pixel.js"]') }));
    const who = ua ? "Android" : "iPhone";
    ok(who + ": /try has the headline, no email box and the button on the first screen", got.h1 === "Speech practice kids love." && got.inputs === 0 && got.btnBottom <= 667, got);
    ok(who + ": its button goes to " + (ua ? "the web app" : "the App Store"), got.href === want, got.href);
    ok(who + ": Rachel's line word for word, noindex, and the pixel", got.rachel && got.robots === "noindex" && got.pixel, got);
    const nav = page.waitForURL((u) => !u.href.startsWith(origin + "/try"), { timeout: 3000 }).then(() => true, () => false);
    if (!ua) await context.route("https://apps.apple.com/**", (r) => r.fulfill({ status: 200, body: "store" }));
    const ev = await page.evaluate(() => { document.getElementById("go").click(); return window.__ev.slice(); });
    ok(who + ": a tap tells the pixel ViewContent, then leaves", ev.length === 1 && ev[0][0] === "ViewContent" && (await nav), ev);
    ok(who + ": nothing is posted from it", posts.length === before, posts.slice(before));
    ok(who + ": no page errors", errors.length === 0, errors);
    await context.close();
  }
}

await browser.close(); srv.close();
console.log(fails ? fails + " FAILURES" : "ALL GREEN");
process.exit(fails ? 1 : 0);
