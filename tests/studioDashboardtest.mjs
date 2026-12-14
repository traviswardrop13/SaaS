// Exercise the actual dashboard and Studio editor. Requests stay on this page's
// Playwright route. No site, account, model, or local test server is required.
import { strict as assert } from "node:assert";
import { existsSync } from "node:fs";
import { chromium, ROOT, launchOpts } from "./_env.mjs";

const browser = await chromium.launch(launchOpts());
const calls = [], errors = [], shelves = {};
const validLogin = { user:"otter1234",studioRecipient:"A".repeat(43) };
const childLogin = { user:"otter1111",studioRecipient:"B".repeat(43) };
const family = {token:"FAMILYTOKEN2", label:"MK", sounds:["R"], login:validLogin, pos:"i"};
const fixture = {
  ok:true, configured:true,
  invites:[family,{token:"NOTALOGIN123", label:"AB"}],
  kids:[
    {childId:"kid1",child:"Test sibling",login:childLogin,focus:"K",hw:{status:"active",hw:{sounds:["S"],pos:"i",interests:["space"],repsPerDay:20,start:"2026-12-09",due:"2026-12-19"},days:{}}},
    {childId:"kid2",child:"No login",focus:"S",hw:{status:"none"}}
  ]
};
let active = false, canCreate = true, retry = false, delay = false, release;
let activity;
const web = "http://localhost:8178";
try {
  const ctx = await browser.newContext({viewport:{width:1280,height:790}});
  const page = await ctx.newPage();
  page.setDefaultTimeout(4000);
  page.on("pageerror", error => { console.error(error); errors.push(String(error)); });
  await page.route("**/*",async route => {
    const req = route.request(), url = new URL(req.url()), path = url.pathname;
    if (url.origin !== web) return route.abort();
    const reply = (json, status=200) => route.fulfill({json,status});
    if (path === "/api/slp/auth/me") return reply({ok:true,name:"SLP",email:"slp@example.org",code:"lab",familyKey:"ABCD2345",onboarded:true});
    if (path === "/api/slp/plan") return reply({ok:true,active:true,source:"pro",pro:{active:true},dashboard:{open:true}});
    if (path === "/api/slp") return reply({...fixture,studioEnabled:active});
    if (path === "/api/slp/family") return reply({ok:true,invite:{...family,login:undefined},...validLogin,password:"test-only"});
    if (path === "/api/slp/login") return reply({ok:true,user:"comet5500",studioRecipient:"C".repeat(43),password:"test-only"});
    if (path === "/api/slp/studio") {
      const b = req.postDataJSON();
      calls.push(b);
      const ref = b.cid || b.inv;
      if (!shelves[ref]) shelves[ref] = [];
      if (b.action === "create") {
        if (retry) {retry=false;return reply({ok:false,error:"Please try again."},503);}
        if (delay) {delay=false; await new Promise(resolve => {release=resolve;});}
        const {brief} = b;
        const words = brief.sound==="S"?["sun","seal","sand","sock"]:["rain","robot","ring","rose"];
        activity = {...brief,id:"draft-1",title:"The lost star",buddy:"dragon",world:"space",
          steps:Array.from({length:brief.length}, (_, i)=>({text:i===1?"<b>Plain text only</b>":"The stars sparkle.",item:"⭐",world:"space",word:words[i%4],emoji:"🌈"}))};
        return reply({ok:true,activity,draft:"server-proof",source:"guided"});
      }
      if (b.action === "publish") shelves[ref]=[activity];
      if (b.action === "remove") shelves[ref]=[];
      return reply({ok:true,activities:shelves[ref],canCreate});
    }
    if (path.startsWith("/api/")) return reply({ok:true});
    const file = path==="/slp.html"&&process.env.SLP_TEST_HTML || ROOT + path;
    if (!existsSync(file)) return route.fulfill({status:404,body:""});
    return route.fulfill({path:file});
  });

  const loc = s=>page.locator(s);
  const wait = s=>loc(s).waitFor({state:"visible"});
  const click = s=>loc(s).click();
  const fill = s=>loc("#studioMessage").fill(s);
  const at = async hash=>{await page.goto(web+"/slp.html#"+hash);};
  const screenshot = async tag=>{
    if(process.env.STUDIO_SHOTS) await page.screenshot({path:process.env.STUDIO_SHOTS+"-"+tag+".png"});
  };
  const fits = async () => {
    const spill = await loc("#studioDialog").evaluate(el=>[el,...el.querySelectorAll("*")].filter(n=>n.clientWidth&&n.scrollWidth>n.clientWidth+2&&getComputedStyle(n).overflowX!=="hidden").map(n=>n.id||n.className));
    assert.deepEqual(spill,[]);
  };
  await at("caseload");
  await wait("#invList [data-login=FAMILYTOKEN2]");
  assert.equal(await loc("#invList [data-studio]").count(),0);
  assert.equal(calls.length,0);
  await at("child/kid1");
  await wait("#chName:text('Test sibling')");
  assert.equal(await loc("#chStudio").isVisible(),false,"no creator or shelf access on a basic account");
  await at("caseload");
  active = true;
  await page.reload();
  await wait("#invList [data-login=FAMILYTOKEN2]");
  assert.equal(await loc("#invList [data-studio]").count(),1,"Only the pending invite with a login offers Studio");
  assert.equal(calls.length,0,"opening the caseload never fetches private shelves");
  await click("#invList [data-studio]");
  await wait("#studioMessage");
  assert.deepEqual(calls[0],{action:"list",inv:family.token,recipient:validLogin.studioRecipient});
  assert.equal(await loc("#studioMode").inputValue({timeout:500}),"world","the multi-activity world opens first");
  await fits();
  await screenshot("compose");
  await click("#studioCustomize summary");
  assert.equal(await loc("#studioEngine1 option").count(),23,"Choose among 22 game engines or let Studio plan the route");
  await loc("#studioEngine1").selectOption("cook");
  await loc("#studioEngine2").selectOption("sail");
  await click("#studioCustomize summary");
  await page.getByRole("button", {name:"Book",exact:true}).click();
  await fill("My child SecretFirstname loves dinosaurs and space. Use the R sound.");
  assert.equal(await loc("#studioCreate").textContent(),"Create book");
  await loc(".ss-browse").selectOption("ocean");
  await page.getByRole("button",{name:"Remove theme ocean"}).click();
  await click("#studioCreate");
  await wait("#studioNext");
  assert.equal(calls[1].action,"create");
  assert.equal(calls[1].brief.kind,"book");
  assert.ok(!("engines" in calls[1].brief),"books omit game choices");
  assert.equal(calls[1].brief.sound,"R");
  assert.deepEqual(calls[1].brief.interests,["dinosaurs","space"]);
  assert.deepEqual(Object.keys(calls[1]).sort(),["action","brief","inv","recipient"]);
  assert.equal(calls[1].recipient,validLogin.studioRecipient);
  assert.ok(!JSON.stringify(calls).includes("SecretFirstname"));
  assert.ok(!await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]).includes("SecretFirstname")));
  await fits();
  await screenshot("review");
  await click("#studioNext");
  assert.ok((await loc("#studioDialog").innerText()).includes("<b>Plain text only</b>"));
  assert.equal(calls.length,2);
  await fill("Make it a shorter game");
  await click("#studioCreate");
  await wait(".ss-review [data-mode=world]");
  assert.equal(calls[2].brief.kind,"game");
  assert.equal(calls[2].brief.length,4);
  assert.equal(calls[2].brief.play,"world");
  assert.equal(await loc(".ss-targets .ss-word").textContent(),"🌈 rain","initial-only assigned games still show the candidate word");
  assert.match(await loc(".ss-review .ss-assigned").innerText(),/current plan/i);
  assert.deepEqual(await loc(".ss-review .ss-route li").allTextContents(),["Build","Color","Trail","Race"],"legacy worlds preserve their original route");
  assert.deepEqual(calls[2].brief.interests,calls[1].brief.interests);
  assert.equal(calls.length,3,"draft requests never send an activity to a family");
  for (let i=1;i<4;i++) {
    assert.equal(await loc("#studioPublish:enabled").count(),0);
    await click("#studioNext");
  }
  await fill("Use another theme");
  await click("#studioPublish");
  assert.equal(calls.length,3,"changes must be reviewed before sharing");
  await fill("");
  await click("#studioCustomize summary");
  await loc("#studioVehicle").selectOption("rover");
  await click("#studioPublish");
  assert.equal(calls.length,3,"updated customization cannot publish stale content");
  await click("#studioResetDesign");
  await click("#studioPublish");
  await wait("[data-studio-remove]");
  assert.deepEqual(calls[3],{action:"publish",inv:family.token,draft:"server-proof",recipient:validLogin.studioRecipient});
  await screenshot("shelf");
  await click(".ss-openItem");
  await click("#studioRemix");
  assert.equal(await loc("#studioMode").inputValue(),"world");
  assert.equal(calls.length,4,"opening remix makes no private draft or shelf writes");
  await fill("Turn it into a coloring album.");
  await click("#studioCreate");
  await wait(".ss-review [data-mode=color]");
  assert.equal(calls.at(-1).brief.play,"color");
  assert.deepEqual(calls.at(-1).brief.interests,calls[2].brief.interests);
  assert.equal(calls.at(-1).brief.design.vehicle,calls[2].brief.design.vehicle);
  assert.equal(shelves[family.token][0].play,"world","remixing leaves the original untouched");
  await click("#studioClose");
  await at("child/kid2");
  await wait("#chName:text('No login')");
  assert.equal(await loc("#chStudio").isVisible(),false);
  await at("child/kid1");
  await click("#chStudio");
  await wait("#studioMessage");
  assert.deepEqual(calls.at(-1),{action:"list",cid:"kid1",recipient:childLogin.studioRecipient});
  assert.ok(!(await loc("#studioDialog").innerText()).includes("SecretFirstname"));
  assert.equal(await loc("[data-studio-remove]").count(),0);
  await page.setViewportSize({width:320,height:568});
  await fits();
  await screenshot("mobile");
  retry=true;
  await fill("Dinosaurs on a rocket. Use the R sound.");
  await click("#studioCreate");
  await wait("#studioError:text('Please try again.')");
  assert.equal(calls.at(-1).brief.sound,"S","an active plan takes precedence over the chat sound");
  await click("#studioCreate");
  await wait("#studioNext");
  await fits();
  await screenshot("mobile-review");
  delay=true;
  await fill("Make it silly.");
  await click("#studioCreate");
  await wait("#studioCreate:disabled");
  await click("#studioClose");
  active=false;
  validLogin.studioHasActivities=true;
  childLogin.studioHasActivities=true;
  await at("child/kid1");
  await page.reload();
  await wait("#chName:text('Test sibling')");
  assert.equal(await loc("#chStudio").isVisible(),true,"a clinician without creation access can still manage a shared shelf");
  assert.equal(await loc("#chStudio").innerText(),"Family shelf");
  await click("#chStudio");
  await wait("#studioShelfEmpty");
  assert.equal(await loc("#studioEdit,#studioMessage,#studioImagine,#studioFromScratch").count(),0,"a stale positive list response cannot promote a shelf-only session");
  assert.deepEqual(calls.at(-1),{action:"list",cid:"kid1",recipient:childLogin.studioRecipient});
  await click("#studioClose");
  canCreate=false;
  await at("caseload");
  await wait("#invList [data-login=FAMILYTOKEN2]");
  assert.equal(await loc("#clCopilot").isVisible(),false);
  assert.equal(await loc("#invList [data-studio]").innerText(),"Family shelf");
  await click("#invList [data-studio]");
  await wait("[data-studio-remove]");
  assert.ok(release);
  release();
  assert.equal(await loc("#studioMessage").count(),0,"creation stays off without clinician premium");
  await click("[data-studio-remove]");
  assert.equal(calls.at(-1).action,"list","removal needs confirmation");
  await click("#studioConfirmRemove");
  await wait("#studioShelfEmpty");
  assert.deepEqual(calls.at(-1),{action:"remove",id:"draft-1",inv:family.token,recipient:validLogin.studioRecipient});
  await page.keyboard.press("Escape");
  assert.equal(await loc("#studioDialog").count(),0);
  active=true;
  delete validLogin.studioHasActivities;
  delete childLogin.studioHasActivities;
  await page.reload();
  await wait("#invList [data-login=FAMILYTOKEN2]");
  await click("#addFamilyTop");
  await click("#famGo");
  await click("#famStudio");
  await wait("#studioShelfEmpty");
  assert.deepEqual(calls.at(-1),{action:"list",inv:family.token,recipient:validLogin.studioRecipient});
  assert.ok(!JSON.stringify(calls).includes("test-only"));
  await click("#studioClose");
  assert.ok(await loc("#famPass").isVisible(),"the one-time login stays available when returning from Studio");
  await page.keyboard.press("Escape");
  await at("caseload");
  await click("#invList [data-login=NOTALOGIN123]");
  await click("#invList .kid:has([data-login=NOTALOGIN123]) [data-studio]");
  await wait("#studioShelfEmpty");
  assert.deepEqual(calls.at(-1),{action:"list",inv:"NOTALOGIN123",recipient:"C".repeat(43)});
  assert.ok(!JSON.stringify(calls).match(/otter1234|otter1111|comet5500|test-only/));
  await click("#studioClose");

  // A full guided draft uses the same production parser and illustrated
  // activity as native. This also checks the keyboard-only demo adapter.
  const beforePreview = calls.length;
  await page.setViewportSize({width:1024,height:768});
  await page.evaluate(async () => {
    const catalog = await fetch("/studio-catalog.json").then(r=>r.json());
    const art = await fetch("/studio-art.json").then(r=>r.json());
    window.SonaStudio.open({inv:"DEMO",label:"Sample",username:"fox1289",sounds:["R"]},{
      catalog,art,
      request: async body => {
        if (body.action==="list") return {ok:true,canCreate:true,activities:[]};
        if (body.action!=="create") throw Error("Unexpected preview write");
        window.lastStudioBrief=JSON.parse(JSON.stringify(body.brief));
        const activity = window.SonaBrief.guided(body.brief,catalog,"d64d659b-afa7-4de4-910a-f90e04c42977");
        return {ok:true,source:"guided",activity,draft:"local-only"};
      }
    });
  });
  await fill("Can you make it playful?");
  await page.keyboard.press("Enter");
  await wait("#studioError:text('favorite interest')");
  await fill("A book about lightning, a little fox, and a rocket. Use R words.");
  await page.keyboard.press("Enter");
  await wait("#studioNext");
  assert.equal(await loc(".ss-review .ss-word").count(),1);
  for (const width of [320,375,390,760,761,768,900,1024,1440]) {
    await page.setViewportSize({width,height:800});
    await fits();
  }
  await screenshot("guided");
  for (let i=1;i<10;i++) {
    assert.equal(await loc("#studioPublish").count(),0);
    await click("#studioNext");
  }
  assert.match(await loc(".ss-review .ss-instruction").innerText(),/Second path/);
  assert.equal(await loc("#studioPublish").count(),1,"sharing waits for both endings");

  await fill("An adventure world with four stops for dinosaurs and space.");
  await loc("#studioMode").selectOption("world");
  await click("#studioCustomize summary");
  for(const [id,value] of [["Vehicle","plane"],["Mission","rescue"],["Difficulty","easy"],["Palette","mint"],["Hero","panda"]]) {
    await loc("#studio"+id).selectOption(value);
  }
  for (const [i,engine] of ["cook","sail","band","skate"].entries()) {
    await loc("#studioEngine"+(i+1)).selectOption(engine);
  }
  assert.equal(await loc("#studioRuleReward").count(),1,"world rules are editable");
  await loc("#studioRuleGoal").selectOption("3");
  await loc("#studioRuleReward").selectOption("shell");
  assert.ok(await loc("#studioRuleObstacle").isDisabled());
  assert.equal(await loc("#studioRuleGoal option[value='5']").count(),0);
  await fits();
  await click("#studioCreate");
  await wait(".ss-route li[aria-current=step]");
  assert.equal(await page.evaluate(()=>window.lastStudioBrief.rules.goal),3);
  assert.equal(await page.evaluate(()=>window.lastStudioBrief.rules.reward),"shell");
  assert.match(await loc(".ss-review .ss-level").innerText(),/shell/i);
  const labels = () => loc(".ss-review .ss-route li").allTextContents();
  assert.deepEqual(await labels(),["Chef’s kitchen","Sailing","Band practice","Skate park"]);
  assert.equal(await loc(".ss-review svg").getAttribute("data-picture"),"pizza");
  assert.ok((await loc(".ss-review .ss-guide").getAttribute("src")).includes("panda"));
  assert.ok((await loc(".ss-review .ss-eyebrow").innerText()).toLowerCase().includes("rescue"));
  await screenshot("world");
  await click("#studioNext");
  assert.equal(await loc(".ss-route li[aria-current=step]").textContent(),"Sailing");
  assert.equal(await loc(".ss-review svg").getAttribute("data-picture"),"boat");
  for (const width of [320,375,390,760,761,768,900,1024,1440]) {
    await page.setViewportSize({width,height:800});
    await fits();
    if(width===390) await screenshot("world-phone");
  }
  await fill("Make it a little sillier");
  await click("#studioCreate");
  await wait(".ss-review .ss-level");
  assert.equal(await page.evaluate(()=>window.lastStudioBrief.rules.reward),"shell","settings survive revisions");
  const beforeReset=await page.evaluate(()=>window.lastStudioBrief);
  await fill("Reset rules");
  await click("#studioCreate");
  await wait(".ss-review .ss-level");
  const afterReset=await page.evaluate(()=>window.lastStudioBrief);
  assert.equal(afterReset.rules,undefined);
  assert.deepEqual(afterReset.engines,beforeReset.engines,"resetting rules preserves the chosen game order");
  assert.deepEqual(afterReset.design,beforeReset.design,"resetting rules preserves the guide, difficulty and world design");
  await fill("Collect shells. Three rounds with no obstacles.");
  await click("#studioCreate");
  await wait(".ss-review .ss-level");
  assert.equal(await page.evaluate(()=>window.lastStudioBrief.rules.reward),"shell");
  for(const mode of ["color","build","trail","race","world","sequence","match","find"]) {
    await loc("#studioMode").selectOption(mode);
    assert.equal(await loc("#studioMode").inputValue(),mode);
  }
  await loc("#studioMode").selectOption("color");
  await click("#studioCreate");
  await wait(".ss-review [data-mode=color]");
  assert.equal(await page.evaluate(()=>window.lastStudioBrief.rules),undefined,"album omits world rules");
  await screenshot("coloring");
  await fits();
  await page.keyboard.press("Escape");
  assert.equal(calls.length,beforePreview,"standalone previews only use the local adapter");
  assert.deepEqual(errors,[]);
  console.log("PASS Studio dashboard. Flag, pending and linked accounts, private drafting, staged review, retry, sharing, removal, mobile layout, and household isolation.");
} finally { await browser.close(); }
