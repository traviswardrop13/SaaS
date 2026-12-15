// Exercise the shared VM exactly as the player, service and JSCore bridge do.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const require=createRequire(import.meta.url);
const player=require('../public/studio-script.js');
const author=require('../public/studio-original.js');
const catalog=require('../public/studio-catalog.json');
const clone=x=>JSON.parse(JSON.stringify(x));
const browser={window:{}};
for(const file of ['script','original']){
  const src=readFileSync(new URL('../public/studio-'+file+'.js',import.meta.url),'utf8');
  vm.runInNewContext(src,browser,{codeGeneration:{strings:false,wasm:false}});
}
const tap=id=>({type:'tap',id,target:''});
const stage=[
  'scene 384387 90DFB0',
  'put hero 🐸 20 65 22 still',
  'put pond 💧 78 65 23 still',
  'put moon 🌙 48 19 16 still',
  'put bell 🔔 25 23 12 still',
  'put star ⭐ 73 20 14 still',
  'draw hero oval 549F41 50 50 38 28',
  'say Tap the frog to cross the pond!'
].join('\n')+'\n';
const jump='arc hero 78 55 30 600; shake pond 4 300; spin star -1 420; spring bell 27 46 710';
const tune='melody 120 60 64 67 72';
const program=stage+[
  'on tap hero if hero.x = 20 -> '+jump+'; '+tune+'; say Ring the bell!',
  'on tap bell if hero.y = 55 and bell.y = 46 and star.visible = 1 -> chord 370 60 64 67; hide star; say Tap the moon!',
  'on tap moon if star.visible = 0 -> win'
].join('\n');
const start=player.start(program,false);
assert.ok(start,player.inspect(program,false).error);
assert(!('motion' in start || 'music' in start));
const before=clone(start);
const next=player.act(program,start,tap('hero'));
assert.deepEqual(start,before);
assert.deepEqual(next.motion,[
  {kind:'arc',id:'hero',fromX:20,fromY:65,power:30,ms:600},
  {kind:'shake',id:'pond',fromX:78,fromY:65,power:4,ms:300},
  {kind:'spin',id:'star',fromX:73,fromY:20,power:-1,ms:420},
  {kind:'spring',id:'bell',fromX:25,fromY:23,power:0,ms:710}
]);
assert.deepEqual(next.music,{kind:'melody',ms:120,notes:[60,64,67,72]});
assert.deepEqual(next.actors.map(a=>[a.x,a.y]),[[78,55],[78,65],[48,19],[27,46],[73,20]]);
assert.deepEqual(player.hint(program,clone(next)),tap('bell'));
assert.deepEqual(player.events(program,clone(next)),{events:[tap('bell')]});
const second=player.act(program,clone(next),tap('bell'));
assert(!('motion' in second));
assert.deepEqual(second.music,{kind:'chord',ms:370,notes:[60,64,67]});
assert.deepEqual(player.hint(program,second),tap('moon'));
const final=player.act(program,clone(second),tap('moon'));
assert(final.won);
assert(!('motion' in final || 'music' in final));
assert.deepEqual(player.events(program,final),{events:[]});
assert.equal(player.act(program,next,tap('hero')),null);
assert.equal(player.playability(program).status,'clear');
assert.equal(player.playability(program).states,3);
assert.equal(player.playability(program).transitions,3);
let browserState=browser.window.SonaScript.start(program,false);
for(const [evt,expected] of [[tap('hero'),next],[tap('bell'),second],[tap('moon'),final]]){
  browserState=browser.window.SonaScript.act(program,clone(browserState),evt);
  assert.deepEqual(clone(browserState),expected);
}
console.log('PASS timed cues follow a single event, update guards immediately and survive JSON bridge round trips');

// A free-play musical instrument can sound the same note twice without
// growing the action graph, changing gameplay or inserting timer events.
const free=stage+'on tap bell -> melody 100 48 48 72 72 84 84 48 48\non tap moon -> spin moon 1 500; win';
const fresh=player.start(free,false);
let state=fresh;
for(let i=0;i<28;i++){
  state=player.act(free,clone(state),tap('bell'));
  assert.equal(state.music.notes.length,8);
  const {music,...rest}=state;
  assert.deepEqual(rest,fresh);
}
assert.equal(player.playability(free).states,1);
assert.equal(player.playability(free).transitions,2);
assert.deepEqual(player.hint(free,state),tap('moon'));
const finish=player.act(free,state,tap('moon'));
assert(finish.won && finish.motion[0].kind==='spin' && !('music' in finish));
assert.deepEqual(player.events(free,clone(finish)),{events:[]});

// A path with a valid solution AND a broken side path still needs repair.
const trapped=stage+'on tap hero -> arc hero 60 40 5 700\non tap moon if hero.x = 20 -> win';
assert.equal(player.playability(trapped).status,'trapped');
assert.deepEqual(player.playability(trapped).path,[tap('hero')]);

const sample=player.sampleMotion;
const [arc,shake,spin,spring]=next.motion;
assert.deepEqual(sample(arc,78,55,0),{x:20,y:65,rotation:0});
assert.deepEqual(sample(arc,78,55,300),{x:49,y:30,rotation:0});
assert.deepEqual(sample(arc,78,55,600),{x:78,y:55,rotation:0});
assert.deepEqual(sample(arc,78,55,9e6),{x:78,y:55,rotation:0});
assert(sample(shake,78,65,25).x>80);
assert(sample(shake,78,65,225).x<78.5);
assert.equal(sample(spin,73,20,210).rotation,-180);
assert.equal(sample(spin,73,20,420).rotation,-360);
assert(sample(spring,27,46,185).y>46);
for(const m of next.motion){
  const {x,y}=next.actors.find(a=>a.id===m.id);
  for(let ms=0;ms<=1000;ms+=7.5){
    const at=sample(m,x,y,ms);
    assert(at.x>=0 && at.x<=100 && at.y>=0 && at.y<=100 && Math.abs(at.rotation)<=720);
    assert.deepEqual(at,clone(browser.window.SonaScript.sampleMotion(clone(m),x,y,ms)));
  }
}
for(const args of [[null,20,30,5],[arc,Infinity,35,0],[arc,20,35,NaN],[arc,20,-1,90],
  [{...arc,kind:'open'},50,50,55],[{...arc,ms:0},70,60,55],[{...arc,power:2000},70,60,55]]){
  assert.equal(sample(...args),null);
}
console.log('PASS projectile, damped spring, spin and shake samples, no clock authority, repeatable instruments and finite trap analysis');

for (const line of [
  'arc hero 0 100 1 120','arc hero 100 0 45 990','spring moon 100 0 990',
  'shake bell 8 120','spin hero 2 120','spin hero -2 990',
  'melody 60 48','melody 240 48 84 60 67 60 69 54 61','chord 600 48 60 72 84','chord 60 84'
])assert.ok(player.start(stage+'on tap hero -> '+line+'; win',false),line);
for(const line of [
  'arc hero 25 30 0 600','arc hero 25 30 10 119','arc hero 25 30 10 991','arc none 25 30 2 120',
  'arc hero 105 30 40 900','arc hero 25 30 46 600','arc hero 25 30 28.5 600','arc hero 25 30 5',
  'spring hero 75 -1 520','spring hero 88 30 1000','spring hero 55 55 350 1','spring hero 25 80 NaN',
  'spin hero 0 200','spin hero 3 300','spin hero 1 Infinity','shake pond 0 440','shake hero 9 900',
  'shake hero 4 500; spin hero -1 600',jump+'; spin moon 1 600','arc hero 60 60 10 600; move hero 10 20',
  'swap moon hero; spring hero 15 45 330','shake pond 1 120; shift pond 2 -8','spin star 1 340; swap star pond',
  'chord 200 60 60','chord 601 60','chord 80 60 70 74 77 79','chord 100','chord 120 55; melody 130 60',
  'melody 120 48 50 51 52 53 54 55 56 57','melody 80 47','melody 60 85','melody 240 64.5',
  'melody 241 72','melody 59 72','melody 120 60; melody 120 70','melody 240 https://example.org'
]){
  const draft=stage+'on tap hero -> '+line+'; win';
  assert.equal(player.start(draft,false),null,line);
  assert(!player.inspect(draft,false).ok,line);
}
for(const change of [
  x=>x.music.kind='sound',x=>x.music.notes[0]=9999,x=>x.music.notes[0]=61,x=>x.music.notes=[],
  x=>x.music.ms=85,x=>x.music.href='remote',x=>x.music=null,x=>x.music.notes[0]='60',
  x=>x.motion.length=0,x=>x.motion.push(x.motion[0]),x=>x.motion[0].fromX=-1,
  x=>x.motion[0].power=31,x=>x.motion[0].ms=0,x=>x.motion[0].id='bell',
  x=>x.motion[1].fromX=90,x=>x.motion[2].rotation=123,x=>x.motion[3].kind='arc',
  x=>x.motion[0]=null,x=>x.motion=null,x=>x.actors[0].x=80,
  x=>x.music=second.music,x=>x.motion=second.motion
]){
  const corrupted=clone(next);
  change(corrupted);
  assert.equal(player.events(program,corrupted),null);
  assert.equal(player.act(program,corrupted,tap('bell')),null);
  assert.equal(player.hint(program,corrupted),null);
}
const legacy=stage+'on tap hero -> win';
const flat=player.start(legacy,false);
assert.equal(player.events(legacy,{...flat,music:next.music}),null);
assert(!('motion' in player.act(legacy,flat,tap('hero'))));
assert.equal(player.start(stage.split('say')[0]+'melody 120 72',true),null);
console.log('PASS action limits, untrusted cue readback, conflicting moves, forbidden audio sources and legacy compatibility');

const brief={kind:'game',sound:'R',length:4,idea:'Make a singing frog jump from lily to lily.'};
const story={...brief,kind:'book'};
const prompt=author.request(brief,catalog),storyPrompt=author.request(story,catalog);
assert.match(prompt.system,/arc id X Y/);
assert.match(prompt.system,/melody MS/);
assert.match(prompt.system,/hero/);
assert.doesNotMatch(storyPrompt.system,/melody MS/);
const manuscript={title:'The Lily Choir',left:'',right:'',
  pages:author.words(brief,catalog).map((word,i)=>({text:'Look for the '+word+'.',script:program.replace('600;',String(610+i*10)+';')}))};
const id='129e9ea7-d95d-440d-bb9e-8a09247c71a0';
const built=author.compile(brief,manuscript,catalog,id);
assert.ok(built && author.read(clone(built),catalog));
assert.match(author.request({...brief,previous:manuscript,pageIndex:0},catalog).system,/chord MS/);
assert.deepEqual(clone(browser.window.SonaOriginal.compile(brief,manuscript,catalog,id)),built);
console.log('PASS writer guidance, browser/server parity, same scene safety and single-round revision grammar');
