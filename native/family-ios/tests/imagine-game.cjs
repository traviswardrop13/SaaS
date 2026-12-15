// Offline game writing. Exercise every move with the bundled SonaScript runtime.
// node tests/imagine-game.cjs [web-checkout] [--stress] [--budget]
'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const content=path.resolve(__dirname,'../SonaNativePreview/Content');
const catalog=require(path.join(content,'StudioCatalog.json'));
const game=require('../Review/imagine-game.js');
const art=require('../Review/imagine-art.js');
const sandbox={window:{}};
vm.createContext(sandbox,{codeGeneration:{strings:false,wasm:false}});
for(const f of ['StudioScript','StudioOriginal']) vm.runInContext(fs.readFileSync(path.join(content,f+'.txt'),'utf8'),sandbox);
for(const f of ['art','game']) vm.runInContext(fs.readFileSync(require.resolve('../Review/imagine-'+f+'.js'),'utf8'),sandbox);
const {SonaOriginal,SonaScript,SonaImagineGame}=sandbox.window;
const settings=['space','ocean','forest','city','sunset','snow','castle','farm','volcano','sky'];
const actions=['tap','drag','swipe','paint'];
const plan={hero:'trex',friend:'robot',object:'cupcake',color:'AA55FF',setting:'space',music:true,actions,difficulty:2};
const banks=Object.keys(catalog.words);
function brief(sound){return {kind:'game',length:4,sound,idea:'An adventure with friends.'};}
function words(sound){return SonaOriginal.words(brief(sound),catalog);}
const totals={games:0,rounds:0,moves:0,choices:0,longest:0};
const ids=['hero','pal','gift'];
function check(program,action,p,detailed){
  const script=program.script;
  totals.rounds++;
  totals.longest=Math.max(totals.longest,script.length);
  assert(script.length<=3200 && script.split('\n').length<=80,'Script budget');
  const {ok,error}=SonaScript.inspect(script,false);
  assert(ok,error+'\n'+script);
  assert.equal(SonaScript.playability(script).status,'clear','Partial or trapped route');
  assert.match(script,{tap:/^on tap /m,drag:/^on drop /m,swipe:/^on swipe /m,paint:/\bpaint (?:hero|pal|gift) \d+ [A-F0-9]{6}/}[action]);
  assert.equal(/\b(chord|melody) /.test(script),p.music);
  if(!detailed)return;
  const start=SonaScript.start(script,false);
  assert(ids.every(id=>start.actors.some(a=>a.id===id&&a.art&&a.art.length>=7)));
  if(p.color) assert(start.actors.find(a=>a.id==='hero').art.some(x=>x.color===p.color));
  const live=[start],visited=new Set(),wins=new Set();
  let choices=0;
  for (const here of live) {
    const key=JSON.stringify([here.score,here.memory,here.actors,here.sky]);
    if(visited.has(key))continue;
    visited.add(key);
    assert(visited.size<90);
    const pieces=here.actors.filter(a=>a.visible);
    for(const [i,a] of pieces.entries()){
      assert(a.y>=a.size/2 && a.y<=100-a.size/2 && a.x*1.34>=a.size/2 && (100-a.x)*1.34>=a.size/2);
      for(const b of pieces.slice(0,i)) {
        assert(Math.hypot((a.x-b.x)*1.34,a.y-b.y)>=(a.size+b.size)/2,
               'Overlap '+a.id+' '+b.id+'\n'+script);
      }
    }
    if(here.won){wins.add(key);continue;}
    const {events}=SonaScript.events(script,here);
    assert(events.length>=1 && events.length<=4);
    assert(SonaScript.hint(script,here));
    if(events.length>1){choices++;totals.choices++;}
    for(const e of events){
      const there=SonaScript.act(script,here,e);
      assert(there && there.motion && there.motion.length>0);
      assert.equal(!!there.music,p.music);
      assert(there.score>here.score);
      if(there.won)assert(there.score>=3&&there.score<=7);
      live.push(there);
      totals.moves++;
    }
  }
  assert(choices>0 && wins.size>=2,'Two distinct finishes required');
  if(action==='paint') assert(/\bpaint /.test(script)&&live.some(state=>state.actors.some((a,i)=>a.art&&
      a.art.some((layer,j)=>layer.color!==start.actors[i].art[j].color))));
}
function play(p,sound,detailed=true){
  const w=words(sound),book=game.create(p,w);
  const expected=JSON.stringify(SonaImagineGame.create(p,w));
  assert.equal(JSON.stringify(book),expected);
  assert.equal(new Set(book.pages.map(x=>x.script)).size,4);
  book.pages.forEach((page,i)=>{
    assert.equal(page.text.toLowerCase().split(/[^a-z]+/g).filter(x=>x===w[i]).length,1,page.text);
    check(page,p.actions[i],p,detailed);
  });
  const item=SonaOriginal.compile(brief(sound),book,catalog,'11111111-2222-3333-4444-555555555555');
  assert(item&&SonaOriginal.read(item,catalog),JSON.stringify([p,book.title,book.pages.map(f=>f.text)]));
  totals.games++;
  return book;
}
// Dense illustrations plus two color options per subject used to exceed
// the VM budget when all three picked pieces had many drawing layers.
const dense={...plan,hero:'dragon',friend:'rainbow',object:'kitten',setting:'volcano',difficulty:3,actions:Array(4).fill('paint')};
const rich=play(dense,'R');
const quiet=play({...dense,music:false},'R');
for(let i=0;i<4;i++)assert.equal(rich.pages[i].script.replace(/(?:melody|chord) [0-9 ]+;/g,''),quiet.pages[i].script);
play({...dense,hero:'kitten',friend:'rainbow',object:'lightning',plot:'race'},'R');
const plots=['party','mystery','rescue','race'].map(plot=>play({...plan,plot},'TH'));
assert.equal(new Set(plots.map(game=>game.title)).size,4);
assert(plots[3].pages.every(page=>page.script.includes('put racer ')&&page.script.includes('shift racer')));
// Repeating a requested mechanic should still change how the game plays.
const web=process.argv.slice(2).find(s=>!s.startsWith('--'));
const {audit}=require(path.resolve(web||require('./studio-web.cjs'),'public/studio-playtest.js'));
for(const action of actions){
  const source=game.create({...plan,actions:Array(4).fill(action)},words('R'));
  const review=audit(brief('R'),source,catalog);
  assert.equal(review.summary.distinctGameplay,4,action+' needs four distinct goals');
}
const first=play(plan,'R');
const changed=play({...plan,actions:['tap','swipe','swipe','paint']},'R');
for(let j=0;j<4;j++)assert.equal(first.pages[j].script===changed.pages[j].script,j!==1);
const easy=play({...plan,difficulty:1},'S'),hard=play({...plan,difficulty:3},'S');
for(let j=0;j<4;j++)assert(SonaScript.playability(hard.pages[j].script).states>SonaScript.playability(easy.pages[j].script).states);
for(let i=0;i<art.keys.length;i++){
  play({...plan,hero:art.keys[i],friend:art.keys[(i+2)%art.keys.length],object:art.keys[(i+8)%art.keys.length],
    music:i%2===0,color:i%3?'':'195BB9',setting:settings[i%settings.length],difficulty:i%3+1,
    actions:Array(4).fill(actions[i%4])},banks[i%banks.length]);
}
for(const invalid of [{hero:'unknown'},{object:plan.hero},{actions:['tap']},{setting:'__proto__'},
  {actions:['tap','tap','swipe','win']},{friend:'constructor'},{color:'FFF\non tap hero -> win'},{difficulty:100},{music:'no'}]){
  assert.throws(()=>game.create({...plan,...invalid},words('R')));
}
assert.throws(()=>game.create(plan,['a','b','c','d\nwin']));
if(process.argv.includes('--stress')){
  let random=3781;
  const next=n=>((random=Math.imul(1664525,random)+1013904223>>>0)>>>9)%n;
  const pick=items=>items[next(items.length)];
  for(let i=0;i<500;i++) {
    const items=art.keys.slice();
    const take=()=>items.splice(next(items.length),1)[0];
    play({hero:take(),friend:take(),object:take(),setting:pick(settings),music:!!next(2),difficulty:next(3)+1,
      plot:pick(['party','race','mystery','rescue']),color:pick(['FFFFFF','','FD5982','0487CB']),actions:Array.from({length:4},()=>pick(actions))},pick(banks),false);
  }
}
if(process.argv.includes('--budget')){
  // Exhaust every ordered role assignment with the densest move and each plot.
  // Compact scenes retain the two palette choices and every active gesture.
  let checked=0;
  const targets=words('R');
  for(const plot of ['race','rescue','party','mystery']){
    for(const hero of art.keys)for(const friend of art.keys)for(const object of art.keys){
      if(new Set([hero,friend,object]).size<3)continue;
      const source=game.create({...dense,hero,friend,object,plot},targets);
      for(const {script} of source.pages){
        assert(script.length<=3200 && script.split('\n').length<=80);
        assert((script.match(/\bpaint (hero|pal|gift) /g)||[]).length>=6);
        checked++;
      }
    }
  }
  console.log('PASS',checked,'high-detail coloring rounds within the script limits');
}
console.log('PASS all subjects, settings, sounds, per-round changes and playable routes',totals);
