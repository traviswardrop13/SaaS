// Real dashboard at phone widths, with synthetic responses. No account,
// outbound analytics, mail, search, or payments are needed for screenshots.
import assert from "node:assert/strict";
import { readFileSync, existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import ts from "typescript";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

assert.ok(readFileSync(ROOT+"/slp.html","utf8").includes('id="creatorMenu"'), "web dashboard needs a Creator Program link");
const source = readFileSync(ROOT+"/../lib/creatorContent.ts","utf8");
const output = {};
new Function("exports",ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText)(output);
const checks = [true,false,false,false], pay = {rateCents:200,viewsPerUnit:1000,capCents:15000,days:30,bonuses:[{views:50000,cents:5000},{views:250000,cents:15000}]};
const sample = {date:"2026-12-18",items:[
  {what:"What’s in my bag?",why:"Parents get a peek at an SLP’s day.",idea:"Pull out bubbles, then show Bubble Pop in Sona."},
  {what:"Two choices, one vote",why:"It’s easy to join in.",idea:"Let parents pick between Dino Dig and Hoops for your next demo."},
  {what:"A quiet morning routine",why:"Small moments feel familiar.",idea:"Film breakfast cleanup and one turn in Sona before school."}
]};
const browser = await chromium.launch(launchOpts(process.platform==="darwin"?["--single-process"]:[]));
try {
  const page = await browser.newPage({viewport:{width:390,height:844},isMobile:true,hasTouch:true,deviceScaleFactor:2});
  page.setDefaultTimeout(5000);
  const host = "https://sona.test", api="/api/slp/creator", errors=[], videos=[], requests=[];
  let approved=false, failVideo=true, trends=sample;
  page.on("pageerror",e=>errors.push(e.message));
  await page.addInitScript(()=>{
    Object.defineProperty(navigator,"clipboard",{value:{writeText:async text=>{window.copied=text;}}});
    if(localStorage.app==="native")Object.defineProperty(navigator,"userAgent",{value:"SonaSLPApp/1"});
  });
  await page.route("**/*",r=>{
    const req=r.request(), u=new URL(req.url()), p=u.pathname;
    if(u.origin!==host) return r.abort();
    const json=(body,status=200)=>r.fulfill({json:body,status});
    if(p==="/api/slp/auth/me")return json({ok:true,creator:approved,email:"demo@example.test",code:""});
    if(p==="/api/slp/plan")return json({ok:true,dashboard:{open:false},pro:{active:false,trialAvailable:true}});
    if(p.startsWith(api)){
      requests.push(p);
      if(!approved)return json({ok:false},403);
      if(req.method()==="GET")return json(p===api?{ok:true,...output.creatorContent,checks,trends,pay}:{ok:true,videos,totalCents:15000,monthCents:15000});
      const b=req.postDataJSON();
      if(p===api){checks[b.step]=b.checked;return json({ok:true});}
      if(failVideo){failVideo=false;return json({ok:false,error:"Check your link."},400);}
      videos.push({...b,status:"submitted",cents:2000});
      return json({ok:true});
    }
    if(p.startsWith("/api/"))return json({ok:true});
    const file=path.join(ROOT,p==="/creators"?"/creators.html":p);
    return existsSync(file)?r.fulfill({path:file}):r.fulfill({status:404,body:""});
  });
  const loc=s=>page.locator(s);
  async function section(id){
    await loc("#chSection").selectOption(id);
    await page.waitForFunction(v=>document.querySelector("#chSection")?.value===v && document.querySelector("#page-creator h1"),id);
    await loc("#page-creator h1").waitFor();
  }
  async function shot(id){
    if(id==="submit")await loc("#chTotals strong").first().waitFor();
    await page.evaluate(()=>document.fonts.ready);
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true,id+" fits the phone");
    if(process.env.CREATOR_SHOTS){
      mkdirSync(process.env.CREATOR_SHOTS,{recursive:true});
      await page.screenshot({path:path.join(process.env.CREATOR_SHOTS,id+".png"),animations:"disabled",scale:"css"});
    }
  }
  const url=host+"/slp.html";
  await page.goto(url);
  await loc("#page-locked.active").waitFor();
  assert.equal(await loc("#creatorMenu").getAttribute("href"),"/creators");
  assert.match(await loc("#creatorMenu").textContent(),/Creator Program/);
  await page.goto(url+"#creator/hooks");
  await loc("#apply").waitFor();
  assert.match(await loc("#apply").getAttribute("href"),/^https:\/\/docs\.google\.com\/forms\//);
  assert.equal(requests.length,0);
  approved=true;
  await page.goto(url+"#creator");
  await loc("#chProgress").waitFor();
  assert.match(await loc("#creatorMenu").textContent(),/Creator Hub/);
  assert.equal(await loc("#chSection").inputValue(),"start");
  await shot("start");
  await loc('[data-step="1"]').check();
  await page.waitForFunction(()=>document.getElementById("chProgress").textContent==="2 of 4");
  await page.reload();
  await loc("#chProgress").waitFor();
  assert.equal(await loc('[data-step="1"]').isChecked(),true);
  await loc(".ch-next").click();
  await loc("#chType").waitFor();
  assert.equal(await loc("#chHooks button").count(),100);
  await shot("hooks");
  for(const type of new Set(output.creatorContent.hooks.map(h=>h.type))){
    await loc("#chType").selectOption(type);
    assert.deepEqual(await loc("#chHooks p").allTextContents(),output.creatorContent.hooks.filter(h=>h.type===type).map(h=>h.text));
  }
  await loc("#chType").selectOption("Parent tips");
  await loc("#chHooks button").first().click();
  const copied=await page.evaluate(()=>window.copied);
  assert.equal(copied,output.creatorContent.hooks[0].text);
  await section("formats");
  assert.equal(await loc("#page-creator details").count(),6);
  assert.ok((await loc(".ch-detail .ch-line p").first().innerText()).startsWith(copied));
  await page.waitForFunction(()=>!document.getElementById("toast").classList.contains("visible"));
  await shot("formats");
  await section("trends");
  assert.equal(await loc(".ch-trends article").count(),3);
  assert.equal(await loc("#page-creator [data-copy]").count(),5);
  await shot("trends");
  await section("submit");
  await shot("submit");
  await loc('#chForm [name=url]').fill("https://www.tiktok.com/@demo/video/111");
  await loc('#chForm [name=platform]').selectOption("tiktok");
  await loc('#chForm [name=posted]').fill("2026-12-17");
  await loc('#chForm [name=views]').fill("10000");
  await loc('#chForm [name=proof]').setInputFiles({name:"views.png",mimeType:"image/png",buffer:await loc("#chTotals").screenshot()});
  await loc("#chForm button").click();
  await page.getByText("Check your link.").waitFor();
  assert.equal(await loc('#chForm [name=views]').inputValue(),"10000");
  await loc("#chForm button").click();
  await loc("[data-update]").waitFor();
  assert.match(videos[0].screenshot,/^data:image\/jpeg;base64,/);
  assert.equal(videos[0].email,undefined);
  await loc("[data-update]").click();
  assert.equal(await loc('#chForm [name=views]').inputValue(),"10000");
  await section("help");
  assert.equal(await loc("#page-creator details").count(),5);
  await page.waitForFunction(()=>!document.getElementById("toast").classList.contains("visible"));
  await shot("help");
  await loc("#chMessage").click();
  await loc("#chatPanel").waitFor();
  await loc("#chatClose").click();
  trends=null;
  await page.setViewportSize({width:320,height:640});
  for(const id of ["start","hooks","formats","trends","submit","help"]){
    await section(id);
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true,"narrow "+id);
    if(id==="trends")assert.equal(await loc("#page-creator [data-copy]").count(),5);
  }
  await page.setViewportSize({width:1280,height:850});
  assert.equal(await loc(".ch-tabs a").count(),6);
  await loc('.ch-tabs a[href="#creator/hooks"]').click();
  await loc("#chHooks").waitFor();
  await page.evaluate(()=>localStorage.app="native");
  const before=requests.length;
  await page.reload();
  await loc("#page-applock.active").waitFor();
  assert.equal(await loc("#creatorMenu").isVisible(),false);
  assert.equal(requests.length,before,"no app data requests");
  assert.deepEqual(errors,[]);
  console.log("PASS creator access, mobile layouts, checklist, hooks, scripts, trends, proof, recovery and chat");
} finally {await browser.close();}
