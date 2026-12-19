// First dashboard load after the email link or code. All data is synthetic.
import { strict as assert } from "node:assert";
import { existsSync } from "node:fs";
import { chromium, ROOT, launchOpts } from "./_env.mjs";
const origin = "https://app.speaksona.com";
const browser = await chromium.launch(launchOpts());
const user = "slpotter2784", email = "test@clinic.invalid", password = "4gkf8mnr";
async function open(width, { known=false, fail=false, guest=false, app=false, profile=false }={}) {
  const ctx = await browser.newContext({viewport:{width,height:width===320?568:848}, ...(app ? {userAgent:"iPhone SonaSLPApp/1"} : {})});
  await ctx.addInitScript(() => {
    localStorage.setItem("sona.moved.v1","1");
    Object.defineProperty(navigator,"clipboard",{value:{writeText:async text=>{window.copied=text;}}});
  });
  const page = await ctx.newPage(), writes=[], errors=[];
  page.setDefaultTimeout(4500);
  page.on("pageerror",e=>errors.push(e.message));
  await ctx.route("**/*", async route=>{
    const req=route.request(), u=new URL(req.url()), p=u.pathname;
    if(u.origin!==origin)return route.abort();
    if(!p.startsWith("/api/")){
      const file=ROOT+(p==="/slps"?"/slp.html":p);
      if(p==="/slp-login"||p==="/slp-login.html") return route.fulfill({contentType:"text/html",body:"<title>Sign in</title>"});
      return existsSync(file)?route.fulfill({path:file}):route.abort();
    }
    const json=(json,status=200)=>route.fulfill({json,status});
    if(req.method()==="POST")writes.push([p,req.postDataJSON()]);
    if(p==="/api/slp/auth/me")return json(guest?{ok:false,quick:true,games:[]}:{ok:true,email,appLogin:known?user:null,code:profile?"clinic1":"",name:profile?"Test":"",clinic:""});
    if(p==="/api/slp/plan")return json({ok:true,self:{active:true},dashboard:{open:true}});
    if(p==="/api/slp")return json({ok:true,configured:true,kids:[],invites:[]});
    if(p==="/api/slp/personal-login"){
      if(fail===401)return json({ok:false,error:"Sign in to your dashboard again to get your app login."},401);
      if(fail){fail=false;return json({ok:false,error:"Try again shortly."},503);}
      const b=req.postDataJSON();
      if(known&&b.action!=="reset")return json({ok:true,user});
      known=true;
      return json({ok:true,user,password:b.action==="reset"?"s6ab4mjq":password});
    }
    return json({ok:false});
  });
  await page.goto(origin+"/slps");
  return { page,writes,async close(){await ctx.close();assert.deepEqual(errors,[]);} };
}
try{
  for(const width of [320,390,1280]){
    const {page,writes,close}=await open(width,{profile:width===1280});
    await page.waitForSelector("#appLoginDialog[open] #myAppPass");
    assert.deepEqual(writes,[["/api/slp/personal-login",{action:"ensure",email}]]);
    assert.equal(await page.textContent("#myAppUser"),user);
    assert.equal(await page.textContent("#myAppPass"),password);
    assert.equal(await page.getAttribute("#myAppDownload","href"),"https://apps.apple.com/us/app/sona-speech/id6785755867");
    assert.equal(await page.getAttribute("#myAppDownload","target"),"_blank");
    assert.ok(await page.evaluate(()=> {
      const dialog=document.querySelector("#appLoginDialog");
      return dialog.scrollWidth<=dialog.clientWidth+1 && dialog.getBoundingClientRect().width<=innerWidth &&
        dialog.getBoundingClientRect().height<=innerHeight && document.body.scrollWidth<=innerWidth;
    }));
    assert.ok(await page.evaluate(p=>![location.href,JSON.stringify(localStorage),JSON.stringify(sessionStorage)].some(v=>v.includes(p)),password));
    await page.click("#myAppCopyUser");
    assert.equal(await page.evaluate(()=>window.copied),user);
    await page.click("#myAppCopyPass");
    assert.equal(await page.evaluate(()=>window.copied),password);
    await page.click("#myAppDone");
    assert.equal(await page.textContent("#myAppPass"),"");
    await page.reload();
    await page.waitForSelector("#myAppOpen");
    assert.equal(writes.length,1);
    assert.ok(!await page.locator("#appLoginDialog").isVisible());
    await page.click("#myAppOpen");
    assert.equal(await page.textContent("#myAppUser"),user);
    assert.ok(!await page.locator("#myAppPass").isVisible());
    page.once("dialog",d=>d.dismiss());
    await page.click("#myAppReset");
    assert.equal(writes.length,1);
    page.once("dialog",d=>d.accept());
    await page.click("#myAppReset");
    await page.waitForSelector("#myAppPass:visible");
    assert.deepEqual(writes[1],["/api/slp/personal-login",{action:"reset",email,user}]);
    assert.equal(await page.textContent("#myAppPass"),"s6ab4mjq");
    await page.keyboard.press("Escape");
    await page.waitForFunction(()=>!document.getElementById("myAppPass").textContent);
    await close();
    console.log("PASS automatic credentials, copy, download, dismiss, no repeat, confirmed reset at "+width);
  }
  {
    const {page,writes,close}=await open(390,{fail:true});
    await page.click("#myAppRetry");
    await page.waitForSelector("#myAppPass:visible");
    assert.equal(writes.length,2);
    assert.equal(await page.textContent("#myAppPass"),password);
    await close();
    console.log("PASS a failed first request offers a retry");
  }
  {
    const {page,writes,close}=await open(390,{fail:401});
    await page.waitForSelector("#myAppError:visible");
    assert.match(await page.textContent("#myAppError"),/Sign in/);
    assert.equal(await page.getAttribute("#myAppSignIn","href"),"/slp-login?verify=1");
    assert.equal(writes.length,1);
    await close();
    console.log("PASS stale sessions require a new sign-in");
  }
  {
    const {page,writes,close}=await open(390,{app:true});
    await page.waitForSelector("#myAppPass:visible");
    assert.equal(writes.length,1);
    await close();
    console.log("PASS verified clinician app also gets credentials");
  }
  {
    const {page,writes,close}=await open(390,{guest:true});
    await page.waitForFunction(()=>location.pathname.includes("slp-login")||document.documentElement.classList.contains("slp-quick"));
    assert.equal(writes.length,0);
    assert.ok(!await page.locator("#appLoginDialog").isVisible());
    await close();
    console.log("PASS no credentials or writes before verification");
  }
} finally { await browser.close(); }
