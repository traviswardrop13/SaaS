// Exercise the shipped web pages with fictional account state. No live inbox, payment or device.
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import path from "node:path";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const origin = "https://sona-parent.example.test";
const browser = await chromium.launch(launchOpts());
try {
  const page = await browser.newPage();
  const state = { signedIn: true, premium: false, saleOpen: true };
  const calls = [];
  let failGet = false;
  await page.route("**/*", async route => {
    const url = new URL(route.request().url());
    if (url.origin !== origin) return route.abort();
    if (url.pathname === "/api/parent-offer") {
      const action = route.request().method() === "POST" ? route.request().postDataJSON().action : "status";
      calls.push(action);
      if (action === "status" && failGet) return route.fulfill({ status: 503, json: { error: "Temporarily unavailable." } });
      if (action === "start") return route.fulfill({ json: { challenge: "fictional-challenge" } });
      if (action === "verify") {
        assert.equal(route.request().postDataJSON().code, "12345678");
        state.signedIn = true;
      } else if (action === "logout") state.signedIn = false;
      return route.fulfill({ json: { ...state, premium: state.signedIn && state.premium } });
    }
    if (url.pathname.startsWith("/api/")) return route.fulfill({ json: {} });
    const file = path.resolve(ROOT, "." + url.pathname);
    if (file.startsWith(ROOT + path.sep) && existsSync(file)) return route.fulfill({ path: file });
    return route.fulfill({ status: 404, body: "" });
  });
  await page.goto(origin + "/parent-premium.html?cancelled=1");
  await page.locator("#status").filter({hasText: /\S/}).waitFor();
  assert.ok(await page.locator("#checkout").isVisible(), "Previously issued cancel links can resume checkout");
  assert.match(await page.locator("#status").innerText(), /cancel/i);
  state.saleOpen = false;
  await page.reload();
  await page.locator("#status").filter({hasText: /closed|not currently open/i}).waitFor();
  assert.ok(await page.locator("#checkout").isHidden());
  failGet = true;
  await page.reload();
  await page.getByText("Temporarily unavailable.").waitFor();
  assert.ok(await page.locator("#refresh").isVisible(), "An initial status failure has a reachable retry");
  failGet = false;
  await page.locator("#refresh").click();
  await page.locator("#status").filter({hasText: /closed|not currently open/i}).waitFor();
  state.saleOpen = true;
  await page.goto(origin + "/parent-premium.html?paid=1");
  await page.getByText(/may take a moment|processing/i).waitFor();
  assert.ok(await page.locator("#checkout").isHidden(), "Pending paid return cannot start another payment");
  assert.equal(await page.evaluate(() => Sona.parentPremiumOn()), false);
  state.signedIn = false;
  // A paid offer is restored in a new, unpaid web client by verifying the parent's email.
  await page.evaluate(() => {
    sessionStorage.clear();
    localStorage.clear();
    localStorage.setItem("sona.paidui","1");
    localStorage.setItem("sona.profile.v1",JSON.stringify({onboarded:true,focusSounds:["L"],targetSound:"L"}));
    ["sona.freeera.v1","sona.freeera2.v1","sona.freeera3.v1","sona.freeera4.v1","sona.freeera5.v1"].forEach(k => localStorage.setItem(k,k === "sona.freeera.v1" ? "post" : "done"));
    localStorage.setItem("sona.firstseen.v1",String(Date.now()));
  });
  const library = origin + "/library.html";
  await page.goto(library);
  const lion = page.locator(".bookBtn").filter({hasText:"Lion and the Lock"});
  await lion.waitFor();
  assert.equal(await page.evaluate(() => Sona.bookLocked("Lion and the Lock")),true,"Named Premium book starts locked");
  await lion.click();
  await page.locator("#bookUnlock").waitFor();
  assert.ok(await page.locator("#book").isHidden());
  await page.evaluate(() => Sona.gateVerify()); // The adult gate has its own UI suite.
  await page.goto(origin + "/settings.html");
  await page.locator('a[href="/parent-premium.html"]').click();
  await page.locator("#send").waitFor();
  assert.ok(await page.locator("#checkout").isHidden());
  await page.locator("#email").fill("adult@example.invalid");
  await page.locator("#send button").click();
  await page.locator("#code").fill("12345678");
  state.premium = true;
  await page.locator("#confirm button").click();
  await page.getByText(/Premium is unlocked/).waitFor();
  await page.goto(library);
  await lion.click();
  await page.locator("#book.show .bh1").waitFor();
  assert.equal(await page.locator("#book.show .bh1").innerText(),"Lion and the Lock");
  await page.goto(origin + "/parent-premium.html");
  await page.locator("#logout").click();
  await page.locator("#send").waitFor();
  await page.goto(library);
  await lion.waitFor();
  assert.equal(await page.evaluate(() => Sona.bookLocked("Lion and the Lock")),true,"Logout locks paid content again");
  assert.equal(calls.filter(a => a === "checkout").length,0,"Checking or restoring never creates a charge");
  console.log("PASS: cancel and paid returns, retry after interruption, verified web restore opens Lion and the Lock, logout and zero checkout creation.");
} finally {
  await browser.close();
}
