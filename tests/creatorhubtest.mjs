// The dashboard on a phone. Use actual assets, payment config and hooks, with
// made-up answers, a sample response and only local network fixtures.
import assert from "node:assert/strict";
import { readFileSync, existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import ts from "typescript";
import { chromium, launchOpts, ROOT } from "./_env.mjs";

assert.ok(readFileSync(ROOT+"/slp.html","utf8").includes('id="creatorMenu"'), "Creator Hub in dashboard");
function load(file) {
  const source=readFileSync(path.join(ROOT,"../lib/"+file+".ts"),"utf8"), output={};
  new Function("exports",ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText)(output);
  return output;
}
const {creatorContent}=load("creatorContent"), {creatorPay:pay}=load("creatorConfig");
const answers=["Ages 4 to 6","How do we fit practice into our day?","S","A puppet got a turn before I did."];
const example={
  hook:"The puppet went first!",
  say:"I work with kids ages four to six. A puppet got a turn before I did, and I still smile about it. Parents ask me how to fit practice into the day. This is a paid partnership with Sona. Here’s a peek at an S practice game you can play together.",
  show:"Hold up a puppet. Cut to a few seconds of the Sona app in demo mode. Keep names and faces off screen.",
  ending:"Search Sona Speech in the App Store."
};
const trends={date:"2026-12-19",items:[
  {what:"What’s in my bag?",why:"Parents get a peek at an SLP’s day.",idea:"Pull out bubbles, then show a game in Sona."},
  {what:"Two choices, one vote",why:"It’s easy to join in.",idea:"Ask parents to pick a Sona game for your next demo."},
  {what:"A morning routine",why:"Small moments feel familiar.",idea:"Film breakfast cleanup and one turn in Sona."}
]};
const browser=await chromium.launch(launchOpts(process.platform==="darwin"?["--single-process"]:[]));
try {
  const page=await browser.newPage({viewport:{width:390,height:844},isMobile:true,hasTouch:true,deviceScaleFactor:2});
  page.setDefaultTimeout(6000);
  const host="https://sona.test", api="/api/slp/creator", errors=[], videos=[], requests=[], scripts=[];
  const approvedAt=new Date(Date.now()-1000*60*91).toISOString();
  let approved=false,removed=false;
  page.on("pageerror",e=>errors.push(e.message));
  await page.addInitScript(()=>{
    Object.defineProperty(navigator,"clipboard",{value:{writeText:async text=>{window.copied=text;}}});
    if(localStorage.app==="native")Object.defineProperty(navigator,"userAgent",{value:"SonaSLPApp/2 SonaCreatorHub/1"});
  });
  await page.route("**/*",r=>{
    const req=r.request(), u=new URL(req.url()), p=u.pathname;
    if(u.origin!==host)return r.abort();
    const json=(body,status=200)=>r.fulfill({json:body,status});
    if(p.startsWith("/api/"))requests.push(p);
    if(p==="/api/slp/auth/me")return json({ok:true,email:"demo@example.test",code:""});
    if(p==="/api/slp/plan")return json({ok:true,dashboard:{open:true}});
    if(p===api){
      assert.equal(req.method(),"GET","opening the application cannot approve a creator");
      return json({ok:true,approved:approved&&!removed,removed,now:new Date().toISOString(),approvedAt,pay,...(approved?{...creatorContent,trends}:{})});
    }
    if(p===api+"/script"){
      scripts.push(req.postDataJSON());
      return json({ok:true,script:example,remaining:pay.scriptsPerDay-scripts.length});
    }
    if(p===api+"/videos"){
      if(req.method()==="GET"){
        const earned=videos.filter(v=>v.status==="approved"||v.status==="paid").reduce((n,v)=>n+v.cents,0);
        return json({ok:true,videos,allCents:earned,monthCents:earned,bonusEarned:earned>0});
      }
      const b=req.postDataJSON();
      if(b.id){
        const v=videos[0];
        assert.equal(b.id,v.id);
        assert.equal(b.version,v.version);
        assert.equal(b.posted,v.posted);
        v.pending={links:b.links,views:b.links.reduce((n,l)=>n+l.views,0),cents:v.cents};
        v.version++;
        return json({ok:true,video:v});
      }
      const video={...b,id:"one",version:1,status:"submitted",cents:pay.bonusCents,bonus:true,views:b.links.reduce((n,l)=>n+l.views,0)};
      videos.push(video);
      return json({ok:true,video});
    }
    if(p.startsWith("/api/"))return json({ok:true});
    const file=path.join(ROOT,p==="/slps"?"/slp.html":p);
    return existsSync(file)?r.fulfill({path:file}):r.fulfill({status:404,body:""});
  });
  const loc=s=>page.locator(s);
  async function section(id){
    await loc("#chNav-"+id).click();
    await loc("#chNav-"+id+'[aria-current="page"]').waitFor();
  }
  async function shot(id,fullPage=false){
    await page.evaluate(async()=>{await document.fonts.ready;window.scrollTo(0,0);});
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),id+" fits the phone");
    if(process.env.CREATOR_SHOTS){
      mkdirSync(process.env.CREATOR_SHOTS,{recursive:true});
      await page.screenshot({path:path.join(process.env.CREATOR_SHOTS,id+".png"),animations:"disabled",scale:"css",fullPage});
    }
  }
  const url=host+"/slps";
  await page.goto(url+"#creator");
  await loc("#chApply").waitFor();
  assert.equal(await loc("#creatorMenu").getAttribute("href"),"#creator");
  assert.equal(await loc("#chSection").count(),0);
  const formURL="https://docs.google.com/forms/d/e/1FAIpQLSdsarxdJ-h3kwr5xb7pLTH_HYlXoCL4hBs8SaTdByfAhoWPIA/viewform";
  assert.equal((await loc("#creatorMenu").textContent()).trim(),"Creator Program");
  assert.equal(await loc("#page-creator h1").textContent(),"Creator Program");
  assert.equal(await loc("#page-creator form").count(),0);
  assert.equal((await loc("#chApply").innerText()).trim(),"Apply");
  assert.equal(await loc("#chApply").getAttribute("href"),formURL);
  assert.equal(await loc("#chApply").getAttribute("target"),"_blank");
  assert.ok(await loc("#chApply").evaluate(a=>a.relList.contains("noopener") && a.relList.contains("noreferrer")));
  assert.ok(!(await loc("#page-creator").innerText()).includes("Instant approval"));
  const rateLabel="$"+pay.rateCents/100+" per "+pay.viewsPerUnit.toLocaleString("en-US")+" views";
  assert.ok((await loc("#page-creator").innerText()).includes(rateLabel));
  await shot("apply",true);
  await page.context().route(formURL,r=>r.fulfill({contentType:"text/html",body:"<title>Test application</title>"}));
  const [form]=await Promise.all([page.context().waitForEvent("page",{timeout:5000}),loc("#chApply").click()]);
  await form.waitForURL(formURL);
  assert.ok(await form.evaluate(()=>!window.opener && !document.referrer));
  await form.close();
  await page.goto(url+"#creator/hooks");
  await page.reload();
  await loc("#chApply").waitFor();
  assert.equal(await loc("#chSection,#chAnswer,#chHooks").count(),0);
  assert.ok(!requests.some(item=>item.startsWith(api+"/")));
  await loc("#chCheck").click();
  await loc("#chCheckResult").getByText(/access yet/i).waitFor();
  approved=true;
  await page.goto(url+"#creator");
  await loc("#chCheck").click();
  await loc("#chSection").waitFor();
  assert.equal((await loc("#creatorMenu").textContent()).trim(),"Creator Program");
  assert.equal(await loc("#chApply").count(),0);
  await loc("#chCountdown").waitFor();
  await shot("start");
  assert.ok(await loc("#chatFab").evaluate(btn=>btn.getBoundingClientRect().bottom<=document.querySelector("#chSection").getBoundingClientRect().top),
    "chat leaves question, copy and submission buttons clear");
  assert.equal(await loc("#chSkip").count(),0);
  await loc("#chQNext").click();
  assert.equal(await loc("#chSkip").count(),0);
  for(let i=0;i<answers.length;i++){
    if(i)assert.ok(await loc("#chSkip").isVisible());
    await loc("#chAnswer").fill(answers[i]);
    await shot("question-"+(i+1));
    await loc("#chQNext").click();
  }
  await loc("#chCopy").waitFor();
  assert.deepEqual(scripts,[{answers}]);
  await shot("script",true);
  await loc("#chRetry").click();
  await page.waitForFunction(()=>document.querySelector("#chRetry:not(:disabled)"));
  assert.deepEqual(scripts,[{answers},{answers}]);
  await loc("#chEdit").click();
  await loc("#chPart-hook").fill("The puppet got the very first turn.");
  await loc("#chEdit").click();
  await loc("#chCopy").click();
  assert.match(await page.evaluate(()=>window.copied),/very first turn/);
  await section("hooks");
  assert.equal(await loc("#chHooks button").count(),100);
  await shot("hooks");
  for(const type of new Set(creatorContent.hooks.map(h=>h.type))){
    await loc("#chType").selectOption(type);
    assert.deepEqual(await loc("#chHooks p").allTextContents(),creatorContent.hooks.filter(h=>h.type===type).map(h=>h.text));
  }
  await loc("#chType").selectOption("Parent tips");
  await loc("#chHooks button").first().click();
  assert.equal(await page.evaluate(()=>window.copied),creatorContent.hooks[0].text);
  await section("trends");
  assert.equal(await loc(".ch-trends article").count(),3);
  assert.equal(await loc("#chPrompts button").count(),5);
  await shot("trends");
  await section("help");
  const faq=loc("#page-creator details").filter({hasText:"How do I get paid?"});
  assert.ok((await faq.textContent()).includes(rateLabel));
  assert.doesNotMatch(await faq.textContent(),/goal is|isn’t active/);
  await shot("help",true);
  await loc("#chMessage").click();
  await loc("#chatPanel").waitFor();
  await loc("#chatClose").click();
  await section("start");
  assert.match(await loc("#chMake").textContent(),/very first turn/);
  await loc(".ch-checklist a").click();
  await loc("#chForm").waitFor();
  const urls=["https://www.tiktok.com/@practice/video/1234567890123456789","https://www.instagram.com/reel/ABC123abc12/"];
  for(let i=0;i<urls.length;i++){
    if(i)await loc("#chAdd").click();
    await loc('#chForm [name="url"]').nth(i).fill(urls[i]);
    await loc('#chForm [name="views"]').nth(i).fill(String(1450+i));
  }
  await loc('#chForm [name="posted"]').fill(await page.evaluate(()=>{
    const d=new Date(Date.now()-300000);
    return new Date(d-d.getTimezoneOffset()*60000).toISOString().slice(0,16);
  }));
  await loc("#chSave").click();
  await page.getByText("Submitted",{exact:true}).first().waitFor();
  assert.equal(videos[0].views,2901);
  await shot("videos",true);
  Object.assign(videos[0],{status:"approved",version:2,closesAt:new Date(Date.now()+86400000).toISOString()});
  await loc("#chRefresh").click();
  const card=loc(".ch-video").first();
  await card.getByText("Approved",{exact:true}).waitFor();
  assert.equal(await card.locator("[data-update]").count(),1,"approved posts can report more views before cutoff");
  await card.locator("[data-update]").click();
  assert.ok(await loc('#chForm [name="posted"]').isDisabled());
  const views=loc('#chForm [name="views"]').first();
  await views.fill("5450");
  await loc("#chSave").click();
  await card.getByText(/update in review/i).waitFor();
  assert.equal(videos[0].pending.views,6901);
  assert.match(await card.textContent(),/2,901 views/);
  assert.match(await card.textContent(),/6,901 views/);
  assert.equal(await loc(".ch-totals b").last().textContent(),"$"+pay.bonusCents/100);
  await card.locator("[data-update]").click();
  assert.equal(await views.inputValue(),"5450","edit the latest report");
  await loc("#chCancel").click();
  videos[0].pending.links.reverse();
  await loc("#chRefresh").click();
  await card.getByText("Instagram · TikTok",{exact:true}).waitFor();
  await card.locator("[data-update]").click();
  assert.equal(await views.getAttribute("min"),"1451","approved minimum follows the link");
  await loc("#chCancel").click();
  videos[0].closesAt=new Date(Date.now()-1000).toISOString();
  videos.push({...videos[0],id:"paid",pending:null,status:"paid",closesAt:new Date(Date.now()+86400000).toISOString()});
  await loc("#chRefresh").click();
  await loc(".ch-video").nth(1).getByText("Paid",{exact:true}).waitFor();
  assert.equal(await loc("[data-update]").count(),0,"closed and paid posts cannot be changed");
  await section("start");
  await page.getByText("Make another video",{exact:true}).waitFor();
  await loc("#chAnswer").fill("Ages 4 to 6");
  for(let i=0;i<4;i++)await loc(i?"#chSkip":"#chQNext").click();
  await loc("#chCopy").waitFor();
  assert.deepEqual(scripts.at(-1),{answers:[answers[0],"","",""]});
  await page.goto(url+"#settings");
  await loc("#page-settings.active").waitFor();
  assert.equal(await loc("#chSection").count(),0);
  await page.evaluate(()=>{localStorage.app="native";});
  requests.length=0;
  await page.setViewportSize({width:320,height:740});
  await page.reload();
  await loc("#chAnswer").waitFor();
  assert.equal(await loc(".mobile-bar").isVisible(),false);
  assert.equal(await loc(".workspace-bar").isVisible(),false);
  for(const id of ["start","hooks","trends","videos","help"]){
    await section(id);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),id+" at 320px");
  }
  assert.deepEqual([...new Set(requests)],["/api/slp/auth/me",api,api+"/videos"]);
  removed=true;
  await page.reload();
  await page.getByText("Creator access closed").waitFor();
  assert.equal(await loc("#chApply,#chAnswer,#chHooks").count(),0);
  assert.deepEqual(errors,[]);
  console.log("Creator Hub phone, clinician app, questionnaire, script, hooks, trends, chat and submissions passed.");
}finally{await browser.close();}
