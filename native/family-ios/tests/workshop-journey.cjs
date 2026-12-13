// node tests/workshop-journey.cjs [built-html] [screenshots-folder]
// Offline browser checks. No address, user input, microphone, hosted service or network.
'use strict';
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const {createRequire}=require('node:module'),{pathToFileURL}=require('node:url');
const web=require('./studio-web.cjs'),review=path.resolve(__dirname,'../Review');
const {chromium}=createRequire(path.join(web,'package.json'))('playwright');
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'sona-journey-'));
const html=process.argv[2]?path.resolve(process.argv[2]):path.join(tmp,'Sona.html');
const proof=process.argv[3]&&path.resolve(process.argv[3]);
async function run(){
  if(!process.argv[2])execFileSync('python3',[path.join(review,'build-originals-preview.py'),web,html,'--journey-home']);
  const content=fs.readFileSync(html,'utf8');
  assert(content.includes("connect-src 'none'"));
  assert(content.includes('id="journey"'),'The workshop needs a Journey home');
  const browser=await chromium.launch({headless:true});
  try{
    const p=await browser.newPage({viewport:{width:1280,height:900},hasTouch:true,reducedMotion:'reduce',acceptDownloads:true});
    await p.context().setOffline(true);
    const errors=[];
    p.setDefaultTimeout(4500);
    p.on('pageerror',e=>errors.push(e.message));
    p.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
    p.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url());});
    const $=s=>p.locator(s),tap=s=>$(s).tap(),read=s=>$(s).innerText(),shown=s=>$(s).isVisible();
    const fits=async()=>{
      assert.deepEqual(await p.evaluate(()=>{
        const root=document.querySelector('dialog[open]')||document.documentElement;
        return [root,...root.querySelectorAll('.j-controls,.j-welcome,.j-actions,.j-episode,.j-player,#art-tools,.journey-tools')]
          .filter(e=>e.clientWidth&&e.scrollWidth>e.clientWidth+1).map(e=>e.id||e.className);
      }),[]);
    };
    const shot=async name=>{
      if(!proof)return;
      fs.mkdirSync(proof,{recursive:true});
      await p.screenshot({path:path.join(proof,name+'.jpg'),quality:90,fullPage:true});
    };
    const resize=async(width,height=844)=>{await p.setViewportSize({width,height});await fits();};
    const stored=()=>p.evaluate(()=>Object.keys(localStorage).filter(k=>k.startsWith('sona.journey.')).map(k=>JSON.parse(localStorage[k])));
    const file=pathToFileURL(html).href+'#journey';
    await p.goto(pathToFileURL(html).href+'#shelf');
    assert(await shown('#shelf'));
    await p.goto('about:blank');
    await p.goto(file);
    await p.evaluate(()=>document.fonts.ready);
    assert(await shown('#journey'));
    assert.equal(await $('.j-episode').count(),3);
    assert.deepEqual(await stored(),[]);
    await shot('home');
    for(const width of [1024,960,821,820,700,640,500,440,320,360,390])await resize(width);
    await shot('home-mobile');
    await tap('#draw-hero');await shot('draw-mobile');
    for(const width of [1280,700,600,390,320,390])await resize(width);
    const draw=async()=>{
      const b=await $('#hero-canvas').boundingBox();
      await p.mouse.move(b.x+b.width*.2,b.y+b.height*.3);
      await p.mouse.down();
      await p.mouse.move(b.x+b.width*.51,b.y+b.height*.78,{steps:22});
      await p.mouse.move(b.x+b.width*.78,b.y+b.height*.18,{steps:22});
      await p.mouse.up();
    };
    await draw();assert(await $('#use-hero').isEnabled());
    await tap('#hero-undo');assert(await $('#use-hero').isDisabled());
    await tap('#hero-redo');
    const hero=await p.evaluate(()=>{
      const c=document.createElement('canvas');c.width=c.height=300;
      const ctx=c.getContext('2d');
      ctx.fillStyle='#f9f9f7';ctx.fillRect(0,0,300,300);
      ctx.fillStyle='#3f317e';ctx.beginPath();ctx.arc(150,160,130,0,Math.PI*2);ctx.fill();
      ctx.fillStyle='#ff8890';ctx.beginPath();ctx.arc(150,150,120,0,Math.PI*2);ctx.fill();
      for(const x of [108,192]){
        ctx.fillStyle='#fff';ctx.beginPath();ctx.arc(x,126,28,0,Math.PI*2);ctx.fill();
        ctx.fillStyle='#292049';ctx.beginPath();ctx.arc(x-2,130,14,0,Math.PI*2);ctx.fill();
      }
      ctx.fillStyle='#453289';ctx.beginPath();ctx.arc(150,170,37,0,Math.PI);ctx.fill();
      return c.toDataURL().split(',')[1];
    });
    const upload=(name,mimeType,buffer)=>$('#paper-file').setInputFiles({name,mimeType,buffer});
    await upload('invalid.png','image/png',Buffer.from('invalid'));
    await p.waitForFunction(()=>document.getElementById('art-status').classList.contains('error'));
    await upload('my-art.png','image/png',Buffer.from(hero,'base64'));
    await $('#use-paper').waitFor();
    const alpha=()=>p.evaluate(()=>{
      const ctx=document.getElementById('hero-canvas').getContext('2d');
      return [ctx.getImageData(10,10,1,1).data[3],ctx.getImageData(182,209,1,1).data[3]];
    });
    assert.deepEqual(await alpha(),[0,255]);
    await $('#paper-level').fill('0');assert.deepEqual(await alpha(),[255,255]);
    await $('#paper-level').fill('35');await shot('photo');
    await tap('#use-paper');await tap('#use-hero');
    assert(await shown('#journey .j-avatar img'));assert.deepEqual(await stored(),[]);
    await tap('#save-journey');await tap('#confirm-save-journey');
    assert.equal((await stored()).length,1);
    await p.reload();assert(await shown('#journey .j-avatar img'));
    await tap('#continue-journey');
    assert(await shown('#objects [data-actor=hero] img'));
    await shot('play-mobile');
    const [dl]=await Promise.all([p.waitForEvent('download'),tap('#export')]);
    assert(!fs.readFileSync(await dl.path(),'utf8').includes('data:image'));
    await p.emulateMedia({reducedMotion:'no-preference'});
    await p.evaluate(()=>{
      window.tweens=[];window.played=[];
      const animate=Element.prototype.animate;
      Element.prototype.animate=function(frames,args){
        if(this.dataset.tween)window.tweens.push([this.dataset.tween,frames.length]);
        return animate.call(this,frames,args);
      };
      window.AudioContext=class{
        get state(){return 'running';} get currentTime(){return 0;}
        createOscillator(){return {frequency:{},connect(){},disconnect(){},stop(){},start(t){window.played.push([t,this.frequency.value]);}};}
        createGain(){return {connect(){},gain:{setValueAtTime(){},exponentialRampToValueAtTime(){},linearRampToValueAtTime(){}}};}
      };
    });
    await tap('#sound');
    await p.evaluate(()=>window.played=[]);
    await tap('#objects [data-actor=star]');
    assert.deepEqual(await p.evaluate(()=>window.tweens.map(w=>w[0])),['spin']);
    assert.equal(await p.evaluate(()=>window.played.length),4);
    await tap('#undo');await tap('#sound');
    await p.emulateMedia({reducedMotion:'reduce'});
    await p.evaluate(()=>{window.played=[];window.tweens=[];});
    await tap('#objects [data-actor=star]');
    assert.deepEqual(await p.evaluate(()=>[window.played.length,window.tweens.length]),[0,0]);
    await tap('#undo');
    for(const width of [320,390,760,821,1280])await resize(width);
    const solve=async()=>{
      for(let turn=0;turn<20;turn++){
        const slot=await p.evaluate(()=>{
          if(state.won)return -1;
          const e=SonaScript.hint(step.script,state);
          return events.findIndex(i=>JSON.stringify(i)===JSON.stringify(e));
        });
        if(slot<0){assert(await shown('#next'));return;}
        if(!await shown('#moves'))await tap('#moves-button');
        await $('#moves button').nth(slot).tap();
      }
      throw Error('Failed to complete the round');
    };
    await solve();await tap('#next');await tap('#shelf-link');
    await p.reload();await tap('#continue-journey');
    assert.match(await read('#counter'),/2 of 4/i);
    for(let r=1;r<4;r++){await solve();await tap('#next');}
    assert(await shown('#journey'));assert.equal(await $('.j-episode.done').count(),1);
    await tap('#continue-journey');assert(await shown('#book-tools'));
    await p.evaluate(()=>{
      window.said=[];window.voices=[{lang:'en-US',name:'Network',voiceURI:'remote',localService:false}];
      Object.defineProperty(window,'speechSynthesis',{value:{
        getVoices(){return window.voices;},speak(u){window.said.push([u.voice.voiceURI,u.text]);},
        cancel(){window.said.push('cancel');}
      }});
      window.SpeechSynthesisUtterance=class {constructor(text){this.text=text;}};
    });
    await tap('#narrate');assert.deepEqual(await p.evaluate(()=>window.said),[]);
    await p.evaluate(()=>window.voices.push({lang:'en-US',name:'Device',voiceURI:'local',localService:true}));
    await tap('#narrate');assert.deepEqual(await p.evaluate(()=>window.said),[['local',await read('#text')]]);
    await tap('#forward');assert.equal(await p.evaluate(()=>window.said.at(-1)),'cancel');
    await tap('#right');await tap('#forward');
    const ending=await read('#text');
    await shot('book');
    await p.evaluate(()=>{window.print=()=>window.printCalled=true;});
    await tap('#print-story');
    assert(await p.evaluate(()=>window.printCalled));
    assert.equal(await $('#paper .j-sheet').count(),6);
    const pdf=await p.pdf({format:'Letter',printBackground:true});
    assert.equal((pdf.toString('latin1').match(/\/Type \/Page\b/g)||[]).length,6);
    if(proof)fs.writeFileSync(path.join(proof,'story.pdf'),pdf);
    await tap('#forward');assert(await shown('#journey'));
    assert.equal(await $('.j-episode.done').count(),2);
    await tap('#sequel');
    const idea=await $('#idea').inputValue();
    assert(idea.includes(ending));assert(!idea.includes('data:'));
    await tap('#prepare');assert(await shown('#request'));
    assert(!(await $('#request').inputValue()).includes('data:image/'));
    p.on('dialog',d=>d.accept());
    await tap('#clear-draft');await tap('#close-builder');
    await tap('#continue-journey');
    for(let r=0;r<4;r++){await solve();await tap('#next');}
    await p.reload();assert.equal(await $('.j-episode.done').count(),3);
    await shot('completed');
    await tap('#add-chapter');await $('#episode-picker').selectOption({index:0});await tap('#pin-chapter');
    assert.equal(await $('.j-episode').count(),4);
    await tap('#shelf-link');assert(await shown('#shelf'));await tap('#journey-link');
    assert(await shown('#journey'));
    await tap('#save-journey');await tap('#reset-journey');
    assert.deepEqual(await stored(),[]);
    assert(await shown('#world-switch'));
    await tap('#world-switch');assert.equal(await $('.j-episode').count(),0);
    await tap('#create');await $('#make-game').waitFor();await shot('rules');
    for(const width of [320,390,640,760,820,1080,1280])await resize(width);
    const examples=$('#rule-examples button');
    assert.equal(await examples.count(),6);
    for(const b of await examples.all()){
      await b.tap();
      assert(await $('#play-design').isEnabled(),await b.innerText());
      assert.equal(await $('#instant-rounds button').count(),4);
    }
    await tap('#instant-rounds button:nth-child(4)');
    await tap('#generated summary');
    assert.match(await read('#generated-code'),/on tap/);
    await $('#game-directions').fill('');
    await tap('#compose summary');
    await $('#move-action').selectOption('drag');
    await $('#move-actor').selectOption('fox');
    await $('#move-target').selectOption('leaf');
    await tap('#move-add');
    assert.equal(await $('#game-directions').inputValue(),'drag the fox to the leaf.');
    assert.match(await read('#generated-code'),/on drop/);
    await resize(390);await shot('rules-mobile');await fits();await resize(1280);
    await $('#game-directions').fill('bad https://example.invalid');
    await p.waitForFunction(()=>document.getElementById('play-design').disabled);
    await tap('#rule-examples button:nth-child(1)');
    await tap('#play-design');assert(await shown('#revise-design'));
    for(let n=0;n<4;n++){await solve();if(n<3)await tap('#next');}
    await tap('#revise-design');
    await $('#game-directions').fill('At sunset, tap the frog twice, then drag it to the moon.');
    await $('#local-sound').selectOption('L');
    await tap('#play-design');
    assert.equal(await p.evaluate(()=>activities[index].sound),'L');
    assert((await p.evaluate(()=>step.script)).includes('on drop'));
    await tap('#pin-design');await tap('#file-confirm');
    await tap('#save-journey');await tap('#confirm-save-journey');
    assert(!JSON.stringify(await p.evaluate(()=>Object.values(localStorage))).includes('At sunset, tap the frog twice'));
    await p.reload();assert.equal(await $('.j-episode').count(),1);
    await tap('#create');await tap('#rule-examples button:nth-child(5)');
    await tap('#play-design');await tap('#pin-design');await tap('#file-confirm');
    assert.equal((await stored())[0].chapters[1].role,'','Painted actors should keep their color changes visible');
    await tap('#draw-hero');await draw();await tap('#use-hero');
    await tap('#continue-journey');
    assert.equal(await $('#hero-role').inputValue(),'');
    assert(!await shown('#objects [data-actor=hero] img'));
    await $('#hero-role').selectOption('hero');
    assert(await shown('#objects [data-actor=hero] img'));
    await tap('#shelf-link');
    await tap('#world-switch');assert.equal(await $('.j-episode').count(),3);
    assert.deepEqual(errors,[]);
    console.log('PASS Journey navigation, local art, 8 episode rounds, story fork, local speech and audio hooks, PDF, continuity, private maps, 6 rule examples, 4 created rounds, revisions and reset.');
  }finally{await browser.close();}
}
run().finally(()=>fs.rmSync(tmp,{recursive:true,force:true})).catch(e=>{console.error(e);process.exitCode=1;});
