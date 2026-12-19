// Approving a creator, checking a video and recording a manual payment
// happen only behind the founder gate, never through the referral tools.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

const html = readFileSync(ROOT + "/leads.html", "utf8");
assert.match(html, /id="creatorAdmin"/, "The founder page must include the private Creator Hub panel.");
const admin = readFileSync(ROOT + "/creator-admin.js", "utf8");
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const page = await browser.newPage({ viewport: { width: 320, height: 700 }, isMobile: true, hasTouch: true });
  page.setDefaultTimeout(5000);
  const key = "founder-for-this-test", email = "creator@example.org";
  const issues = [], calls = [], applicants = [];
  const videos = [
    { id: "one", version: 2, platform: "tiktok", url: "https://www.tiktok.com/@demo/video/1", posted: "2026-12-01", email, views: 49000, cents: 9800, status: "submitted", screenshot: true },
    { id: "two", version: 1, platform: "x", url: "https://x.com/i/status/2", posted: "2026-12-02", email, views: 900, cents: 0, status: "submitted" }
  ];
  const pay = { days: 30, viewsPerUnit: 1000, rateCents: 200, capCents: 15000, bonuses: [{ views: 50000, cents: 5000 }, { views: 250000, cents: 15000 }], taxCents: 60000 };
  let proof;
  page.on("pageerror", e => issues.push(e.message));
  page.on("dialog", dialog => dialog.accept());
  await page.route("**/*", route => {
    const req = route.request();
    const { pathname, search } = new URL(req.url());
    const json = (body, status = 200) => route.fulfill({ status, json: body });
    if (pathname === "/leads.html") return route.fulfill({ contentType: "text/html", body: html });
    if (pathname === "/creator-admin.js") return route.fulfill({ contentType: "text/javascript", body: admin });
    if (pathname === "/api/founders/leads") return req.headers()["x-founder-key"] === key ?
      json({ ok: true, leads: [], clinicians: [] }) : json({ ok: false, error: "Wrong key." }, 401);
    if (!pathname.startsWith("/api/founders/creator")) return route.fulfill({ status: 404 });
    const data = req.method() === "POST" ? req.postDataJSON() : null;
    if (req.headers()["x-founder-key"] !== key || req.url().includes(key) || req.postData()?.includes(key)) issues.push("Founder key misplaced");
    calls.push({ pathname, search, data });
    if (pathname === "/api/founders/creators") {
      if (data?.action === "add") applicants.push({ email: data.email, approved: false, mailStatus: "waiting" });
      if (data?.action === "approve") Object.assign(applicants[0], { approved: true, mailStatus: applicants[0].approved ? "sent" : "failed" });
      return json({ ok: true, applicants });
    }
    if (pathname === "/api/founders/creator/videos") {
      if (search) return json({ ok: true, screenshot: proof });
      if (data) {
        const video = videos.find(v => v.id === data.id);
        if (!video || video.version !== data.version) return json({ ok: false, error: "Stale video" }, 409);
        if (data.action === "approve") Object.assign(video, { status: "approved", views: data.views, cents: 15000 });
        if (data.action === "paid") video.status = "paid";
        if (data.action === "reject") video.status = "rejected";
        video.version++;
        return json({ ok: true, video });
      }
      return json({ ok: true, videos, pay, year: "2026", tax: videos[0].status === "paid" ? [{ email, cents: 60000 }] : [] });
    }
    return route.fulfill({ status: 404 });
  });
  await page.goto("https://test.invalid/leads.html");
  proof = await page.evaluate(() => document.createElement("canvas").toDataURL("image/jpeg"));
  const panel = page.locator("#creatorAdmin"), people = panel.locator("details").first(), submissions = panel.locator("details").last();
  const press = (scope, name) => scope.getByRole("button", { name, exact: true }).click();
  await page.fill("#key", "wrong");
  await page.click("#go");
  await page.getByText("Wrong key.").waitFor();
  assert.equal(await panel.isVisible(), false);
  assert.equal(calls.length, 0);
  await page.fill("#key", key);
  await page.click("#go");
  await people.locator("summary").click();
  await people.getByLabel("Applicant email").fill(email);
  await press(people, "Add applicant");
  await people.getByText(email).waitFor();
  await press(people, "Approve");
  await press(people, "Retry email");
  await people.getByText(/Email sent/).waitFor();
  assert.equal(await people.getByRole("button", { name: "Approve" }).count(), 0);
  await submissions.locator("summary").click();
  assert.equal(calls.filter(c => c.search).length, 0, "proof is private until opened");
  const first = submissions.locator(".review").first();
  await press(first, "View screenshot");
  await first.getByRole("img").waitFor();
  assert.equal(calls.find(c => c.search).search, "?id=one&version=2");
  assert.equal(await first.getByRole("img").getAttribute("src"), proof);
  assert.equal(await first.getByRole("link").getAttribute("rel"), "noopener noreferrer");
  await first.getByLabel("Checked views").fill("50000");
  await first.getByText("$150.00", { exact: true }).waitFor();
  assert.equal(await panel.evaluate(el => el.scrollWidth <= el.clientWidth), true, "fits a small phone");
  await press(first, "Approve");
  await press(first, "Mark paid");
  await submissions.getByText(email + " · $600.00").waitFor();
  await press(submissions.locator(".review").last(), "Reject");
  await submissions.getByText("Rejected", { exact: true }).waitFor();
  assert.deepEqual(calls.map(c => c.data).filter(Boolean), [
    { action: "add", email }, { action: "approve", email }, { action: "approve", email },
    { action: "approve", id: "one", version: 2, views: 50000 }, { action: "paid", id: "one", version: 3 },
    { action: "reject", id: "two", version: 1 }
  ]);
  assert.equal(await submissions.getByText(/1099 review/).isVisible(), true);
  await Promise.all([page.waitForEvent("load"), page.click("#lock")]);
  assert.equal(await panel.isVisible(), false);
  assert.equal(await page.evaluate(() => sessionStorage.getItem("sona.founderKey")), null);
  assert.doesNotMatch(await panel.textContent(), /creator@example/);
  assert.deepEqual(issues, []);
  console.log("PASS Creator applicants, email retry, video evidence, verified views, manual payout, tax review, rejection and lock on a phone");
} finally {
  await browser.close();
}
