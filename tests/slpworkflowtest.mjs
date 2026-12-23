// Local synthetic UI checks for the SLP workflow additions. Never contacts Sona.
import { createServer } from 'node:http';
import { readFileSync, existsSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { chromium, ROOT, launchOpts } from './_env.mjs';
const project = ROOT.replace(/\/public$/, '');
const source = readFileSync(project+'/tests/slptest.mjs','utf8');
const fixtureCode = source.slice(source.indexOf('const day ='),source.indexOf('// ── mock API:'));
const fixture = () => runInNewContext(fixtureCode+'\nfixture();',{Date});
const htmlPath = process.env.SLP_HTML || ROOT+'/slp.html';
const port = 8187;
const account = {ok:true,email:'rachel@example.com',code:'rachel-k4',familyKey:'ABCD2345',name:'Rachel K',clinic:'Bright Steps',onboarded:true};
const mime = {html:'text/html',js:'text/javascript',css:'text/css',svg:'image/svg+xml',png:'image/png',webp:'image/webp',woff2:'font/woff2'};
let data=fixture(), posts=[], reads=[], failHw=false, failFeedback=false, delayHw=0, nextHw=0;
let hasFamilyCode=true;
const server = createServer((req,res)=>{
  const url=new URL(req.url,'http://localhost'); let body='';
  req.on('data',c=>body+=c);req.on('end',()=>{
    let payload={};try{payload=JSON.parse(body||'{}');}catch{}
    const json=(value,status=200)=>{res.writeHead(status,{'content-type':'application/json','cache-control':'no-store'});res.end(JSON.stringify(value));};
    if(url.pathname.startsWith('/api/')){
      if(req.method==='GET')reads.push(url.pathname);else posts.push({path:url.pathname,body:payload});
      if(url.pathname==='/api/slp/auth/me'||url.pathname==='/api/slp/account')return json(hasFamilyCode ? account : {...account,code:'',onboarded:false});
      if(url.pathname==='/api/slp')return json({ok:true,configured:true,kids:data.kids,invites:data.invites});
      if(url.pathname==='/api/slp/homework'){
        if(req.method==='GET')return json({ok:true,items:data.kids.map(k=>({childId:k.childId,...k.hw}))});
        const respond=()=>{
          if(failHw)return json({ok:false,error:'Synthetic assignment failure'},503);
          const kid=data.kids.find(k=>k.childId===payload.childId);
          if(!kid)return json({ok:false,error:'Child not found'},404);
          kid.hw={status:'active',hw:{...payload.hw,id:'check'+(++nextHw),by:account.name},days:{}};
          return json({ok:true,hw:kid.hw.hw,aboveNorm:[]});
        };
        if(delayHw)return setTimeout(respond,delayHw);return respond();
      }
      if(url.pathname==='/api/slp/feedback')return failFeedback?json({ok:false,error:'Synthetic feedback failure'},503):json({ok:true,received:true,replyEmail:account.email});
      return json({ok:true});
    }
    const path=url.pathname==='/slp.html'?htmlPath:ROOT+url.pathname;
    if(!existsSync(path)){res.writeHead(404);return res.end();}
    res.writeHead(200,{'content-type':mime[path.split('.').pop()]||'application/octet-stream'});res.end(readFileSync(path));
  });
});
await new Promise(resolve=>server.listen(port,'127.0.0.1',resolve));
const browser=await chromium.launch(launchOpts());
let checks=0,failures=0;
function ok(name,result,detail=''){checks++;if(!result)failures++;console.log((result?'PASS ':'FAIL ')+name+(!result&&detail?' :: '+detail:''));}
const visible=async(pg,selector)=>await pg.locator(selector).count()>0&&await pg.locator(selector).first().isVisible();
const exists=async(pg,selector)=>await pg.locator(selector).count()>0;
const writes=path=>posts.filter(p=>!path||p.path===path);
function reset(){data=fixture();posts=[];reads=[];failHw=false;failFeedback=false;delayHw=0;hasFamilyCode=true;}
async function open(hash='#today',width=1440){
  const ctx=await browser.newContext({viewport:{width,height:1000}}),pg=await ctx.newPage(),errors=[];
  pg.setDefaultTimeout(2200);pg.on('pageerror',e=>errors.push(e.message));
  await pg.addInitScript(()=>{window.__copied=[];Object.defineProperty(navigator,'clipboard',{value:{writeText:s=>(window.__copied.push(s),Promise.resolve())}});window.confirm=()=>true;});
  await pg.goto('http://127.0.0.1:'+port+'/slp.html'+hash);await pg.waitForFunction(()=>document.getElementById('sidebarName').textContent==='Rachel K');await pg.waitForTimeout(100);
  return {ctx,pg,errors};
}
async function section(name,fn){reset();try{await fn();}catch(e){ok(name+' completes',false,e.message.slice(0,220));}}
async function go(pg,hash){await pg.evaluate(hash=>location.hash=hash,hash);await pg.waitForTimeout(100);}
const text=async(pg,selector)=>await exists(pg,selector)?await pg.locator(selector).textContent():'';
const date=n=>{const d=new Date();d.setDate(d.getDate()+n);return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');};
try {
  await section('A clinician can return to an edited note during a caseload review',async()=>{
    const {ctx,pg}=await open('#child/c1');
    const edited='Family asked to review the current home plan at our next visit.';
    try {
      const generated=await pg.locator('#chNote').inputValue();
      await pg.locator('#chNote').fill(edited);
      await go(pg,'#child/c2');
      ok('another family has its own note',!(await pg.locator('#chNote').inputValue()).includes(edited));
      await go(pg,'#caseload');
      await pg.locator('#clTable [data-note="c1"]').click();
      ok('caseload copies the clinician’s edits',await pg.evaluate(()=>window.__copied.at(-1))===edited);
      await go(pg,'#child/c1');
      ok('the edit is still there after returning to the child',await pg.locator('#chNote').inputValue()===edited);
      if(await exists(pg,'#chNoteReset')){
        await pg.locator('#chNoteReset').click();
        ok('reset restores the generated snapshot',await pg.locator('#chNote').inputValue()===generated);
        ok('reset is hidden when there is no draft',!await visible(pg,'#chNoteReset'));
      } else ok('clinician can explicitly restore the generated snapshot',false);
      await pg.locator('#chNote').fill(edited);
      await pg.reload();
      await pg.locator('#page-child.active #chName').getByText('Mia',{exact:false}).waitFor();
      ok('edits expire on reload',await pg.locator('#chNote').inputValue()===generated);
      ok('the private note is never posted',!posts.some(p=>JSON.stringify(p.body).includes(edited)));
    } finally {await ctx.close();}
  });
  // SLPCLEAN1 (17 Nov 2026): the homework draft and Plan sessions are gone;
  // SLPPRO1 (the same evening): so is Plan activities, which replaced them.
  // tests/sessiongamestest.mjs plays Session games, which replaced it.
  // NO CALLS (Travis, 30 Sep 2026: "I don't want request to call to be an
  // option"; Rachel doesn't take phone calls): Talk to Rachel is feedback only.
  await section('Feedback, and no call request',async()=>{
    const {ctx,pg}=await open('#feedback');
    ok('there is no call mode, call form or call link',!await exists(pg,'#fbModeCall')&&!await exists(pg,'#callFields')&&!await exists(pg,'#callAvailability')&&!await exists(pg,'#rachelCall'));
    const intro=await text(pg,'#page-feedback');
    // 29 Sep 2026: Travis reversed "no fellowship in copy" — her name now carries "MS, CF-SLP"; never CCC or "certified".
    ok('feedback introduces Rachel with her current product credential',/Rachel/.test(intro)&&/pediatric speech-language pathologist in (?:my|her) clinical fellowship/i.test(intro)&&/Rachel, MS, CF-SLP/.test(intro)&&!/\bCCC\b|certified|fully licen[sc]ed/i.test(intro),intro);
    ok('…and never offers a call',!/\bcall\b/i.test(intro),intro.match(/.{0,40}\bcall\b.{0,40}/i));
    await pg.locator('#fbTopic').selectOption('dashboard');await pg.locator('#fbText').fill('The child switcher is useful.');await pg.locator('#fbSend').click();await pg.waitForTimeout(100);
    const fb=writes('/api/slp/feedback').at(-1);
    ok('feedback sends selected scope and supplied text, and nothing about a call',fb?.body.kind==='feedback'&&fb.body.category==='dashboard'&&fb.body.text==='The child switcher is useful.'&&!('availability' in fb.body)&&!('timezone' in fb.body),JSON.stringify(fb));
    ok('feedback success says it was received',await visible(pg,'#fbSuccess')&&/received/i.test(await text(pg,'#fbSuccess')));
    ok('reply email is the signed-in account, not a required duplicate field',/rachel@example.com/.test(await text(pg,'#page-feedback')));
    await ctx.close();
  });
  await section('Feedback failure preserves draft',async()=>{
    failFeedback=true;const {ctx,pg}=await open('#feedback');
    await pg.locator('#fbText').fill('Keep this draft after a send failure');await pg.locator('#fbSend').click();await pg.waitForTimeout(100);
    ok('failed request retains the message',await pg.locator('#fbText').inputValue()==='Keep this draft after a send failure');
    ok('failed request permits retry without showing success',!await pg.locator('#fbSend').isDisabled()&&!await visible(pg,'#fbSuccess'));
    await ctx.close();
  });
  await section('Quick homework current plan',async()=>{
    const {ctx,pg}=await open('#child/c1/homework');
    ok('homework deep link opens quick assignment',await visible(pg,'#quickHomework'));
    if(!await exists(pg,'#quickAssign')){await ctx.close();return;}
    const preview=await text(pg,'#quickPreview');
    ok('quick preview carries existing sound and position',/R/.test(preview)&&/middle/i.test(preview),preview);
    ok('quick assignment starts today and discloses replacement',/replace|replaces|replacing/i.test(await text(pg,'#quickHomework')));
    ok('above-age norm flag is visible before assigning',await visible(pg,'#quickNorm')&&/R/.test(await text(pg,'#quickNorm')));
    delayHw=250;
    await pg.evaluate(()=>{document.getElementById('quickAssign').click();document.getElementById('quickAssign').click();});await pg.waitForTimeout(50);
    ok('repeated click while saving produces only one assignment',writes('/api/slp/homework').length===1,JSON.stringify(writes('/api/slp/homework')));
    await pg.waitForTimeout(400);
    const payload=writes('/api/slp/homework')[0]?.body;
    ok('quick send preserves selected target, position, note and reps',payload?.childId==='c1'&&payload.hw.sounds.join()==='R'&&payload.hw.pos==='m'&&payload.hw.repsPerDay===20&&payload.hw.note==='Two minutes after breakfast is plenty.',JSON.stringify(payload));
    ok('quick send gives 14 inclusive days from today',payload?.hw.start===date(0)&&payload.hw.due===date(13),JSON.stringify(payload?.hw));
    ok('quick send does not resend the old assignment id',!payload?.hw.id,JSON.stringify(payload?.hw));
    await ctx.close();
  });
  await section('Quick homework previous plan and no target',async()=>{
    const {ctx,pg}=await open('#child/c2/homework');
    if(!await exists(pg,'#quickAssign')){ok('quick assignment controls exist',false);await ctx.close();return;}
    await pg.locator('#quickNote').fill('Please practice when it works for your family.');await pg.locator('#quickAssign').click();await pg.waitForTimeout(200);
    const payload=writes('/api/slp/homework').at(-1)?.body;
    ok('repeat preserves clinician word list and position',payload?.hw.sounds.join()==='K'&&payload.hw.pos==='i'&&JSON.stringify(payload.hw.words)==='["cat","key","kite"]',JSON.stringify(payload));
    ok('quick note is included in homework sent to family',payload?.hw.note==='Please practice when it works for your family.');
    await go(pg,'#child/c6/homework');
    ok('child with no known target cannot receive invented homework',await pg.locator('#quickAssign').isDisabled());
    const before=writes('/api/slp/homework').length;await pg.locator('#quickCustomize').click();
    ok('targetless child can explicitly choose homework in composer',await visible(pg,'#composer')&&writes('/api/slp/homework').length===before);
    await ctx.close();
  });
  await section('Personalization follows just the selected child',async()=>{
    const hw=data.kids[0].hw.hw;
    hw.repsPerDay=18;
    hw.interests=['music','space'];
    const {ctx,pg}=await open('#child/c1/homework');
    try {
      ok('quick preview names only the assigned interests',/Music, Space/.test(await text(pg,'#quickPreview')));
      await pg.locator('#quickCustomize').click();
      ok('custom editing keeps an existing non-preset daily goal',await pg.locator('#hwReps').inputValue()==='18');
      ok('custom editing preserves the selected interests',await pg.locator('#hwInterests button[aria-pressed="true"]').allTextContents().then(xs=>xs.join()==='Music,Space'));
      await pg.locator('#hwSave').click();await pg.waitForTimeout(150);
      const saved=writes('/api/slp/homework').at(-1)?.body;
      ok('custom send carries the same goal and interests',saved?.hw.repsPerDay===18&&saved.hw.interests?.join()==='music,space');
      await go(pg,'#child/c2/homework');await pg.locator('#quickCustomize').click();
      ok('a different child starts with their own choices',await pg.locator('#hwInterests button[aria-pressed="true"]').count()===0);
    } finally { await ctx.close(); }
  });
  await section('Interest-only homework does not invent a target or a goal',async()=>{
    const {ctx,pg}=await open('#child/c6/homework');
    try {
      await pg.locator('#quickCustomize').click();
      await pg.locator('#hwInterests').getByRole('button',{name:'Animals'}).click();
      await pg.locator('#hwSave').click();
      await pg.waitForTimeout(150);
      const hw=writes('/api/slp/homework').at(-1)?.body.hw;
      ok('interest-only request leaves sounds, position and daily goal to the family',hw?.useFamilySounds===true&&hw.sounds.length===0&&hw.pos===''&&hw.repsPerDay===0&&hw.interests.join()==='animals');
      await go(pg,'#child/c6');
      const panel=await text(pg,'#chHw');
      ok('overview names the family goal and skips attainment for an unassigned goal',/family.s goal/i.test(panel)&&/Animals/.test(panel)&&!/0 a day|Hit the daily target/i.test(panel));
      await go(pg,'#child/c6/homework');await pg.locator('#quickAssign').click();await pg.waitForTimeout(100);
      const repeated=writes('/api/slp/homework').at(-1)?.body.hw;
      ok('quick repeat preserves family-selected sounds and goal',repeated?.useFamilySounds&&repeated.repsPerDay===0&&repeated.sounds.length===0&&repeated.interests.join()==='animals');
    } finally { await ctx.close(); }
  });
  await section('Future and interest-only plans report only what happened', async()=>{
    data.kids[0].hw.status='scheduled';data.kids[0].hw.hw.start=date(4);data.kids[0].hw.hw.due=date(10);
    data.kids[1].hw.status='ended';Object.assign(data.kids[1].hw.hw,{sounds:[],interests:['animals'],useFamilySounds:true,repsPerDay:0,pos:''});
    const {ctx,pg}=await open('#child/c1');
    try{
      ok('a scheduled plan shows its status and offers a change before it starts',/scheduled/i.test(await text(pg,'#chHwPill'))&&!/Hit the daily target/.test(await text(pg,'#chHw'))&&await visible(pg,'#hwEndBtn'));
      await go(pg,'#child/c2');
      const summary=await text(pg,'#chHw');
      ok('an ended interest-only plan has no invented target or missed-goal count',/ended/i.test(await text(pg,'#chHwPill'))&&/Family’s sounds.*Family’s goal.*Animals/.test(summary)&&!/Hit the daily target|0 a day/i.test(summary)&&!/target \(0/.test(await pg.locator('#chNote').inputValue()));
    }finally{await ctx.close();}
  });
  await section('Bulk partial retry only sends unfinished children', async()=>{
    const {ctx,pg}=await open('#caseload');
    const sent=[];let reject=true;
    await pg.route('**/api/slp/homework',async route=>{
      const body=route.request().postDataJSON();
      sent.push(body.childId);
      const fail=reject&&body.childId==='c2';
      await route.fulfill({json:fail?{ok:false,error:'Temporary save failure'}:{ok:true,hw:body.hw}});
    });
    try{
      for(const id of ['c1','c2'])await pg.locator('[data-sel="'+id+'"]').check();
      await pg.locator('#clBulk').click();
      await pg.locator('#hwSounds button').first().click();
      await pg.locator('#hwSave').click();await pg.waitForFunction(()=>!document.getElementById('hwSave').disabled);
      ok('batch status names the family whose assignment failed',/Leo/.test(await text(pg,'#hwErr')));
      reject=false;await pg.locator('#hwSave').click();await pg.waitForTimeout(130);
      ok('retry leaves the successful assignment and its progress untouched',sent.join()==='c1,c2,c2',sent.join());
    }finally{await ctx.close();}
  });
  await section('Session planning starts with this child’s interests',async()=>{
    data.kids[0].hw.hw.interests=['space','music'];
    const {ctx,pg}=await open('#play');const sent=[];
    await pg.route('**/api/slp/games/pick',async r=>{sent.push(r.request().postDataJSON());await r.fulfill({json:{ok:false,error:'Temporary error'},status:503});});
    try{
      await pg.locator('#playFrom').selectOption('c1');
      ok('session activities use the selected child’s assigned interests',await pg.locator('#playLoves').inputValue()==='Space, Music');
      await pg.locator('#playLoves').fill('mia likes music');await pg.locator('#playGo').click();await pg.waitForTimeout(80);
      ok('a known child name is kept out of the suggestions request regardless of case',sent.length===0);
      await pg.locator('#playFrom').selectOption('c2');
      ok('another client does not inherit the previous interest text',await pg.locator('#playLoves').inputValue()==='');
    }finally{await ctx.close();}
  });
  await section('Late password response stays with the right family',async()=>{
    data.kids[0].login={user:'family-first'};
    data.kids[1].login={user:'family-second'};
    const {ctx,pg}=await open('#child/c1');
    let pending;
    await pg.route('**/api/slp/login',route=>{pending=route;});
    try{
      await pg.locator('#chLoginNew').click();
      await pg.locator('#chJump').selectOption('c2');
      await pg.waitForFunction(()=>location.hash==='#child/c2/overview'&&document.getElementById('chLoginLine').textContent.includes('family-second'));
      await pending.fulfill({json:{ok:true,user:'family-first',password:'fixture-only-password'}});
      await pg.waitForTimeout(100);
      ok('switching clients cannot show the previous family’s one-time password',!await visible(pg,'#chLoginOut')&&!/fixture-only-password/.test(await text(pg,'#chLoginOut')));
    }finally{await ctx.close();}
  });
  await section('Failed invite cancellation offers a retry',async()=>{
    const {ctx,pg}=await open('#caseload');
    await pg.route('**/api/slp/invite',r=>r.fulfill({status:503,json:{ok:false,error:'Could not cancel. Try again.'}}));
    try{
      const cancel=pg.locator('#invList [data-del]').first();await cancel.click();await pg.waitForTimeout(100);
      ok('cancel failure keeps the invite and explains how to retry',!await cancel.isDisabled()&&/could not cancel/i.test(await text(pg,'#toast')));
    }finally{await ctx.close();}
  });
  await section('Assignment failure preserves draft',async()=>{
    failHw=true;const {ctx,pg}=await open('#child/c2/homework');
    if(!await exists(pg,'#quickAssign')){ok('quick controls available for failure check',false);await ctx.close();return;}
    await pg.locator('#quickNote').fill('Keep my note on retry');await pg.locator('#quickAssign').click();await pg.waitForTimeout(150);
    ok('failed homework request retains note and enables retry',await pg.locator('#quickNote').inputValue()==='Keep my note on retry'&&!await pg.locator('#quickAssign').isDisabled());
    ok('failed homework request shows an error',await visible(pg,'#quickErr')&&/fail|couldn|try|error/i.test(await text(pg,'#quickErr')),await text(pg,'#quickErr'));
    await ctx.close();
  });
  await section('Child navigation and Session games',async()=>{
    const {ctx,pg,errors}=await open('#child/c1/homework');
    ok('the homework tab has a deep link',await visible(pg,'#quickHomework'));
    await pg.locator('#chJump').selectOption('c2');await pg.waitForTimeout(100);
    ok('child jump keeps the homework tab',await pg.evaluate(()=>location.hash)==='#child/c2/homework'&&await visible(pg,'#quickHomework'));
    const forward=await pg.locator('#chNext').isDisabled()?'#chPrev':'#chNext';
    const backward=forward==='#chPrev'?'#chNext':'#chPrev';
    await pg.locator(forward).click();await pg.waitForTimeout(100);
    ok('an adjacent child keeps the current workspace view',/^#child\/(?!c2\/)[^/]+\/homework$/.test(await pg.evaluate(()=>location.hash)),await pg.evaluate(()=>location.hash));
    await pg.locator(backward).click();await pg.waitForTimeout(100);
    ok('the opposite arrow comes back on the homework tab',await pg.evaluate(()=>location.hash)==='#child/c2/homework');
    ok('the child page has no Next session tab any more',!await exists(pg,'[data-child-view="plan"]')&&!await exists(pg,'#sessionPlanner'));
    await go(pg,'#child/c1');
    await pg.locator('#chPlanBtn').click();await pg.waitForTimeout(150);
    const form=()=>pg.evaluate(()=>({hash:location.hash,s:document.getElementById('playSound').value,p:document.getElementById('playPos').value,a:document.getElementById('playAge').value,l:document.getElementById('playLoves').value}));
    const box=await form();
    ok('Session games on a child page chooses their sound, position and age, never their name',box.hash==='#play'&&box.s==='R'&&box.p==='m'&&box.a==='5-6'&&box.l==='',box);
    await go(pg,'#child/c3/plan');
    const old=await form();
    ok('an old Next session address opens Session games for that child',old.hash==='#play'&&old.s==='TH'&&old.p==='mix'&&old.a==='7-8'&&old.l==='',old);
    ok('moving around and choosing a child sends nothing',posts.length===0,JSON.stringify(posts));
    ok('navigation has no runtime errors',errors.length===0,errors.join('; '));await ctx.close();
  });
  for(const width of [390,320])await section('Mobile '+width,async()=>{
    const {ctx,pg,errors}=await open('#feedback',width);
    for(const [hash,selector] of [['#feedback','#page-feedback'],['#child/c1/homework','#quickHomework'],['#play','#page-play'],['#settings','#page-settings']]){
      await go(pg,hash);ok(hash+' visible at '+width,await visible(pg,selector));
      const dims=await pg.evaluate(()=>({width:document.documentElement.clientWidth,scroll:document.documentElement.scrollWidth,body:document.body.scrollWidth}));
      ok(hash+' fits viewport at '+width,dims.scroll<=dims.width+1&&dims.body<=dims.width+1,JSON.stringify(dims));
    }
    ok('mobile pages have no runtime errors at '+width,errors.length===0,errors.join('; '));await ctx.close();
  });
} finally { await browser.close();await new Promise(resolve=>server.close(resolve)); }
console.log(JSON.stringify({checks,failures,htmlPath}));process.exitCode=failures?1:0;
