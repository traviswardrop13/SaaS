// Drive dashboard entry, editorial review and delivery using only intercepted
// Studio requests. Never opens a network socket or a real account.
import { strict as assert } from "node:assert";
import { createRequire } from "node:module";
import { randomUUID } from "node:crypto";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { execFileSync } from "node:child_process";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const browser = await chromium.launch(launchOpts());
const origin = "http://localhost:8178";
const kids = Array.from({length:32},(_,i)=>({
  childId:"child"+i,child:"Sample "+i,login:{user:"otter"+(1000+i),studioRecipient:String(i).padStart(43,"0")},focus:"K",hw:{
    status:"active",hw:{sounds:["S"],pos:"i",interests:["space"],repsPerDay:20},days:{}
  }
}));
const invites = [{token:"FAMILYTOKEN2",label:"Pending",sounds:["R"],login:{user:"rover2379",studioRecipient:"I".repeat(43)},pos:"i"}];
const require=createRequire(import.meta.url);
const generator=require("../public/studio-brief.js"),catalog=require("../public/studio-catalog.json");
const shelves=new Map(),proofs=new Map();
shelves.set("child3",Array.from({length:7},(_,i)=>({id:"old-"+i})));
kids[2].hw.hw.words=["custom sample"];
kids[5].hw.hw.interests=[];
kids.push({...kids[0],childId:"archived",meta:{archived:true},login:{user:"archived"}});
kids.push({...kids[0],childId:"missing",login:null});
kids.push({...kids[0],childId:"unbound",login:{user:"unbound"}});
kids.push({...kids[0],childId:"unsupported",login:{user:"unknown",studioRecipient:"U".repeat(43)},hw:{status:"active",hw:{sounds:["XX"]}}});
kids.push({...kids[0],childId:"duplicate"});
let enabled=true,failCreate=false,ambiguous=false;
const calls=[],errors=[];
try {
  const ctx = await browser.newContext({viewport:{width:1280,height:820}});
  const page = await ctx.newPage();
  page.setDefaultTimeout(4000);
  page.on("dialog",async d=>{await d.accept();});
  page.on("pageerror",e=>{errors.push(String(e)); console.error(e);});
  const loc = s=>page.locator(s);
  const click = s=>loc(s).click();
  const wait = s=>loc(s).waitFor({state:"visible"});
  await page.route("**/*", async route => {
    const request=route.request(),url=new URL(request.url()),path=url.pathname;
    if(url.origin!==origin) return route.abort();
    const reply=(json,status=200)=>route.fulfill({json,status});
    if(path==="/api/slp/auth/me")return reply({ok:true,name:"SLP",email:"slp@example.org",code:"lab",familyKey:"ABCD2345",onboarded:true});
    if(path==="/api/slp/plan")return reply({ok:true,active:true,source:"pro",pro:{active:true},dashboard:{open:true}});
    if(path==="/api/slp")return reply({ok:true,configured:true,studioEnabled:enabled,kids,invites});
    if(path==="/api/slp/studio") {
      const b=request.postDataJSON();
      calls.push(b);
      const key=b.cid || b.inv;
      if (!shelves.has(key)) shelves.set(key,[]);
      const shelf=shelves.get(key);
      if (b.action==="create") {
        if (failCreate && b.brief.kind==="book") { failCreate=false; return reply({ok:false,error:"Please try again."},503); }
        const activity=generator.guided(b.brief,catalog,randomUUID()),draft=randomUUID();
        proofs.set(draft,{key,activity});
        return reply({ok:true,source:b.inv?"guided":"ai",draft,activity});
      }
      if (b.action==="publish") {
        const item=proofs.get(b.draft);
        assert.equal(item.key,key);
        assert.ok(!shelf.some(a=>a.id===item.activity.id));
        shelf.unshift(item.activity);
        if (ambiguous) { ambiguous=false; return route.abort(); }
      }
      return reply({ok:true,canCreate:key!=="child4",activities:shelf});
    }
    if(path.startsWith("/api/")) return reply({ok:true});
    if(!existsSync(ROOT+path))return route.fulfill({status:404,body:""});
    return route.fulfill({path:ROOT+path});
  });
  const shots=async tag=>{
    if (process.env.STUDIO_SHOTS) await page.screenshot({path:process.env.STUDIO_SHOTS+"-"+tag+".png"});
  };
  const fits=async (label,widths=[320,375,390,760,761,820,1024,1280])=>{
    for(const width of widths) {
      await page.setViewportSize({width,height:width===320?568:820});
      const spill=await loc("#copilotDialog").evaluate(el=>[el,...el.querySelectorAll("*")].filter(n=>n.clientWidth && n.scrollWidth>n.clientWidth+3 &&
        !["hidden","auto"].includes(getComputedStyle(n).overflowX) && n.tagName!=="INPUT" && n.tagName!=="SELECT")
        .map(n=>(n.id||n.className)+" "+n.clientWidth+"/"+n.scrollWidth));
      assert.deepEqual(spill,[],label+" fits "+width+"px "+JSON.stringify(spill));
      assert.ok(await loc(".cp-stage").evaluate(n=>n.clientHeight>=150));
      if (width===390 || width===1280) await shots(label+width);
    }
  };
  const start=async()=>{
    await page.goto(origin+"/slp.html#caseload");
    await wait("#invList [data-login=FAMILYTOKEN2]");
  };
  const open=async()=>{
    await click("#clCopilot");
    await wait("#copilotSearch");
  };
  const choose=async username=>loc(".cp-choice").filter({hasText:username}).locator("input").check();
  const pick=async username=>loc(".cp-family").filter({hasText:username}).click();
  const approve=async pages=>{
    for(let i=1;i<pages;i++) {
      assert.equal(await loc("#copilotApprove").count(),0);
      assert.equal(await loc("#copilotSend").count(),0);
      await click("#copilotNext");
    }
    await click("#copilotApprove");
  };
  const confirm=async()=>{
    await click("#copilotConfirm");
    assert.ok(await loc("#copilotSend").isDisabled());
    await loc("#copilotReady").check();
    await click("#copilotSend");
  };
  const before=()=>calls.filter(b=>b.action==="publish").length;
  enabled=false; await start();
  assert.equal(await loc("#clCopilot").isVisible(),false);
  enabled=true; await page.reload();
  await wait("#invList [data-login=FAMILYTOKEN2]");
  assert.equal(await loc("#clCopilot").isVisible(),true);
  await open();
  assert.equal(calls.length,0,"no silent shelf inspection");
  assert.equal(await loc(".cp-choice").count(),34,"pending, linked, unsupported sound. No archive, no duplicate users or missing or unbound logins.");
  await fits("choose");
  await click("#copilotAll");
  assert.equal(await loc(".cp-choice input:checked").count(),33);
  await loc("#copilotFallback").selectOption("foxes");
  assert.ok(await loc(".cp-choice input:disabled").count()===1);
  await loc("#copilotDate1").selectOption("color");
  await loc("#copilotDate3").selectOption("match");
  assert.ok(await loc("#copilotCheck").isDisabled(),"leave room in server request budget for sending");
  await loc("#copilotDate6").selectOption("race");
  assert.ok(await loc("#copilotCheck").isDisabled(),"at most 5 days");
  await loc("#copilotDate1").selectOption("");
  await loc("#copilotDate3").selectOption("");
  await loc("#copilotDate6").selectOption("");
  await click("#copilotCheck");
  await wait("#copilotBuild");
  assert.equal(calls.length,33);
  assert.ok(calls.every(c=>c.action==="list" && Object.keys(c).length===3));
  await fits("weekly");
  assert.ok(await loc("#copilotSmallBatch").isVisible());
  assert.equal(await loc(".cp-chip").textContent(),"Space ×","preserve existing interests");
  await pick("otter1005");
  assert.equal(await loc(".cp-chip").textContent(),"Foxes ×","fill only missing interests");
  await pick("otter1002");
  assert.equal(await loc("#copilotFormat option[value=book]").count(),0,"custom words prevent books");
  await click("#copilotDay1");
  assert.equal(await loc("#copilotFormat").inputValue(),"match");
  await pick("otter1004");
  assert.match(await loc(".cp-work").innerText(),/Studio plan/);
  assert.equal(await loc("#copilotFormat").count(),0);
  await pick("otter1003");
  assert.match(await loc(".cp-work").innerText(),/spaces left/);
  await click("#copilotSkip");
  await click("#copilotDay1");
  await click("#copilotSkip");
  await click("#copilotDay2");
  assert.equal(await loc("#copilotCreateDay").count(),1);
  await click("#copilotChange");
  await click("#copilotNone");
  await loc("#copilotSearch").fill("otter1000");
  assert.equal(await loc(".cp-choice").count(),1);
  await click("#copilotAll");
  await loc("#copilotSearch").fill("");
  await choose("rover2379");
  await click("#copilotCheck");
  await wait("#copilotMessage");
  await loc("#copilotMessage").fill("SecretRealName likes dinosaurs, volcanoes, and a fossil dig. Work on R sounds.");
  await click("#copilotApply");
  assert.equal(await loc("#copilotSound").inputValue(),"S","honor assigned sounds");
  assert.ok(await loc("#copilotSound").isDisabled());
  await click(".cp-summary");
  await loc("#copilotEngine1").selectOption("sail");
  await loc("#copilotEngine2").selectOption("band");
  await loc("#copilotDesignHero").selectOption("panda");
  assert.equal(await loc("#copilotRuleGoal").count(),1,"day-specific world controls");
  await loc("#copilotRuleGoal").selectOption("5");
  await loc("#copilotRuleReward").selectOption("seed");
  await loc("#copilotRuleObstacle").selectOption("wind");
  await fits("engine");
  await pick("rover2379");
  assert.equal(await loc("#copilotMessage").inputValue(),"");
  assert.ok(!(await loc(".cp-work").innerText()).includes("otter1000"));
  await loc("#copilotTheme").selectOption("ocean");
  await click("#copilotApplyWeek");
  await click("#copilotDay1");
  await click("#copilotSkip");
  failCreate=true;
  await click("#copilotBuild");
  await wait("#copilotNext");
  const creations=calls.filter(b=>b.action==="create");
  assert.equal(creations.length,5);
  assert.equal(before(),0,"making a batch never sends drafts");
  assert.deepEqual(creations[0].brief.engines,["sail","band"]);
  assert.equal(creations[0].brief.design.hero,"panda");
  assert.deepEqual(creations[0].brief.rules,{goal:5,reward:"seed",obstacle:"wind"});
  assert.ok(creations.slice(1).every(b=>!("rules" in b.brief)),"rules stay in one day and family");
  assert.match(await loc(".cp-preview .ss-level").innerText(),/seed/i);
  assert.ok(creations[0].brief.interests.includes("dinosaurs"));
  assert.ok(creations.filter(b=>b.inv).every(b=>b.brief.interests.join()==="ocean" && b.brief.sound==="R" && !b.brief.engines));
  assert.ok(creations.filter(b=>b.cid).every(b=>b.brief.sound==="S" && !b.brief.interests.includes("ocean")));
  assert.ok(!JSON.stringify(calls).match(/SecretRealName|Sample|otter|rover2379|FAMILY_PASSWORD/));
  assert.ok(!await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]).includes("SecretRealName")));
  assert.match(await loc(".cp-preview .ss-word").innerText(),/sun/i,"the story word remains visible with assigned initial sounds");
  assert.match(await loc(".cp-preview .ss-assigned").innerText(),/current plan/i);
  await fits("review");
  assert.equal(await loc(".cp-preview .ss-stop[aria-current=step]").textContent(),"Sailing");
  await approve(4);
  await approve(4);
  assert.equal(before(),0);
  await click("#copilotBuild");
  await wait("#copilotNext");
  assert.equal(calls.filter(b=>b.action==="create").length,6,"retry only the failed day");
  await approve(6);
  assert.equal(await loc("#copilotConfirm").count(),1);
  await loc("#copilotMessage").fill("Change this draft");
  assert.ok(await loc("#copilotConfirm").isDisabled());
  assert.ok(await loc("#copilotPrint").isDisabled());
  await loc("#copilotMessage").fill("");
  await click("#copilotDay0");
  await click("#copilotEdit");
  await loc("#copilotTone").selectOption("calm");
  assert.equal(await loc("#copilotConfirm").count(),0,"editing revokes review");
  await click("#copilotCreateDay");
  await wait("#copilotNext");
  await approve(4);
  await click("#copilotPrint");
  const printed=async()=>loc(".cp-print").evaluate(iframe=>iframe.contentDocument.body.innerText);
  const plan=await printed();
  assert.match(plan,/Approved preview/);
  assert.match(plan,/Story paths/);
  assert.ok(!/Sample|SecretRealName|otter|rover2379|FAMILYTOKEN|proof/i.test(plan));
  assert.equal(await loc(".cp-print").evaluate(f=>f.contentDocument.querySelectorAll("article").length),3);
  await click("#copilotConfirm");
  assert.ok(await loc("#copilotSend").isDisabled());
  assert.match(await loc(".cp-work").innerText(),/sound and words match/i);
  await fits("delivery");
  await click("#copilotCancel");
  assert.equal(before(),0);
  ambiguous=true;
  await confirm();
  await wait("#copilotRetry");
  assert.equal(before(),1);
  assert.equal(await loc("#copilotSend").count(),0);
  await click("#copilotRetry");
  await wait("#copilotConfirm");
  await confirm();
  await wait(".cp-successPanel");
  assert.equal(before(),3,"ambiguous delivery reconciled without double-publishing");
  assert.equal(shelves.get("child0").length,3);
  assert.equal(shelves.get("FAMILYTOKEN2").length,0);
  assert.deepEqual(shelves.get("child0").map(a=>a.play),["world","find","color"],"calendar order on a prepending shelf");
  await click("#copilotPrint");
  assert.match(await printed(),/Open your Sona shelf/);
  assert.match(await printed(),/sound and words match/i);
  assert.match(await printed(),/Story words · sun/i);
  await click("#copilotNextFamily");
  await wait("#copilotNext");
  assert.equal(await loc(".cp-print").count(),0,"printing never retains another family document");
  await approve(4);
  await approve(4);
  await confirm();
  await wait(".cp-successPanel");
  assert.equal(shelves.get("FAMILYTOKEN2").length,2);
  assert.ok(calls.filter(b=>b.action==="publish").every(b=>Object.keys(b).sort().join(",")===(b.inv?"action,draft,inv,recipient":"action,cid,draft,recipient")));
  for (const b of calls) {
    const row=b.inv?invites.find(f=>f.token===b.inv):kids.find(f=>f.childId===b.cid);
    assert.equal(b.recipient,row.login.studioRecipient,"requests retain the original family binding");
    assert.ok(!b.brief || !("recipient" in b.brief));
  }
  await click("#copilotClose");
  assert.equal(await loc("#copilotDialog").count(),0);
  assert.deepEqual(errors,[]);
  console.log("PASS Weekly Copilot. Caseload, shelf checks, privacy, personalization, all branches, review, revision, retry, printing and signed sends.");
  // All five packed days, six turns per day, widest unbroken valid title.
  // Check that the isolated print document still fits Letter and A4.
  await page.evaluate(async () => {
    const catalog=await fetch("/studio-catalog.json").then(r=>r.json());
    const art=await fetch("/studio-art.json").then(r=>r.json());
    let index=0;
    const sample={cid:"print-test",label:"Synthetic Test",username:"printcheck",sounds:["R"],interests:["robots"],selected:true,locked:true,assigned:true};
    window.SonaCopilot.open([sample],{catalog,art,request:async b=>{
      if(b.action==="list")return {ok:true,activities:[],canCreate:true};
      const id="print-"+(++index);
      const activity=window.SonaBrief.guided(b.brief,catalog,id);
      activity.title="W".repeat(52);
      return {ok:true,source:"guided",activity,draft:id};
    }});
  });
  await page.getByRole("button",{name:"5 days",exact:true}).click();
  for(let i=0;i<5;i++) await loc("#copilotDate"+i).selectOption("world");
  await click("#copilotCheck");
  for(let i=0;i<5;i++) {
    await click("#copilotDay"+i);
    await loc("#copilotLength").selectOption("6");
    await loc("#copilotMessage").fill("A world with six stops. Farm game then farm game then farm game then farm game then farm game then farm game.");
    await click("#copilotApply");
  }
  await click("#copilotBuild");
  await wait("#copilotNext");
  await page.evaluate(()=>{
    for(let day=0;day<5;day++){
      for(let i=1;i<6;i++) document.querySelector("#copilotNext").click();
      document.querySelector("#copilotApprove").click();
    }
  });
  await click("#copilotPrint");
  const safeHTML=await loc(".cp-print").evaluate(iframe=>iframe.contentDocument.documentElement.outerHTML);
  assert.ok(!/printcheck|print-test|Synthetic Test/.test(safeHTML));
  const printPage=await ctx.newPage();
  await printPage.setContent(safeHTML);
  await printPage.emulateMedia({media:"print"});
  await printPage.setViewportSize({width:650,height:910});
  assert.equal(await printPage.locator("article").count(),5);
  const widest=await printPage.locator("body").evaluate(n=>n.scrollWidth);
  assert.ok(widest<=650,"no clipped text in the family handout, widest "+widest);
  for (const format of ["Letter","A4"]) {
    const pdf=await printPage.pdf({format});
    assert.equal(pdf.toString("latin1").match(/\/Type\s*\/Page\b/g)?.length,1,"five days fit one "+format+" sheet");
  }
  await printPage.close();
  await click("#copilotClose");
  console.log("PASS Printable five-day plan fits a single Letter or A4 sheet without family identifiers.");
  // Time, dropped connections and delays are injected into the local
  // adapter. Exercise real UI transitions with no service credentials.
  await page.evaluate(async () => {
    const catalog=await fetch("/studio-catalog.json").then(r=>r.json());
    const art=await fetch("/studio-art.json").then(r=>r.json());
    let serial=0;
    const realNow=Date.now;
    window.quickTime=0;
    Date.now=()=>realNow()+window.quickTime;
    window.demoLog=[];
    window.demoTasks=[];
    window.mockWeek=handle=>{
      const demo={cid:handle,label:"Synthetic",username:handle,sounds:["R"],interests:["space"],selected:true,locked:true};
      window.SonaCopilot.open([demo],{catalog,art,request:async payload=>{
        window.demoLog.push(payload);
        if(payload.action==="list")return {ok:true,activities:[],canCreate:true};
        if(payload.action==="publish")return {ok:false,status:400,error:"Expired."};
        const token="local-"+(++serial);
        const activity=window.SonaBrief.guided(payload.brief,catalog,token);
        const task=window.demoTasks.shift();
        if(task==="delay" || task==="sound")await new Promise(resolve=>{
          const release=window.releaseRequest;
          window.releaseRequest=()=>{ if (release) release(); resolve(); };
        });
        if(task==="rate")return {ok:false,status:429};
        if(task==="sound")activity.sound="K";
        if(task==="fork")activity.fork.alternate[0].word="wrong";
        if(task==="levels")activity.levels.pop();
        return {ok:true,activity,draft:token,source:"guided"};
      }});
    };
    window.mockWeek("delay");
    window.demoTasks=["delay","sound"];
  });
  await click("#copilotCheck");
  await click("#copilotBuild");
  await wait("#copilotStop");
  await page.waitForFunction(()=>!!window.releaseRequest);
  await click("#copilotStop");
  await page.evaluate(()=>window.releaseRequest());
  await wait("#copilotNext");
  assert.equal(await page.evaluate(()=>window.demoLog.filter(b=>b.action==="create").length),2,"stopping keeps queued work private and unstarted");
  await click("#copilotDay1");
  assert.match(await loc(".cp-work").innerText(),/didn’t match/);
  await page.evaluate(()=>{window.demoTasks=["fork"];});
  await click("#copilotCreateDay");
  await wait(".cp-warning");
  assert.equal(await loc("#copilotApprove").count(),0);
  assert.equal(await loc("#copilotConfirm").count(),0);
  await click("#copilotClose");
  await page.evaluate(()=>{window.demoTasks=["levels"];window.mockWeek("checked");});
  await page.getByRole("button",{name:"1 day",exact:true}).click();
  await click("#copilotCheck");
  await click("#copilotBuild");
  await wait(".cp-warning");
  assert.match(await loc(".cp-work").innerText(),/didn’t match/);
  await click("#copilotBuild");
  await approve(4);
  await click("#copilotConfirm");
  await loc("#copilotReady").check();
  await page.evaluate(()=>window.quickTime+=31*60000);
  await click("#copilotSend");
  await wait("#copilotBuild");
  assert.equal(await page.evaluate(()=>window.demoLog.filter(b=>b.action==="publish").length),0,"an expired signed draft cannot leave the browser");
  await click("#copilotBuild");
  await approve(4);
  await confirm();
  await wait("#copilotBuild");
  assert.equal(await loc("#copilotSend").count(),0,"server revocation invalidates a local review");
  await page.evaluate(()=>{window.demoTasks=["delay"];window.releaseRequest=null;});
  await click("#copilotBuild");
  await page.waitForFunction(()=>!!window.releaseRequest);
  await click("#copilotClose");
  await page.evaluate(()=>{window.mockWeek("fresh");window.releaseRequest();});
  await wait("#copilotSearch");
  assert.equal(await loc(".cp-choice").count(),1);
  assert.equal(await loc(".cp-preview").count(),0,"a delayed response cannot enter a different plan");
  await page.evaluate(()=>{window.demoTasks=["rate"];});
  await page.getByRole("button",{name:"1 day",exact:true}).click();
  await click("#copilotCheck");
  await click("#copilotBuild");
  await wait(".cp-warning");
  assert.match(await loc(".cp-work").innerText(),/request limit/);
  await page.evaluate(()=>{location.hash="today";});
  await loc("#copilotDialog").waitFor({state:"detached"});
  assert.deepEqual(errors,[]);
  console.log("PASS Recovery. Cancel, stale callbacks, malformed stories, wrong sounds, rate limits, expired approvals and changed routes.");
  const output=mkdtempSync(path.join(tmpdir(),"sona-copilot-"));
  try {
    const filename=path.join(output,"Copilot.html");
    execFileSync(process.execPath,[fileURLToPath(new URL("../scripts/preview-studio-copilot.mjs",import.meta.url)),filename]);
    const offline=await ctx.newPage();
    offline.setDefaultTimeout(4000);
    const outbound=[];
    offline.on("pageerror",error=>{errors.push(String(error));console.error(error);});
    offline.on("request",request=>{ if(/^https?:/.test(request.url())) outbound.push(request.url()); });
    await offline.route(/^https?:/,route=>route.abort());
    offline.on("dialog",async d=>{await d.accept();});
    await offline.goto(pathToFileURL(filename).href);
    const tap=s=>offline.locator(s).click();
    const expect=s=>offline.locator(s).waitFor({state:"visible"});
    await expect("#copilotSearch");
    assert.equal(await offline.locator(".cp-choice").count(),36);
    assert.equal(await offline.locator(".cp-choice :checked").count(),1);
    await tap("#copilotCheck");
    await tap("#copilotBuild");
    for(const count of [4,6,4]) {
      for(let i=1;i<count;i++) {
        await offline.locator("#copilotNext").focus();
        await offline.keyboard.press("Enter");
      }
      await tap("#copilotApprove");
    }
    await tap("#copilotConfirm");
    await tap("#copilotReady");
    await tap("#copilotSend");
    await expect(".cp-successPanel");
    await tap("#copilotPrint");
    assert.equal(await offline.locator(".cp-print").evaluate(f=>f.contentDocument.querySelectorAll("article").length),3);
    await offline.keyboard.press("Escape");
    await tap("#single");
    await tap("#studioShelf");
    assert.equal(await offline.locator(".ss-openItem").count(),3);
    await offline.keyboard.press("Escape");
    await offline.locator("#person").selectOption("1");
    await tap("#single");
    await tap("#studioShelf");
    await expect("#studioShelfEmpty");
    await offline.keyboard.press("Escape");
    await tap("#weekly");
    await tap("#copilotNone");
    await offline.locator(".cp-choice").filter({hasText:"sample1003"}).locator("input").check();
    await offline.getByRole("button",{name:"1 day",exact:true}).click();
    await tap("#copilotCheck");
    await tap("#copilotBuild");
    await expect("#copilotNext");
    assert.ok(await offline.locator(".cp-preview .ss-word").isVisible());
    assert.match(await offline.locator(".cp-preview .ss-assigned").innerText(),/custom word list/i);
    await tap("#copilotClose");
    await tap("#limited");
    await tap("#weekly");
    await tap("#copilotCheck");
    await expect("#copilotRetry");
    assert.equal(await offline.locator("#copilotBuild").count(),0);
    assert.deepEqual(outbound,[]);
    assert.deepEqual(errors,[]);
    await offline.close();
    console.log("PASS No-account offline preview. Three-day keyboard walkthrough, private family shelves and access controls.");
  } finally { rmSync(output,{recursive:true,force:true}); }
} finally { await browser.close(); }
