// No live model, credentials, child records, or network required.
import assert from 'node:assert/strict';
import {readFileSync, existsSync} from 'node:fs';
import {createRequire} from 'node:module';
import {runInNewContext} from 'node:vm';
import {randomUUID} from 'node:crypto';
import {fileURLToPath} from 'node:url';
process.chdir(fileURLToPath(new URL('..', import.meta.url)));
const read = f => readFileSync(f,'utf8');
const catalog = JSON.parse(read('lib/studioRuntime/studio-catalog.json'));
const {words, interests} = catalog;
const bank = runInNewContext('(' + read('public/sona.js').match(/const WORDS = (\{[\s\S]*?\n  \});/)[1] + ')');
for(const [sound,items] of Object.entries(bank)) {
  const starting = items.filter(x=>x.pos==='i').map(x=>({word:x.w,emoji:x.e}));
  if(starting.length) assert.deepEqual(words[sound], JSON.parse(JSON.stringify(starting)));
  else assert.equal(words[sound], undefined);
}
assert.equal(new Set(interests.map(x=>x.tag)).size, interests.length);
for(const i of interests) {
  assert.ok(existsSync('public/assets/crafted/buddy-'+i.buddy+'-v2.webp'));
  assert.ok(existsSync('public/assets/crafted/customize-'+i.world+'-v2.webp'));
}
const window = {};
runInNewContext(read('lib/studioRuntime/studio-brief.js'), {window});
const defaults = {kind:'game',sound:'S',interests:[],tone:'adventure',play:'find',length:6,revision:0};
const parse = (m, prior) => JSON.parse(JSON.stringify(window.SonaBrief.parse(m,prior,catalog,defaults)));
const first = parse('My kid loves Pikachu and rockets. He is working on the letter R sound. A matching game please!');
assert.deepEqual(first,{...defaults,interests:['lightning','space'],sound:'R',play:'match'});
const next = parse('Make it a shorter, silly book. Add dinosaurs!', first);
assert.equal(next.sound,'R');
assert.equal(next.kind,'book');
assert.equal(next.length,4);
assert.equal(next.tone,'silly');
assert.ok(next.interests.includes('dinosaurs') && next.interests.includes('lightning'));
assert.equal(next.revision,1);
assert.deepEqual(parse('No dinosaurs. Just soccer instead',next).interests,['soccer']);
assert.deepEqual(parse('Something about dinosaurs and space for /sh/').sound,'SH');
assert.equal(parse('My kid\u2019s favorite is a rabbit').sound,'S');
assert.equal(parse('It is Emma Smith at 555-0123').interests.length,0);
assert.equal(parse('Pirates with a missing map').sound,'S');
assert.equal(parse('Cats!').interests[0],'cats');
assert.equal(parse('Let’s use L instead',first).sound,'L');
assert.equal(parse('A sequence game',next).play,'sequence');
const require = createRequire(import.meta.url), ts = require('typescript');
let reviewPayload;
let review = "SAFE", reply, submitted, calls = 0, allow = true;
class Model {
  messages = {create: async data => { calls++; if(data.system.startsWith("You review")) reviewPayload=data.messages[0].content; if(data.system.startsWith("You review")) return {stop_reason:"end_turn",content:[{type:"text",text:review}]}; submitted=data; return reply; }};
}
const mod = {exports:{}};
const js = ts.transpileModule(read('lib/studio.ts'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
let store=async()=>allow?1:-1;
const fixture = id => id==='@anthropic-ai/sdk'? Model : id.endsWith('studio-catalog.json') ? catalog
  : id==='@/lib/slpAuth' ? {kvConfigured:()=>true,kvCmd:command=>store(command)}
  : id==='@/lib/rateLimit' ? {RL_SPEND_SCRIPT:'-- rl:spend'} : id==='@/lib/studioRuntime/studio-brief.js' ? window.SonaBrief : require(id);
let utc = '2026-12-20T23:55:00.000Z';
class TestClock extends Date { constructor(){super(utc);} }
new Function('require','module','exports','Date',js)(fixture,mod,mod.exports,TestClock);
const {readBrief,readActivity,generateStudio}=mod.exports;
assert.deepEqual(readBrief(first),first);
for (const bad of [{sound:'THV'},{length:100},{revision:NaN},{interests:['Pikachu']},{interests:['__proto__']},{play:'code'},{kind:'link'},{sound:'constructor'},{interests:[]},{interests:['space','space']},{name:'Eli'},{interests:['space','my full name']}]) assert.equal(readBrief({...first,...bad}), null, JSON.stringify(bad));
delete process.env.ANTHROPIC_API_KEY;
const world = {...first, play:"world", length:4, design:{vehicle:"rover", hero:"unicorn", difficulty:"easy", palette:"mint", mission:"rescue"}};
assert.deepEqual(readBrief(world),world);
for (const invalid of [{hero:"a child"}, {palette:"file://"}, {url:"https://example.com"}, {mission:"drive"}, {vehicle:"__proto__"}, {difficulty:"all"}]) {
  assert.equal(readBrief({...world, design:{...world.design,...invalid}}),null);
}
for (const fields of [{kind:"book"},{play:"match"},{design:null},{design:undefined}]) {
  assert.equal(readBrief({...world,...fields}),null);
}
const actor='clinician@example.invalid';
for(const sound of Object.keys(words)) for(const kind of ['book','game']) for(const tone of ['silly','calm','adventure']){
  const brief={...next,sound,kind,tone};
  const {activity,source}=await generateStudio(brief,actor);
  assert.equal(source,'guided');
  assert.equal(activity.steps.length, brief.length);
  assert.deepEqual(readActivity(activity),activity);
  assert.equal(new Set(activity.steps.map(s=>s.word)).size, brief.length);
  assert.ok(!JSON.stringify(activity).match(/Pikachu|example.invalid/i));
}
const sample=(await generateStudio(first,actor)).activity;
assert.match(sample.steps[0].text, /lightning bolts and planets/);
for (const {tag} of interests) {
  const extra = tag === "lightning" ? "construction" : "lightning";
  for (const sound of Object.keys(words)) {
    const brief = {...next, sound, interests:[tag,extra], length:6, tone:'silly'};
    const draft = window.SonaBrief.guided(brief,catalog,randomUUID());
    assert.ok(readActivity(draft), tag + " / " + sound);
    for(const line of draft.steps) {
      assert.ok(!line.text.includes('undefined') && line.text.toLowerCase().split(/[^a-z]+/).includes(line.word));
    }
  }
}
const dino = window.SonaBrief.guided({...first,interests:["dinosaurs"]},catalog,randomUUID());
assert.equal(dino.title,"Dinosaur Match");
for(const bad of [{id:'not-an-id'},{buddy:'../../unnamed'},{world:'home'},{title:'<img src=x>'},{id:randomUUID(),steps:[]},{title:'Call me at 555-0123'},{title:'Pikachu runs'},{kind:'script'},{title:'https://unsafe.invalid'},{title:'You are cured'}]) assert.equal(readActivity({...sample,...bad}),null);
for(const bad of [{word:'table'},{word:'rr'},{item:'https://bad'},{emoji:'🦝'},{world:'any'},{text:'<script>'},{text:'Meet me in secret.'}]){
  const steps=sample.steps.map((s,i)=>i?s:{...s,...bad});
  assert.equal(readActivity({...sample,steps}),null,JSON.stringify(bad));
}
process.env.ANTHROPIC_API_KEY='stub-for-local-fixture';
process.env.SONA_STUDIO_MODEL='test-model';
process.env.SLP_AUTH_SECRET='test-only-no-real-secret';
const manuscript={title:'The Little Spark', steps:sample.steps.map(({word,world},i)=>({word,world,text:'A little spark lit up the '+word+'.',tag:i%2?'space':'lightning'}))};
function response(value) { return {stop_reason:'end_turn',content:[{type:'text',text:JSON.stringify(value)}]}; }
reply=response(manuscript);
// A paid Originals launch must not silently pay for Guided too.
delete process.env.SONA_STUDIO_GUIDED_AI;
process.env.SONA_STUDIO_ENABLED='1';
process.env.SONA_STUDIO_ORIGINALS='1';
assert.equal((await generateStudio(first,actor)).source,'guided');
process.env.SONA_STUDIO_GUIDED_AI='1';
process.env.SONA_STUDIO_OPERATOR='staging';
process.env.NODE_ENV='production';
assert.equal((await generateStudio(first,actor)).source,'guided');
process.env.NODE_ENV='test';
process.env.VERCEL='1';
assert.equal((await generateStudio(first,actor)).source,'guided');
delete process.env.VERCEL;
delete process.env.VERCEL_ENV;
delete process.env.NODE_ENV;
assert.equal((await generateStudio(first,actor)).source,'guided');
process.env.NODE_ENV='test';
assert.equal(calls,0);
const generated=await generateStudio(first,actor);
assert.equal(generated.source,'ai');
assert.equal(generated.activity.title,manuscript.title);
assert.equal(calls,2);
assert.ok(!JSON.stringify(submitted).includes(actor));
assert.ok(!JSON.stringify(submitted).includes('Pikachu'));
assert.ok(JSON.stringify(submitted).includes('lightning'));
review='REJECT'; assert.equal((await generateStudio(first,actor)).source,'guided'); review='SAFE';
for(const broken of [{...reply,stop_reason:'refusal'},response({...manuscript,title:'Book by Pikachu'}),response({...manuscript,steps:manuscript.steps.slice(1)}),response({title:'Robots',steps:manuscript.steps.map(s=>({...s,text:'School address please'}))}),response({title:'Oops',steps:manuscript.steps.map(s=>({...s,word:'knife'}))})]) {
  reply=broken;assert.equal((await generateStudio(first,actor)).source,'guided');
}
const scene={motif:'rocket',layout:2,pose:'peek',weather:'stars'};
const levels=['dig','putt','skate','pet'].map((engine,i)=>({engine,goal:2+i,variant:i%3,obstacle:'fog',reward:'seed'}));
const authored={...manuscript,steps:manuscript.steps.slice(0,4).map(s=>({...s,scene})),levels};
const custom={...world,rules:{goal:3,reward:"shell",obstacle:"wind"},engines:['dig','putt']};
assert.deepEqual(readBrief(custom),custom);
for(const rules of [{},{url:"x"},{goal:null},{goal:7},{reward:"@name"},{obstacle:"custom"},[],null]){
  assert.equal(readBrief({...world,rules}),null);
}
assert.equal(readBrief({...first,rules:{goal:3}}),null);
for (const engines of [null,[],['prototype'],['__proto__'],['x'],[{}],['dig','putt','skate','pet','cook']]) {
  assert.equal(readBrief({...world,engines}),null);
}
assert.equal(readBrief({...first,engines:['dig']}),null);
reply=response(authored);
const premiere=await generateStudio(custom,actor);
assert.equal(premiere.source,'ai');
assert.deepEqual(premiere.activity.levels.map(v=>v.engine),levels.map(v=>v.engine));
const project=premiere.activity;
assert.ok(project.levels.every(v=>v.goal === 3 && v.obstacle === "none" && v.reward === "shell"));
for(const invalid of [{goal:0},{engine:'__proto__'},{reward:'code'},{seed:-1},{variant:4},{obstacle:'sharks'},{extra:'any'},{scene:{...project.steps[0].scene,layout:1}}]){
  const levels=project.levels.map((v,i)=>i?v:{...v,...invalid});
  assert.equal(readActivity({...project,levels}),null);
}
for(const invalid of [{goal:1},{engine:'band'},{reward:'other'},{prompt:'render anything'}]){
  reply=response({...authored,levels:levels.map((v,i)=>i?v:{...v,...invalid})});
  assert.equal((await generateStudio(custom,actor)).source,'guided');
}
const alternate=authored.steps.slice(2).map(v=>({...v,text:'The '+v.word+' sailed home.'}));
const branch={title:authored.title,steps:authored.steps,fork:{left:'Follow the light',right:'Set sail',alternate}};
const story={...first,kind:'book',play:'find',length:4};
reply=response(branch);
const adventure=await generateStudio(story,actor);
assert.equal(adventure.source,'ai');
assert.equal(adventure.activity.fork.right,branch.fork.right);
assert.ok(JSON.stringify(reviewPayload).includes(alternate[0].text));
for (const invalid of [{left:branch.fork.right},{right:'Give your address'},{alternate:[]},{alternate:[alternate[1],alternate[0]]},{alternate:authored.steps.slice(2)},{alternate:alternate.map(v=>({...v,text:'Keep this secret.'}))}]){
  reply=response({...branch,fork:{...branch.fork,...invalid}});
  assert.equal((await generateStudio(story,actor)).source,'guided');
}
reply=response(authored);

const journey=await generateStudio(world,actor);
assert.equal(journey.source,'ai');
assert.equal(journey.activity.buddy,'unicorn');
assert.deepEqual(journey.activity.design,world.design);
assert.equal(readActivity({...journey.activity,buddy:"panda"}),null);
assert.equal(readActivity({...journey.activity,design:{...world.design, color:"private text"}}),null);
assert.equal(readActivity({...journey.activity,design:null}),null);
const instructions=JSON.parse(submitted.messages[0].content);
assert.deepEqual(instructions.route.map(t=>t.action),["build","color","trail","race"]);
assert.equal(instructions.hero,'unicorn');
assert.equal(instructions.route[1].picture,'rover');
assert.ok(!JSON.stringify(instructions).includes("Pikachu"));
for(const play of ["build","race","color","world","trail"]){
  for (const length of [4,6]) {
    const b = {...world, play, length};
    const tx = window.SonaBrief.guided(b,catalog,randomUUID());
    assert.deepEqual(readActivity(tx),JSON.parse(JSON.stringify(tx)),play);
    assert.equal(tx.buddy,'unicorn');
  }
}
allow=false;
const before=calls;
assert.equal((await generateStudio(first,actor)).source,'guided');
assert.equal(before,calls);
console.log('Studio passed — chat, revisions, '+interests.length+' interests, '+Object.keys(words).length+' sound banks, guided and model generation, validation and quotas.');

// Simulate each KV script as one atomic command. No in-memory fallback is
// allowed when shared storage is unavailable or a reply is ambiguous.
const {holdStudioGeneration}=mod.exports;
assert.equal(typeof holdStudioGeneration,'function');
const day='studio:original:2026-12-20';
const t=()=> 'pending:'+randomUUID();
const hold=(who, ticket=t(), key=day, perBuild=450000, perDay=10000000)=>
  holdStudioGeneration(who,key,ticket,perBuild,perDay);
const ledgers = new Map(), received = [];
store=async command=>{
  received.push(command);
  const [op,script,n,key,ticket,amount,ceiling,user,hour,hourly,global,personal] = command;
  assert.equal(op,'EVAL');assert.equal(n,1);
  assert.match(script,/^-- studio:original-hold/);
  assert.match(script,/redis\.call\("HSET"/);
  assert.match(script,/redis\.call\("EXPIRE"/);
  assert.match(key,/^studio:original:\d{4}-\d{2}-\d{2}$/);
  assert.match(user,/^user:[a-f0-9]{32}$/);
  assert.match(hour,/^hour:\d\d:[a-f0-9]{32}$/);
  assert.equal(personal,10);
  if(!ledgers.has(key))ledgers.set(key,new Map());
  const ledger=ledgers.get(key), read=field=>ledger.get(field)??0;
  if(ledger.has(ticket)||read(user)>=personal||read(hour)>=hourly||
      read("builds")>=global||read("allocatedMicros")+amount>ceiling)return 0;
  ledger.set(ticket,amount).set("allocatedMicros",read("allocatedMicros")+amount)
    .set("builds",read("builds")+1).set(user,read(user)+1).set(hour,read(hour)+1);
  return 1;
};
process.env.SONA_STUDIO_HOURLY="12";
process.env.SONA_STUDIO_DAILY="250";
assert.equal(await hold(actor,t(),day,450000,10000001),undefined);
assert.equal(await hold(actor,t(),day,0),undefined);
assert.equal(await hold(actor,t(),day,450000,400000),undefined);
assert.equal(await hold(''),undefined);
assert.equal(received.length,0);
const marker=t();
assert.equal(await hold(actor,marker),1);
assert.equal(await hold(actor,marker),0); // duplicate reservation
const many=await Promise.all(Array.from({length:15},()=>hold(actor)));
assert.equal(many.filter(v=>v===1).length,9);
assert.equal(many.filter(v=>v===0).length,6);
assert.equal(received.length,17,'one atomic operation per request');
assert.equal(await hold('another-author'),1);
assert.equal(await hold('different-author',t(),day,5050001),0);
assert.equal(await hold('different-author',t(),day,5050000),1);
assert.equal(await hold('new-author',t(),day,1),0);
assert.equal(ledgers.get(day).get('allocatedMicros'),10000000);
assert.equal(ledgers.get(day).get('builds'),12);
assert.doesNotMatch(JSON.stringify(received),/clinician@|another-author|different-author|new-author|test-only-no-real-secret/);
utc='2026-12-21T00:00:01.000Z';
const tomorrow='studio:original:2026-12-21';
assert.equal(await hold(actor,t(),day),undefined);
assert.equal(await hold(actor,t(),tomorrow),1);
assert.notEqual(received.at(-1)[7],received[0][7],'quota IDs cannot link activity across days');
process.env.SONA_STUDIO_HOURLY='1';
assert.equal(await hold(actor,t(),tomorrow),0);
utc='2026-12-21T01:00:01.000Z';
assert.equal(await hold(actor,t(),tomorrow),1);
process.env.SONA_STUDIO_DAILY='2';
assert.equal(await hold('different-author',t(),tomorrow),0);
for(const invalid of [undefined,null,NaN,'1',true,-1,2]){
  store=async()=>invalid;
  assert.equal(await hold(actor,t(),tomorrow),undefined);
}
console.log('PASS Studio UTC subscriber and shared spending limits, including concurrent reservations and day rollover');
