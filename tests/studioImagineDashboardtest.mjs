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
let enabled=true, withAI=false, hold, shelf=[], drafts=new Map(), reject="", deny=false;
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
    if(path==="/api/slp/studio"){
      const body=req.postDataJSON();calls.push(body);
      const list=()=>reply({ok:true,canCreate:true,canCreateOriginal:withAI,queueOriginals:true,canImagine:enabled,activities:shelf});
      if(body.action==="list")return list();
      if(deny)return reply({ok:false,error:"private details"},403);
      if(body.action==="create"&&body.imagine){
        const draft=randomUUID();
        const activity=await page.evaluate(([p,c,id])=>{
          const result=window.SonaImagine.render(p,null);
          return window.SonaOriginal.compile({kind:p.kind,sound:p.sound,length:4,idea:"A fictional adventure."},result.project.manuscript,c,id);
        },[body.imagine,catalog,randomUUID()]);
        drafts.set(draft,activity);
        if(hold)await hold();
        return reply({ok:true,source:reject||"imagine",activity,draft});
      }
      if(body.action==="publish"&&drafts.has(body.draft)){shelf.unshift(drafts.get(body.draft));return list();}
      if(body.action==="remove"){shelf=shelf.filter(a=>a.id!==body.id);return list();}
      return reply({ok:false},400);
    }
    if(req.postData())unsafe.push(req.postData());
    if(path.startsWith("/api/"))return reply({ok:true});
    const file=ROOT+path;
    return existsSync(file)?route.fulfill({path:file}):route.fulfill({status:404,body:""});
  });
  const $=s=>page.locator(s),click=s=>$(s).click(),wait=s=>$(s).waitFor({state:"visible"});
  async function fits(){
    const overflow=await $("#studioDialog").evaluate(n=>[n,...n.querySelectorAll("*")].filter(e=>e.clientWidth && e.scrollWidth>e.clientWidth+3&&!["scroll","auto","hidden"].includes(getComputedStyle(e).overflowX)).map(e=>e.className));
    assert.deepEqual(overflow,[]);
  }
  const open=()=>click("#invList [data-studio]");
  await page.goto(origin+"/slp.html#caseload");
  const build=async text=>{await $("#imagineIdea").fill(text);await click("#imagineBuild");};
  async function shot(label){
    if(process.env.STUDIO_SHOTS)await page.screenshot({path:process.env.STUDIO_SHOTS+"-"+label+".png"});
  }
  await open();await wait("#imagineIdea");await fits();await shot("imagine");
  assert.ok(await $("#originalBoard svg").count()>=3);
  assert.equal(await $("#studioFromScratch").count(),0);
  assert.equal(await $("#imagineSound").inputValue(),"R");
  for(const text of ["SampleStudent loves dinosaurs","A shark book for SH"]){
    await build(text);await wait("#studioError");
  }
  assert.equal(calls.length,1);
  const prompt="My kid loves dinosaurs and race cars. Make a space game for R.";
  reject="ai";await build(prompt);await wait("#studioError");reject="";
  assert.equal(await $("#originalNext").count(),0);
  await build(prompt);await wait("#originalNext");await shot("preview");
  assert.deepEqual(Object.keys(calls.at(-1)).sort(),["action","imagine","inv","recipient"]);
  assert.equal(calls.at(-1).imagine.hero,"trex");
  assert.equal(await $("#originalPublish").count(),0);
  const firstProof=[...drafts.keys()].at(-1);
  await click("#originalHint");await click("#originalMoves summary");await $("#originalMoves button").first().click();assert.ok(await $("#originalUndo").isEnabled());
  await click("#originalUndo");assert.ok(await $("#originalUndo").isDisabled());
  await build("Make the dinosaur purple");await wait("#imagineUndo:enabled");
  assert.equal(calls.at(-1).imagine.color,"9B65EC");
  await click("#imagineUndo");await click("#imagineRedo");
  await build("Turn it into a mystery book");await $(".ss-versions").filter({hasText:"Two endings"}).waitFor();
  assert.equal(calls.at(-1).imagine.kind,"book");
  assert.equal(calls.at(-1).imagine.color,"9B65EC");
  assert.equal(calls.length,5);
  for(let i=0;i<5;i++){assert.equal(await $("#originalPublish").count(),0);await click("#originalNext");}
  assert.ok(await $("#originalPublish").isDisabled());
  await $("#originalApprove").check();await $("#imagineIdea").fill("Make it easier");
  assert.ok(await $("#originalPublish").isDisabled());
  await $("#imagineIdea").fill("");await $("#originalApprove").check();
  await click("#originalPublish");await wait("#studioShelf[aria-pressed=true]");
  assert.equal(shelf[0].kind,"book");
  assert.deepEqual(Object.keys(calls.at(-1)).sort(),["action","draft","inv","recipient"]);
  assert.notEqual(calls.at(-1).draft,firstProof);
  assert.ok(!JSON.stringify(calls).includes("My kid"));
  assert.ok(!JSON.stringify(calls).includes(child.login.user));
  assert.ok(!JSON.stringify(unsafe).includes("My kid"));
  assert.ok(!(await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]))).includes("My kid"));
  await click(".ss-openItem");await wait("#originalNext");
  assert.equal(await $("#originalPublish").count(),0);
  await click("[data-studio-remove]");await click("#studioConfirmRemove");await wait("#studioShelfEmpty");
  assert.equal(shelf.length,0);
  await click("#studioImagine");assert.equal(await $("#imagineIdea").inputValue(),"");
  let release,arrived;
  const pending=new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(new Error("Delayed Imagine request did not arrive")),5500);
    arrived=()=>{clearTimeout(timer);resolve();};
  });
  hold=()=>new Promise(resolve=>{release=resolve;arrived();});
  await build("A shark in space");await pending;
  assert.ok(await $("#imagineIdea").isDisabled());
  await click("#studioClose");withAI=true;
  await page.evaluate(()=>window.SonaStudio.open({
    cid:"child",label:"Other",recipient:"B".repeat(43),username:"otter5678",sounds:["SH"],locked:true,assigned:true,position:"m"
  }));
  await wait("#studioFromScratch");
  assert.equal(await $("#studioFromScratch").getAttribute("aria-pressed"),"true","Original authoring opens first when both creation modes are available");
  await wait("#originalIdea");
  await click("#studioShelf");
  await page.getByRole("button",{name:"Create an activity"}).click();
  assert.equal(await $("#studioFromScratch").getAttribute("aria-pressed"),"true","the empty shelf opens the same authoring mode");
  await click("#studioImagine");await wait("#imagineIdea");
  const stale=page.waitForResponse(r=>r.url().endsWith("/api/slp/studio"));
  release();hold=null;await (await stale).finished();
  assert.equal(await $("#imagineIdea").inputValue(),"");
  assert.equal(await $("#originalNext").count(),0);
  for(const width of [320,390,760,761,900,1280]){await page.setViewportSize({width,height:850});await fits();if(width===320)await shot("small");}
  await build("A robot book");await wait("#studioError");assert.equal(calls.at(-1).action,"list");
  await build("A robot game");await wait("#originalNext");
  assert.deepEqual(Object.keys(calls.at(-1)).sort(),["action","cid","imagine","recipient"]);
  assert.equal(calls.at(-1).imagine.sound,"SH");
  for(const width of [320,390,760,761,900,1280]){await page.setViewportSize({width,height:850});await fits();if(width===320)await shot("small-preview");}
  deny=true;await build("Make the robot blue");await wait("#studioError");
  assert.doesNotMatch(await $("#studioError").innerText(),/private details/);
  assert.equal(await $("#studioImagine").count(),0);
  assert.equal(await $("#studioEdit").count(),0);
  assert.equal(await $("#studioFromScratch").count(),0);
  await click("#studioClose");enabled=false;await open();await wait("#originalIdea");
  assert.equal(await $("#studioImagine").count(),0);
  assert.deepEqual(errors,[]);
  console.log("Imagine dashboard passed");
} finally {await browser.close();}
