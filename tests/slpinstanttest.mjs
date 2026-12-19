// Run the real pages on distinct virtual HTTPS hosts. No email, ad or
// practice data leaves the test browser. The API itself is in slpwelcome.
import { strict as assert } from "node:assert";
import { existsSync } from "node:fs";
import next from "../next.config.js";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const www = "https://www.speaksona.com", bare = "https://speaksona.com", app = "https://app.speaksona.com";
const pages = new Map((await next.rewrites()).map(r => [r.source, r.destination]));
assert.equal(pages.get("/slp"), "/start.html");
assert.ok(!(await next.redirects()).some(r => r.source === "/slp"));
const browser = await chromium.launch(launchOpts());
const games = [
  { key: "slice", name: "Fruit Slice", pic: "/assets/crafted/home-fruit.webp", ages: "5-8" },
  { key: "feed", name: "Feed Echo", pic: "/assets/crafted/home-feed.webp", ages: "3-4" }
];
async function visit(url, { width = 375, native = false } = {}) {
  const ctx = await browser.newContext({ viewport: { width, height: 820 } });
  const page = await ctx.newPage(), errors = [], calls = [], leads = [];
  let issued = false;
  page.setDefaultTimeout(6000);
  page.on("pageerror", e => errors.push(String(e)));
  await page.exposeFunction("recordLead", args => leads.push(args));
  await page.addInitScript(native => {
    window.sonaTrack = (...args) => window.recordLead(args);
    if (native) window.Capacitor = { isNativePlatform: () => true };
  }, native);
  await ctx.route("**/*", route => {
    const req = route.request(), u = new URL(req.url()), path = u.pathname;
    if (![www, bare, app].includes(u.origin)) return route.abort();
    if (path === "/moving.html" || path === "/handoff.html") errors.push("Unexpected family migration: " + path);
    if (path.startsWith("/api/")) {
      const headers = { "Access-Control-Allow-Origin": new URL(url).origin, "Access-Control-Allow-Credentials": "true",
        "Access-Control-Allow-Methods": "POST", "Access-Control-Allow-Headers": "Content-Type" };
      if (req.method() === "OPTIONS") return route.fulfill({ status: 204, headers });
      const body = req.postData() ? req.postDataJSON() : {};
      const cookie = req.headers().cookie || "";
      calls.push({ path, origin: u.origin, body });
      function reply(json, set) {
        if (set) headers["Set-Cookie"] = set + "; Secure; HttpOnly; SameSite=Lax; Path=/";
        return route.fulfill({ json, headers });
      }
      if (path === "/api/slp/auth/request" && body.email === "different@clinic.test")
        return route.fulfill({ status: 409, headers, json: { ok: false, error: "Sign out of the open dashboard first." } });
      if (path === "/api/slp/auth/request") return body.instant
        ? reply({ ok: true, sent: true, quick: true, code: true }, "slp_quick=test")
        : reply({ ok: true, sent: true, code: true });
      if (path === "/api/slp/auth/code") return reply({ ok: true }, "slp_session=test");
      if (path === "/api/slp/auth/me") {
        if (cookie.includes("slp_session=test")) return reply({ ok: true, name: "Test",
          email:"example@clinic.test",appLogin:issued ? "slporca1234" : null });
        return reply(cookie.includes("slp_quick=test") ? { ok: false, quick: true, games } : { ok: false });
      }
      if (path === "/api/slp/personal-login" && cookie.includes("slp_session=test")) {
        issued = true;
        return reply({ok:true,user:"slporca1234",password:"mockpass"});
      }
      if (path === "/api/slp/plan") return reply({ ok: true, dashboard: { open: true } });
      if (path === "/api/slp/quick" && cookie.includes("slp_quick=test"))
        return reply({ ok: true, key: body.key, go: "/arcade-feed.html", exp: Date.now() + 60000 });
      if (path === "/api/slp/auth/logout") return reply({ ok: true }, "slp_quick=; Max-Age=0");
      return reply({ ok: false });
    }
    if (path === "/today.html") return route.fulfill({ contentType: "text/html", body: "<title>Family</title>" });
    if (path === "/pixel.js" || path === "/analytics.js") return route.fulfill({ contentType: "text/javascript", body: "" });
    if (path === "/slp.html") return route.fulfill({ status: 308, headers: { location: "/slps" } });
    const file = ROOT + (pages.get(path.toLowerCase()) || path);
    return existsSync(file) ? route.fulfill({ path: file }) : route.abort();
  });
  await page.goto(url).catch(e => { if (!String(e).includes("ERR_ABORTED")) throw e; });
  return { page, ctx, calls, leads, async finish() { await ctx.close(); assert.deepEqual(errors, []); } };
}
try {
  for (const url of [bare + "/slp", www + "/SLP", www + "/", www + "/slp-login", bare + "/slp-login.html"]) {
    const legacy = url.includes("login");
    const { page, ctx, calls, leads, finish } = await visit(url, { width: legacy ? 1280 : 320 });
    if (legacy) await page.waitForURL(app + "/slp-login");
    await page.fill(legacy ? "#email" : "#oEmail", "example@clinic.test");
    await page.click(legacy ? "#send" : "#oGo");
    await page.waitForURL(app + "/slps");
    await page.waitForSelector("#quickGames button");
    assert.equal(calls[0].body.instant, true);
    assert.equal(calls[0].body.wantCode, true);
    assert.equal(calls[0].body.flow, legacy ? undefined : "free-dashboard");
    assert.deepEqual(calls.map(c => c.path), ["/api/slp/auth/request", "/api/slp/auth/me"]);
    assert.ok(calls.every(c => c.origin === app));
    assert.deepEqual(leads, legacy ? [] : [["Lead"]]);
    assert.deepEqual((await ctx.cookies()).map(c => [c.domain, c.name, c.httpOnly]), [["app.speaksona.com","slp_quick",true]]);
    assert.ok(await page.evaluate(() => document.body.scrollWidth <= innerWidth &&
      !JSON.stringify([localStorage, sessionStorage, location.href]).includes("example@")));
    assert.equal(await page.locator("#quickGames button").count(), 2);
    assert.equal(await page.locator("#addFamilyTop").isVisible(), false);
    assert.equal(await page.locator("#playGo").isVisible(), false);
    if (url === bare + "/slp") {
      await page.selectOption("#playSound", "S");
      await page.selectOption("#playPos", "f");
      await page.selectOption("#playAge", "3-4");
      await page.getByRole("button", { name: /Feed Echo/ }).click();
      await page.waitForURL(app + "/arcade-feed.html");
      assert.deepEqual(calls.find(c => c.path === "/api/slp/quick")?.body,
        { key: "feed", sound: "S", pos: "f", age: "3-4" });
      await page.waitForFunction(() => window.Sona && Sona.sessionPlay()?.game === "feed");
      await page.goto(app + "/slps#play");
      await page.waitForSelector("#quickGames button");
      assert.equal(await page.evaluate(() => sessionStorage.getItem("sona.sessplay.v1")), null);
      // A browser restoring the old page from its back/forward cache
      // must recheck the session rather than leave a disabled tile.
      await page.evaluate(() => {
        window.PLAY_GOING = true;
        document.querySelector("#quickGames button").disabled = true;
        window.dispatchEvent(new PageTransitionEvent("pageshow", { persisted: true }));
      });
      await page.waitForSelector("#quickGames button:first-child:enabled");
      await page.click("#quickExit");
      await page.waitForURL(app + "/slp-login");
      assert.equal((await ctx.cookies()).length, 0);
    } else if (url === www + "/SLP") {
      await page.click("#quickFamily summary");
      await page.click("#quickFamily a");
      await page.waitForURL(app + "/slp-login?verify=1");
      await page.fill("#email", "example@clinic.test");
      await page.click("#useCode");
      await page.fill("#code", "012345");
      await page.waitForSelector("#page-play.active #playGo");
      assert.equal(calls.filter(c => c.path === "/api/slp/auth/request").length, 1);
      assert.equal(calls.find(c => c.path === "/api/slp/auth/code").body.code, "012345");
      await page.waitForSelector("#appLoginDialog[open] #myAppPass");
      assert.equal(await page.textContent("#myAppUser"), "slporca1234");
      assert.equal(await page.textContent("#myAppPass"), "mockpass");
      assert.deepEqual(calls.filter(c=>c.path==="/api/slp/personal-login"), [
        {path:"/api/slp/personal-login",origin:app,body:{email:"example@clinic.test",action:"ensure"}}
      ]);
      await page.click("#myAppDone");
      await page.reload();
      await page.waitForSelector("#myAppOpen");
      assert.equal(await page.locator("#appLoginDialog").isVisible(),false);
      assert.equal(calls.filter(c=>c.path==="/api/slp/personal-login").length,1);
    } else if (url === www + "/") {
      await ctx.addCookies([{ url: app, name: "slp_session", value: "test", httpOnly: true }]);
      await page.evaluate(() => window.dispatchEvent(new Event("focus")));
      await page.waitForSelector("#page-play.active #playGo");
      assert.equal(await page.locator("#quickGames").isVisible(), false);
      await page.waitForSelector("#appLoginDialog[open] #myAppPass");
    }
    await finish();
    console.log("PASS immediate entry", url);
  }
  {
    const { page, calls, finish } = await visit(www + "/slp-login?verify=1");
    await page.waitForURL(app + "/slp-login?verify=1");
    await page.fill("#email", "example@clinic.test");
    await page.click("#send");
    await page.fill("#code", "012345");
    await page.waitForSelector("#page-play.active #playGo");
    assert.equal(page.url(), app + "/slps");
    assert.ok(calls.every(c => c.origin === app));
    assert.equal(calls[0].body.instant, undefined);
    await finish();
    console.log("PASS www fallback verifies and opens on the same host");
  }
  {
    const { page, calls, leads, finish } = await visit(bare + "/slp");
    await page.fill("#oEmail", "different@clinic.test");
    await page.click("#oGo");
    await page.click("#oErr a");
    await page.waitForURL(app + "/slp-login?switch=1");
    await page.waitForSelector("#switchUser");
    assert.deepEqual(calls.map(c => c.path), ["/api/slp/auth/request"]);
    assert.deepEqual(leads, []);
    await page.click("#switchUser");
    await page.waitForSelector("#switchUser", { state: "hidden" });
    assert.deepEqual(calls.map(c => c.path), ["/api/slp/auth/request", "/api/slp/auth/logout"]);
    await finish();
    console.log("PASS shared browser switch never opens another dashboard");
  }
  {
    const {page,calls,finish}=await visit(www + "/slp-login.html?to=creator&untrusted=ignore");
    await page.waitForURL(app + "/slp-login?to=creator");
    await page.fill("#email","example@clinic.test");
    await page.click("#send");
    await page.waitForSelector("#code:visible");
    assert.equal(calls[0].body.to,"creator");
    assert.equal(calls[0].body.instant,undefined);
    await page.fill("#code","012345");
    await page.waitForURL(app + "/slps#creator");
    await page.waitForSelector("#appLoginDialog[open] #myAppPass");
    assert.ok(calls.every(c=>c.origin===app));
    await finish();
    console.log("PASS creator return across hosts, then verified personal app login");
  }
  for (const url of [www + "/slp", www + "/slp-login"]) {
    const { page, calls, finish } = await visit(url, { native: true });
    await page.waitForURL(www + "/today.html");
    assert.equal(calls.length, 0);
    await finish();
    console.log("PASS family guard", url);
  }
} finally { await browser.close(); }
