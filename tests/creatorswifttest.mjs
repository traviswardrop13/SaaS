// The Swift dashboard keeps its sign-in private. Only the public application
// link can leave the embedded Creator Program page.
import assert from "node:assert/strict";
import { existsSync, readFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { execFileSync } from "node:child_process";

const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8");
const swift = name => read("native/slp-swift/SonaSLP/" + name + ".swift");
const form = "https://docs.google.com/forms/d/e/1FAIpQLSdsarxdJ-h3kwr5xb7pLTH_HYlXoCL4hBs8SaTdByfAhoWPIA/viewform";
const tabs = swift("App/SonaSLPApp");
assert.deepEqual([...tabs.matchAll(/\.tabItem\s*\{\s*Label\("([^"]+)"/g)].map(m => m[1]),
  ["Today", "Caseload", "Creator Program", "Settings"], "Creator Program sits directly after Caseload");
assert.match(tabs, /CreatorHubView\(\)\s*\.tabItem \{ Label\("Creator Program"/);
assert.doesNotMatch(swift("Views/TodayView"), /creator|get paid to post/i, "no invitation or hide action on Today");
assert.match(swift("Views/SignInView"), /struct ProfileSetupView[\s\S]*?CreatorHubView\(\)[\s\S]*?Label\("Creator Program"/, "no caseload setup required to apply");

const page = swift("Views/CreatorHubView"), policy = swift("API/CreatorHubSession");
assert.match(page, /\.navigationTitle\("Creator Program"\)/);
assert.doesNotMatch(page, /"[^"\n]*Creator Hub/);
assert.match(page, /websiteDataStore = \.nonPersistent\(\)/, "a new private data store for each signed-in view");
assert.match(page, /applicationNameForUserAgent = "SonaSLPApp\/\d+ SonaCreatorHub\/\d+"/);
assert.match(page, /HTTPCookieStorage\.shared\.cookies\(for:/);
assert.match(page, /await [^\n]*\.setCookie\(session\.cookie\)[\s\S]*?\.load\(URLRequest\(url: session\.url/, "finish signing in before opening the Hub");
assert.match(page, /navigationAction\.request\.httpMethod == "GET"[^\n]*return \.cancel/);
const popup = page.match(/if navigationAction\.targetFrame == nil \{([\s\S]*?)return \.cancel\s*\}/)?.[1];
assert.ok(popup, "cancel the original popup");
assert.match(popup, /navigationAction\.navigationType == \.linkActivated,\s*navigationAction\.sourceFrame\.isMainFrame/);
assert.match(popup, /let application = session\.applicationURL\(for: navigationAction\.request\.url, from: webView\.url\)/);
assert.match(popup, /UIApplication\.shared\.open\(application[,)]/);
assert.ok(policy.includes('"' + form + '"'), "the native app must accept exactly the public application link");
assert.equal((page.match(/UIApplication\.shared\.open/g) || []).length, 1);
assert.match(page, /navigationAction\.targetFrame\?\.isMainFrame == true/, "no popups or subframes in WebKit");
assert.match(page, /session\.allows\(navigationAction\.request\.url\)/);
assert.match(page, /session\.allows\(navigationResponse\.response\.url\)/, "redirects are checked too");
assert.match(page, /dismantleUIView[\s\S]*?\.stopLoading\(\)/);
assert.doesNotMatch(page, /document\.cookie|WKScriptMessageHandler|WKUserScript|URLQueryItem|\.setValue\(.*[Cc]ookie/);
assert.match(policy, /"\/slps#creator"/);
assert.match(policy, /"slp_session"/);
for (const section of ["start", "hooks", "trends", "videos", "help"]) {
  assert.ok(policy.includes('"creator/' + section + '"'), "native entry allows " + section);
}
assert.match(policy, /\.isHTTPOnly/);
assert.match(policy, /\.isSecure/);
assert.match(read("lib/slpAuth.ts"), /const COOKIE = "slp_session"/);
assert.match(read("next.config.js"), /source: "\/slps", destination: "\/slp\.html"/);
console.log("PASS Swift Creator Program entry, session handoff and browser lifecycle");

// Exercise the actual URL and cookie rules in Foundation where the iOS
// development toolchain is available. No network or real sign-in is used.
if (process.platform === "darwin") {
  const dir = mkdtempSync(join(tmpdir(), "creator-swift-"));
  try {
    const check = join(dir, "main.swift");
    writeFileSync(check, policy + String.raw`
let base = URL(string: "https://app.speaksona.com")!
func example(_ name: String = "slp_session", _ flags: String = "Secure; HttpOnly", _ url: URL = base) -> HTTPCookie {
    HTTPCookie.cookies(withResponseHeaderFields: [
        "Set-Cookie": name + "=example; Path=/; Max-Age=3600; " + flags
    ], for: url)[0]
}
let session = CreatorHubSession(base: base, cookies: [example("unrelated"), example()])!
precondition(session.cookie.name == "slp_session")
precondition(session.url.absoluteString == "https://app.speaksona.com/slps#creator")
precondition(session.allows(session.url))
for slug in ["start", "hooks", "trends", "videos", "help"] {
    precondition(session.allows(URL(string: session.url.absoluteString + "/" + slug)))
}
precondition(session.allows(base.appendingPathComponent("slps")))
let form = URL(string: "${form}")!
precondition(!session.allows(form))
precondition(session.applicationURL(for: form, from: session.url) == form)
precondition(session.applicationURL(for: nil, from: session.url) == nil)
precondition(session.applicationURL(for: form, from: nil) == nil)
for target in [form.absoluteString + "?name=demo", form.absoluteString + "#extra", form.absoluteString + "/",
               form.absoluteString.replacingOccurrences(of: "https:", with: "http:"),
               form.absoluteString.replacingOccurrences(of: "docs.google.com", with: "docs.google.com.invalid"),
               form.absoluteString.replacingOccurrences(of: "docs.google.com", with: "user@docs.google.com"),
               form.absoluteString.replacingOccurrences(of: "docs.google.com", with: "docs.google.com:443"),
               "https://docs.google.com/forms/d/e/another/viewform", session.url.absoluteString] {
    precondition(session.applicationURL(for: URL(string: target), from: session.url) == nil)
}
for url in ["http://app.speaksona.com/slps", "https://not.speaksona.com/slps",
            "https://app.speaksona.com:8443/slps", "https://name@app.speaksona.com/slps",
            "https://app.speaksona.com/slps#creator/unknown", "https://app.speaksona.com/slps#creator/help/more",
            "https://app.speaksona.com/slps#today", "https://app.speaksona.com/slps?name=something",
            "https://app.speaksona.com/slp-login.html", "https://app.speaksona.com/today.html",
            "https://app.speaksona.com.invalid/slps", "file:///slps", "about:blank"] {
    precondition(!session.allows(URL(string: url)))
    precondition(session.applicationURL(for: form, from: URL(string: url)) == nil)
}
for cookies in [[], [example("family")], [example("slp_session", "Secure")], [example("slp_session", "HttpOnly")],
                [example("slp_session", "Secure; HttpOnly; Domain=speaksona.com")],
                [example("slp_session", "Secure; HttpOnly", URL(string: "https://other.speaksona.com")!)]] {
    precondition(CreatorHubSession(base: base, cookies: cookies) == nil)
}
precondition(CreatorHubSession(base: base, cookies: [example()], now: Date.distantFuture) == nil)
for badOrigin in ["https://other.speaksona.com", "https://demo.vercel.app", "https://app.speaksona.com:8443"] {
    let untrusted = URL(string: badOrigin)!
    let cookie = example("slp_session", "Secure; HttpOnly", untrusted)
    precondition(CreatorHubSession(base: untrusted, cookies: [cookie]) == nil)
}
print("PASS Swift Creator Program cookie selection and navigation boundaries")
`);
    execFileSync("xcrun", ["swift", "-module-cache-path", join(dir, "cache"), check], { stdio: "inherit" });
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

// Run WebKit's exact readiness expression against the real page in Chromium.
// This account has a roster, but the embedded Hub should never fetch it.
const { chromium, launchOpts, ROOT } = await import("./_env.mjs");
const check = page.match(/let check = """([\s\S]*?)"""/)[1];
const agent = page.match(/applicationNameForUserAgent = "(.*?)"/)[1];
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const origin = "https://app.speaksona.com", requests = [];
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, isMobile: true,
    userAgent: "Mozilla/5.0 (iPhone) AppleWebKit/605.1.15 " + agent });
  await context.addCookies([{ name: "slp_session", value: "example", url: origin, httpOnly: true, secure: true, sameSite: "Lax" }]);
  const tab = await context.newPage();
  tab.setDefaultTimeout(5000);
  let removed = false;
  await context.route("**/*", async route => {
    const req = route.request(), url = new URL(req.url()), path = url.pathname;
    if (url.origin !== origin) return route.abort();
    if (path.startsWith("/api/")) requests.push([req.method(), path, (await req.allHeaders()).cookie]);
    if (path === "/api/slp/auth/me") return route.fulfill({ json: { ok: true, email: "demo@example.test", code: "demo" } });
    if (path === "/api/slp/creator") return route.fulfill({ json: { ok: true, approved: false, removed, now: new Date().toISOString(),
      pay: { bonusCents: 1000, bonusHours: 48, rateCents: 500, viewsPerUnit: 1000, capCents: 10000, days: 30 } } });
    const file = ROOT + (path === "/slps" ? "/slp.html" : path);
    return existsSync(file) ? route.fulfill({ path: file }) : route.fulfill({ status: 404, body: "" });
  });
  await tab.goto(origin + "/slps#creator");
  assert.equal(await tab.evaluate(check), true);
  const apply = tab.locator("#page-creator #chApply");
  await apply.waitFor();
  assert.equal(await apply.getAttribute("href"), form);
  assert.equal(await apply.getAttribute("target"), "_blank");
  assert.match(await apply.getAttribute("rel"), /\bnoopener\b/);
  assert.equal(await tab.locator("#chSection, #chCountdown, #page-creator form").count(), 0);
  assert.doesNotMatch(await tab.locator("#page-creator").innerText(), /instant approval|apply and start now/i);
  const reads = [["GET", "/api/slp/auth/me", "slp_session=example"], ["GET", "/api/slp/creator", "slp_session=example"]];
  assert.equal(await tab.evaluate(() => document.cookie), "");
  assert.deepEqual(requests, reads);
  assert.equal(await tab.locator(".sidebar").isVisible(), false);
  removed = true;
  await tab.locator("#chCheck").click();
  await tab.locator("#page-creator #chMessage").waitFor();
  assert.equal(await apply.count(), 0);
  assert.deepEqual(requests, [...reads, reads[1]]);
  console.log("PASS embedded application and closed account without loading the roster or granting access");
} finally { await browser.close(); }
