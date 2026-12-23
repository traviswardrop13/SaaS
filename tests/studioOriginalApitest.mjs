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
  SONA_STUDIO_ORIGINAL_MAX_USD:"1", SONA_STUDIO_ORIGINAL_DAILY_USD:"100",
});
const owner="writer@example.test", account="never-share-this-receipt", actor="apple-parent-secret";
const rec={code:"unit", owner, cid:"profile_placeholder", user:"viewer", hash:"local-login",createdAt:"first"};
const signature=login=>login.user+"."+"z".repeat(43);
let shelf=null, paid=true, session=true, healthy=true, allowQuota=true, uncertainStore=false;
let attempts=0, allocated=0, count=null, queueDepth=0, pulse=null, ledgerUnavailable=false;
const settlements=[], pending=new Map(), stored=[], requests=[], responses=[];
async function kv(command) {
  stored.push(command);
  const [op, script, n, key, marker, ...args]=command;
  if(!healthy)return undefined;
  if(op==="GET" && script==="studio:spend:all")return count;
  if(op==="GET" && script.endsWith(":worker"))return pulse;
  if(op==="ZCARD" && script.endsWith(":pending"))return queueDepth;
  if(op==="HGET" && /^studio:original:\d{4}-\d\d-\d\d$/.test(script) && n==="allocatedMicros") {
    if(ledgerUnavailable)throw Error("private store error");
    return allocated;
  }
  if(op==="EVAL"&&script.startsWith("-- rl:spend")) return allowQuota ? 1 : -1;
  if(op!=="EVAL"||n!==1||!/^studio:original:\d{4}-\d\d-\d\d$/.test(key)) throw Error("Unexpected cost operation");
  if(script.startsWith("-- studio:original-hold")) {
    const [hold,day]=args;
    if(pending.has(marker)||allocated+hold>day)return 0;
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
async function roster(command) {
  const [verb,key,...args]=command;
  if(verb==="GET")return key==="slpcode:unit"?owner:shelf;
  if(verb==="HGET")return rec.user;
  if(verb==="HEXISTS")return Number(key!=="removed");
  if(verb==="EVAL"&&key.startsWith("-- studio:shelf")){
    const old=args[7], next=args[8];
    if(old!==(shelf||""))return 0;
    shelf=next;return 1;
  }
  throw Error("Unexpected roster operation");
}
const mocks = new Map(Object.entries({
  "@/lib/slpAuth":{kvConfigured:()=>healthy,kvCmd:kv, liveSession:async()=>session?{email:owner}:null,
    readSession:()=>null, safeEqualStr:(a,b)=>a===b, rosterKey:()=>"roster",
    readTicket:t=>t==="claim."+"x".repeat(43)?{login:signature(rec)}:null},
  "@/lib/studioAccess":{parentStudioConfigured:()=>true,parentStudioActor:async proof=>proof===account?actor:null,clinicianStudioAccess:async()=>paid},
  "@/lib/proGate":{dashboardGate:async()=>null},
  "@/lib/rateLimit":{rateLimit:async()=>null,RL_SPEND_SCRIPT:"-- rl:spend"},
  "@/lib/familyLogin":{studioRecipient:()=>"bound-login",studioSharingEnabled:()=>true,
    loginIndexKey:()=>"username",studioShelfKey:()=>"shelf",loginKey:()=>"login",readLogin:async()=>rec,
    refField:m=>m.cid,studioLoginProof:signature},
  "@/lib/roster":{readAccount:async()=>({code:"unit"}),HASH_TTL:7000,cleanChildId:s=>s,
    rosterCommand:roster,metaKey:()=>"meta",goneKey:()=>"removed"}
}));
function load(name){
  if (!name.startsWith("@/"))return require(name);
  if (name.startsWith("@/public/"))return require(root+name.slice(2));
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
const parent="@/app/api/studio/route", slp="@/app/api/slp/studio/route", family="@/app/api/family/studio/route";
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
const story={
  title:"The Shy Star",left:"Explore",right:"Wait",
  pages:["A rabbit followed a star.","A rocket shook the tree.","A ring hung from a twig.",
    "The rain stopped and the star came out.","A ring of fireflies visited.",
    "The rain made one little star bloom."].map((text,i)=>({text,
      script:"scene AAD6FF F2DAA8\nput fox 🦊 "+(16+i*4)+" 64 24 bob\nput star ⭐ 65 59 18 pulse"}))
};
const payload={transaction:account,original};
const builder=load("@/public/studio-original.js"), words=load("@/public/studio-catalog.json");
for(const idea of ["Let my kid catch fruit.", "My kid is all about chameleons.", "My daughter draws dinosaurs.",
  "My kid really loves races.", "Make a book for my kid who loves stars."]) {
  assert.equal(load("@/lib/studioOriginal").inputOK({...original,idea}),true);
}
assert.equal(builder.validate({...original,idea:"My kid loves space and is working on /r/."}, words),true);
assert.equal(builder.validate({...original,idea:"Take our kid to /zz/ please."}, words),false);
assert.equal(builder.validate({...original,idea:"Make one at https://example.org/r/ please."}, words),false);
assert.equal((await load(parent).GET()).status,200);
const writerStatus=async()=>(await load(parent).GET()).status;
env.SONA_STUDIO_ORIGINAL_MAX_USD="0.001";
assert.equal(await writerStatus(),503,"a configured but unusable budget cannot advertise the writer");
env.SONA_STUDIO_ORIGINAL_MAX_USD="1";
allocated="99000000"; assert.equal(await writerStatus(),200);
for(allocated of [99000001,"damaged",-1,undefined])assert.equal(await writerStatus(),503);
allocated=null;assert.equal(await writerStatus(),200);
allocated=0;ledgerUnavailable=true;
assert.equal(await writerStatus(),503);
ledgerUnavailable=false;
for(count of [250,"250","broken",undefined])assert.equal(await writerStatus(),503);
count="249";assert.equal(await writerStatus(),200);
count=null;
env.SONA_STUDIO_JOBS="1"; assert.equal(await writerStatus(),503);
env.SONA_STUDIO_JOBS_KEY="29".repeat(32); assert.equal(await writerStatus(),503);
pulse="1"; assert.equal(await writerStatus(),200);
queueDepth=64;assert.equal(await writerStatus(),503);
delete env.SONA_STUDIO_JOBS;
delete env.SONA_STUDIO_JOBS_KEY;
assert.ok(stored.every(([op])=>["GET","HGET","ZCARD"].includes(op)),"writer preflight must be read only");
for(const setting of ["SONA_STUDIO_ORIGINALS","SONA_STUDIO_MODEL","ANTHROPIC_API_KEY","SONA_STUDIO_INPUT_USD_PER_MTOK","SONA_STUDIO_OUTPUT_USD_PER_MTOK",
                     "SONA_STUDIO_ORIGINAL_MAX_USD","SONA_STUDIO_ORIGINAL_DAILY_USD"]){
  const saved=env[setting];
  delete env[setting];
  assert.equal((await load(parent).GET()).status,503,setting);
  env[setting]=saved;
}
assert.equal(attempts,0);
const ref={cid:rec.cid,recipient:"bound-login"};
const create={...ref,action:"create",original};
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
session=false;await call(slp,create,401);session=true;
paid=false;await call(slp,create,402);paid=true;
await call(slp,{...create,recipient:"old-login"},409);
await call(slp,{...create,brief:{}},400);
await call(slp,{...create,label:"not-a-setting"},400);
assert.equal(attempts,0);
const availability=()=>call(slp,{...ref,action:"list"},200);
assert.equal((await availability()).canCreateOriginal,true);
assert.equal((await availability()).queueOriginals,undefined);
env.SONA_STUDIO_JOBS="1";
assert.equal((await availability()).canCreateOriginal,false);
env.SONA_STUDIO_JOBS_KEY="29".repeat(32);
assert.equal((await availability()).queueOriginals,true);
paid=false;
assert.equal((await availability()).queueOriginals,undefined);
paid=true;
delete env.SONA_STUDIO_JOBS;
delete env.SONA_STUDIO_JOBS_KEY;
for(const k of ["SONA_STUDIO_ORIGINALS","ANTHROPIC_API_KEY","SONA_STUDIO_MODEL","SLP_AUTH_SECRET",
  "SONA_STUDIO_INPUT_USD_PER_MTOK","SONA_STUDIO_OUTPUT_USD_PER_MTOK","SONA_STUDIO_ORIGINAL_MAX_USD",
  "SONA_STUDIO_ORIGINAL_DAILY_USD"]){
  const prior=env[k];delete env[k];
  await call(parent,payload,503);
  assert.equal((await availability()).canCreateOriginal,false);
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
success(manuscript);
const generated=await call(parent,payload,200);
assert.equal(generated.activity.play,"script");
assert.equal(generated.source,"ai");
assert.deepEqual(generated.usage,{inputTokens:224,outputTokens:60,estimatedMicros:696});
assert.deepEqual(settlements.at(-1),{estimate:696,input:224,output:60,ok:1,uncertain:0,calls:2});
assert.equal(allocated,696);
assert.equal(requests[0].output_config.format.type,"json_schema");
assert.equal(requests[0].service_tier,"standard_only");
assert.equal(requests[0].model,"test-only-model");
assert.equal(requests[1].output_config,undefined);
assert.ok(requests[1].messages[0].content.includes("on drop bee"));
assert.equal(JSON.parse(requests[0].messages[0].content).idea,original.idea);
const studio=load("@/lib/studio");
assert.deepEqual(studio.readActivity(generated.activity),generated.activity);
assert.equal(studio.readActivity({...generated.activity,external:"bad"}),null);
const mutated=structuredClone(generated.activity);
mutated.steps[0].script="window.location";
assert.equal(studio.readActivity(mutated),null);
assert.equal(studio.readActivity({...generated.activity,play:"world"}),null);
success(story);
const draft=await call(slp,{...create,original:book},200);
assert.equal(draft.source,"ai");
assert.ok(draft.draft);
assert.equal(draft.activity.fork.alternate.length,2);
assert.equal(draft.usage.estimatedMicros,696);
const changed=structuredClone(story);
changed.pages[5].text="The star danced in the rain.";
success(changed);
const revised=await call(slp,{...create,original:{...book,previous:story,idea:"Change the second ending to dancing."}},200);
assert.deepEqual(JSON.parse(requests.at(-2).messages[0].content).prior,story);
assert.equal(revised.activity.fork.alternate[1].text,changed.pages[5].text);
assert.equal(shelf,null);
// Scope is enforced at composition and readback, even when the provider
// tries to return an entire book or a malformed replacement.
const scoped={...book,previous:story,idea:"Make the right ending dance.",pageIndex:5};
const beforeFocus=attempts;
for(const index of [-1,1.25,6,"1",null]) await call(parent,{...payload,original:{...scoped,pageIndex:index}},400);
await call(parent,{...payload,original:{...book,pageIndex:0}},400);
assert.equal(attempts,beforeFocus);
success(changed.pages[5]);
const single=await call(slp,{...create,original:scoped},200);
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
const publish={action:"publish",...ref,draft:revised.draft};
await call(slp,{...publish,draft:publish.draft+"1"},400);
await call(slp,publish,200);await call(slp,publish,409);
const calls=attempts;
paid=false;delete env.SONA_STUDIO_ORIGINALS;
const sync={code:"unit",ticket:"claim."+"x".repeat(43)};
assert.deepEqual((await call(family,sync,200)).activities,[revised.activity]);
await call(slp,{...ref,action:"remove",id:revised.activity.id},200);
assert.equal((await call(family,sync,200)).activities.length,0);
assert.equal(attempts,calls);
assert.doesNotMatch(JSON.stringify(requests),/writer@example|local-login|never-share|apple-parent|profile_placeholder|bound-login|mock-only/);
assert.doesNotMatch(JSON.stringify(stored),/honey garden|api_key|apple-parent|example.test|star bloom|profile_placeholder/i);
paid=true;env.SONA_STUDIO_ORIGINALS="1";
console.log("PASS SDK wire format, metered generation, branching revision, signed publish and free playback");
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
await call(slp,create,429);
pause=null;release();await first;
assert.equal(allocated,696);
await call(slp,create,429);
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
console.log("PASS concurrent cap across parent and clinician, uncertain charges and failed reconciliation");
