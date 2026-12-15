// node tests/imagine-ui.cjs [workshop.html] [optional screenshot folder]
// Private offline review. No account, provider, microphone, or speech credit.
'use strict';
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const {createRequire}=require('node:module'),{pathToFileURL}=require('node:url');
const web=require('./studio-web.cjs'),review=path.resolve(__dirname,'../Review');
const {chromium}=createRequire(path.join(web,'package.json'))('playwright');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'sona-imagine-'));
const html=process.argv[2]?path.resolve(process.argv[2]):path.join(tmp,'Sona.html');
const proof=process.argv[3]&&path.resolve(process.argv[3]);
async function run(){
  if(!process.argv[2])execFileSync('python3',[path.join(review,'build-originals-preview.py'),web,html,'--imagine-home']);
  const content=fs.readFileSync(html,'utf8');
  assert(content.includes("connect-src 'none'"));
  assert(content.includes('id="imagine"'),'The workshop needs the conversational creator');
  const browser=await chromium.launch({headless:true});
  try{
    const p=await browser.newPage({viewport:{width:1350,height:909},hasTouch:true,reducedMotion:'reduce',acceptDownloads:true});
    await p.context().setOffline(true);
    const errors=[];
    p.setDefaultTimeout(4000);
    p.on('pageerror',e=>errors.push(e.message));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url());});
    const $=s=>p.locator(s),tap=s=>$(s).tap(),read=s=>$(s).innerText(),shown=s=>$(s).isVisible();
    const fits=async()=>{
      assert.deepEqual(await p.evaluate(()=>{
        const root=document.querySelector('dialog[open]')||document.documentElement;
        return [root,...root.querySelectorAll('.top,#imagine,#imagine *,#ip-guide *')]
          .filter(e=>e.clientWidth&&e.scrollWidth>e.clientWidth+2&&!e.closest('svg')&&getComputedStyle(e).overflowX==='visible')
          .map(e=>(e.id||e.className||e.nodeName)+' '+e.clientWidth+' / '+e.scrollWidth);
      }),[]);
      assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
    };
    const shot=async name=>{
      if(!proof)return;
      fs.mkdirSync(proof,{recursive:true});
      await p.screenshot({path:path.join(proof,name+'.jpg'),quality:92,fullPage:true});
    };
    const resize=async(width,height=844)=>{await p.setViewportSize({width,height});await fits();};
    const sweep=async()=>{for(const w of [1280,1024,940,821,820,767,668,500,440,375,320,390])await resize(w);};
    const stored=()=>p.evaluate(()=>JSON.stringify(localStorage));
    const open=async hash=>{await p.goto('about:blank');await p.goto(pathToFileURL(html).href+hash);await p.evaluate(()=>document.fonts.ready);};
    const send=async msg=>{
      await $('#ip-idea').fill(msg);await tap('#ip-send');
      assert(!await shown('#ip-warning'),msg+' / '+await read('#ip-warning'));
      await fits();
    };
    const project=async()=>{
      const [dl]=await Promise.all([p.waitForEvent('download'),tap('#ip-export')]);
      return JSON.parse(fs.readFileSync(await dl.path(),'utf8'));
    };
    await open('#shelf');assert(await shown('#shelf'));
    await open('#journey');assert(await shown('#journey'));
    await open('');
    assert(await shown('#imagine'));
    assert.equal(await $('#ip-art svg').count(),1);
    assert.equal(await $('#ip-sound option').count(),18);
    await shot('start');await sweep();await shot('start-phone');
    await tap('#ip-help');await sweep();await shot('guide-phone');
    assert((await $('#ip-cast button').count())>=30);
    await tap('#ip-cast button:first-child');
    assert((await $('#ip-idea').inputValue()).length>1);
    await send('My kid loves dinosaurs and race cars. Make a space game for R.');
    assert(await shown('#ip-play'));assert.equal(await $('#ip-sound').inputValue(),'R');
    const first=await project();
    assert.equal(first.kind,'game');assert.equal(first.length,4);
    assert.deepEqual(Object.keys(first).sort(),['kind','length','manuscript','sound']);
    assert(!JSON.stringify(first).includes('My kid loves'));
    await shot('game-phone');await sweep();await resize(1280);await shot('game');
    await send('Make the dinosaur purple');
    const changed=await project();assert.notDeepEqual(changed,first);
    await tap('#ip-undo');assert.deepEqual(await project(),first);
    await tap('#ip-redo');assert.deepEqual(await project(),changed);
    await tap('#ip-history');assert.equal(await $('#ip-versions button').count(),2);
    await tap('#ip-versions button:last-child');assert.deepEqual(await project(),first);
    await tap('#ip-redo');assert.deepEqual(await project(),changed);
    await send('Make round 2 a swipe');
    assert((await project()).manuscript.pages[1].script.includes('on swipe '));
    assert.equal(await $('#ip-scenes button').nth(1).getAttribute('aria-pressed'),'true');
    await tap('#ip-play');assert.match(await read('#counter'),/2 of 4/i);await tap('#shelf-link');
    await send('Make round 3 a drag');
    await send('Practice SH');assert.equal(await $('#ip-sound').inputValue(),'SH');
    await tap('#ip-play');assert(await shown('#studio'));
    assert(await shown('#moves-button'));assert.equal(await read('#shelf-link'),'Back to chat');
    await resize(390);
    const client=await p.context().newCDPSession(p);
    const touch=(type,...touchPoints)=>client.send('Input.dispatchTouchEvent',{type,touchPoints});
    const gestures={tap:0,drop:0,swipe:0};
    for(let round=0;round<4;round++){
      assert.equal(await $('#scene-list').inputValue(),String(round));
      for(let attempt=0;attempt<16;attempt++){
        const turn=await p.evaluate(()=>{
          if(state.won)return null;
          const event=SonaScript.hint(step.script,state);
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
          return {event,start,end,expected:JSON.stringify(SonaScript.act(step.script,state,event))};
        });
        if(!turn)break;
        const {event,start,end}=turn;
        await touch('touchStart',start);
        if(end){
          await touch('touchMove',{x:(start.x+end.x)/2,y:(start.y+end.y)/2});
          await touch('touchMove',end);
        }
        await touch('touchEnd');
        assert.equal(await p.evaluate(()=>JSON.stringify(state)),turn.expected,'Touch '+event.type+' missed');
        gestures[event.type]++;
      }
      assert(await shown('#next'));
      if(round<3)await tap('#next');
    }
    assert(Object.values(gestures).every(n=>n>0));
    console.log('PASS four generated touch rounds',gestures);
    await tap('#shelf-link');assert(await shown('#imagine'));
    await send('Turn it into a mystery book');
    const book=await project();assert.equal(book.kind,'book');
    assert.equal(book.manuscript.pages.length,6);assert.equal(book.sound,'SH');
    await sweep();await shot('book-phone');
    await tap('#ip-scenes button:last-child');
    assert.equal(await read('#ip-lines'),book.manuscript.pages[5].text);
    await tap('#ip-play');assert(await shown('#book-tools'));
    await tap('#forward');await tap('#right');await tap('#shelf-link');
    await $('#ip-idea').fill('phone 208-555-0123 <img src=x>');
    await tap('#ip-send');assert(await shown('#ip-warning'));
    assert.deepEqual(await project(),book);
    assert.equal(await stored(),'{}');
    await tap('#ip-pin');assert(await shown('#files'));await tap('#file-confirm');
    assert(await shown('#journey'));assert.equal(await $('.j-episode').count(),4);
    assert(!(await stored()).includes('My kid loves'));
    await tap('#ip-return');assert(await shown('#imagine'));
    await tap('#ip-new');await tap('#ip-confirm');assert(!await shown('#ip-play'));
    for(let i=0;i<3;i++){
      await $('#ip-starters button').nth(i).tap();
      assert(await shown('#ip-play'),await read('#ip-warning'));
      await tap('#ip-new');await tap('#ip-confirm');
    }
    await tap('#ip-shelf');assert(await shown('#shelf'));
    await tap('#ip-return');await tap('#ip-journey');assert(await shown('#journey'));
    assert.deepEqual(errors,[]);
    console.log('PASS offline creator, layouts, privacy, game and book changes, undo and redo, play, export and journey save.');
  }finally{await browser.close();}
}
run().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>fs.rmSync(tmp,{recursive:true,force:true}));
