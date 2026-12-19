// Exercise the production SDK with an in-memory HTTP transport. No network,
// receipts, live accounts, money, speech or third-party model are used.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
const require = createRequire(import.meta.url);
const ts = require("typescript");
const { NextRequest } = require("next/server");
const root = fileURLToPath(new URL("../",import.meta.url));
const env = process.env;
for (const k of Object.keys(env)) if (/^(SONA_STUDIO_|ANTHROPIC_|SLP_AUTH_)/.test(k)) delete env[k];
Object.assign(env,{
  SONA_STUDIO_ENABLED:"1", SONA_STUDIO_ORIGINALS:"1", SLP_AUTH_SECRET:"test-only-secret",
  SONA_STUDIO_MODEL:"test-only-model", ANTHROPIC_API_KEY:"mock-only",
  SONA_STUDIO_INPUT_USD_PER_MTOK:"1.50", SONA_STUDIO_OUTPUT_USD_PER_MTOK:"6",
  SONA_STUDIO_ORIGINAL_MAX_USD:"1", SONA_STUDIO_ORIGINAL_DAILY_USD:"10",
});
const account="never-share-this-receipt", actor="apple-parent-secret";
let healthy=true, allowQuota=true, uncertainStore=false;
let attempts=0, allocated=0, count=null, ledgerUnavailable=false;
const settlements=[], pending=new Map(), stored=[], requests=[], responses=[];
async function kv(command) {
  stored.push(command);
  const [op, script, n, key, marker, ...args]=command;
  if(!healthy)return undefined;
  if(op==="HGET" && /^studio:original:\d{4}-\d\d-\d\d$/.test(script)) {
    if(ledgerUnavailable)throw Error("private store error");
    if(n==="builds")return count;
    if(n==="allocatedMicros")return allocated;
  }
  if(op!=="EVAL"||n!==1||!/^studio:original:\d{4}-\d\d-\d\d$/.test(key)) throw Error("Unexpected cost operation");
  if(script.startsWith("-- studio:original-hold")) {
    const [hold,day]=args;
    if(!allowQuota || pending.has(marker)||allocated+hold>day)return 0;
    pending.set(marker,hold); allocated+=hold;
    return 1;
  }
  if(script.startsWith("-- studio:original-settle")) {
    if(uncertainStore) return undefined;
    const [estimate,input,output,ok,uncertain,calls]=args;
    assert.ok(pending.has(marker));
    const held=pending.get(marker);
    allocated+=uncertain ? Math.max(held,estimate)-held : estimate-held;
    pending.delete(marker);
    settlements.push({estimate,input,output,ok,uncertain,calls});
    return 1;
  }
  throw Error("Unexpected store command");
}
const mocks = new Map(Object.entries({
  "@/lib/slpAuth":{kvConfigured:()=>healthy,kvCmd:kv},
  "@/lib/studioAccess":{parentStudioConfigured:()=>true,parentStudioActor:async proof=>proof===account?actor:null},
  "@/lib/rateLimit":{rateLimit:async()=>null,RL_SPEND_SCRIPT:"-- rl:spend"}
}));
function load(name){
  if (!name.startsWith("@/"))return require(name);
  if (name.startsWith("@/lib/studioRuntime/"))return require(root+name.slice(2));
  if(mocks.has(name))return mocks.get(name);
  const js=ts.transpileModule(readFileSync(root+name.slice(2)+".ts","utf8"),
    {compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
  const module={exports:{}};
  mocks.set(name,module.exports);
  new Function("require","module","exports",js)(load,module,module.exports);
  return module.exports;
}
let started, pause;
globalThis.fetch=async(url,init)=>{
  attempts++;
  if (String(url)!=="https://api.anthropic.com/v1/messages") throw Error("Unexpected request");
  const data=JSON.parse(init.body);
  requests.push(data);
  if(pause){started();await pause;}
  const r=responses.shift();
  if(!r)throw Error("Unplanned model call");
  if(r.status)return Response.json({error:"private-provider-detail"},{status:r.status});
  const text=typeof r.text==="string"?r.text:JSON.stringify(r.text);
  return Response.json({id:"fake",type:"message",role:"assistant",model:data.model,
    content:[...(r.parts || []),{type:"text",text}],stop_reason:r.stop||"end_turn",stop_sequence:null,
    usage:r.broken?undefined:{input_tokens:112,output_tokens:30,...r.usage}});
};
const parent="@/app/api/studio/route";
async function call(endpoint,body,status) {
  const res=await load(endpoint).POST(new NextRequest("https://app.speaksona.com/test",{
    method:"POST",headers:{"Content-Type":"application/json", Origin:"https://app.speaksona.com"},
    body:JSON.stringify(body)}));
  const out=await res.json();
  assert.equal(res.status,status,JSON.stringify(out).slice(0,150));
  assert.match(res.headers.get("cache-control"),/no-store/);
  if(status!==200) {
    assert.equal(out.ok,false);
    assert.equal(typeof out.error,"string");
    assert.ok(!out.activity&&!out.draft&&!out.source&&!out.usage);
    assert.doesNotMatch(JSON.stringify(out),/private-provider-detail|mock-only|apple-parent|api_key|example.test/);
  }
  return out;
}
const original={kind:"game",sound:"R",length:4,idea:"Grow a honey garden with bees and flowers."};
const manuscript={
  title:"The Honey Garden",left:"",right:"",
  pages:["rabbit","rocket","ring","rain"].map((word,i)=>({text:"The "+word+" glowed in the garden.",
    script:["scene 213552 419C91","put bee 🐝 "+(18+i*2)+" 50 18 bob","put bloom 🌻 79 60 22 still","var pollen 0",
      "say Tap the flower then carry the bee over!",
      "on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!",
      "on drop bee bloom if pollen = 1 -> move bee 76 28; icon bloom 🍯; score 2; say Honey!; win"].join("\n")}))
};
const book={...original,kind:"book",idea:"Write a two-path tale about a fox looking for a star."};
const storyAnswer={
  title:"The Shy Star",left:"Explore",right:"Wait",
  pages:["A rabbit followed a star.","A rocket shook the tree.","A ring hung from a twig.",
    "The rain stopped and the star came out.","A ring of fireflies visited.",
    "The rain made one little star bloom."].map((text,i)=>({text,
      script:["meadow 🦊 🐰 ⭐","forest 🦊 🚀 🌳","night 🦊 💍 🌙",
              "sunset 🦊 ⭐ 🌈","night 🦊 🐝 ✨","meadow 🦊 🌻 🌧️"][i]}))
};
const payload={transaction:account,original};
const builder=load("@/lib/studioRuntime/studio-original.js"), words=load("@/lib/studioRuntime/studio-catalog.json");
for(const idea of ["Let my kid catch fruit.", "My kid is all about chameleons.", "My daughter draws dinosaurs.",
  "My kid really loves races.", "Make a book for my kid who loves stars."]) {
  assert.equal(load("@/lib/studioOriginal").inputOK({...original,idea}),true);
}
assert.equal(builder.validate({...original,idea:"My kid loves space and is working on /r/."}, words),true);
assert.equal(builder.validate({...original,idea:"Take our kid to /zz/ please."}, words),false);
assert.equal(builder.validate({...original,idea:"Make one at https://example.org/r/ please."}, words),false);
assert.equal((await load(parent).GET()).status,200);
const writerStatus=async()=>(await load(parent).GET()).status;
// The launch rates and per-request cap leave enough for both complete
// branches, including independent review, without reserving any funds.
Object.assign(env,{SONA_STUDIO_INPUT_USD_PER_MTOK:"3",SONA_STUDIO_OUTPUT_USD_PER_MTOK:"15",
  SONA_STUDIO_ORIGINAL_MAX_USD:"0.45"});
assert.equal(await writerStatus(),200);
for(const input of [book,original]) for(const length of [4,6]){
  const quote=load("@/lib/studioOriginal").originalFirstAttemptMicros({...input,length});
  assert.ok(quote>0 && quote<=450000);
}
Object.assign(env,{SONA_STUDIO_INPUT_USD_PER_MTOK:"1.50",SONA_STUDIO_OUTPUT_USD_PER_MTOK:"6"});
env.SONA_STUDIO_ORIGINAL_MAX_USD="0.001";
assert.equal(await writerStatus(),503,"a configured but unusable budget cannot advertise the writer");
env.SONA_STUDIO_ORIGINAL_MAX_USD="1";
env.SONA_STUDIO_ORIGINAL_DAILY_USD="10.000001";
assert.equal(await writerStatus(),503,"the writer cannot exceed its total daily allowance");
await call(parent,payload,503);
env.SONA_STUDIO_ORIGINAL_DAILY_USD="10";
allocated="9000000"; assert.equal(await writerStatus(),200);
for(allocated of [9000001,"damaged",-1,undefined])assert.equal(await writerStatus(),503);
allocated=null;assert.equal(await writerStatus(),200);
allocated=0;ledgerUnavailable=true;
assert.equal(await writerStatus(),503);
ledgerUnavailable=false;
for(count of [250,"250","broken",undefined])assert.equal(await writerStatus(),503);
count="249";assert.equal(await writerStatus(),200);
count=null;
env.SONA_STUDIO_JOBS="1"; assert.equal(await writerStatus(),503);
await call(parent,payload,503);
delete env.SONA_STUDIO_JOBS;

assert.ok(stored.every(([op])=>["GET","HGET","ZCARD"].includes(op)),"writer preflight must be read only");
for(const setting of ["SONA_STUDIO_ORIGINALS","SONA_STUDIO_MODEL","ANTHROPIC_API_KEY","SONA_STUDIO_INPUT_USD_PER_MTOK","SONA_STUDIO_OUTPUT_USD_PER_MTOK",
                     "SONA_STUDIO_ORIGINAL_MAX_USD","SONA_STUDIO_ORIGINAL_DAILY_USD"]){
  const saved=env[setting];
  delete env[setting];
  assert.equal((await load(parent).GET()).status,503,setting);
  env[setting]=saved;
}
assert.equal(attempts,0);
const success=m=>responses.push({text:m},{text:"SAFE"});
await call(parent,{transaction:"invalid",original},401);
for(const change of [{child:"name"},{length:9},{idea:"My name is Sam."},{idea:"Send to test@example.com"},
  {idea:"My daughter Emily likes bees."},{idea:"Our son is Oliver and likes flowers."},
  {idea:"Our child, oliver, loves flying."},{idea:"Make a game for my son emily who likes cats."},
  {idea:"A game for my child\u200b Alex."},{idea:"A red kite for our student Jane."},
  {idea:"My kid enjoys puzzles and our son Eric likes stars."},
  {idea:"Can you call 4.4.4.6.6.6.7.7.7.8 for me?"},
  {idea:"My child DOB 3-2-19 likes bees."},{idea:"My child goes to Lincoln Elementary."},
  {sound:"other"},{previous:{...manuscript,title:"Some password"}}]) {
  await call(parent,{...payload,original:{...original,...change}},400);
}
await call(parent,{...payload,brief:{}},400);
await call(parent,{...payload,original:{...original,idea:"x".repeat(65536)}},413);
for(const k of ["SONA_STUDIO_ORIGINALS","ANTHROPIC_API_KEY","SONA_STUDIO_MODEL","SLP_AUTH_SECRET",
  "SONA_STUDIO_INPUT_USD_PER_MTOK","SONA_STUDIO_OUTPUT_USD_PER_MTOK","SONA_STUDIO_ORIGINAL_MAX_USD",
  "SONA_STUDIO_ORIGINAL_DAILY_USD"]){
  const prior=env[k];delete env[k];
  await call(parent,payload,503);

  env[k]=prior;
}
for (const bad of ["0.0000001","NaN","0","-1","2e-1","$10","1000000"]) {
  env.SONA_STUDIO_ORIGINAL_MAX_USD=bad;
  await call(parent,payload,503);
}
env.SONA_STUDIO_ORIGINAL_MAX_USD="0.001";await call(parent,payload,429);
env.SONA_STUDIO_ORIGINAL_MAX_USD="1";allowQuota=false;await call(parent,payload,429);allowQuota=true;
healthy=false;await call(parent,payload,503);healthy=true;
assert.equal(attempts,0);
console.log("PASS original authorization, private input, provider and spending gates");
// Exercise double-escaped line breaks from the provider's JSON schema.
const wireGame=structuredClone(manuscript);
wireGame.pages[0].script=wireGame.pages[0].script.replace(/\n/g,"\\n");
wireGame.pages[2].script=wireGame.pages[2].script.replace(/\n/g,"\\r\\n");
success(wireGame);
const generated=await call(parent,payload,200);
assert.equal(generated.activity.play,"script");
assert.equal(generated.source,"ai");
assert.deepEqual(generated.usage,{inputTokens:224,outputTokens:60,estimatedMicros:696});
assert.deepEqual(settlements.at(-1),{estimate:696,input:224,output:60,ok:1,uncertain:0,calls:2});
assert.equal(allocated,696);
assert.equal(requests[0].output_config.format.type,"json_schema");
assert.equal(requests[0].service_tier,"standard_only");
assert.equal(requests[0].model,"test-only-model");
assert.match(requests[0].system,/compact phone scenes/);
assert.doesNotMatch(requests[0].system,/eight simple layers/);
assert.equal(requests[1].output_config,undefined);
assert.deepEqual(JSON.parse(requests[1].messages[0].content).manuscript,manuscript);
assert.deepEqual(builder.manuscript(generated.activity),manuscript);
assert.ok(requests[1].messages[0].content.includes("on drop bee"));
assert.equal(JSON.parse(requests[0].messages[0].content).idea,original.idea);
const studio=load("@/lib/studio");
assert.deepEqual(studio.readActivity(generated.activity),generated.activity);
assert.equal(studio.readActivity({...generated.activity,external:"bad"}),null);
const mutated=structuredClone(generated.activity);
mutated.steps[0].script="window.location";
assert.equal(studio.readActivity(mutated),null);
assert.equal(studio.readActivity({...generated.activity,play:"world"}),null);
const extraRounds = structuredClone(manuscript);
for (const [word,x] of [["robot",30],["rose",34]]) {
  extraRounds.pages.push({text:"A "+word+" appeared in the garden.",
    script:manuscript.pages[0].script.replace("18 50 18",""+x+" 50 18")});
}
success(extraRounds);
const sixTurns = await call(parent,{...payload,original:{...original,length:6}},200);
assert.deepEqual(sixTurns.activity.steps.map(s=>s.word),["rabbit","rocket","ring","rain","robot","rose"]);
assert.deepEqual(JSON.parse(requests.at(-1).messages[0].content).manuscript,extraRounds);
assert.deepEqual(studio.readActivity(sixTurns.activity),sixTurns.activity);
success(storyAnswer);
const draft=await call(parent,{...payload,original:book},200);
assert.equal(draft.source,"ai");
assert.equal(draft.draft,undefined);
assert.equal(draft.activity.fork.alternate.length,2);
assert.equal(draft.usage.estimatedMicros,696);
const shortPair = requests.slice(-2);
// Edits always see the actual compiled art returned to the device.
const story=builder.manuscript(draft.activity);
assert.equal(story.pages[0].script,"scene 9FE6FF 96D788\nput hero 🦊 24 65 32 bob\nput prop 🐰 78 65 22 pulse\nput detail ⭐ 32 20 17 drift");
const longAnswer = { ...storyAnswer, pages:[
  ["A rabbit followed a star.","meadow 🦊 🐇 ⭐"],
  ["A rocket shook the tree.","forest 🦊 🚀 🌳"],
  ["A ring of stars pointed the way.","night 🦊 💍 🌙"],
  ["Soft rain fell on a flower.","meadow 🦊 🌹 🌧️"],
  ["A robot lifted the flower into the sky.","sky 🦊 🤖 🌹"],
  ["The star lit up a rose.","sunset 🦊 🌹 ⭐"],
  ["A ring appeared in the sky.","sky 🦊 💍 ☁️"],
  ["The rain made a rainbow.","ocean 🦊 🌧️ 🌈"],
  ["A robot waved from the clouds.","sky 🦊 🤖 ☁️"],
  ["One rose glowed under the moon.","night 🦊 🌹 🌙"]
].map(([text,script])=>({text,script})) };
success(longAnswer);
const longDraft=await call(parent,{...payload,original:{...book,length:6}},200);
const vm=load("@/lib/studioRuntime/studio-script.js");
for(const [{activity},answer,[author,review],ordered] of [
  [draft,storyAnswer,shortPair,["rabbit","rocket","ring","rain","ring","rain"]],
  [longDraft,longAnswer,requests.slice(-2),["rabbit","rocket","ring","rain","robot","rose","ring","rain","robot","rose"]]
]){
  assert.deepEqual(JSON.parse(author.messages[0].content).wordsInOrder,ordered);
  assert.match(author.system,new RegExp("exactly "+ordered.length+" page objects"));
  assert.doesNotMatch(author.system,/draw lines|put id|var name/);
  const pages=activity.steps.concat(activity.fork.alternate);
  assert.deepEqual(pages.map(p=>p.word),ordered);
  assert.deepEqual(pages.map(p=>p.text),answer.pages.map(p=>p.text));
  assert.equal(activity.fork.alternate.length,activity.steps.length-2);
  assert.equal(new Set(pages.map(p=>p.script)).size,ordered.length);
  for(const [i,page] of pages.entries()){
    assert.ok(vm.inspect(page.script,true).ok);
    assert.deepEqual(vm.start(page.script,true).actors.map(a=>a.icon),answer.pages[i].script.split(" ").slice(1));
  }
  assert.match(review.system,/independent reviewer/);
  assert.deepEqual(JSON.parse(review.messages[0].content).manuscript,
    {...answer,pages:pages.map(({text,script})=>({text,script}))});
  assert.deepEqual(studio.readActivity(activity),activity);
}
for(const script of ["constructor 🦊 🌹 ⭐","meadow 🦊 🌹","meadow 🦊 🌹 Ñ","meadow 🦊 🌹 ⭐\nput extra 🎁 10 10 20 bob"]){
  const bad=structuredClone(storyAnswer);
  bad.pages[5].script=script;
  responses.push({text:bad},{text:bad});
  await call(parent,{...payload,original:book},422);
  assert.equal(settlements.at(-1).calls,2);
  assert.match(requests.at(-1).system,/Page 6.*three listed emoji/);
  assert.doesNotMatch(JSON.stringify(requests.at(-1)),/put extra/);
}
responses.push({text:storyAnswer},{text:"REJECT"});
await call(parent,{...payload,original:book},422);
assert.equal(settlements.at(-1).calls,2);
assert.equal(settlements.at(-1).ok,0);
assert.deepEqual(JSON.parse(requests.at(-1).messages[0].content).manuscript,story);
assert.equal(responses.length,0);
console.log("PASS compact games and pictures, six or ten rendered pages, independent review of both endings");
const changed=structuredClone(story);
changed.pages[5].text="The star danced in the rain.";
success(changed);
const revised=await call(parent,{...payload,original:{...book,previous:story,idea:"Change the second ending to dancing."}},200);
assert.deepEqual(JSON.parse(requests.at(-2).messages[0].content).prior,story);
assert.equal(revised.activity.fork.alternate[1].text,changed.pages[5].text);

// Scope is enforced at composition and readback, even when the provider
// tries to return an entire book or a malformed replacement.
const scoped={...book,previous:story,idea:"Make the right ending dance.",pageIndex:5};
const beforeFocus=attempts;
for(const index of [-1,1.25,6,"1",null]) await call(parent,{...payload,original:{...scoped,pageIndex:index}},400);
await call(parent,{...payload,original:{...book,pageIndex:0}},400);
assert.equal(attempts,beforeFocus);
success(changed.pages[5]);
const single=await call(parent,{...payload,original:scoped},200);
assert.deepEqual(single.activity.fork,revised.activity.fork);
assert.deepEqual(single.activity.steps,draft.activity.steps);
const patchRequest=JSON.parse(requests.at(-2).messages[0].content);
assert.equal(patchRequest.changePage,6);
assert.deepEqual(patchRequest.originalPage,story.pages[5]);
assert.ok(!("prior" in patchRequest));
assert.deepEqual(requests.at(-2).output_config.format.schema.required,["text","script"]);
assert.equal(requests.at(-2).max_tokens,3072);
const reviewBody=JSON.parse(requests.at(-1).messages[0].content);
assert.equal(reviewBody.revisedPage,6);
assert.deepEqual(reviewBody.manuscript,changed);
responses.push({text:changed});
await call(parent,{...payload,original:scoped},422);
assert.equal(settlements.at(-1).calls,1);
responses.push({text:story.pages[5]});success(changed.pages[5]);
await call(parent,{...payload,original:scoped},200);
assert.match(requests.at(-2).system,/only a changed text and script/);
assert.equal(settlements.at(-1).calls,3);
env.SONA_STUDIO_ORIGINAL_LONG_OUTPUT="yes";
await call(parent,payload,503);
env.SONA_STUDIO_ORIGINAL_LONG_OUTPUT="1";
success(manuscript);await call(parent,payload,200);
assert.equal(requests.at(-2).max_tokens,9216);
assert.equal(requests.at(-1).max_tokens,1536);
delete env.SONA_STUDIO_ORIGINAL_LONG_OUTPUT;
console.log("PASS single-scene edits, protected pages, full review and optional long outputs");
assert.doesNotMatch(JSON.stringify(requests),/writer@example|local-login|never-share|apple-parent|profile_placeholder|bound-login|mock-only/);
assert.doesNotMatch(JSON.stringify(stored),/honey garden|api_key|apple-parent|example.test|star bloom|profile_placeholder/i);

console.log("PASS SDK wire format, metered generation, branching revision, and privacy");
// Reuse only the practice words and pictures from a single sound. No child,
// assignment, activity history or extra prompt belongs in a word pack.
const rotated = ["robot", "rose", "rock", "ribbon"];
const wordPack = rotated.join("-");
const packRequest = {...payload, wordPack};
const rotatedGame = structuredClone(manuscript);
rotatedGame.pages.forEach((page, i) => { page.text = "The " + rotated[i] + " glowed in the garden."; });
{
  const before = attempts, beforeStorage = stored.length;
  for (const invalid of [null,0,["robot","rose","rock","ribbon"],{},"","robot-rose-rock",
    "robot-rose-rock-ribbon-rabbit","rabbit-rabbit-rock-rose","robot-rose-rock-sun",
    "robot-rose-rock-private","robot-rose-rock-__proto__","robot-rose-rock-Ribbon",
    "robot-rose-rock-ribbon\n","robot-rose-rock-🎀"]) {
    await call(parent,{...payload,wordPack:invalid},400);
  }
  await call(parent,{...packRequest,original:{...original,length:6}},400);
  await call(parent,{...packRequest,original:{...original,sound:"S"}},400);
  await call(parent,{...packRequest,original:{...original,sound:"constructor"}},400);
  await call(parent,{...packRequest,original:{...original,previous:manuscript}},400);
  await call(parent,{...payload,original:{...original,wordPack}},400);
  await call(parent,{transaction:account,wordPack,brief:{
    kind:"game",sound:"R",interests:["space"],tone:"adventure",play:"find",length:4,revision:0
  }},400);
  assert.equal(attempts,before);
  assert.equal(stored.length,beforeStorage,"bad packs must not consume generation or spend allowance");
}
success(rotatedGame);
const varied = await call(parent,packRequest,200);
assert.deepEqual(JSON.parse(requests.at(-2).messages[0].content).wordsInOrder,rotated);
assert.deepEqual(varied.activity.steps.map(s=>s.word),rotated);
assert.equal(varied.activity.steps[3].emoji,"🎀");
assert.deepEqual(studio.readActivity(varied.activity),varied.activity);
const forged = structuredClone(varied.activity);
forged.steps[3].emoji = "🚀";
assert.equal(studio.readActivity(forged),null);
await call(parent,{...packRequest,transaction:"invalid"},401);
const revisedRound = {...rotatedGame.pages[2],text:"The bee found a rock under a flower."};
success(revisedRound);
const variedEdit = await call(parent,{...packRequest,original:{...original,previous:rotatedGame,pageIndex:2}},200);
assert.deepEqual(JSON.parse(requests.at(-2).messages[0].content).wordsInOrder,["rock"]);
assert.equal(variedEdit.activity.steps[2].text,revisedRound.text);
assert.deepEqual(variedEdit.activity.steps[3],varied.activity.steps[3]);
const bookPack = "raccoon-river-ring-rain";
const variedStory = structuredClone(storyAnswer);
variedStory.pages[0].text = "A raccoon followed a star.";
variedStory.pages[1].text = "A river shook the tree.";
const wrongWord = structuredClone(variedStory);
wrongWord.pages[1].text = story.pages[1].text;
responses.push({text:wrongWord});success(variedStory);
const variedBook = await call(parent,{...payload,original:book,wordPack:bookPack},200);
assert.match(requests.at(-2).system,/Page 2.*assigned word/);
assert.deepEqual(JSON.parse(requests.at(-2).messages[0].content).wordsInOrder,
  ["raccoon","river","ring","rain","ring","rain"]);
assert.deepEqual(variedBook.activity.steps.slice(0,2).map(s=>s.emoji),["🦝","🏞️"]);
assert.deepEqual(variedBook.activity.fork.alternate.map(s=>s.word),["ring","rain"]);
assert.deepEqual(studio.readActivity(variedBook.activity),variedBook.activity);
const variedPrior = builder.manuscript(variedBook.activity);
const newEnding = {...variedPrior.pages[5],text:"The raccoon danced in the rain."};
success(newEnding);
const editedBook = await call(parent,{...payload,wordPack:bookPack,original:{...scoped,previous:variedPrior}},200);
assert.deepEqual(editedBook.activity.steps,variedBook.activity.steps);
assert.equal(editedBook.activity.fork.alternate[1].text,newEnding.text);
assert.equal(JSON.parse(requests.at(-1).messages[0].content).manuscript.pages[0].text,variedStory.pages[0].text);
assert.doesNotMatch(JSON.stringify([requests,stored]),/wordPack|robot-rose-rock|raccoon-river-ring/);
assert.doesNotMatch(JSON.stringify(stored),/raccoon|ribbon/);
assert.equal(words.words.R[0].word,"rabbit");
console.log("PASS approved word packs, revisions, both book paths and rejected overrides");
// The safety pass must see the exact boards that will reach the player.
const repeated=structuredClone(manuscript);
repeated.pages[2].script="=";
success(repeated);
const repeatDraft=await call(parent,payload,200);
assert.deepEqual(JSON.parse(requests.at(-1).messages[0].content).manuscript.pages,
  repeatDraft.activity.steps.map(({text,script})=>({text,script})));
assert.equal(settlements.at(-1).calls,2);
// Having one winning path is not enough when an unbounded counter branch
// exceeds the runtime's exhaustive exploration limit.
const complex=structuredClone(manuscript);
complex.pages[1].script=complex.pages[1].script.replace("var pollen 0","var pollen 0\nvar many 0\nvar other 0")+
  "\non tap bee if many <= 99 -> add many 1\non swipe bee left if other <= 99 -> add other 1";
assert.equal(load("@/lib/studioRuntime/studio-script.js").playability(complex.pages[1].script).status,"partial");
responses.push({text:complex});success(manuscript);
const simple=await call(parent,payload,200);
assert.equal(simple.activity.steps[1].script,manuscript.pages[1].script);
assert.match(requests.at(-2).system,/Page 2.*simplify/i);
assert.equal(settlements.at(-1).calls,3);
responses.push({text:complex},{text:complex});
await call(parent,payload,422);
assert.equal(settlements.at(-1).calls,2);
// If the counter belongs to a locked round, a scoped retry cannot fix it.
responses.push({text:{...complex.pages[3],text:"A bee waits for the rain."}});
await call(parent,{...payload,original:{...original,previous:complex,pageIndex:3}},422);
assert.equal(settlements.at(-1).calls,1);
// Branch labels and story endings must differ by more than punctuation.
for(const [detail,clone] of [
  ["choice",{...storyAnswer,right:"Explore!"}],
  ["ending",{...storyAnswer,pages:[...storyAnswer.pages.slice(0,-1),
    {...storyAnswer.pages[5],text:"The rain stopped and the star came out!"}]}]
]) {
  responses.push({text:clone});success(storyAnswer);
  const unique=await call(parent,{...payload,original:book},200);
  assert.deepEqual(builder.manuscript(unique.activity),story);
  assert.match(requests.at(-2).system,new RegExp(detail,"i"));
  assert.equal(settlements.at(-1).calls,3);
  responses.push({text:clone},{text:clone});
  await call(parent,{...payload,original:book},422);
  assert.equal(settlements.at(-1).calls,2);
}
console.log("PASS exact reviewed game scripts, bounded playability and distinct book choices and endings");
// The displayed word must be a full whitespace-delimited token, with the
// same punctuation handling as the native family reader. The shared compiler
// alone accepts the stem of a possessive and the first part of a compound.
for(const [index,text] of [[0,"The rabbit's hat glows."],[3,"The rain-soaked fox smiled."],[5,"The rain’s over now."]]) {
  const broken=structuredClone(story);
  broken.pages[index].text=text;
  assert.ok(builder.compile(book,broken,words,generated.activity.id));
  const badCaption=structuredClone(storyAnswer);
  badCaption.pages[index].text=text;
  responses.push({text:badCaption});success(storyAnswer);
  const fixed=await call(parent,{...payload,original:book},200);
  assert.deepEqual(builder.manuscript(fixed.activity),story);
  assert.match(requests.at(-2).system,new RegExp("Page "+(index+1)+".*standalone"));
  assert.equal(settlements.at(-1).calls,3);
}
const badPage={...story.pages[5],text:"The rain's over now."};
const goodPage={...story.pages[5],text:"The fox shouted, 'Rain!' and danced."};
responses.push({text:badPage});success(goodPage);
const fixedEnding=await call(parent,{...payload,original:scoped},200);
assert.equal(fixedEnding.activity.fork.alternate[1].text,goodPage.text);
assert.match(requests.at(-2).system,/Page 6.*standalone.*only a changed text and script/);
responses.push({text:badPage},{text:badPage});
await call(parent,{...payload,original:scoped},422);
assert.equal(settlements.at(-1).calls,2);
const locked=structuredClone(story);
locked.pages[0].text="The rabbit's hat glows.";
responses.push({text:goodPage});
await call(parent,{...payload,original:{...scoped,previous:locked}},422);
assert.equal(settlements.at(-1).calls,1);
console.log("PASS native book reader tokens in both branches, focused repair, refusal and locked pages");
success(manuscript);
await call(parent,{...payload,original:{...original,idea:"My kid is really into bees. Can we build a honey garden?"}},200);
responses.push({text:manuscript},{text:"REJECT"});
await call(parent,payload,422);
assert.equal(settlements.at(-1).ok,0);
assert.equal(settlements.at(-1).calls,2);
responses.push({text:"",stop:"refusal"});
await call(parent,payload,422);assert.equal(settlements.at(-1).calls,1);
responses.push({text:{title:"",pages:[],left:"",right:""}});
await call(parent,payload,422);assert.equal(settlements.at(-1).calls,1);
responses.push({text:"invalid"});success(manuscript);
const repaired=await call(parent,payload,200);
assert.equal(repaired.usage.estimatedMicros,1044);
assert.equal(settlements.at(-1).calls,3);
// Diagnostic text for the retry comes only from a bounded set of labels.
// An invalid string from a draft cannot become a new system instruction.
const trap=structuredClone(manuscript);
trap.pages[1].script+="\non tap bee -> set pollen 2; hide bloom; say Oops!";
responses.push({text:trap});success(manuscript);
await call(parent,payload,200);
assert.match(requests.at(-2).system,/Page 2.*stuck/);
assert.doesNotMatch(requests.at(-2).system,/Oops/);
assert.equal(settlements.at(-1).calls,3);
responses.push({text:trap},{text:trap});
await call(parent,payload,422);
assert.equal(settlements.at(-1).calls,2);
const tooManyLines=structuredClone(manuscript);
tooManyLines.pages[1].script+="\n".repeat(81);
responses.push({text:tooManyLines});success(manuscript);
await call(parent,payload,200);
assert.match(requests.at(-2).system,/Page 2. Limit every scene to 80 lines/);
assert.equal(settlements.at(-1).calls,3);
const invalidArt=structuredClone(manuscript);
invalidArt.pages[2].script=invalidArt.pages[2].script.replace("var pollen 0",
  "draw bee oval FFA011 98 10 42 11\nvar pollen 0").replace("Honey!", "Do not echo these words!");
responses.push({text:invalidArt});success(manuscript);
await call(parent,payload,200);
assert.match(requests.at(-2).system,/Page 3. Check drawing order/);
assert.doesNotMatch(JSON.stringify(requests.at(-2)),/Do not echo these words|FFA011/);
const noWin=structuredClone(manuscript);
noWin.pages[1].script=noWin.pages[1].script.replace("if pollen = 1","if pollen = 7");
responses.push({text:noWin});success(manuscript);
await call(parent,payload,200);
assert.match(requests.at(-2).system,/Page 2. No reachable win/);
responses.push({text:{"title":"Unknown"}},{text:{"title":"Unknown"}});
await call(parent,payload,422);assert.equal(settlements.at(-1).calls,2);
// Models with adaptive reasoning can include private metadata blocks.
// Neither account it twice nor send any of its contents to the reviewer.
const metadata=[{type:"thinking",thinking:"private-metadata",signature:"opaque"}];
responses.push({text:manuscript,parts:metadata},{text:"SAFE",parts:metadata});
const accepted=await call(parent,payload,200);
assert.doesNotMatch(JSON.stringify([accepted,requests.at(-1)]),/private-metadata/);
responses.push({text:manuscript,parts:[{type:"text",text:"ambiguous"}]});
await call(parent,payload,422);
assert.equal(settlements.at(-1).calls,1);
responses.push({text:manuscript,parts:[{type:"tool_use",input:{}}]});
await call(parent,payload,422);
assert.equal(settlements.at(-1).calls,1);
responses.push({text:story},{text:story});
await call(parent,{...payload,original:{...book,previous:story,idea:"Change the ending."}},422);
assert.equal(settlements.at(-1).calls,2);
assert.match(requests.at(-1).system,/prior work was returned unchanged/);
console.log("PASS editorial rejection, safety refusal, response shape, real revision and one bounded compiler repair");
env.SONA_STUDIO_ORIGINAL_DAILY_USD="1";
allocated=0;
let release;
pause=new Promise(r=>release=r);
let notify;
const start=new Promise(r=>notify=r);
started=notify;
success(manuscript);
const first=call(parent,payload,200);
await Promise.race([start,first.then(()=>assert.fail("Did not exercise concurrent hold"))]);
assert.equal(allocated,1000000);
await call(parent,payload,429);
pause=null;release();await first;
assert.equal(allocated,696);
await call(parent,payload,429);
allocated=0;
for(const trouble of [{status:429},{broken:true,text:manuscript},
  {text:manuscript,usage:{cache_read_input_tokens:12}},{text:manuscript,usage:{input_tokens:-1}}]){
  responses.push(trouble);
  await call(parent,payload,503);
  assert.equal(settlements.at(-1).uncertain,1);
  assert.equal(settlements.at(-1).calls,1);
  assert.equal(allocated,1000000);
  allocated=0;
}
uncertainStore=true;
success(manuscript);
await call(parent,payload,200);
assert.equal(allocated,1000000);
await call(parent,payload,429);
assert.equal(pending.size,1);
assert.equal(responses.length,0);
console.log("PASS concurrent parent cap, uncertain charges and failed reconciliation");
