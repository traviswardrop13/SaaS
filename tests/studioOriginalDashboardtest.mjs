// Local-only clinician journey. Run against real bundled parsers, scripts and
// dashboard. Intercept every request before it can reach an external host.
import assert from "node:assert/strict";
import {existsSync,readFileSync} from "node:fs";
import {randomUUID} from "node:crypto";
import {launchOpts,chromium,ROOT} from "./_env.mjs";
const origin="http://localhost:8764", calls=[], errors=[], unsafe=[];
const child={token:"FAMILYTOKEN2",label:"SampleStudent Learner",sounds:["R"],pos:"i",
  login:{user:"otter1234",studioRecipient:"A".repeat(43)}};
const catalog=JSON.parse(readFileSync(ROOT+"/studio-catalog.json"));
let enabled=true, plan=true, shelf=[], response, drafts=new Map(), serial=0;
let queued=false, planSteps=[], jobIdea, jobCalls=[];
const flower=[
  "draw bloom rect 236C46 47 54 6 42",
  "draw bloom poly 236C46 50 85 30 82 17 66 36 71",
  "draw bloom poly 3FA54D 50 90 73 86 83 72 62 78",
  "draw bloom oval FDB525 50 20 14 18",
  "draw bloom oval FDB525 31 32 18 14",
  "draw bloom oval FDB525 69 32 18 14",
  "draw bloom oval FDB525 38 53 14 16",
  "draw bloom oval FDB525 62 53 14 16",
  "draw bloom oval FFE085 50 36 20 20",
  "draw bloom oval 663C28 41 34 3 4",
  "draw bloom oval 663C28 59 34 3 4",
  "draw bloom poly 663C28 43 41 57 41 53 46 47 46"
].join("\n");
const game=[
  "scene 8DC8F4 699249",
  "put bee 🐝 19 48 20 bob",
  "put bloom 🌻 78 49 25",
  "put sky ☁️ 49 23 21 drift",
  flower,
  "var step 0",
  "say Tap the flower then bring the bee to it!",
  "on tap bloom if step = 0 -> set step 1; fx bloom pulse; score 1; say Bring the bee!",
  "on drop bee bloom if step = 1 -> set step 2; move bee 68 30; icon bloom 🍯; score 2; say Swipe the cloud up!",
  "on swipe sky up if step = 2 -> shift sky 0 -5; sky FFCD55; say Honey!; win"
].join("\n");
function make(brief) {
  if (brief.pageIndex!==undefined) {
    const revision=structuredClone(brief.previous);
    const page=revision.pages[brief.pageIndex];
    page.text+=" The bee rested.";
    return revision;
  }
  const book=brief.kind==="book";
  const text=["A rabbit watched the bee.","A rocket flew by.","The ring fell into the hive.","The rain stopped at last.",
    "The robot waved.","The bee sat on a rose."].slice(0,brief.length);
  if(book) text.push(...["The ring rolled to a cloud.","A rainbow followed the rain.","A robot smiled.","The rose bloomed."].slice(0,brief.length-2));
  return {title:book?"The honey cloud":"Make the meadow sing",pages:text.map((line,i)=>({
    text:line,script:book?"scene 6A97CE 84AF69\nput bee 🐝 "+(13+i*12)+" 35 22 bob\nput bloom 🌻 61 70 28\n"+flower:game.replace("19 48",(19+i*5)+" 48")
  })),left:book?"Follow the bee":"",right:book?"Climb the cloud":""};
}
const browser=await chromium.launch(launchOpts());
try {
  const page=await browser.newPage({viewport:{width:1280,height:850},reducedMotion:"reduce",hasTouch:true});
  page.setDefaultTimeout(5500);
  page.on("pageerror", e=>errors.push(String(e)));
  await page.route("**/*",async route=>{
    const req=route.request(),url=new URL(req.url()),path=url.pathname;
    const reply=(json,status=200)=>route.fulfill({json,status});
    if(url.origin!==origin) return route.abort();
    if(path==="/api/slp/auth/me") return reply({ok:true,name:"SLP",email:"slp@example.org",code:"lab",familyKey:"ABCD2345",onboarded:true});
    if(path==="/api/slp/plan") return reply({ok:true,active:true,source:"pro",pro:{active:true},dashboard:{open:true}});
    if(path==="/api/slp") return reply({ok:true,configured:true,studioEnabled:true,invites:[child],kids:[]});
    if(path==="/api/studio/jobs/slp"){
      const body=req.postDataJSON(); jobCalls.push(body);
      const step=planSteps.shift();
      if(body.action==="create")jobIdea=body.original;
      const jobId=body.jobId;
      if(step==="drop")return route.abort();
      if(step==="terminal")return reply({ok:false,jobId,state:"failed",error:"do not show provider details"},503);
      if(step==="wrong")return reply({ok:true,jobId:randomUUID(),state:"running",retryAfter:5},202);
      if(step==="slow")return reply({ok:true,jobId,state:"queued",retryAfter:22},202);
      if(step==="queued"||step==="running")return reply({ok:true,jobId,state:step,retryAfter:5},202);
      if(step==="ready"){
        const activity=await page.evaluate(([brief,model,cat,id])=>window.SonaOriginal.compile(brief,model,cat,id),
            [jobIdea,make(jobIdea),catalog,randomUUID()]);
        const draft="ready-"+(++serial);drafts.set(draft,activity);
        return reply({ok:true,jobId,source:"ai",state:"ready",activity,draft,usage:{inputTokens:12,outputTokens:400,estimatedMicros:300}});
      }
      if(typeof step!=="number")errors.push("Unexpected poll");
      return reply({ok:false,error:"do not show provider details"},step||500);
    }
    if(path==="/api/slp/studio"){
      const body=req.postDataJSON();calls.push(body);
      const list=()=>reply({ok:true,canCreate:plan,canCreateOriginal:enabled,queueOriginals:queued,activities:shelf});
      if(body.action==="list")return list();
      if(body.action==="create"){
        if(response){const h=response;response=null;return h(reply);}
        const m=make(body.original);
        const data=await page.evaluate(([brief,model,cat,id])=>window.SonaOriginal.compile(brief,model,cat,id),[body.original,m,catalog,randomUUID()]);
        if(!data) {errors.push("Fixture rejected by compiler");return reply({ok:false},422);}
        const draft="proof-"+(++serial);
        drafts.set(draft,data);
        return reply({ok:true,source:"ai",activity:data,draft,usage:{inputTokens:12,outputTokens:400,estimatedMicros:300}});
      }
      if(body.action==="publish"&&drafts.has(body.draft)) {shelf.unshift(drafts.get(body.draft)); return list();}
      if(body.action==="remove"){shelf=shelf.filter(a=>a.id!==body.id);return list();}
      return reply({ok:false},400);
    }
    if(req.postData())unsafe.push(req.postData());
    if(path.startsWith("/api/"))return reply({ok:true});
    const file=ROOT+path;
    return existsSync(file)?route.fulfill({path:file}):route.fulfill({status:404,body:""});
  });
  const $=s=>page.locator(s),click=s=>$(s).click(),wait=s=>$(s).waitFor({state:"visible"});
  const sendIdea=async text=>{await $("#originalIdea").fill(text);await $("#originalConsent").check();await click("#originalBuild")};
  const shot=async id=>{if(process.env.STUDIO_SHOTS)await page.screenshot({path:process.env.STUDIO_SHOTS+"-"+id+".png"});};
  async function fits(){
    const overflow=await $("#studioDialog").evaluate(n=>[n,...n.querySelectorAll("*")].filter(e=>e.clientWidth && e.scrollWidth>e.clientWidth+3&&!["scroll","auto","hidden"].includes(getComputedStyle(e).overflowX)).map(e=>e.className));
    assert.deepEqual(overflow,[]);
  }
  const open=()=>click("#invList [data-studio]");
  await page.goto(origin+"/slp.html#caseload");
  await open();await wait("#originalIdea");
  const scope=$("#originalScope");
  assert.equal(await scope.count(),0);
  assert.equal(await $("#studioFromScratch").getAttribute("aria-pressed"),"true");
  assert.equal(await $("#originalSound").inputValue(),"R");
  assert.ok(await $("#originalSound").isDisabled());
  assert.equal(await $("#studioMode").count(),0);
  await fits();await shot("editor");
  for(const width of [320,390,760,761,900,1280]){await page.setViewportSize({width,height:850});await fits();}
  await click("#studioEdit");await wait("#studioMessage");await click("#studioFromScratch");
  await $("#originalIdea").fill("The bee sings");
  assert.ok(await $("#originalBuild").isDisabled());
  await $("#originalConsent").check();
  await $("#originalIdea").fill("A bumblebee sings");
  assert.ok(!await $("#originalConsent").isChecked());
  await sendIdea("Use SampleStudent as the hero.");await wait("#studioError");
  await sendIdea("Use a rocket for bee@example.com");await wait("#studioError");
  assert.equal(calls.length,1);
  response=reply=>reply({ok:false,error:"never echo this"},429);
  await sendIdea("Make a bee find the honey.");
  await wait("#studioError");
  assert.doesNotMatch(await $("#studioError").innerText(),/never echo this/);
  assert.ok(!await $("#originalConsent").isChecked());
  await sendIdea("Build a puzzle where a bee finds honey. Make the cloud move up.");
  await wait("#originalNext");
  assert.deepEqual(Object.keys(calls.at(-1)).sort(),["action","inv","original","recipient"]);
  const first=calls.at(-1).original;
  assert.deepEqual(Object.keys(first).sort(),["idea","kind","length","sound"]);
  assert.equal(first.length,4);assert.equal(first.kind,"game");assert.equal(first.sound,"R");
  assert.ok(!(await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]))).includes("bee finds honey"));
  assert.ok(!JSON.stringify(calls).includes(child.label));
  assert.ok(!JSON.stringify(calls).includes(child.login.user));
  assert.equal(await $("#originalPublish").count(),0);
  assert.ok(await $("#originalConsent").isDisabled());
  assert.equal(await scope.count(),0);
  await fits();await shot("game");
  const actor=id=>'[data-original-actor="'+id+'"]';
  const layers=$(actor("bloom")+" svg > *");
  assert.deepEqual(await layers.evaluateAll(els=>els.slice(0,4).map(e=>e.tagName)),["rect","polygon","polygon","ellipse"]);
  assert.equal(await layers.first().getAttribute("fill"),"#236C46");
  const center=async id=>{const r=await $(actor(id)).boundingBox();return [r.x+r.width/2,r.y+r.height/2];};
  await click(actor("bloom"));
  assert.match(await $("#originalHintText").innerText(),/Bring the bee/);
  await page.mouse.move(...await center("bee"));await page.mouse.down();await page.mouse.move(...await center("bloom"),{steps:6});await page.mouse.up();
  assert.match(await $("#originalHintText").innerText(),/Swipe the cloud/);
  assert.equal(await layers.count(),0);assert.equal(await $(actor("bloom")).innerText(),"🍯");
  const sky=await center("sky");
  await page.mouse.move(...sky);await page.mouse.down();await page.mouse.move(sky[0],sky[1]-45,{steps:6});await page.mouse.up();
  assert.match(await $("#originalHintText").innerText(),/Honey/);
  await click("#originalUndo");assert.match(await $("#originalHintText").innerText(),/Swipe/);
  await click("#originalReset");await click("#originalHint");assert.match(await $("#originalHintText").innerText(),/bloom/i);
  assert.equal(await layers.count(),12);
  await $(actor("bloom")).tap();
  assert.match(await $("#originalHintText").innerText(),/Bring the bee/);
  await click("#originalReset");
  await click("#originalMoves summary");await $("#originalMoves button").first().press("Enter");
  assert.match(await $("#originalHintText").innerText(),/Bring the bee/);
  await click("#originalCode summary");assert.ok((await $("#originalCode pre").innerText()).includes("on drop bee bloom"));
  await page.setViewportSize({width:320,height:568});await fits();
  await $("#originalBoard").evaluate(e=>e.scrollIntoView({block:"center"}));await shot("small-game");
  const beforeTests=calls.length;
  await click("#originalPlaytest summary");
  await page.getByText("4 rounds tested",{exact:true}).waitFor();
  assert.match(await $("#originalPlaytest").innerText(),/One win takes 3 moves/);
  assert.match(await $("#originalPlaytest").innerText(),/Similar rules to round 1/);
  await fits();
  assert.equal(calls.length,beforeTests);
  assert.equal(await $("#originalPublish").count(),0);
  const advance=async n=>{for(let i=0;i<n;i++){await click("#originalNext");}};
  await advance(3);
  assert.equal(await scope.inputValue(),"");
  assert.equal(await scope.locator("option").count(),5);
  assert.match(await scope.locator('option[value="0"]').textContent(),/Round 1/);
  await fits();
  assert.ok(await $("#originalPublish").isDisabled());
  await $("#originalApprove").check();
  await $("#originalIdea").fill("Make it a little easier.");
  assert.ok(await $("#originalPublish").isDisabled());
  await $("#originalConsent").check();await click("#originalBuild");
  await wait("#originalNext");
  assert.equal(calls.at(-1).original.previous.title,"Make the meadow sing");
  assert.ok(!("pageIndex" in calls.at(-1).original));
  assert.equal(await scope.count(),0);
  assert.ok(!JSON.stringify(calls.at(-1)).includes(first.idea));
  await $(".ss-versions button").first().click();await fits();
  assert.equal(await $(".ss-versions button").first().getAttribute("aria-pressed"),"true");
  await scope.selectOption("0");
  await $(".ss-versions button").last().click();
  assert.ok(await $("#originalConsent").isDisabled());
  await advance(3);assert.equal(await scope.inputValue(),"");
  await $("#originalApprove").check();await click("#originalPublish");
  await wait("[data-studio-remove]");
  assert.deepEqual(calls.at(-1),{action:"publish",inv:child.token,recipient:child.login.studioRecipient,draft:"proof-2"});
  await click(".ss-openItem");await wait(actor("bee"));await fits();
  await click("#studioClose");
  plan=false;enabled=false;await open();await click(".ss-openItem");
  await wait(actor("bee"));assert.equal(await $("#originalBuild").count(),0);
  assert.equal(await $("#studioRemix").count(),0);
  await click("#studioClose");plan=true;
  await open();await wait("#studioMessage");
  assert.equal(await $("#studioFromScratch").count(),0);
  await click("#studioClose");enabled=true;
  await page.setViewportSize({width:990,height:770});
  await open();await wait("#originalIdea");await click("#originalBook");
  const corrupt=structuredClone(shelf[0]);corrupt.id=randomUUID();
  corrupt.steps[0].script+="\nwindow.hacked=true";
  await click("#originalGame");
  response=reply=>reply({ok:true,source:"ai",activity:corrupt,draft:"invalid"});
  await sendIdea("Write a new puzzle in the hive.");await wait("#studioError");
  assert.equal(await $("#originalBoard").count(),0);
  response=reply=>reply({ok:true,source:"guided",activity:shelf[0],draft:"invalid"});
  await sendIdea("Write a different puzzle in the hive.");await wait("#studioError");
  assert.equal(await $("#originalBoard").count(),0);
  await click("#originalBook");
  await sendIdea("Write a book about a lost bee and its friends.");
  await wait("#originalNext");await fits();await shot("book");
  await click("#originalPlaytest summary");
  await page.getByText(/pages across both paths/).waitFor();
  assert.match(await $("#originalPlaytest").innerText(),/final lines differ/);
  await fits();
  assert.equal(await layers.count(),12);
  await advance(3);assert.equal(await $("#originalPublish").count(),0);
  await click("#originalNext");assert.match(await $(".ss-review").innerText(),/Climb the cloud/);
  await advance(1);await $("#originalApprove").check();await click("#originalPublish");
  await $("[data-studio-remove]").nth(1).waitFor();
  assert.equal(calls.at(-1).draft,"proof-3");
  assert.equal(shelf.length,2);
  const beforeReplay=calls.length;
  await $(".ss-openItem").first().click();await advance(5);
  await click("#originalRemix");
  assert.equal(await $("#originalPublish").count(),0);
  assert.ok(!await $("#originalConsent").isDisabled());
  assert.equal(calls.length,beforeReplay);
  assert.deepEqual(await scope.locator("option").allTextContents(),[
    "Whole project","Page 1 · Both paths","Page 2 · Both paths",
    "Page 3 · Follow the bee","Page 4 · Follow the bee",
    "Page 3 · Climb the cloud","Page 4 · Climb the cloud"
  ]);
  await $("#originalConsent").check();
  await scope.selectOption("5");
  assert.ok(await $("#originalLocks").isVisible());
  assert.ok(!await $("#originalConsent").isChecked());
  await advance(2);await click("#originalBack");
  await click("#studioEdit");await click("#studioFromScratch");
  assert.equal(await scope.inputValue(),"5");
  await page.setViewportSize({width:320,height:568});await fits();
  await page.setViewportSize({width:990,height:770});
  // These are valid books in isolation. Neither is an acceptable edit to
  // just the selected ending. Do not adopt one or unlock a publish action.
  for(const changeOtherPage of [false,true]){
    const wrong=structuredClone(shelf[0]);wrong.id=randomUUID();
    if(changeOtherPage){
      wrong.steps[0].text+=" The bee rested.";
      wrong.fork.alternate[1].text+=" The bee rested.";
    }
    assert.ok(await page.evaluate(([item,cat])=>window.SonaOriginal.read(item,cat),[wrong,catalog]));
    response=reply=>reply({ok:true,source:"ai",activity:wrong,draft:"wrong-scene"});
    await sendIdea("Give the bee a quieter ending.");await wait("#studioError");
    assert.equal(await scope.inputValue(),"5");
    assert.equal(await $("#originalPublish").count(),0);
  }
  await sendIdea("Give the bee a quieter ending.");
  await scope.waitFor({state:"detached"});
  await wait("#originalNext");
  const edit=calls.at(-1).original;
  assert.deepEqual(Object.keys(calls.at(-1)).sort(),["action","inv","original","recipient"]);
  assert.deepEqual(edit,{kind:"book",sound:"R",length:4,pageIndex:5,idea:"Give the bee a quieter ending.",
    previous:make({kind:"book",length:4})});
  assert.equal(await scope.count(),0);
  await advance(5);
  assert.match(await $(".ss-review .ss-line").innerText(),/The bee rested/);
  assert.equal(await scope.inputValue(),"");
  assert.ok(await $("#originalLocks").isHidden());
  assert.ok(await $("#originalPublish").isDisabled());
  await scope.selectOption("3");
  page.once("dialog",dialog=>dialog.accept());
  await click("#originalClear");
  assert.equal(await scope.count(),0);
  assert.equal(await $("#originalIdea").inputValue(),"");
  await click("#studioClose");

  // The login and practice plan are locked to this dialog. A previous
  // response must never be usable after switching to a different family.
  let release, arrived;
  const requestStarted=new Promise(resolve=>{arrived=resolve;});
  response=async reply=>{
    await new Promise(resolve=>{release=resolve;arrived();});
    return reply({ok:true,source:"ai",activity:shelf[1],draft:"otherFamily"});
  };
  await open();await wait("#originalIdea");
  await sendIdea("Build a different hive.");
  await wait(".ss-status.ss-writing");await requestStarted;
  assert.equal(await $(".ss-body").getAttribute("aria-busy"),"true");
  assert.ok(await $("#originalIdea").isDisabled());
  await click("#studioClose");
  const other=()=>page.evaluate(()=>window.SonaStudio.open({
    cid:"secondChild",username:"familyTest",recipient:"B".repeat(43),label:"Second",
    sounds:["R"],locked:true,assigned:true,position:"f",customWords:true
  }));
  shelf=[];
  await other();await wait("#originalIdea");
  assert.ok(await $("#originalBook").isDisabled());
  const stale=page.waitForResponse(r=>r.url().endsWith("/api/slp/studio"));
  release();await (await stale).finished();
  await $("#originalLength").selectOption("6");
  assert.equal(await $("#originalBoard").count(),0);
  await sendIdea("Make the sky light up with each step.");
  await wait("#originalNext");await advance(5);
  assert.equal(calls.at(-1).original.length,6);
  assert.equal(calls.at(-1).cid,"secondChild");assert.ok(!("inv" in calls.at(-1)));
  assert.equal(calls.at(-1).recipient,"B".repeat(43));
  assert.ok(!("previous" in calls.at(-1).original));
  assert.equal(await scope.inputValue(),"");
  assert.equal(await scope.locator("option").count(),7);
  await scope.selectOption("0");
  await sendIdea("Let the bee rest in the opening round.");
  await wait("#originalNext");
  assert.equal(calls.at(-1).original.pageIndex,0);
  assert.match(await $(".ss-review .ss-line").innerText(),/The bee rested/);
  assert.equal(await scope.count(),0);
  await click("#studioClose");
  shelf=Array.from({length:8},()=>({...drafts.get("proof-1"),id:randomUUID()}));
  await open();await wait("#studioFromScratch");
  assert.equal(await $("#studioShelf").getAttribute("aria-pressed"),"true");
  await click("#studioFromScratch");
  assert.ok(await $("#originalConsent").isDisabled());
  assert.ok(await $("#originalBuild").isDisabled());
  await click("#studioClose");
  // The server must opt an eligible session into queued builds. The old
  // editor flow above exercises the default synchronous behavior.
  queued=true;shelf=[];plan=true;enabled=true;
  const beforeJobs=calls.filter(row=>row.action==="create").length;
  const fast=await page.evaluate(()=>{
    const schedule=window.setTimeout.bind(window);
    window.setTimeout=function(fn,delay,...args){
      return schedule(fn,[5000,10000,15000].includes(delay)?0:delay,...args);
    };
    return !!window.crypto;
  });
  assert(fast);
  const jobText="Build a honey garden with a dancing bee.";
  await open();await wait("#originalIdea");
  planSteps=["drop","running",503,502,"ready"];
  await sendIdea(jobText);await wait("#originalNext");
  assert.equal(jobCalls.length,5);
  const firstJob=jobCalls[0];
  assert.match(firstJob.jobId,/^[0-9a-f-]{36}$/i);
  assert.deepEqual(Object.keys(firstJob).sort(),["action","inv","jobId","original","recipient"]);
  assert.equal(firstJob.action,"create");
  for(const row of jobCalls.slice(1))assert.deepEqual(row,
    {jobId:firstJob.jobId,action:"status",inv:child.token,recipient:child.login.studioRecipient});
  assert.equal(await $("#originalPublish").count(),0);
  await advance(3);await $("#originalApprove").check();await click("#originalPublish");
  await wait("[data-studio-remove]");
  assert.equal(calls.at(-1).action,"publish");assert.match(calls.at(-1).draft,/^ready-/);
  assert.equal(shelf.length,1);
  await click("#studioClose");shelf=[];
  await other();await wait("#originalIdea");
  const usedIDs=new Set([firstJob.jobId]);
  await page.evaluate(()=>Object.defineProperty(window.crypto,"randomUUID",{value:undefined}));
  for(const steps of [["queued",429],["running",409],[401],[410],[422],["terminal"],[502,503,500,504],["wrong"],
                      ["drop","drop","drop","drop"],Array(73).fill("running")]){
    planSteps=steps.slice();jobCalls=[];
    await sendIdea(jobText);await wait("#studioError");
    assert.doesNotMatch(await $("#studioError").innerText(),/do not show provider details/);
    assert.equal(await $("#originalConsent").isChecked(),false);
    assert.equal(planSteps.length,0);
    assert.equal(jobCalls.filter(x=>x.action==="create").length,1);
    assert.equal(new Set(jobCalls.map(x=>x.jobId)).size,1);
    const id=jobCalls[0].jobId;assert(!usedIDs.has(id));usedIDs.add(id);
    for(const row of jobCalls.slice(1))assert.deepEqual(row,
      {jobId:id,action:"status",cid:"secondChild",recipient:"B".repeat(43)});
    assert(!JSON.stringify(jobCalls).includes("familyTest"));
  }
  // Closing a dialog abandons pending timers and drafts, including before
  // opening a different child's account.
  planSteps=["slow"];jobCalls=[];
  await sendIdea(jobText);await page.getByText(/waiting for the builder/i).waitFor();
  await click("#studioClose");await open();await wait("#originalIdea");
  assert.equal(jobCalls.length,1);
  assert.equal(await $("#originalIdea").inputValue(),"");
  const saved=await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]));
  assert(!saved.includes(firstJob.jobId) && !saved.includes(jobText));
  await click("#studioClose");
  assert.equal(calls.filter(row=>row.action==="create").length,beforeJobs);
  console.log("PASS queued SLP create, status-only recovery, signed sharing, bounded retries, rejection and account switch.");
  assert.equal(unsafe.filter(x=>x.includes("bee finds honey")).length,0);
  assert.deepEqual(errors,[]);
  console.log("PASS original authoring, consent, revisions, vector artwork, tap, drag, swipe, touch, keyboard, undo, both endings, signature, free replay, feature-off, mobile.");
  console.log("PASS malformed drafts, no guided substitution, shelf limits, practice plans, pending and linked accounts, stale build isolation.");
  console.log("PASS single-round and single-path revisions, consent, locked scenes, fresh review and request privacy.");
} finally {await browser.close();}
