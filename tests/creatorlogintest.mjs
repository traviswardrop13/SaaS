// Start signed out, as a visitor following the public creator link would.
import assert from "node:assert/strict";
import ts from "typescript";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

const config = {};
const source = readFileSync(path.join(ROOT, "../lib/creatorConfig.ts"), "utf8");
new Function("exports", ts.transpileModule(source, {compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText)(config);
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  page.setDefaultTimeout(6000);
  const host = "https://sona.test";
  let signedIn = false, request;
  await page.route("**/*", route => {
    const req = route.request(), { origin, pathname: p } = new URL(req.url());
    if (origin !== host) return route.abort();
    const send = json => route.fulfill({ json });
    if (p === "/api/slp/auth/me") return send({ ok: signedIn, quick: !signedIn && new URL(page.url()).hash === "#creator", games:[], email: "demo@example.test" });
    if (p === "/api/slp/auth/request") {
      request = req.postDataJSON();
      return send({ ok: true, sent: true, code: true });
    }
    if (p === "/api/slp/auth/code") {
      signedIn = req.postDataJSON().code === "123456";
      return send({ ok: signedIn });
    }
    if (p === "/api/slp/plan") return send({ ok: true, dashboard: { open: true } });
    if (p === "/api/slp/creator") return send({ ok: true, approved: false, pay: config.creatorPay, now: new Date().toISOString() });
    if (p.startsWith("/api/")) return send({ ok: true });
    const file = path.join(ROOT, p === "/slps" ? "/slp.html" : p === "/slp-login" ? "/slp-login.html" : p);
    return existsSync(file) ? route.fulfill({ path: file }) : route.fulfill({ status: 404, body: "" });
  });
  for (const entry of ["/slps#creator", "/slp-login.html?to=https://example.test", "/slps"]) {
    signedIn = false;
    const creator = entry === "/slps#creator";
    await page.goto(host + entry);
    await page.fill("#email", "demo@example.test");
    assert.equal(page.url(), host + (creator ? "/slp-login?to=creator" : entry === "/slps" ? "/slp-login" : entry));
    await page.click("#send");
    await page.fill("#code", "123456");
    assert.equal(request.to, creator ? "creator" : undefined);
    assert.equal(request.instant, creator ? undefined : true);
    await page.waitForURL(host + (creator ? "/slps#creator" : "/slps"));
    if (creator) await page.locator("#chApply").waitFor();
  }
  console.log("PASS code sign-in returns applicants to the form and ignores other destinations");
} finally { await browser.close(); }
