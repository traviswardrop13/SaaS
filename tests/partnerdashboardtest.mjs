// Real clinician page, synthetic signed-in adult. All requests stay local to Playwright.
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

const html = readFileSync(process.env.SLP_TEST_HTML || ROOT + "/slp.html", "utf8");
const share = html.split('id="page-refer" data-sells')[1]?.split('id="page-feedback"')[0];
assert.ok(share?.includes('id="creatorCard" hidden'), "affiliate tools start hidden inside the web-only Share & earn page");
assert.ok(share.includes('id="peerCard"'), "keep the existing clinician reward separate");
assert.ok(!share.includes('id="addFamily'), "the affiliate area has no family invitation form");

const origin = "https://dashboard.test";
const peerLink = origin + "/?ref=t9pl4x87";
const creatorLink = origin + "/discover.html?via=0123456789abcdef01234567";
const peer = {ok:true, link:peerLink, signedUp:6, trialing:1, paying:2, need:3,
  free:false, progress:"One more paying colleague to go."};
const creator = {ok:true, enabled:true, joined:false, rateLabel:"35%"};
const member = {...creator, joined:true, link:creatorLink, sales:9, pendingCents:400, readyCents:1905, paidCents:12999};
const errors = [];
const browser = await chromium.launch(launchOpts());
async function visit(state) {
  const page = await browser.newPage({
    viewport:{width:1350, height:900},
    ...(state.app && {userAgent:"Mozilla/5.0 SonaSLPApp/1"}),
    ...(state.familyUA && {userAgent:"Mozilla/5.0 SonaFamilyApp/1"}),
  });
  page.setDefaultTimeout(5000);
  page.on("pageerror", e => errors.push(e.message));
  await page.addInitScript(family => {
    if (family) window.Capacitor = {isNativePlatform:() => true};
    Object.defineProperty(navigator, "clipboard", {value:{writeText:async text => {window.copied = text;}}});
  }, !!state.family);
  state.calls = [];
  await page.route("**/*", route => {
    const req = route.request(), url = new URL(req.url()), path = url.pathname;
    if (url.origin !== origin) return route.abort();
    if (path === "/slp.html") return route.fulfill({body:html, contentType:"text/html"});
    if (path === "/today.html") return route.fulfill({body:"Family home",contentType:"text/html"});
    if (!path.startsWith("/api/")) return existsSync(ROOT + path) ? route.fulfill({path:ROOT + path}) : route.abort();
    if (path === "/api/slp/auth/me") return route.fulfill({json:{ok:true, name:"Alex", email:"alex@example.org",
      code:state.locked ? "" : "alex5", familyKey:"PRIVATE-KEY", onboarded:true}});
    if (path === "/api/slp/plan") return route.fulfill({json:{ok:true, active:!state.locked, dashboard:{open:!state.locked},
      source:state.locked ? "none" : "pro", pro:{active:!state.locked, status:state.plan || "active"}, clinic:{active:false}, self:{active:false}}});
    if (path === "/api/slp") return route.fulfill({json:{ok:true,kids:[],invites:[]}});
    if (path === "/api/slp/referral" || path === "/api/slp/partners") {
      state.calls.push({path:path+url.search, method:req.method(), body:req.postDataJSON()});
      const json = path === "/api/slp/referral" ? state.peer : req.method() === "POST" ? state.enroll : state.creator;
      return json ? route.fulfill({json}) : route.fulfill({status:503,json:{ok:false}});
    }
    return route.fulfill({status:404,json:{ok:false}});
  });
  await page.goto(origin + "/slp.html#refer", {waitUntil:"commit"});
  return page;
}
async function fit(page, width, name) {
  await page.setViewportSize({width,height:width < 700 ? 700 : 900});
  await page.evaluate(() => document.fonts.ready);
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "fits at " + width);
  if (process.env.TEST_OUT) await page.screenshot({path:process.env.TEST_OUT + "/partners-" + name + "-" + width + ".png",fullPage:true});
}
try {
  const state = {peer, creator};
  const p = await visit(state);
  const see = selector => p.locator(selector).waitFor({state:"visible"});
  const shown = selector => p.locator(selector).innerText();
  const copied = () => p.evaluate(() => window.copied);
  await see("#creatorJoin");
  await see("#refCopy");
  assert.equal(await p.locator("#addFamilyTop").isVisible(), false);
  assert.match(await shown("#creatorCard"), /35%/);
  assert.match(await shown("#creatorCard"), /renewals/i);
  assert.match(await shown("#creatorCard"), /SLP or SLPA/);
  assert.match(await shown("#creatorCard"), /public/i);
  assert.match(await shown("#creatorCard"), /clients/i);
  assert.match(await shown("#creatorCard"), /team/i);
  assert.equal(await shown("#refPaying"), "2 of 3");
  assert.doesNotMatch(await shown("#peerCard"), /\$/);
  assert.equal(await p.locator("#creatorJoin").isDisabled(), true);
  assert.equal(await p.locator("#creatorLink").isVisible(), false);
  assert.ok(state.calls.every(c => c.method === "GET" && !c.path.includes("?")));
  await fit(p, 1350, "join");
  await fit(p, 375, "join");
  await p.check("#creatorAgree");
  await p.click("#creatorJoin");
  await see("#creatorError");
  assert.equal(await p.locator("#creatorLink").isVisible(), false);
  state.enroll = member;
  await p.click("#creatorJoin");
  await see("#creatorLink");
  assert.deepEqual(state.calls.filter(c => c.method === "POST"), Array(2).fill({path:"/api/slp/partners",method:"POST",body:{accept:true}}));
  assert.equal(await p.inputValue("#creatorLink"), creatorLink);
  assert.equal(await p.inputValue("#refLink"), peerLink);
  assert.equal(await p.locator("#creatorJoin").isVisible(), false);
  for (const sum of ["$4.00","$19.05","$129.99"]) assert.ok((await shown("#creatorCard")).includes(sum));
  await p.click("#creatorCopy");
  assert.equal(await copied(), creatorLink);
  await p.click("#captionCopy");
  assert.match(await copied(), /^Ad\b.*commission/i);
  assert.ok((await copied()).includes(creatorLink));
  assert.ok(!(await copied()).includes(peerLink) && !(await copied()).includes("PRIVATE-KEY"));
  await p.click("#refCopy");
  assert.ok((await copied()).endsWith(peerLink) && !(await copied()).includes(creatorLink));
  for (const w of [320,390,768,1024,1350]) await fit(p, w, "member");
  await p.emulateMedia({media:"print"});
  assert.equal(await p.locator("#creatorCard").isVisible(), false);
  await p.emulateMedia({media:"screen"});
  await p.click('[data-page="settings"]');
  await see("#addFamilyTop");
  await see("#setManage");
  assert.equal(await p.locator("#creatorCard").isVisible(), false);
  state.creator = null;
  state.peer = {...peer, paying:3, free:true};
  await p.click('[data-page="refer"]');
  await p.locator("#refReward").filter({hasText:"Free"}).waitFor();
  assert.equal(await shown("#refPaying"), "3 of 3");
  assert.doesNotMatch(await shown("#peerCard"), /\$8|commission/);
  assert.equal(await p.locator("#creatorCard").isVisible(), false);
  assert.equal(await p.inputValue("#creatorLink"), "");
  await p.close();

  const malformed = await visit({creator:{...member,link:peerLink},peer});
  await malformed.locator("#refStats").waitFor();
  assert.equal(await malformed.locator("#creatorCard").isVisible(), false, "never offer the colleague link in a public caption");
  await malformed.close();

  const disabled = await visit({creator:{ok:true,enabled:false},peer,locked:true});
  await disabled.locator("#refStats").waitFor();
  assert.match(await disabled.innerText("#peerCard"), /Refer 3 SLPs/);
  assert.equal(await disabled.locator("#creatorCard").isVisible(), false);
  await disabled.click("#refCopy");
  assert.ok((await disabled.evaluate(() => window.copied)).endsWith(peerLink));
  await disabled.close();

  for (const native of [{app:true},{app:true,locked:true},{family:true},{familyUA:true}]) {
    const page = await visit(native);
    if (native.family || native.familyUA) await page.waitForURL("**/today.html");
    else {
      await page.locator(native.locked ? "#page-applock" : "#page-play").waitFor();
      assert.equal(await page.locator('[data-page="refer"]').isVisible(), false);
    }
    assert.deepEqual(native.calls, []);
    await page.close();
  }
  assert.deepEqual(errors, []);
  console.log("PASS Web affiliates, consent, disclosures, earnings, colleague rewards, fallback, print and native guards.");
} finally {
  await browser.close();
}
