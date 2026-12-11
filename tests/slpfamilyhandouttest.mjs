// Only synthetic families are served. No listener or real account is needed.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { chromium, launchOpts, ROOT } from './_env.mjs';

const dashboard = readFileSync(process.env.SLP_HTML || ROOT + '/slp.html', 'utf8');
const core = readFileSync(ROOT + '/sona.js', 'utf8');
const account = {ok:true, code:'demo', name:'Demo clinician', familyKey:'TEST-ONLY'};
const date = offset => {
  const d = new Date();
  d.setDate(d.getDate() + offset);
  return [d.getFullYear(), String(d.getMonth()+1).padStart(2,'0'), String(d.getDate()).padStart(2,'0')].join('-');
};
const saved = {id:'hw-one', title:'Breakfast practice', sounds:['R'], pos:'i', repsPerDay:15,
  interests:['animals'], words:['rabbit','nonsenseword'], note:'After breakfast, use <one> card.',
  start:date(-1), due:date(5), by:'PRIVATE_AUTHOR'};
const family = (childId, status, hw) => ({childId, child:'PRIVATE_'+childId, age:'7', focus:'R',
  login:{user:'PRIVATE_LOGIN'}, outcomes:{}, meta:{joinedAt:date(-12)}, hw:{status, hw, days:{}}});
const kids = [
  family('first','active',saved),
  family('second','scheduled',{...saved, id:'hw-two',title:'Animal games', note:'',start:date(3),
    due:date(12),sounds:[],pos:'',words:null,repsPerDay:0}),
  family('finished','completed',saved), family('stale','active',{...saved,due:date(-1)}),
  family('never','none',null), family('fallback','active',{...saved, words:['nonsenseword']})
];
const browser = await chromium.launch(launchOpts(process.platform==='darwin'?['--single-process','--no-sandbox']:[]));
try {
  const ctx = await browser.newContext({viewport:{width:390,height:844}});
  const errors = [], writes = [];
  await ctx.route('**/*', async route=>{
    const url = new URL(route.request().url());
    assert.equal(url.host,'sona.example');
    if(route.request().method()!=='GET') writes.push([route.request().method(),url.pathname]);
    if(url.pathname==='/slp.html')return route.fulfill({contentType:'text/html',body:dashboard});
    if(url.pathname==='/sona.js')return route.fulfill({contentType:'text/javascript',body:core});
    const data={'/api/slp/auth/me':account,'/api/slp/account':account,
      '/api/slp/plan':{ok:true,active:true,dashboard:{open:true}},'/api/slp':{ok:true,kids,invites:[]}};
    if(data[url.pathname])return route.fulfill({json:data[url.pathname]});
    return route.fulfill({status:404,body:''});
  });
  await ctx.addInitScript(()=>{
    Object.defineProperty(navigator,'clipboard',{value:{writeText:async text=>{
      if(window.blockCopy)throw new Error('Test clipboard permission');
      window.copiedText=text;
    }}});
    window.print=()=>{window.chartPrints=(window.chartPrints||0)+1;};
  });
  const pg=await ctx.newPage();
  pg.on('pageerror',e=>errors.push(e.message));
  pg.setDefaultTimeout(2200);
  await pg.goto('https://sona.example/slp.html#child/first');
  async function child(id){
    await pg.evaluate(id=>location.hash='#child/'+id,id);
    await pg.waitForFunction(id=>document.querySelector('#chName').textContent.includes('PRIVATE_'+id),id);
  }
  await child('first');
  const details=pg.locator('#familyHandout'), preview=pg.locator('#familyHandoutText');
  assert.equal(await details.count(),1,'Saved homework should offer a family handout');
  assert.equal(await details.getAttribute('open'),null);
  await details.locator('summary').click();
  const text=await preview.inputValue();
  assert.match(text,/Breakfast practice/); assert.match(text,/15/); assert.match(text,/rabbit/i);
  assert.match(text,/After breakfast, use <one> card\./);
  assert.match(text,new RegExp(saved.start.slice(0,4)));
  assert.doesNotMatch(text,/nonsenseword|PRIVATE_|pass rate|practice snapshot|https:|DEMO-ONLY/i);
  await pg.getByRole('button',{name:'Copy family plan'}).click();
  assert.equal(await pg.evaluate(()=>window.copiedText),text);
  await pg.waitForFunction(()=>!document.querySelector('#familyHandoutCopy').disabled);
  await pg.evaluate(()=>window.blockCopy=true);
  await pg.getByRole('button',{name:'Copy family plan'}).click();
  await pg.waitForFunction(()=>document.activeElement.id==='familyHandoutText');
  assert.equal(await preview.evaluate(e=>e.selectionEnd-e.selectionStart),text.length);

  // Capture the isolated print document without displaying an OS print dialog.
  await pg.evaluate(()=>{
    const open=window.open;
    window.open=function(){
      const win=open.call(window,'about:blank','_blank');
      win.print=()=>{window.capturedPrint=win.document.body.innerText;};
      return win;
    };
  });
  const popup=pg.waitForEvent('popup');
  await pg.getByRole('button',{name:'Print family plan'}).click();
  const printed=await popup; await pg.waitForFunction(()=>!!window.capturedPrint);
  assert.match(await pg.evaluate(()=>window.capturedPrint),/Breakfast practice/);
  assert.match(await printed.locator('body').innerText(),/After breakfast, use <one> card\./);
  assert.doesNotMatch(await printed.locator('body').innerText(),/PRIVATE_|Caseload|Progress note|Pass rate/i);
  assert.equal(await printed.evaluate(()=>window.opener),null);
  const closed=printed.waitForEvent('close');
  await printed.evaluate(()=>window.dispatchEvent(new Event('afterprint')));
  await closed;
  await pg.emulateMedia({media:'print'});
  assert.equal(await details.isVisible(),false);
  assert.equal(await pg.locator('#chNoteCard').isVisible(),true);
  await pg.emulateMedia({media:'screen'});
  await pg.locator('#chPrint').click();
  assert.equal(await pg.evaluate(()=>window.chartPrints),1);
  const secondPrint=pg.waitForEvent('popup');
  await pg.getByRole('button',{name:'Print family plan'}).click();
  const pendingPrint=await secondPrint, closedOnNavigate=pendingPrint.waitForEvent('close');
  await child('second'); await closedOnNavigate;
  await details.locator('summary').click();
  const future=await preview.inputValue();
  assert.match(future,/Animal games/); assert.doesNotMatch(future,/Breakfast|rabbit|15 a day|<one>/);
  assert.match(future,/family.{0,5}goal/i);
  for(const id of ['finished','stale','never']){
    await child(id); assert.equal(await details.isVisible(),false,'No obsolete handout for '+id);
  }
  await child('fallback'); await details.locator('summary').click();
  assert.doesNotMatch(await preview.inputValue(),/nonsenseword/);
  assert.deepEqual(writes,[]); assert.deepEqual(errors,[]);
  console.log('PASS saved, scheduled, expired and missing plans, bank matching, privacy, clipboard fallback, isolated printing and full-chart printing');
} finally {await browser.close();}
