// node tests/workshop-collection.cjs COLLECTION [BUILT_HTML] [PROOF_DIR]
// Uses Chromium offline. No external provider, production API, or real child
// data. Any fallback to the Moves controls is recorded and fails the test.
'use strict';
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {createRequire}=require('node:module');
const {execFileSync}=require('node:child_process');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const web=require('./studio-web.cjs'),review=path.resolve(__dirname,'../Review');
const {chromium}=createRequire(path.join(web,'package.json'))('playwright');
const Original=require(path.join(web,'public/studio-original.js'));
const catalog=require(path.join(web,'public/studio-catalog.json'));
if(!process.argv[2])throw Error('Pass the folder containing 01.json to 50.json.');
const folder=path.resolve(process.argv[2]);
const cases=Array.from({length:50},(_,i)=>JSON.parse(fs.readFileSync(path.join(folder,String(i+1).padStart(2,'0')+'.json'),'utf8')));
const proof=process.argv[4]&&path.resolve(process.argv[4]);
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'sona-collection-'));
const html=process.argv[3]?path.resolve(process.argv[3]):path.join(tmp,'collection.html');
const stats={projects:0,rounds:0,paths:0,taps:0,drops:0,swipes:0,exports:0,editorChecks:0,misses:[],errors:[]};
const label=c=>c.category==='coloring'?'art':c.category;
const article=id=>'article[data-case="'+id+'"]';
const urls=[];
const soundOptions=[...new Set(cases.map(c=>c.brief.sound))].sort();

async function run(){
  if(!process.argv[3])execFileSync('python3',[path.join(review,'build-originals-preview.py'),web,html,'--collection',folder]);
  const content=fs.readFileSync(html,'utf8');
  stats.sha256=createHash('sha256').update(content).digest('hex');
  const scripts=[...content.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
  assert.equal(scripts.length,3);
  assert(scripts.every(script=>content.includes("'sha256-"+createHash('sha256').update(script).digest('base64')+"'")));
  assert(content.includes("connect-src 'none'"));
  if(proof)fs.mkdirSync(proof,{recursive:true});
  const browser=await chromium.launch({headless:true});
  let p;
  try{
    p=await browser.newPage({viewport:{width:1280,height:900},hasTouch:true,reducedMotion:'reduce',acceptDownloads:true});
    p.setDefaultTimeout(6500);
    await p.context().setOffline(true);
    p.on('pageerror',e=>stats.errors.push(e.message));
    p.on('console',message=>{if(message.type()==='error')stats.errors.push(message.text());});
    p.on('request',request=>{if(/^https?:/.test(request.url()))urls.push(request.url());});
    const session=await p.context().newCDPSession(p);
    const touch=(type,...touchPoints)=>session.send('Input.dispatchTouchEvent',{type,touchPoints});
    const $=s=>p.locator(s);
    const tap=s=>$(s).tap();
    const value=s=>$(s).inputValue();
    const read=s=>$(s).innerText();
    const size=(width,height=844)=>p.setViewportSize({width,height});
    const shot=async(name,fullPage=false)=>{
      if(proof)await p.screenshot({path:path.join(proof,name+'.jpg'),quality:87,fullPage});
    };
    const fits=async()=>{
      const issues=await p.evaluate(()=>{
        const root=document.querySelector('dialog[open]')||document.documentElement;
        return [root,...root.querySelectorAll('article,.metadata,.object-tools,#scopes,#filters,#stage-wrap')]
          .filter(n=>n.clientWidth&&n.scrollWidth>n.clientWidth+1)
          .map(n=>(n.id||n.className)+' '+n.scrollWidth+' > '+n.clientWidth);
      });
      assert.deepEqual(issues,[]);
    };
    const download=async()=>{
      const [dl]=await Promise.all([p.waitForEvent('download'),tap('#export')]);
      return JSON.parse(fs.readFileSync(await dl.path(),'utf8'));
    };
    await p.goto(pathToFileURL(html).href);
    await p.evaluate(()=>document.fonts.ready);
    await $(article('01')+' .artwork>svg').waitFor();
    const startup=await p.evaluate(()=>({
      drawings:document.querySelectorAll('article .artwork>svg').length,
      fullProjects:projects.filter((p,i)=>p.category&&activities[i]).length,
      scripts:document.scripts.length,loadMS:Math.round(performance.getEntriesByType('navigation')[0].loadEventEnd)
    }));
    assert.equal(startup.fullProjects,0,'Do not compile the 50 full projects on load');
    assert.equal(startup.scripts,3);assert(startup.drawings>0&&startup.drawings<50);
    assert.equal(await $('article').count(),50);
    const embedded=await p.evaluate(()=>collection);
    assert.equal(embedded.length,cases.length);
    cases.forEach((entry,i)=>assert.deepEqual(embedded[i],{...entry,id:String(entry.id).padStart(2,'0')},'Embedded project '+entry.id+' differs from input'));
    assert.equal(await $('[data-scope=collection]').getAttribute('aria-pressed'),'true');
    await shot('shelf-desktop');
    for(const width of [320,360,375,390,430,640,641,767,801,820,821,960,961,1080,1280]){
      await size(width);await fits();
      if(width===390)await shot('shelf-mobile');
    }
    for(const entry of cases){
      const s=article(entry.id);
      assert.equal(await $(s).getAttribute('data-format'),label(entry));
      assert.equal(await read(s+' h2'),entry.manuscript.title);
      assert((await read(s+' .metadata')).includes('/'+entry.brief.sound.toLowerCase()+'/'));
      assert((await $(s+' details p').textContent())===entry.brief.idea);
      const words=Original.words(entry.brief,catalog).slice(0,entry.brief.length);
      assert.equal(await read(s+' .words'),words.join(', '));
      await $(s).scrollIntoViewIfNeeded();await $(s+' .artwork>svg').waitFor();
    }
    await p.evaluate(()=>window.scrollTo(0,0));
    assert.equal(await $('article .artwork>svg').count(),50);
    assert(await p.evaluate(()=>new Set([...document.querySelectorAll('[id]')].map(el=>el.id)).size===document.querySelectorAll('[id]').length));
    await shot('all-projects',true);
    for(const format of ['game','book','art']){
      await tap('[data-filter='+format+']');
      assert.equal(await $('article').count(),cases.filter(c=>label(c)===format).length);
      assert.equal(await $('article:not([data-format='+format+'])').count(),0);
    }
    await tap('[data-filter=all]');
    for(const sound of soundOptions){
      await $('#filter-sound').selectOption(sound);
      const ids=await $('article').evaluateAll(cards=>cards.map(n=>n.dataset.case).sort());
      assert.deepEqual(ids,cases.filter(c=>c.brief.sound===sound).map(c=>c.id));
    }
    await tap('#clear-search');await size(390);
    await $('#search').fill('no such project anywhere');assert(await $('#empty').isVisible());
    await tap('#clear-search');
    const word=Original.words(cases[0].brief,catalog)[0];
    await $('#search').fill(word);assert(await $(article('01')).isVisible());
    const interest=cases[0].brief.idea.match(/[a-z]{5,}/i)[0];
    await $('#search').fill(interest.toUpperCase());
    await $('#filter-sound').selectOption(cases[0].brief.sound);
    await tap('[data-filter=game]');assert(await $(article('01')).isVisible());
    await shot('filtered-mobile');
    await tap('[data-scope=originals]');assert.equal(await $('article').count(),7);
    await tap('#compare-link');await tap('#play-after');assert.match(await read('#counter'),/4 of 4/i);
    await tap('#shelf-link');await tap('[data-scope=mine]');assert(await $('#empty').isVisible());
    await tap('[data-scope=collection]');assert.equal(await value('#search'),interest.toUpperCase());
    assert.equal(await value('#filter-sound'),cases[0].brief.sound);
    await tap('#clear-search');assert.equal(await $('article').count(),50);
    console.log('PASS 50 live covers, '+soundOptions.length+' sounds, format, interests, words, saved filters, originals and comparison');
    console.log('Initial drawings',startup.drawings,'full collection projects compiled',startup.fullProjects,'load',startup.loadMS+' ms');

    async function solve(id,round){
      for(let turn=0;turn<20;turn++){
        const plan=await p.evaluate(()=>{
          if(state.won)return null;
          const event=SonaScript.hint(step.script,state);
          if(!event)throw Error('The hint solver cannot finish '+step.word);
          document.getElementById('stage').scrollIntoView({block:'center',behavior:'instant'});
          const center=id=>{
            const r=nodes.get(id).getBoundingClientRect();
            return {x:r.left+r.width/2,y:r.top+r.height/2};
          };
          const start=center(event.id);
          let end;
          if(event.type==='drop')end=center(event.target);
          if(event.type==='swipe'){
            const [x,y]={up:[0,-50],down:[0,50],left:[-50,0],right:[50,0]}[event.target];
            end={x:Math.min(innerWidth-1,Math.max(1,start.x+x)),y:start.y+y};
          }
          const hit=document.elementFromPoint(start.x,start.y)?.closest('[data-actor]')?.dataset.actor;
          return {event,start,end,hit,before:JSON.stringify(state),expected:JSON.stringify(SonaScript.act(step.script,state,event))};
        });
        if(!plan)return;
        const {event,start,end,hit}=plan;
        await touch('touchStart',start);
        if(end){
          await touch('touchMove',{x:(start.x+end.x)/2,y:(start.y+end.y)/2});
          await touch('touchMove',end);
        }
        await touch('touchEnd');
        const actual=await p.evaluate(()=>JSON.stringify(state));
        if(actual!==plan.expected){
          const cause=hit!==event.id?'covered by '+(hit||'background'):actual===plan.before?'gesture missed':'wrong event';
          const miss={id,round,turn:turn+1,event,cause};
          stats.misses.push(miss);console.warn('Touch mismatch',JSON.stringify(miss));
          await shot('miss-'+id+'-'+round+'-'+turn,true);
          // Collect a complete report even when one move fails. This remains a
          // hard failure at the end. Never count a keyboard fallback as touch.
          await p.evaluate(({before,event})=>{
            if(JSON.stringify(state)!==before)document.getElementById('undo').click();
            if(JSON.stringify(state)!==before)throw Error('Could not restore the last position');
            const slot=events.findIndex(e=>event.id===e.id&&event.target===e.target&&event.type===e.type);
            if(document.getElementById('moves').hidden)document.getElementById('moves-button').click();
            document.querySelectorAll('#moves button')[slot].click();
          },{before:plan.before,event});
        }else stats[event.type+'s']++;
      }
      throw Error('No finish reached for '+id+' round '+round);
    }

    const proofIDs=['01','11','21','31','32','35','41','47','50'];
    for(const entry of cases){
      const {id,brief,manuscript}=entry;
      const checked=Original.compile(brief,manuscript,catalog,'00000000-0000-4000-8000-000000000000');
      assert(checked,'Invalid manuscript in '+id);
      await $('#search').fill('#'+id);
      assert.equal(await $('article').count(),1);
      await tap(article(id)+' .cover');
      assert.equal(await read('#title'),manuscript.title);
      assert.equal(await p.evaluate(()=>document.body.dataset.medium),brief.kind==='book'?'book':entry.category==='coloring'?'paint':'game');
      await fits();
      if(proofIDs.includes(id)){
        await p.evaluate(()=>window.scrollTo(0,0));await shot('project-'+id,true);
      }
      await tap('#edit');await fits();
      assert(await $('#design').isVisible());
      assert(await $('#preview-objects .actor').count()>0);
      await tap('#source-tab');assert.equal(await value('#source'),manuscript.pages[0].script);
      await tap('#check');assert(!(await $('#validation.error').count()));
      await tap('#run');assert(!(await $('#editor').isVisible()));
      stats.editorChecks++;
      const result=await download();
      assert.deepEqual(result,{kind:brief.kind,sound:brief.sound,length:brief.length,manuscript:Original.manuscript(checked)});
      stats.exports++;
      if(brief.kind==='book'){
        for(const side of ['left','right']){
          for(let n=0;n<brief.length;n++){
            const row=n<2||side==='left'?n:n+brief.length-2;
            assert.equal(await read('#text'),manuscript.pages[row].text);
            if(n===1)await tap('#'+side);
            else{
              if(n===brief.length-1)assert(await $('#end').isVisible());
              await tap('#forward');
            }
          }
          stats.paths++;
        }
      }else{
        for(let n=0;n<brief.length;n++){
          assert.equal(await read('#text'),manuscript.pages[n].text);
          await solve(id,n+1);assert(await $('#next').isVisible());
          if(proofIDs.includes(id)&&n===brief.length-1)await shot('complete-'+id,true);
          await tap('#next');stats.rounds++;
        }
      }
      await tap('#shelf-link');
      assert.equal(await value('#search'),'#'+id);
      stats.projects++;
      if(stats.projects%10===0)console.log('Checked',stats.projects,'touch projects');
    }
    assert.deepEqual(await p.evaluate(()=>Object.keys(localStorage)),[]);
    await $('#search').fill('#01');
    await tap(article('01')+' .project-actions button');
    await $('#idea').fill('Add a tiny green scarf to the main character.');
    await tap('#prepare');
    assert((await value('#request')).includes(cases[0].manuscript.title));
    assert(await $('#copy-request').isDisabled());
    p.once('dialog',dialog=>dialog.accept());await tap('#clear-draft');await tap('#close-builder');
    await tap(article('01')+' .cover');
    await tap('#edit');await $('#sky-color').fill('#36a0bc');await tap('#run');
    await tap('#save-project');await $('#file-title-input').fill('A Blue Sky');await tap('#file-confirm');
    await tap('#shelf-link');assert.equal(await $('[data-scope=mine]').getAttribute('aria-pressed'),'true');
    assert.equal(await read('article h2'),'A Blue Sky');
    await tap('[data-scope=collection]');assert.equal(await value('#search'),'#01');
    assert.equal(await read('article h2'),cases[0].manuscript.title);
    await p.reload();assert.equal(await $('article').count(),50);
    await tap('[data-scope=mine]');await tap('article .cover');
    assert.match((await download()).manuscript.pages[0].script,/^scene 36A0BC/i);
    await tap('#shelf-link');await p.getByRole('button',{name:'Delete'}).click();await tap('#file-confirm');
    assert.deepEqual(await p.evaluate(()=>Object.keys(localStorage)),[]);
    // A coloring copy remains discoverable as coloring after a portable
    // round-trip even if a particular game does not use four palette dots.
    await tap('[data-scope=collection]');await $('#search').fill('#42');
    await tap(article('42')+' .cover');await tap('#save-project');
    await $('#file-title-input').fill('My Wheels');await tap('#file-confirm');
    await p.reload();await tap('[data-scope=mine]');
    assert.equal(await $('article').getAttribute('data-format'),label(cases[41]));
    await p.getByRole('button',{name:'Delete'}).click();await tap('#file-confirm');
    assert.deepEqual(await p.evaluate(()=>Object.keys(localStorage)),[]);
    assert.deepEqual(stats.errors,[]);assert.deepEqual(urls,[]);
    assert.deepEqual(stats.misses,[]);
    console.log('PASS actual phone taps, drops, swipes, story choices, scene checks, portable exports, explicit save, refresh and deletion');
    console.log(JSON.stringify(stats));
    await session.detach();
  }catch(e){
    if(proof&&p)await p.screenshot({path:path.join(proof,'failure.jpg'),quality:85}).catch(()=>{});
    throw e;
  }finally{
    if(proof)fs.writeFileSync(path.join(proof,'results.json'),JSON.stringify(stats,null,2)+'\n');
    await browser.close();
  }
}
run().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>fs.rmSync(tmp,{recursive:true,force:true}));
