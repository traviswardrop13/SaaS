// Real parent page and browser storage. Stub both ends of checkout, including
// the Stripe destination. A test must never initiate a real purchase.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { chromium, launchOpts, OUT, ROOT } from "./_env.mjs";

const source = readFileSync(path.join(ROOT, "discover.html"), "utf8");
const host = "https://app.speaksona.com";
const via = "abc0123400009999deadbeef";
const link = "/discover.html?via=" + via;
const offer = { ok: true, offer: "Lifetime access", price: "$13.57" }; // deliberately synthetic
const stripe = "https://buy.stripe.com/example?client_reference_id=sp_" + "a".repeat(32);
const errors = [];
const browser = await chromium.launch(launchOpts());
try {
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  page.setDefaultTimeout(3500);
  page.on("pageerror", e => errors.push(e.message));
  const requests = [];
  let answer;
  await page.route("**/*", async route => {
    const req = route.request();
    const u = new URL(req.url());
    // A CSS font request can name its own static stylesheet, never the creator page.
    const fontFromCSS = u.origin === host && u.pathname.startsWith("/fonts/") && req.headers().referer === host + "/fonts.css";
    if (u.pathname !== "/discover.html" && req.headers().referer && !fontFromCSS) errors.push("unexpected referrer " + req.headers().referer);
    if (req.url() === stripe || (u.origin === host && ["/today.html", "/slp.html", "/join.html"].includes(u.pathname))) {
      return route.fulfill({contentType: "text/html", body: "<p>Destination</p>"});
    }
    if (u.origin === host) {
      if (u.pathname === "/discover.html") return route.fulfill({contentType: "text/html", body: source});
      if (u.pathname === "/api/partners") {
        if (req.method() === "POST" && req.headers().origin !== host) errors.push("missing same-origin request");
        requests.push([req.method(), u.pathname + u.search, req.postData() && req.postDataJSON()]);
        return answer(route, req);
      }
      if (!u.search && /^\/(assets\/.*\.webp|fonts\/.*\.woff2|fonts.css)$/.test(u.pathname)) {
        return route.fulfill({ path: path.join(ROOT, u.pathname) });
      }
    }
    errors.push("unexpected network request " + req.url());
    await route.abort();
  });
  const get = ["GET", "/api/partners?via=" + via, null];
  const post = ["POST", "/api/partners", { via, publicPost: true, noClient: true }];
  const agree = page.getByRole("checkbox");
  const pay = page.getByRole("button", {name: /Stripe/});
  const login = page.getByRole("link", {name: /login/i});
  const open = async (url = link, fn = (route, req) => route.fulfill({json: req.method() === "GET" ? offer : {ok:true, url:stripe}})) => {
    requests.length = 0;
    answer = fn;
    await page.goto(host + url);
    assert.equal(await login.getAttribute("href"), "/join.html?login=1");
  };
  async function blocked() {
    assert.equal(await pay.isVisible(), false);
    assert.equal(await agree.isVisible(), false);
    assert.deepEqual(requests, []);
  }
  for (const url of ["/discover.html", link.slice(0,-1), link + "&via=" + via, link + "#family-link=key",
    ...["slp", "k", "inv", "me", "login", "ref", "extra"].map(k => link + "&" + k + "=sensitive")]) {
    await open(url);
    await blocked();
    assert.ok(!page.url().includes("sensitive"));
  }
  console.log("PASS invalid, mixed and family links have no offer or attribution");
  for (const [key, value] of [
    ["sona.slp", "code"], ["sona.slpok", "code"], ["sona.slpunlock", "1"], ["sona.slpticket", "ticket"],
    ["sona.login", "login"], ["sona.childtickets.v1", "{}"], ["sona.boardask.v1", "clinic"],
    ["sona.pilot.v1@k2", '{"code":"code"}'], ["sona.pilot.v1", '{"consent":true}'],
    ["sona.profile.v1@k2", '{"slpCode":"code"}'], ["sona.profile.v1", '{"slpShare":true}'],
    ["sona.profile.v1@k3", '{"role":"slp"}'], ["sona.caseplan.v1", "{}"], ["sona.profile.v1", "corrupt"]
  ]) {
    await page.evaluate(([k, v]) => { localStorage.clear(); localStorage.setItem(k, v); }, [key, value]);
    await open();
    await blocked();
  }
  await page.evaluate(() => { localStorage.clear(); sessionStorage.setItem("sona.join.handoff.v1", "key"); });
  await open();
  await blocked();
  await login.click();
  await page.waitForURL(host + "/join.html?login=1");
  await page.evaluate(() => {
    sessionStorage.clear();
    localStorage.setItem("sona.profile.v1", JSON.stringify({role:"parent", slpCode:"", childName:"PRIVATE-FIXTURE"}));
  });
  console.log("PASS linked households, other slots, pending login and unreadable profile take ordinary login only");

  await open(link + "&utm_source=public-post&fbclid=never-forward");
  await pay.waitFor();
  assert.ok(await page.getByText(/commission/).isVisible());
  assert.ok(await page.getByRole("checkbox",{name:/public post.*client.*clinic.*team/i}).isVisible());
  assert.ok(await page.getByText(/one payment/i).isVisible());
  assert.ok(await page.getByText(/Settings → Restore/i).isVisible());
  assert.ok(!(await page.getByText(/until canceled/i).isVisible()));
  assert.ok((await page.locator("body").innerText()).includes(offer.price));
  assert.ok(!(await page.locator("body").innerText()).includes("PRIVATE-FIXTURE"));
  assert.ok(!await agree.isChecked() && await pay.isDisabled());
  assert.deepEqual(requests, [get]);
  await page.evaluate(() => document.fonts.ready);
  for (const [name, width, height] of [["mobile",390,844],["desktop",1280,820],["narrow",320,568]]) {
    await page.setViewportSize({width,height});
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), name + " fits");
    await page.screenshot({path:path.join(OUT, "sona-discover-" + name + ".png"), fullPage:true});
  }
  await agree.check();
  await pay.click();
  await page.waitForURL(stripe);
  assert.deepEqual(requests, [get,post]);
  console.log("PASS server offer, disclosure, explicit opt-in, clean POST and Stripe redirect");

  for (const recurring of ["month", "year"]) {
    await open(link, route => route.fulfill({json:{...offer,offer:"Sona Premium",recurring}}));
    await pay.waitFor();
    assert.ok((await page.locator("body").innerText()).includes(offer.price + " per " + recurring));
    assert.ok(await page.getByText(/renews until canceled/i).isVisible());
    assert.ok(await page.getByText(/purchase and renewals/i).isVisible());
    assert.ok(await page.getByText(/Settings → Restore/i).isVisible());
    assert.match(await page.getByRole("link",{name:"hello@speaksona.com"}).getAttribute("href"), /^mailto:hello@speaksona\.com/);
    assert.ok(!(await page.getByText(/one payment/i).isVisible()));
    assert.ok(await pay.isDisabled());
  }
  console.log("PASS recurring offer shows billing period, cancellation, restore and renewal commission");

  await open();
  await agree.check();
  await page.evaluate(() => localStorage.setItem("sona.slpticket", "new"));
  await pay.click();
  assert.deepEqual(requests,[get]);
  assert.equal(await pay.isVisible(),false);
  await page.evaluate(() => localStorage.clear());

  await open(link, route => route.fulfill({status:404, json:{ok:false}}));
  await page.getByText(/unavailable/i).waitFor();
  assert.equal(await pay.isVisible(), false);
  await open(link, route => route.abort());
  const retry = page.getByRole("button", {name:/try again/i});
  await retry.waitFor();
  answer = route => route.fulfill({json:offer});
  await retry.click();
  await agree.check();
  for (const url of ["https://buy.stripe.com.evil.example/", "http:" + stripe.slice(6), stripe.split("?")[0], stripe + "&prefilled_email=x"]) {
    answer = route => route.fulfill({json:{ok:true,url}});
    await pay.click();
    await page.getByRole("alert").waitFor();
    assert.ok(page.url().startsWith(host));
    assert.ok(await pay.isEnabled());
  }
  console.log("PASS late clinician link, disabled offer, retry and untrusted Stripe destinations");
  await page.addInitScript(() => { window.Capacitor = {isNativePlatform: () => true}; });
  requests.length = 0;
  await page.goto(host + link, {waitUntil:"commit"});
  await page.waitForURL(host + "/today.html");
  await page.addInitScript(() => Object.defineProperty(navigator,"userAgent",{value:"SonaSLPApp/1"}));
  await page.goto(host + link, {waitUntil:"commit"});
  await page.waitForURL(host + "/slp.html");
  assert.deepEqual(requests, []);
  assert.deepEqual(errors, []);
  console.log("PASS native shells bypass sales, no external tracking or browser errors");
} finally {
  await browser.close();
}
