// Exercise the real founder page on a small phone, with no network, money or mail.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

const html = readFileSync(ROOT + "/leads.html", "utf8");
assert.ok(html.includes('id="creatorAdmin"'), "The founder page needs a private Creator Hub panel.");
const js = readFileSync(ROOT + "/creator-admin.js", "utf8");
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const page = await browser.newPage({ viewport: { width: 320, height: 700 }, isMobile: true, hasTouch: true });
  page.setDefaultTimeout(6000);
  const key = "founder-for-this-test", email = "creator@example.org";
  const issues = [], calls = [], dialogs = [];
  const posted = new Date(Date.now() - 3600000).toISOString(), closesAt = new Date(Date.now() + 86400000).toISOString();
  const creators = [
    { email, role: "SLP", platform: "TikTok", handle: "@demo", followers: "1K–9,999", approvedAt: posted },
    { email: "new@example.org", role: "Student", platform: "Instagram", handle: "<img onerror=bad>", followers: "0–999", approvedAt: posted }
  ];
  const links = [
    { platform: "TikTok", url: "https://www.tiktok.com/@demo/video/1", views: 900 },
    { platform: "YouTube Shorts", url: "https://www.youtube.com/shorts/12345678901", views: 700 },
    { platform: "Instagram", url: "https://www.instagram.com/reel/demo/", views: 300 },
    { platform: "Facebook", url: "https://www.facebook.com/reel/123", views: 100 }
  ];
  // Deliberately vary the pay terms to catch a hard-coded preview.
  const pay = { days: 30, viewsPerUnit: 1000, rateCents: 300, capCents: 10000, bonusCents: 1000, taxCents: 60000 };
  const terms = { viewsPerUnit: 1000, rateCents: 400, capCents: 7500 };
  const videos = [
    { id: "one", version: 2, terms, links, posted, closesAt, email, views: 2000, cents: 800, status: "submitted", screenshot: true },
    { id: "two", version: 1, links: [links[0]], posted, closesAt, email, views: 900, cents: 1100, status: "submitted", bonus: true },
    { id: "old", version: 4, links: [links[2]], posted, closesAt: posted, email, views: 300, cents: 0, status: "submitted" },
    { id: "rewrite", version: 7, terms, links: [{ ...links[0], views: 1200 }], posted, closesAt, email: "new@example.org", views: 1200, cents: 400,
      status: "approved", pending: { links: [{ ...links[0], views: 2300 }, links[2]], views: 2600, cents: 800, reportedAt: posted } },
    { id: "deleted", version: 6, links: [], posted, closesAt, email: "former@example.org", views: 0, cents: 1100, status: "approved", deleted: true, canMarkPaid: true }
  ];
  for (const v of videos) {
    v.joinedAt = new Date(Date.now() - 45*86400000).toISOString();
    v.submittedAt = new Date().toISOString();
  }
  let proof, cancel = false, failedReads = 0;
  page.on("pageerror", e => issues.push(e.message));
  page.on("dialog", dialog => {
    dialogs.push(dialog.message());
    return cancel ? dialog.dismiss() : dialog.accept();
  });
  await page.route("**/*", route => {
    const req = route.request(), { pathname, search } = new URL(req.url());
    const json = (body, status = 200) => route.fulfill({ status, json: body });
    if (pathname === "/leads.html") return route.fulfill({ contentType: "text/html", body: html });
    if (pathname === "/creator-admin.js") return route.fulfill({ contentType: "text/javascript", body: js });
    if (pathname === "/api/founders/leads") return req.headers()["x-founder-key"] === key ?
      json({ ok: true, leads: [], clinicians: [] }) : json({ ok: false, error: "Wrong key." }, 401);
    if (!pathname.startsWith("/api/founders/creator")) return route.fulfill({ status: 404 });
    const data = req.method() === "POST" ? req.postDataJSON() : null;
    if (req.headers()["x-founder-key"] !== key || req.url().includes(key) || req.postData()?.includes(key)) issues.push("Founder key misplaced");
    calls.push({ pathname, search, data });
    if (pathname === "/api/founders/creators") {
      if (data?.action === "approve") {
        if (data.email === "unverified@example.org") return json({ok:false,error:"Verify this Sona email first."},409);
        creators.push({email:data.email, handle:data.handle, approvedAt:posted});
      }
      if (data?.action === "remove") creators[0].removed = true;
      return json({ ok: true, creators });
    }
    if (pathname === "/api/founders/creator/videos") {
      if (search) return json({ ok: true, screenshot: proof });
      if (data) {
        const v = videos.find(v => v.id === data.id);
        if (!v || v.version !== data.version) return json({ ok: false, error: "Stale video" }, 409);
        if (data.action === "correctDate") v.posted = data.posted;
        if (data.action === "approve" && v.pending) {
          Object.assign(v, v.pending);
          delete v.pending;
        }
        if (data.views) {
          v.links = v.links.map((l, i) => ({ ...l, views: data.views[i] }));
          v.views = data.views.reduce((a, b) => a + b, 0);
          v.cents = Math.min(7500, Math.floor(v.views / 1000) * 400);
        }
        if (data.action === "approve") Object.assign(v, { status: "approved", screenshot: false });
        if (data.action === "approve" || data.action === "update") v.canMarkPaid = v.cents === terms.capCents;
        if (data.action === "paid") {
          v.status = "paid";
          failedReads = 2; // The save succeeds but the refresh and first retry fail.
        }
        if (data.action === "reject") v.status = "rejected";
        v.version++;
        return json({ ok: true, video: v });
      }
      if (failedReads) {
        failedReads--;
        return json({ ok: false, error: "Ledger unavailable." }, 503);
      }
      return json({ ok: true, videos, pay, year: "2026", tax: videos[0].status === "paid" ? [{ email, cents: 60001 }] : [] });
    }
    return route.fulfill({ status: 404 });
  });
  await page.goto("https://test.invalid/leads.html");
  proof = await page.evaluate(() => document.createElement("canvas").toDataURL("image/jpeg"));
  const panel = page.locator("#creatorAdmin");
  const press = (scope, name) => scope.getByRole("button", { name, exact: true }).click();
  await page.fill("#key", "wrong");
  await page.click("#go");
  await page.getByText("Wrong key.").waitFor();
  assert.equal(await panel.isVisible(), false);
  assert.equal(calls.length, 0);
  await page.fill("#key", key);
  await page.click("#go");
  await panel.locator("summary").first().click();
  const creator = panel.locator(".creator").filter({ hasText: email });
  await creator.getByText(/@demo/).waitFor();
  await panel.getByText(/new@example.org/).waitFor();
  const former = panel.locator(".creator").filter({ hasText: "former@example.org" });
  await former.getByText(/Account deleted/).first().waitFor();
  assert.deepEqual(await former.getByRole("button").allTextContents(), ["Mark paid"]);
  assert.equal(await panel.locator("img").count(), 0);
  assert.equal(calls.filter(c => c.search).length, 0, "proof stays private until requested");
  const first = creator.locator(".review").first(), bonus = creator.locator(".review").nth(1), expired = creator.locator(".review").last();
  await press(first, "View screenshot");
  await first.getByRole("img").waitFor();
  assert.equal(calls.find(c => c.search).search, "?id=one&version=2");
  assert.equal(await first.getByRole("img").getAttribute("src"), proof);
  assert.equal(await first.getByRole("link").count(), 4);
  assert.equal(await first.getByRole("link").first().getAttribute("rel"), "noopener noreferrer");
  assert.equal(await panel.evaluate(el => el.scrollWidth <= el.clientWidth), true, "fits a small phone");
  const earlier = new Date(Math.floor((Date.now() - 31*86400000)/60000)*60000);
  const localTime = d => new Date(d - d.getTimezoneOffset()*60000).toISOString().slice(0,16);
  await expired.getByText("Correct posting time", { exact: true }).click();
  await expired.getByLabel("Posting time (local)").fill(localTime(earlier));
  const eligible = expired.getByLabel("Eligible Instagram views");
  assert.equal(await eligible.getAttribute("max"), "300");
  assert.ok(await panel.evaluate(el => el.scrollWidth <= el.clientWidth), "date correction fits the phone");
  await eligible.fill("200");
  await press(expired, "Save posting time");
  await expired.getByRole("button", { name: "Save posting time" }).waitFor({ state: "hidden" });
  assert.match(dialogs.at(-1), /verified.*200 views/i);
  const revised = panel.locator(".creator").filter({ hasText: "new@example.org" }).locator(".review");
  assert.match(await panel.locator("summary").first().textContent(), /4 to review/);
  assert.match(await revised.textContent(), /\$4\.00 approved/i);
  assert.equal(await revised.getByRole("button", { name: "Mark paid" }).count(), 0);
  assert.equal(await revised.getByLabel("TikTok views").inputValue(), "2300");
  assert.equal(await revised.getByLabel("Instagram views").inputValue(), "300");
  await revised.getByText("$8.00", { exact: true }).waitFor();
  await revised.getByText("Correct posting time", { exact: true }).click();
  await revised.getByLabel("Posting time (local)").fill(localTime(earlier));
  assert.ok(await revised.getByRole("button", { name: "Save posting time" }).isDisabled());
  await revised.getByText(/reject the update/i).waitFor();
  await press(revised, "Cancel");
  await revised.getByLabel("Instagram views").fill("700");
  await revised.getByText("$12.00", { exact: true }).waitFor();
  await press(revised, "Approve");
  await revised.getByText("Approved", { exact: true }).waitFor();
  assert.equal(await revised.getByRole("button", { name: "Mark paid" }).count(), 0,
    "an approved video must still be able to earn more before its cutoff");
  assert.match(await revised.textContent(), /wait to pay/i);
  const corrected = new Date(Math.floor((Date.now() - 7200000)/60000)*60000);
  const local = localTime(corrected);
  for (const row of [first, revised]) {
    await row.getByText("Correct posting time", { exact: true }).click();
    await row.getByLabel("Posting time (local)").fill(local);
    if (row === revised) {
      assert.ok(await row.getByRole("button", { name: "Update views" }).isDisabled());
      cancel = true;
      await press(row, "Save posting time");
      assert.match(dialogs.at(-1), /payout.*cutoff/i);
      assert.equal(calls.filter(c => c.data?.action === "correctDate").length, 2);
      cancel = false;
    }
    await press(row, "Save posting time");
    await row.getByRole("button", { name: "Save posting time" }).waitFor({ state: "hidden" });
  }
  await bonus.getByLabel("TikTok views").fill("15000");
  await bonus.getByText("$11.00", { exact: true }).waitFor();
  await bonus.getByLabel("TikTok views").fill("900");
  assert.equal(await expired.getByRole("button", { name: "Update views" }).count(), 0);
  assert.equal(await expired.getByLabel("Instagram views").getAttribute("max"), "200");
  await first.getByLabel("TikTok views").fill("1900");
  await first.getByText("$12.00", { exact: true }).waitFor();
  await press(first, "Approve");
  await creator.getByText(/\$12.00 owed/).waitFor();
  assert.equal(await first.getByRole("button", { name: "Mark paid" }).count(), 0);
  await first.getByLabel("Facebook views").fill("25000");
  await first.getByText("Correct posting time", { exact: true }).click();
  assert.ok(await first.getByLabel("Posting time (local)").isDisabled());
  await press(first, "Cancel");
  assert.equal(await first.getByRole("button", { name: "Mark paid" }).count(), 0, "an unsaved cap is not payable");
  await press(first, "Update views");
  await creator.getByText(/\$75.00 owed/).waitFor();
  await first.getByLabel("Facebook views").fill("100");
  assert.ok(await first.getByRole("button", { name: "Mark paid" }).isDisabled());
  await first.getByLabel("Facebook views").fill("25000");
  await first.getByText("Correct posting time", { exact: true }).click();
  await first.getByLabel("Posting time (local)").fill(localTime(earlier));
  assert.ok(await first.getByRole("button", { name: "Mark paid" }).isDisabled());
  await press(first, "Cancel");
  // A refresh gets permission from the server when the window closes.
  const final = videos.find(v => v.id === "rewrite");
  final.closesAt = posted;
  final.canMarkPaid = true;
  await press(revised, "Refresh totals");
  await revised.getByRole("button", { name: "Mark paid" }).waitFor();
  assert.doesNotMatch(await revised.textContent(), /wait to pay/i);
  cancel = true;
  await press(first, "Mark paid");
  assert.match(dialogs.at(-1), /creator@example.org.*\$75.00/);
  assert.equal(calls.some(c => c.data?.action === "paid"), false);
  cancel = false;
  await press(first, "Mark paid");
  for (let i = 0; i < 2; i++) {
    await panel.getByRole("button", { name: "Refresh" }).waitFor();
    assert.doesNotMatch(await panel.textContent(), /owed|\$75\.00/, "hide stale balances after losing contact");
    assert.equal(await panel.getByRole("button", { name: "Mark paid" }).count(), 0);
    await press(panel, "Refresh");
  }
  await creator.getByText(/1099.*\$600.01/).waitFor();
  assert.equal(calls.filter(c => c.data?.action === "paid").length, 1, "refresh retries reads only");
  assert.equal(await first.getByRole("button").count(), 0);
  assert.equal(await first.getByRole("spinbutton").count(), 0);
  await press(bonus, "Reject");
  await bonus.getByText("Rejected", { exact: true }).waitFor();
  await press(creator, "Remove creator");
  await creator.getByText(/Removed/).first().waitFor();
  await first.getByText("Paid", { exact: true }).waitFor();
  assert.deepEqual(calls.map(c => c.data).filter(Boolean), [
    { action: "correctDate", id: "old", version: 4, posted: earlier.toISOString(), views: [200] },
    { action: "approve", id: "rewrite", version: 7, views: [2300, 700] },
    { action: "correctDate", id: "one", version: 2, posted: corrected.toISOString() },
    { action: "correctDate", id: "rewrite", version: 8, posted: corrected.toISOString() },
    { action: "approve", id: "one", version: 3, views: [1900, 700, 300, 100] },
    { action: "update", id: "one", version: 4, views: [1900, 700, 300, 25000] },
    { action: "paid", id: "one", version: 5 },
    { action: "reject", id: "two", version: 1 }, { action: "remove", email }
  ]);
  const form = panel.getByRole("form", { name: "Approve a creator" });
  const applicant = form.getByLabel("Sona email"), handle = form.getByLabel(/handle/i);
  const reviewed = form.getByRole("checkbox", {name:/reviewed.*Google Form.*agreed/i});
  const approve = form.getByRole("button", {name:"Approve creator"});
  const approvals = () => calls.filter(c => c.pathname === "/api/founders/creators" && c.data?.action === "approve");
  for (const field of [applicant, handle]) {
    assert.ok(await field.evaluate(el=>el.getBoundingClientRect().width >= 220), "phone approval fields fit an email or handle");
  }
  await applicant.fill("unverified@example.org");
  assert.ok(await approve.isDisabled());
  await reviewed.check();
  cancel = true;
  await approve.click();
  assert.match(dialogs.at(-1), /unverified@example.org/);
  assert.equal(approvals().length,0,"cancel leaves the member list alone");
  cancel = false;
  await approve.click();
  await panel.getByText(/Verify this Sona email first/).waitFor();
  await press(panel,"Refresh");
  await applicant.fill("typo@example.org");
  await reviewed.check();
  await applicant.fill("applicant@example.org");
  assert.ok(await approve.isDisabled(),"changing the Sona account requires a fresh confirmation");
  await handle.fill("@practice");
  await reviewed.check();
  await approve.click();
  const joined = panel.locator(".creator").filter({hasText:"applicant@example.org"});
  await joined.getByText(/@practice/).waitFor();
  assert.doesNotMatch(await joined.textContent(), /undefined|null|followers/);
  assert.equal(await applicant.inputValue(),"");
  assert.ok(!await reviewed.isChecked());
  assert.equal(approvals().length,2,"refreshing never replays the approval");
  assert.deepEqual(approvals()[1].data,{action:"approve",email:"applicant@example.org",reviewed:true,handle:"@practice"});
  assert.ok(await panel.evaluate(el => el.scrollWidth <= el.clientWidth),"approval fits the phone");
  await Promise.all([page.waitForEvent("load"), page.click("#lock")]);
  assert.equal(await panel.isVisible(), false);
  assert.equal(await page.evaluate(() => sessionStorage.getItem("sona.founderKey")), null);
  assert.doesNotMatch(await panel.textContent(), /creator@example|applicant@example/);
  assert.deepEqual(issues, []);
  console.log("PASS Founder application approval, private creator roster, four links, proof, view limits, bonus, cap, manual payment, read-only retry, 1099 review, rejection, removal and lock on a phone");
} finally {
  await browser.close();
}
