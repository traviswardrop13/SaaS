// Drive the real dashboard against a synthetic caseload. No server or live account.
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import path from "node:path";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const account = {ok:true, code:"example", name:"Sample clinician", email:"slp@example.test"};
const plan = {ok:true, active:true, dashboard:{open:true}, pro:{active:true}};
let kids = [
  ["c1","Mia"], ["c2","Leo"], ["c3","Ava"], ["c4","Sam"], ["c5","Zoe"]
].map(([childId,child]) => ({
  childId, child, age:"6", focus:"S", meta:{archived:childId==="c5"},
  outcomes:{}, hw:{status:"none",hw:null,days:{}}
}));
const browser = await chromium.launch(launchOpts(process.platform === "darwin" ? ["--single-process"] : []));
try {
  const page = await browser.newPage();
  const writes = [];
  const errors = [];
  page.on("pageerror",error=>errors.push(error.message));
  await page.route("**/*",async route=>{
    const request=route.request(), url=new URL(request.url());
    if (url.origin!=="https://sona.test") return route.abort();
    if (url.pathname.startsWith("/api/")) {
      if (request.method()!=="GET") writes.push(url.pathname);
      const result = {
        "/api/slp/auth/me":account, "/api/slp/account":account, "/api/slp/plan":plan,
        "/api/slp":{ok:true,configured:true,kids,invites:[]}
      }[url.pathname] || {ok:true};
      return route.fulfill({json:result});
    }
    const file = url.pathname==="/slp.html" && process.env.SLP_HTML
      ? process.env.SLP_HTML : path.join(ROOT,url.pathname);
    if (!existsSync(file)) return route.fulfill({status:404,body:""});
    return route.fulfill({path:file});
  });
  const byId=id=>page.locator("#"+id);
  const checkChild=id=>page.locator('[data-sel="'+id+'"]').check();
  const options=()=>byId("chJump").locator("option").evaluateAll(els=>els.map(el=>el.value));
  const waitForChild=id=>page.waitForFunction(id=>document.querySelector("#page-child.active")&&
    document.getElementById("chJump").value===id,id);
  await page.goto("https://sona.test/slp.html#caseload");
  await page.locator("[data-sel]").first().waitFor();
  assert.equal(await byId("clReview").count(),1,"Caseload must offer a dedicated review action");
  assert.equal(await byId("clReview").isVisible(),false);
  await byId("clSort").selectOption("name");
  await checkChild("c1");
  await byId("clSearch").fill("Leo");
  await checkChild("c2");
  await byId("clSearch").fill("no matches");
  assert.match(await byId("clSelectionCount").innerText(),/2 selected/);
  await byId("clSelectionCount").click();
  assert.match(await byId("clSelectedNames").innerText(),/Leo, Mia/);
  await byId("clSelectionCount").click();
  await byId("clReview").click();
  await waitForChild("c2");
  assert.equal(await byId("chReviewPosition").evaluate(el=>document.activeElement===el),true);
  assert.deepEqual(await options(),["c2","c1"],"Review must follow the selected sort and omit all other children");
  assert.match(await byId("chReviewPosition").innerText(),/1 of 2/);
  assert.equal(await byId("chPrev").isDisabled(),true);
  await page.locator('[data-child-view="homework"]').click();
  await byId("quickHomework").waitFor();
  await byId("chNext").click();
  await waitForChild("c1");
  assert.equal(await byId("quickHomework").isVisible(),true);
  assert.equal(await byId("chNext").isDisabled(),true);
  await byId("chJump").selectOption("c2");
  await waitForChild("c2");
  await byId("chBack").click();
  await byId("clReview").waitFor();
  assert.equal(await byId("clReview").evaluate(el=>document.activeElement===el),true);
  assert.equal(await byId("clSearch").inputValue(),"no matches");
  assert.match(await byId("clBulk").innerText(),/2 selected/);
  await byId("clBulk").click();
  await byId("hwBulkNote").waitFor();
  assert.match(await byId("hwBulkNote").innerText(),/Mia, Leo/,"Bulk homework still includes both selected families");
  await byId("hwCancel").click();
  await byId("chBack").click();
  await byId("clClear").waitFor();
  await byId("clClear").click();
  assert.equal(await byId("clBulk").isVisible(),false);
  await byId("clSearch").fill("");
  assert.equal(await page.locator("[data-sel]:checked").count(),0);
  await page.setViewportSize({width:390,height:844});
  await byId("clArchived").check();
  await checkChild("c5");
  await checkChild("c3");
  await byId("clArchived").uncheck();
  await byId("clReview").click();
  await waitForChild("c3");
  assert.deepEqual(await options(),["c3","c5"],"An explicitly selected archived family survives filters");
  for (const id of ["chBack","chReviewPosition","chPrev","chJump","chNext"]) {
    const box=await byId(id).boundingBox();
    assert.ok(box && box.x>=0 && box.x+box.width<=391,id+" must fit on a narrow screen");
  }
  // Simulate an authoritative roster reload after a family left, before
  // stepping again. Navigation must not reveal an unrelated replacement.
  kids=kids.filter(k=>k.childId!=="c3");
  await page.evaluate(()=>new Promise(resolve=>loadAll(function(){route();resolve();})));
  assert.match(await byId("chName").innerText(),/Not on your caseload/);
  assert.deepEqual(await options(),["c5"]);
  assert.equal(await byId("chNext").isEnabled(),true);
  await byId("chNext").click();
  await waitForChild("c5");
  await page.reload();
  await waitForChild("c5");
  assert.equal(await byId("chReviewPosition").isVisible(),false,"Reload must restore ordinary child navigation");
  assert.deepEqual((await options()).sort(),["c1","c2","c4","c5"]);
  assert.deepEqual(writes,[],"Reviewing, switching and clearing must remain read-only");
  assert.deepEqual(errors,[]);
  console.log("PASS: selected caseload review, filtered selection, order, view navigation, archive, removal and refresh");
} finally {
  await browser.close();
}
