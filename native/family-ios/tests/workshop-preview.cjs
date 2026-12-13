// node tests/workshop-preview.cjs [built-HTML] [optional-screenshot-directory]
// Run offline against the exact self-contained deliverable, or build one in a
// temporary directory using the paired web checkout.
'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {pathToFileURL} = require('node:url');
const {createRequire} = require('node:module');
const {execFileSync} = require('node:child_process');
const assert = require('node:assert/strict');

const web = require('./studio-web.cjs');
const review = path.resolve(__dirname, '../Review');
const originals = path.join(review, 'Originals');
const {chromium} = createRequire(path.join(web, 'package.json'))('playwright');
const fixtures = new Map(fs.readdirSync(originals).filter(f=>f.endsWith('.json')).sort().map(file=>
  [path.basename(file,'.json'), JSON.parse(fs.readFileSync(path.join(originals,file),'utf8'))]));
const out = process.argv[3] && path.resolve(process.argv[3]);
const temp = fs.mkdtempSync(path.join(os.tmpdir(),'sona-workshop-'));
const html = process.argv[2] ? path.resolve(process.argv[2]) : path.join(temp,'Workshop.html');
const url = pathToFileURL(html).href;
const prefix='sona.workshop.v1.';
const example = slug=>'article[data-example="'+slug+'"]';

async function run(){
  if(!process.argv[2])execFileSync('python3',[path.join(review,'build-originals-preview.py'),web,html]);
  if(out)fs.mkdirSync(out,{recursive:true});
  const browser = await chromium.launch({headless:true});
  const errors=[];
  try{
    const p=await browser.newPage({viewport:{width:1280,height:860},reducedMotion:'reduce',hasTouch:true,acceptDownloads:true});
    p.setDefaultTimeout(5000);
    p.on('pageerror',e=>errors.push(e.message));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push('Unexpected network request');});
    await p.context().setOffline(true);
    const $=s=>p.locator(s);
    const tap=s=>$(s).click();
    const read=s=>$(s).innerText();
    const fill=(s,text)=>$(s).fill(text);
    const shown=s=>$(s).isVisible();
    const snap=async(name,fullPage=false)=>{
      if(out)await p.screenshot({path:path.join(out,name+'.jpg'),quality:87,fullPage});
    };
    const download=async s=>{
      const [dl]=await Promise.all([p.waitForEvent('download'),tap(s)]);
      return fs.readFileSync(await dl.path(),'utf8');
    };
    const copies=()=>p.evaluate(prefix=>Object.keys(localStorage).filter(k=>k.startsWith(prefix))
      .map(k=>[k,localStorage.getItem(k)]),prefix);
    const open=slug=>tap(example(slug)+' .cover');
    const size=(width,height=820)=>p.setViewportSize({width,height});
    const fits=async()=>{
      const result=await p.evaluate(()=>{
        const dialog=document.querySelector('dialog[open]');
        const element=dialog||document.documentElement;
        return {width:innerWidth,target:dialog?.id||'page',overflow:element.scrollWidth-element.clientWidth};
      });
      assert(result.overflow<=1,JSON.stringify(result));
    };
    const back=()=>tap('#shelf-link');
    await p.goto(url);
    await p.evaluate(()=>document.fonts.ready);
    assert.equal(await $('article').count(),fixtures.size);
    assert.equal(await $('script').count(),3);
    assert.equal(await $('article .artwork>svg').count(),fixtures.size);
    assert.equal(await p.evaluate(()=>new Set([...document.querySelectorAll('[id]')].map(n=>n.id)).size===document.querySelectorAll('[id]').length),true);
    await snap('shelf-desktop',true);
    for(const width of [320,360,375,390,412,640,641,760,820,821,960,961,1080,1280]){
      await size(width);await fits();
      if(width===390)await snap('shelf-phone');
    }
    for(const fmt of ['game','book','art']){
      await tap('[data-filter='+fmt+']');
      assert.equal(await $('article:not([data-format='+fmt+'])').count(),0);
    }
    await tap('[data-filter=mine]');
    assert(await shown('#empty'));await tap('#open-examples');
    assert.equal(await $('article').count(),fixtures.size);
    assert.deepEqual(await copies(),[]);
    console.log('PASS dynamic covers, filters, empty state, desktop and phone breakpoints');

    let totalWins=0,paths=0;
    for(const [slug,{brief,manuscript}] of fixtures){
      const card=example(slug);
      await tap(card+' summary');
      assert.equal(await read(card+' details p'),brief.idea);
      assert.equal(await read(card+' h2'),manuscript.title);
      assert((await read(card+' .metadata')).includes('/'+brief.sound.toLowerCase()+'/'));
      await open(slug);
      assert.equal(await read('#title'),manuscript.title);
      await fits();await snap(slug+'-desktop');
      for(const width of [320,390,821,1280]){
        await size(width);await fits();
        if(width===390)await snap(slug+'-phone',true);
      }
      if(brief.kind==='book'){
        for(const side of ['left','right']){
          for(let i=0;i<brief.length;i++){
            const page=i<2||side==='left'?i:i+brief.length-2;
            assert.equal(await read('#text'),manuscript.pages[page].text);
            if(i===1){
              await tap('#forward');
              assert.equal(await p.evaluate(()=>document.activeElement.id),'left');
              await tap('#'+side);
            }else{
              if(i===brief.length-1)assert(await shown('#end'));
              await tap('#forward');
            }
          }
          paths++;
        }
      }else{
        await tap('#moves-button');
        for(let round=0;round<brief.length;round++){
          assert.equal(await read('#text'),manuscript.pages[round].text);
          // Use the shipped solver for hints and the real keyboard-accessible
          // controls to execute them. This covers arbitrary future programs.
          const count=await p.evaluate(()=>{
            let n=0;
            while(!state.won&&n++<99){
              document.getElementById('hint').click();
              const move=events.findIndex(e=>help&&e.type===help.type&&e.id===help.id&&e.target===help.target);
              const button=document.querySelectorAll('#moves button')[move];
              if(!button||!button.offsetHeight)throw Error('Missing reachable hint for '+step.word);
              button.click();
            }
            return n;
          });
          assert(count>0&&count<99,slug+' round '+round);
          assert(await shown('#next'));totalWins++;
          await tap('#next');
        }
      }
      await back();
    }
    assert.deepEqual(await copies(),[]);
    console.log('PASS '+fixtures.size+' examples, '+totalWins+' rounds, '+paths+' complete story paths');

    await size(390,844);
    const actor=id=>$('[data-actor="'+id+'"]');
    const center=async element=>{
      const box=await element.boundingBox();
      assert(box,'A visible touch target is required');
      return {x:box.x+box.width/2,y:box.y+box.height/2};
    };
    async function touchDrag(from,to){
      const client=await p.context().newCDPSession(p);
      const touch=(type,...touchPoints)=>client.send('Input.dispatchTouchEvent',{type,touchPoints});
      await $('#stage').scrollIntoViewIfNeeded();
      const start=await center(actor(from));
      const end=to==='up'?{x:start.x,y:start.y-70}:await center(actor(to));
      await touch('touchStart',start);
      await touch('touchMove',{x:(start.x+end.x)/2,y:(start.y+end.y)/2});
      await touch('touchMove',end);
      await touch('touchEnd');
      await client.detach();
    }
    if(fixtures.has('Current')){
      assert.equal(await $(example('Current')).getAttribute('data-format'),'game');
      await open('Current');
      await $('#scene-list').selectOption('3');
      await actor('rivet').tap();
      assert(!(await shown('#next')));
      await touchDrag('gold','lime');
      await touchDrag('red_blue','lime');
      for(const id of ['gold','lime','rivet'])await actor(id).tap();
      assert(await shown('#next'),'Final train challenge should resolve after swapping and flipping cars');
      await snap('train-repaired');await back();
    }
    if(fixtures.has('Reef')){
      assert.equal(await $(example('Reef')).getAttribute('data-format'),'game');
    }
    if(fixtures.has('Loom')){
      assert.equal(await $(example('Loom')).getAttribute('data-format'),'art');
      await open('Loom');
      await $('#scene-list').selectOption('3');
      await actor('a').tap();
      await touchDrag('b','l');
      await touchDrag('c','r');
      await actor('l').tap();await actor('star').tap();
      assert(!(await shown('#next')));
      assert.match(await read('#prompt'),/Swipe Lulu/i);
      await snap('loom-runway');
      await touchDrag('lulu','up');
      assert(await shown('#next'),'Runway finishes with a swipe');
      assert(await shown('[data-actor=h]'));
      await snap('loom-celebration');await back();
    }
    console.log('PASS touch paths for available train and fashion studio projects');

    await open('CloudPost');
    await $('[data-actor=cloud]').tap();await $('[data-actor=cloud]').tap();
    await $('[data-actor=spark]').tap();await $('[data-actor=jar]').tap();
    assert(await shown('#next'));
    await back();await open('Moon');await back();await open('CloudPost');
    assert(await shown('#next'));
    await tap('#undo');assert(!(await shown('#next')));
    await tap('#restart');await tap('#swipe');
    if(fs.existsSync(path.join(review,'Revisions/Whale.json'))){
      const followup=JSON.parse(fs.readFileSync(path.join(review,'Revisions/Whale.json'),'utf8'));
      await tap('#compare-project');
      assert((await read('#compare-idea')).includes(followup.brief.idea));
      await fits();await snap('comparison-phone');
      await size(1280,900);await snap('comparison-desktop');
      await size(390,844);await tap('#play-after');
      assert.match(await read('#counter'),/4 of 4/i);
      assert.equal(await read('#text'),followup.manuscript.pages[3].text);
      assert(!(await shown('#edit')));
      await actor('fin').tap();assert.match(await read('#prompt'),/Too low/i);
      await actor('up').tap();await actor('up').tap();await actor('up').tap();
      await actor('fin').tap();assert.match(await read('#prompt'),/Too high/i);
      await actor('down').tap();await actor('fin').tap();
      assert(await shown('#next'));assert(await shown('[data-actor=rabbit]'));
      await snap('whale-delivery',true);
      const exported=JSON.parse(await download('#export'));
      assert.deepEqual(exported.manuscript.pages,followup.manuscript.pages);
      await tap('#show-before');
      assert.equal(await read('#text'),fixtures.get('CloudPost').manuscript.pages[3].text);
      await tap('#preview-return');
      assert.equal(await $('#swipe').getAttribute('aria-pressed'),'true');
      await back();
      assert.equal(await $('article').count(),fixtures.size);
      await tap('#compare-link');await tap('#play-before');
      assert.match(await read('#prompt'),/Swipe away/i);
      await tap('#show-after');assert.match(await read('#prompt'),/Tap shells/i);
      const ocean=await $('#land').innerHTML();
      await tap('#save-project');await fill('#file-title-input','The Water Park');
      await tap('#file-confirm');
      assert.equal(await read('#title'),'The Water Park');
      assert.equal(await $('#land').innerHTML(),ocean);
      assert(await shown('#edit'));assert(!(await shown('#preview-actions')));
      await back();
      await $('article').filter({hasText:'The Water Park'}).getByRole('button',{name:'Delete'}).click();
      await tap('#file-confirm');await tap('[data-filter=all]');
      await tap('#compare-link');await tap('#play-after');await tap('#preview-return');
      assert.equal(await $('#swipe').getAttribute('aria-pressed'),'true');
      assert.deepEqual(await copies(),[]);
      console.log('PASS follow-up comparison, missed attempts, retry, whale delivery, export and untouched source edits');
    }
    await tap('#edit');
    assert(await shown('#design'));
    for(const width of [320,390,760,1280,390]){
      await size(width,844);await fits();
      if(width===1280)await snap('design-desktop');
    }
    const fox=$('[data-object=fox]');
    const pos=await fox.boundingBox();
    const origin={x:pos.x+pos.width/2,y:pos.y+pos.height/2};
    const screen=await p.context().newCDPSession(p);
    const touch=(type,...touchPoints)=>screen.send('Input.dispatchTouchEvent',{type,touchPoints});
    await touch('touchStart',origin);
    await touch('touchMove',{x:origin.x+44,y:origin.y-28});
    await touch('touchEnd');
    await screen.detach();
    assert.equal(await $('#object-select').inputValue(),'fox');
    assert((await fox.boundingBox()).x>pos.x+35);
    await tap('#design-undo');
    assert(Math.abs((await fox.boundingBox()).x-pos.x)<1);
    await fox.press('ArrowRight');
    await $('#layer-select').selectOption('0');
    await fill('#layer-color','#3ac9a1');
    await fill('#object-size','28');
    await $('#object-fx').selectOption('spin');
    await snap('design-phone');
    await tap('#source-tab');
    assert.match(await $('#source').inputValue(),/put fox 🦊 19 79 28 spin/);
    assert.match(await $('#source').inputValue(),/draw fox poly 3AC9A1/);
    assert.match(await $('#source').inputValue(),/on swipe cloud right/);
    const src=await $('#source').inputValue();
    await fill('#source',src+'\n</textarea><script>self.evil=true</script>');
    await tap('#design-tab');assert(await shown('#source'));assert(!(await shown('#design')));
    await tap('#run');assert(await shown('#editor'));
    assert.equal(await p.evaluate(()=>!!self.evil),false);
    await fill('#source',src);await fill('#sky-color','#4d2d77');
    await fill('#caption','A rabbit found a letter.');
    await tap('#check');assert.match(await read('#validation'),/winning path/);
    await tap('#run');assert.equal(await read('#text'),'A rabbit found a letter.');
    await tap('#save-project');await fits();await snap('save-copy-phone');
    await fill('#file-title-input','<script>');await tap('#file-confirm');
    assert(await shown('#file-error'));assert.deepEqual(await copies(),[]);
    await fill('#file-title-input','Purple Post');await tap('#file-confirm');
    assert.equal(await read('#title'),'Purple Post');
    const firstCopy=JSON.parse(await download('#export'));
    assert.deepEqual(Object.keys(firstCopy).sort(),['kind','length','manuscript','sound']);
    assert.match(firstCopy.manuscript.pages[0].script,/scene 4D2D77/);
    assert.match(firstCopy.manuscript.pages[0].script,/draw fox poly 3AC9A1/);
    assert.match(firstCopy.manuscript.pages[0].script,/put fox 🦊 19 79 28 spin/);
    const stored=await copies();
    assert.equal(stored.length,1);assert.deepEqual(JSON.parse(stored[0][1]),firstCopy);
    assert(!stored[0][1].includes(fixtures.get('CloudPost').brief.idea));
    await p.reload();
    assert.equal(await $('article').count(),fixtures.size+1);
    await tap('[data-filter=mine]');await tap('article .cover');
    assert.equal(await read('#title'),'Purple Post');
    assert.equal(await read('#text'),'A rabbit found a letter.');
    assert(!(await shown('#rule')));assert(!(await shown('#next')));
    await back();await tap('[data-filter=all]');await open('CloudPost');
    assert.equal(await read('#text'),fixtures.get('CloudPost').manuscript.pages[0].text);
    assert.equal(await $('#tap').getAttribute('aria-pressed'),'true');
    await back();
    console.log('PASS touch play, drag, undo, keyboard nudge, recolor, resize, motion, source validation, named save, export, reload, untouched example');

    await tap('#create');
    await $('#kind').selectOption('art');await fits();await snap('new-coloring-phone');
    await fill('#idea','Paint a tiny garden under the ocean.');
    await tap('#prepare');
    assert.match(await $('#request').inputValue(),/Make a coloring game/);
    assert(await $('#copy-request').isDisabled());
    await tap('#brief-tab');
    await fill('#idea','');
    await $('#kind').selectOption('game');
    await tap('#close-builder');
    // Editing the alternate branch changes neither the other ending nor
    // the example once Restore is confirmed.
    await open('Moon');
    await $('#scene-list').selectOption('4');await tap('#edit');
    await fill('#sky-color','#39bdea');await tap('#run');
    const changedBook=JSON.parse(await download('#export'));
    assert.match(changedBook.manuscript.pages[4].script,/^scene 39BDEA/i);
    assert.deepEqual(changedBook.manuscript.pages[2],fixtures.get('Moon').manuscript.pages[2]);
    await back();
    await $(example('Moon')).getByRole('button',{name:'Restore'}).click();
    await tap('#file-confirm');
    const revise=example('Moon')+' .project-actions button';
    await tap(revise);assert(await $('#revise').isChecked());
    await fill('#idea','Turn the moon into a little blue pear.');
    await tap('#prepare');await fits();await snap('request-phone');
    const request=await $('#request').inputValue();
    assert(request.includes(fixtures.get('Moon').manuscript.title));
    assert(!request.includes('Purple Post'));
    assert(await $('#save-request').isDisabled());assert(await $('#copy-request').isDisabled());
    await $('#approve').check();
    assert.equal((await download('#save-request')).trim(),request.trim());
    await tap('#to-answer');await fits();
    await fill('#answer','{}');await tap('#open-project');
    assert(await shown('#builder-status'));
    const manuscript=structuredClone(fixtures.get('Moon').manuscript);
    manuscript.title='The Blue Pear';
    await fill('#answer',JSON.stringify(manuscript));
    await tap('#open-project');assert.equal(await read('#title'),'The Blue Pear');
    assert.deepEqual(await copies(),stored);
    await tap('#save-project');await tap('#file-confirm');
    const all=await copies();
    assert.equal(all.length,2);assert(!JSON.stringify(all).includes('Turn the moon'));
    await back();await tap('[data-filter=mine]');
    assert.equal(await $('article').count(),2);
    const remove=$('article').filter({hasText:'The Blue Pear'}).getByRole('button',{name:'Delete'});
    await remove.click();await tap('#file-cancel');assert.equal((await copies()).length,2);
    await remove.click();await tap('#file-confirm');assert.deepEqual(await copies(),stored);
    await p.reload();assert.equal(await $('article').count(),fixtures.size+1);
    console.log('PASS revision binds to selected work, request review, bare response, privacy, cancel and confirmed delete');

    // A prepared revision must survive saving the imported project that
    // supplied it. Importing a separate file must leave the idea intact.
    await tap('#import');await fill('#answer',JSON.stringify(firstCopy));
    await tap('#open-project');await tap('#remix');
    await fill('#idea','Give the fox a yellow envelope.');
    await tap('#prepare');await tap('#close-builder');
    await tap('#save-project');await fill('#file-title-input','Letter to the Moon');
    await tap('#file-confirm');
    await tap('#create');assert(await shown('#request'));
    assert((await $('#request').inputValue()).includes('yellow envelope'));
    await tap('#brief-tab');assert.match(await read('#revise-label'),/Letter to the Moon/);
    await tap('#close-builder');await back();await tap('#import');
    await fill('#answer',JSON.stringify(firstCopy));await tap('#open-project');
    await tap('#create');await tap('#brief-tab');
    assert.equal(await $('#idea').inputValue(),'Give the fox a yellow envelope.');
    p.once('dialog',dialog=>dialog.accept());await tap('#clear-draft');
    assert.equal(await $('#idea').inputValue(),'');await tap('#close-builder');
    await back();await tap('[data-filter=mine]');
    await $('article').filter({hasText:'This tab only'}).getByRole('button',{name:'Delete'}).click();
    await tap('#file-confirm');
    await $('article').filter({hasText:'Letter to the Moon'}).getByRole('button',{name:'Delete'}).click();
    await tap('#file-confirm');
    assert.deepEqual(await copies(),stored);
    console.log('PASS dangling revision regression and draft preservation across unrelated imports');

    await tap('#import');await $('#upload').setInputFiles({name:'large.json',mimeType:'application/json',buffer:Buffer.alloc(128*1024+1)});
    assert.match(await read('#builder-status'),/128 KB/);
    await $('#upload').setInputFiles({name:'copy.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(firstCopy))});
    await p.waitForFunction(()=>document.getElementById('answer').value.length>0);
    await tap('#open-project');assert.equal(await read('#title'),'Purple Post');
    await p.evaluate(()=>{Storage.prototype.setItem=function(){throw new DOMException('Out of room','QuotaExceededError');};});
    await tap('#save-project');await tap('#file-confirm');
    assert.match(await read('#file-error'),/full or blocked/);
    assert.deepEqual(JSON.parse(await download('#backup')),firstCopy);
    await tap('#file-cancel');await back();await tap('[data-filter=mine]');
    const unsaved=$('article').filter({hasText:'This tab only'});
    await unsaved.getByRole('button',{name:'Delete'}).click();await tap('#file-confirm');
    assert.deepEqual(await copies(),stored);
    await p.evaluate(prefix=>{
      const key=Object.keys(localStorage).find(k=>k.startsWith(prefix));
      localStorage.removeItem(key);
    },prefix);
    await $('article').getByRole('button',{name:'Delete'}).click();await tap('#file-confirm');
    assert.match(await read('#file-error'),/another tab/);await tap('#file-cancel');
    await p.reload();
    await p.evaluate(prefix=>localStorage.setItem(prefix+'bad','{"kind":"book"}'),prefix);
    await p.reload();
    assert.match(await read('#shelf-status'),/left untouched/);
    assert.equal((await copies()).length,1);
    await p.addInitScript(()=>Object.defineProperty(window,'localStorage',{get(){throw new DOMException('Denied','SecurityError');}}));
    await p.reload();
    assert.match(await read('#shelf-status'),/unavailable/);
    await open('Color');await tap('#save-project');await tap('#file-confirm');
    assert.match(await read('#file-error'),/full or blocked/);
    assert.equal(JSON.parse(await download('#backup')).manuscript.title,fixtures.get('Color').manuscript.title);
    assert.deepEqual(errors,[]);
    console.log('PASS portable import, quota recovery, stale deletion, corrupt or blocked storage, no network or page errors');
  }finally{await browser.close();}
}
run().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>fs.rmSync(temp,{recursive:true,force:true}));
