// Drive the production dashboard against two synthetic families, without a server.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

// The Swift dashboard reads the same roster. A signed-in clinician should
// never enter a separate purchase screen in either client.
const swift = (file) => readFileSync(ROOT + "/../native/slp-swift/SonaSLP/" + file + ".swift", "utf8");
const model = swift("App/AppModel"), login = swift("Views/SignInView"), invite = swift("Views/AddFamilyView");
const sources = [model, login, invite, swift("API/API"), swift("App/SonaSLPApp")].join("\n");
assert.equal(/LockedView|\bneedPlan\b|\blocked\b|Sona Pro|api\/slp\/(checkout|plan)\b/.test(sources), false, "no native plan gate or lock screen");
assert.match(model, /e\.status == 401 \{ phase = \.signedOut \}/, "an expired sign-in still signs out");
assert.match(login, /Free for you and every family you work with\./);
assert.match(invite, /free for your family.+every game/);
assert.doesNotMatch(invite, /daily practice and free games|\["covered"\]/);
console.log("PASS native clinician sign-in, free roster and full family access");

const pageSource = readFileSync(process.env.SLP_HTML || ROOT + "/slp.html", "utf8");
const roster = ["c1", "c2"].map((childId, i) => ({
  childId, child: i ? "BB" : "AA", age: "6", focus: "R", meta: {}, outcomes: {},
  hw: { status: "none", hw: null, days: {} },
}));
const writes = [];
let result = "success", releaseWrite, failRosterRead = false;
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const page = await browser.newPage();
  page.setDefaultTimeout(2500);
  await page.route("**/*", async (route) => {
    const req = route.request(), path = new URL(req.url()).pathname;
    if (path === "/slp.html") return route.fulfill({ contentType: "text/html", body: pageSource });
    if (path === "/sona.js") return route.fulfill({ contentType: "application/javascript", body: readFileSync(ROOT + path) });
    if (req.method() === "GET") {
      if (path === "/api/slp" && failRosterRead) return route.fulfill({ status: 503, json: { ok: false } });
      const reads = {
        "/api/slp/auth/me": { ok: true, code: "demo", email: "staff@example.invalid", name: "Demo" },
        // A cached pre-migration response cannot lock an authenticated child page.
        "/api/slp/plan": { ok: true, dashboard: { open: false } },
        "/api/slp": { ok: true, kids: roster, invites: [], configured: true },
        "/api/slp/childgames": { ok: true, games: null },
      };
      return reads[path] ? route.fulfill({ json: reads[path] }) : route.fulfill({ status: 404 });
    }
    const body = req.postDataJSON();
    writes.push([path, req.method(), body]);
    if (path !== "/api/slp/child" || req.method() !== "POST") return route.fulfill({ status: 400 });
    if (result === "hold") await new Promise(resolve => { releaseWrite = resolve; });
    if (result === "error") return route.fulfill({ status: 503, json: { ok: false, error: "Try again" } });
    const child = roster.find(k => k.childId === body.childId);
    if (body.action === "archive") child.meta.archived = true;
    else delete child.meta.archived;
    return route.fulfill({ json: { ok: true, childId: child.childId, meta: child.meta } });
  });
  async function go(hash) {
    await page.evaluate(h => { location.hash = h; }, hash);
    const [view, id] = hash.split("/");
    await page.locator("#page-" + view + ".active").waitFor();
    if (view === "child") await page.waitForFunction(target => (window.CURRENT?.childId || "") === target, roster.some(k => k.childId === id) ? id : "");
  }
  await page.goto("https://sona.test/slp.html#child/c1");
  await page.getByRole("heading", { name: "AA, age 6" }).waitFor();
  const toggle = page.locator("#chArchive");
  assert.equal(await toggle.count(), 1, "child overview should offer reversible archive separately from removal");
  assert.equal(await toggle.textContent(), "Archive child");
  assert.equal(await page.locator("#chRemove").isVisible(), true);

  result = "error";
  await toggle.click();
  await page.locator("#chArchiveMessage").getByText(/try again/i).waitFor();
  assert.equal(await toggle.isEnabled(), true);
  assert.equal(await toggle.textContent(), "Archive child");
  assert.equal(roster[0].meta.archived, undefined);

  result = "hold";
  await page.evaluate(() => { document.querySelector("#chArchive").click(); document.querySelector("#chArchive").click(); });
  await page.waitForFunction(() => document.querySelector("#chArchive").disabled);
  await go("child/c2");
  assert.equal(await toggle.isEnabled(), true);
  await go("caseload");
  result = "success";
  releaseWrite();
  await page.locator('[data-child="c1"]').waitFor({ state: "hidden" });
  assert.equal(await page.locator('[data-child="c2"]').isVisible(), true);
  assert.equal(writes.length, 2);
  assert.deepEqual(writes[1], ["/api/slp/child", "POST", { childId: "c1", action: "archive" }]);
  await page.locator("#clArchived").check();
  await page.locator('[data-child="c1"] a.name').click();
  await page.getByRole("button", { name: "Restore to active caseload" }).waitFor();
  await toggle.click();
  await page.getByRole("button", { name: "Archive child" }).waitFor();
  assert.deepEqual(writes[2], ["/api/slp/child", "POST", { childId: "c1", action: "unarchive" }]);
  await go("caseload");
  await page.locator("#clArchived").uncheck();
  assert.equal(await page.locator('[data-child="c1"]').isVisible(), true);

  await go("child/c1");
  failRosterRead = true;
  await toggle.click();
  await page.getByRole("button", { name: "Restore to active caseload" }).waitFor();
  assert.equal(await page.locator("#loadError").isVisible(), true, "a failed refresh is reported independently of the saved archive");
  await go("caseload");
  assert.equal(await page.locator('[data-child="c1"]').count(), 0, "a confirmed archive survives a failed roster refresh");
  failRosterRead = false;
  await go("child/not-on-roster");
  assert.equal(await toggle.isVisible(), false);
  await page.evaluate(() => document.querySelector("#chArchive").click());
  assert.equal(writes.length, 4, "unknown child may not cause a write");
  console.log("PASS archive and restore, failure and retry, independent pending family, roster filters, failed refresh, unknown child");
} finally { await browser.close(); }
