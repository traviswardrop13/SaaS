/**
 * node test-copilot-export.mjs WEB_REPO ENHANCED_HTML OUTPUT_DIR
 * Use the browser and Playwright installation from the Sona web clone.
 * Every action uses a local HTML file and the offline sample adapter.
 */
import assert from 'node:assert/strict';
import {mkdirSync,readFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
if (process.argv.length!==5) throw Error('Usage: node test-copilot-export.mjs WEB_REPO ENHANCED_HTML OUTPUT_DIR');
const [web,file,out]=process.argv.slice(2).map(p=>resolve(p));
const {chromium,launchOpts}=await import(pathToFileURL(join(web,'tests','_env.mjs')).href);
mkdirSync(out,{recursive:true});
const browser=await chromium.launch(launchOpts());
try {
  const context=await browser.newContext({viewport:{width:1230,height:900},acceptDownloads:true,offline:true});
  const page=await context.newPage(), errors=[], traffic=[], downloads=[];
  page.setDefaultTimeout(6000);
  page.on('pageerror',error=>errors.push(error.message));
  page.on('dialog',dialog=>dialog.accept());
  page.on('request',request=>{if(/^https?:/.test(request.url())) traffic.push(request.url());});
  page.on('download',d=>downloads.push(d.suggestedFilename()));
  await page.route(/^https?:/,route=>route.abort());
  const field=s=>page.locator(s), tap=s=>field(s).click(), wait=s=>field(s).waitFor({state:'visible'});
  const close=()=>page.keyboard.press('Escape');
  async function checkEmpty() {
    assert.ok(await field('#sampleDownload').isDisabled());
    const count=downloads.length;
    await field('#sampleDownload').evaluate(button=>button.click());
    assert.equal(downloads.length,count);
    assert.match(await field('#samplePanel').innerText(),/send|publish/i);
  }
  async function download(selector,name,expected){
    const [file]=await Promise.all([page.waitForEvent('download'),tap(selector)]);
    assert.equal(file.suggestedFilename(),'sona-sample-week.json');
    const output=join(out,name+'.json');
    await file.saveAs(output);
    const bytes=readFileSync(output,'utf8'), decoded=JSON.parse(bytes);
    assert.ok(Buffer.byteLength(bytes)<8192);
    assert.deepEqual(decoded,{format:'sona-review-week-v1',plans:expected});
    assert.ok(decoded.plans.length>=1&&decoded.plans.length<=8);
    // Regenerate from the exported bytes with new IDs, as the Mac player
    // does. Include every scene, route, level, page, second path and word.
    const matches=await page.evaluate(plans=>{
      const canonical=value=>JSON.stringify(value,(_,v)=>{
        if(!v||typeof v!=='object'||Array.isArray(v))return v;
        return Object.fromEntries(Object.keys(v).sort().map(k=>[k,v[k]]));
      });
      return plans.map(plan=>{
        const {id,...rebuilt}=window.SonaBrief.guided(plan,window.catalog,'new-local-id');
        return window.reviewTestActivities.some(({id,...original})=>canonical(rebuilt)===canonical(original));
      });
    },decoded.plans);
    assert.ok(matches.every(Boolean),'every exported plan rebuilds the same guided activity with a fresh ID');
    assert.doesNotMatch(bytes,/private|sample\d|arctic fox|cedar bay|pending|active\d|prompt|proof|login|username|cid|invitation|in-memory|<>|<|>|family|credential|sample-only|sample-recipient|child\d|token/i);
    for(const plan of decoded.plans){
      const keys=['kind','play','sound','tone','length','interests','revision'];
      if(['world','color','build','trail','race'].includes(plan.play))keys.push('design');
      if(plan.engines)keys.push('engines');
      if(plan.rules)keys.push('rules');
      assert.deepEqual(Object.keys(plan).sort(),keys.sort());
      if(plan.design)assert.deepEqual(Object.keys(plan.design).sort(),['difficulty','hero','mission','palette','vehicle']);
      if(plan.rules)assert.ok(Object.keys(plan.rules).every(k=>['goal','reward','obstacle'].includes(k)));
    }
    console.log('PASS',name,expected.length,'published plans',bytes.length,'bytes');
  }
  async function approve(count){
    for(let i=1;i<count;i++)await tap('#copilotNext');
    await tap('#copilotApprove');
  }
  async function send(){
    await tap('#copilotConfirm');
    await tap('#copilotReady');
    await tap('#copilotSend');
    await wait('.cp-successPanel');
  }
  const briefs=()=>page.evaluate(()=>window.reviewTestPlans);
  const clear=()=>page.evaluate(()=>{window.reviewTestPlans=[];});
  async function build(pages){
    await clear();
    await tap('#copilotBuild');
    for(const count of pages)await approve(count);
    assert.equal(await field('#sampleDownloadSent').count(),0);
    const actual=await briefs();
    assert.equal(actual.length,pages.length);
    await send();
    return actual.reverse(); // Weekly publishes the last scheduled day first.
  }
  async function removeFirst(n){
    await tap('#single');
    await tap('#studioShelf');
    assert.equal(await field('[data-studio-remove]').count(),n);
    await field('[data-studio-remove]').first().click();
    await tap('#studioConfirmRemove');
    await wait(n===1?'#studioShelfEmpty':'.ss-status:text("Removed")');
    await close();
  }
  async function oneDay(second=false){
    await tap('#weekly');
    if(second) {
      await tap('#copilotNone');
      await field('.cp-choice').filter({hasText:'sample1002'}).locator('input').check();
    }
    await page.getByRole('button',{name:'1 day',exact:true}).click();
    await tap('#copilotCheck');
    await wait('#copilotBuild');
  }
  async function fits(selector,tag){
    for(const width of [320,390,820,1230]){
      await page.setViewportSize({width,height:width<400?700:900});
      await field(selector).scrollIntoViewIfNeeded();
      const spill=await field(selector).evaluate(n=>[n,...n.querySelectorAll('*')].filter(c=>c.clientWidth&&c.scrollWidth>c.clientWidth+2).map(c=>c.className||c.tagName));
      assert.deepEqual(spill,[],selector+' at '+width);
      if (process.env.SAMPLE_SHOTS && [390,1230].includes(width)) await page.screenshot({path:join(out,tag+'-'+width+'.png')});
    }
  }
  await page.goto(pathToFileURL(file).href);
  await wait('#copilotSearch');
  // Observe the actual guided composer inputs, excluding all cover previews.
  // No secret, login or content is supplied to the test from an external app.
  await page.evaluate(()=>{
    const original=window.SonaBrief.guided;
    window.reviewTestPlans=[];
    window.reviewTestActivities=[];
    window.SonaBrief.guided=function(b,c,id){
      const activity=original(b,c,id);
      if(String(id).startsWith('sample-only-')){
        window.reviewTestPlans.push(JSON.parse(JSON.stringify(b)));
        window.reviewTestActivities.push(JSON.parse(JSON.stringify(activity)));
      }
      return activity;
    };
  });
  await close();
  assert.equal(await field('#sampleDownload').count(),1,'standalone demo has a sample download button');
  await checkEmpty();
  await tap('#retry');
  await oneDay();
  await tap('#copilotBuild');
  await wait('.cp-warning');
  await close();
  await checkEmpty();
  await oneDay();
  await tap('#copilotBuild');
  await approve(4);
  await close();
  await checkEmpty();
  console.log('PASS Empty shelf, failed draft and approved but unsent drafts block download');
  await tap('#weekly');
  await tap('#copilotCheck');
  await field('#copilotMessage').fill('PrivateExample likes dinosaurs and rockets. <private> Try a treasure hunt in space.');
  await tap('#copilotApply');
  await field('#copilotFormat').selectOption('world');
  await tap('.cp-summary');
  await field('#copilotEngine1').selectOption('sail');
  await field('#copilotEngine2').selectOption('band');
  await field('#copilotRuleGoal').selectOption('4');
  await field('#copilotRuleReward').selectOption('seed');
  await field('#copilotRuleObstacle').selectOption('wind');
  const first=await build([4,6,4]);
  assert.ok(first.every(b=>b.sound==='R'));
  assert.deepEqual(first.map(b=>b.play),['color','find','world']);
  assert.deepEqual(first[2].engines,['sail','band']);
  assert.deepEqual(first[2].rules,{goal:4,reward:'seed',obstacle:'wind'});
  await fits('.cp-successPanel .sample-card','sent');
  await download('#sampleDownloadSent','sample-week',first);
  await close();
  await fits('#samplePanel','home');
  await download('#sampleDownload','sample-home',first);
  await field('#person').selectOption('1');
  await checkEmpty();
  await oneDay(true);
  const second=await build([4]);
  assert.equal(second[0].sound,'S');
  await download('#sampleDownloadSent','sample-second',second);
  await close();
  await field('#person').selectOption('0');
  await removeFirst(3);
  const kept=first.slice(0,2);
  await download('#sampleDownload','sample-after-removal',kept);
  await field('#person').selectOption('1');
  await download('#sampleDownload','sample-unchanged',second);
  await removeFirst(1);
  await checkEmpty();
  await field('#person').selectOption('0');
  await tap('#weekly');
  await page.getByRole('button',{name:'5 days',exact:true}).click();
  await tap('#copilotCheck');
  const extra=await build([4,4,6,4,4]);
  await close();
  await oneDay();
  const last=await build([4]);
  await download('#sampleDownloadSent','sample-eight',[...kept,...extra,...last]);
  await close();
  await tap('#limited');
  await download('#sampleDownload','sample-playback',[...kept,...extra,...last]);
  await page.reload();
  await wait('#copilotSearch');
  await close();
  await checkEmpty();
  assert.deepEqual(errors,[]);
  assert.deepEqual(traffic,[]);
  assert.equal(downloads.length,7);
  console.log('PASS Two sample shelves, removal, empty, restricted playback, eight-item limit, reload, 320–1230px and zero HTTP requests');
} finally { await browser.close(); }
