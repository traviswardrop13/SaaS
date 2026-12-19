// No model, network, real family, credential or account needed.
import {readFileSync} from "node:fs";
import {createHash} from "node:crypto";
import {createRequire} from "node:module";
import assert from "node:assert/strict";
const require=createRequire(import.meta.url),ts=require("typescript"),{NextRequest}=require("next/server");
const root=new URL("../",import.meta.url);
const sample="4".repeat(64),admin="3".repeat(64);
const fake=v=>createHash("sha256").update(v).digest("hex");
let limit=null, held=0, count=0, calls=0, logged=[], requests=[];
const loadMap=new Map();
const cmds=[];
async function store(cmd){
  cmds.push(cmd);
  const [op,p,a,k,marker,max,total]=cmd;
  assert.ok((op==="EVAL"?k:p).startsWith("studio:operator:v1:"));
  if(op==="GET") return p.endsWith(":grant")?limit:String(count);
  if(op==="SET"){limit=a; return "OK";}
  if(op==="HGET")return String(held);
  if(op==="HMGET")return [held,held,calls,0,0];
  if(op==="EVAL" && p.startsWith("-- rl:spend")) return ++count;
  if(op==="EVAL" && p.startsWith("-- studio:original-hold")){
    assert.equal(Number(max),450000);assert.equal(Number(total),2000000);
    if(held+max>total)return 0;
    held+=max;return 1;
  }
  if(op==="EVAL" && p.startsWith("-- studio:original-settle")){
    assert.ok(max>0);held+=max-450000;return 1;
  }
  throw Error("unexpected KV operation");
}
loadMap.set("@/lib/slpAuth",{kvConfigured:()=>true,kvCmd:store});
function load(name){
  if(!name.startsWith("@/"))return require(name);
  if(name.startsWith("@/lib/studioRuntime/"))return require("../"+name.slice(2));
  if(loadMap.has(name))return loadMap.get(name);
  let source=readFileSync(new URL(name.slice(2)+".ts",root),"utf8");
  if(name.includes("studio-operator"))source=source
    .replace(/const verifier = "[a-f0-9]{64}";/,'const verifier = "'+fake(sample)+'";')
    .replace(/const controlVerifier = "[a-f0-9]{64}";/,'const controlVerifier = "'+fake(admin)+'";')
    .replace(/Date.parse\("[0-9T:Z-]+"\)/,"Date.now()+3600000");
  const js=ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
  const mod={exports:{}};loadMap.set(name,mod.exports);
  new Function("require","module","exports",js)(load,mod,mod.exports);
  return mod.exports;
}
const replies=[];
globalThis.fetch=async(url,init)=>{
  assert.equal(String(url),"https://api.anthropic.com/v1/messages");
  calls++; requests.push(init.body);
  const manuscript={title:"The Honey Garden",left:"",right:"",pages:["robot","rose","rock","ribbon"].map((word,i)=>({
    text:"A "+word+" glowed in the garden.",script:["scene 213552 419C91","put bee 🐝 "+(18+i*4)+" 50 18 bob","put bloom 🌻 79 60 22 still","var pollen 0","say Tap the flower then carry the bee over!","on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!","on drop bee bloom if pollen = 1 -> move bee 76 28; icon bloom 🍯; score 2; say Honey!; win"].join(i % 2 ? "\\n" : "\n")
  }))};
  const text=calls===1?JSON.stringify(manuscript):calls===2?"SAFE":replies.shift();
  assert.equal(typeof text,"string","unexpected extra model call");
  return Response.json({id:"fake",type:"message",role:"assistant",model:"test",content:[{type:"text",text}],stop_reason:"end_turn",stop_sequence:null,usage:{input_tokens:100,output_tokens:10}});
};
const env=process.env;
for(const k of Object.keys(env))if(/^(SONA_STUDIO_|ANTHROPIC_|SLP_AUTH_|KV_REST|UPSTASH)/.test(k))delete env[k];
Object.assign(env,{ANTHROPIC_API_KEY:"offline-fixture",VERCEL_ENV:"production",VERCEL_GIT_COMMIT_REF:"codex/sona-writer-phone-dec18"});
const api=load("@/app/api/studio-operator/route");
const game={original:{kind:"game",idea:"Grow a honey garden with bees and flowers.",sound:"R",length:4},wordPack:"robot-rose-rock-ribbon"};
const call=async(method,key=sample,body,headers={})=>{
 const out=await api[method](new NextRequest("https://example.invalid/api/studio-operator",{method,headers:{authorization:"Bearer "+key,"content-type":"application/json",...headers},body:body===undefined?undefined:JSON.stringify(body)}));
 assert.match(out.headers.get("cache-control")||"",/no-store/);
 return out;
};
const grant=(limit,key=admin)=>call("PUT",key,undefined,{"x-operator-test-limit":limit});
assert.equal((await call("GET")).status,404);
assert.equal((await grant("2")).status,404);
env.VERCEL_ENV="preview";
env.VERCEL_GIT_COMMIT_REF="main";assert.equal((await call("GET")).status,404);
env.VERCEL_GIT_COMMIT_REF="codex/sona-writer-phone-dec18";
assert.equal((await call("GET","1".repeat(64))).status,404);
assert.equal((await call("GET",sample,undefined,{origin:"https://other.invalid"})).status,404);
assert.equal((await grant("2",sample)).status,404);
assert.equal((await grant("100")).status,400);
assert.equal(cmds.length,0);
assert.equal((await call("GET")).status,503);
assert.equal((await call("POST",sample,game)).status,503);
const emptyPut=async body=>api.PUT(new NextRequest("https://example.invalid/api/studio-operator",{
  method:"PUT",headers:{authorization:"Bearer "+admin,"x-operator-test-limit":"0"},body
}));
assert.equal((await emptyPut("unexpected payload")).status,400);
assert.equal((await emptyPut(new Uint8Array(0))).status,200);
assert.equal((await grant("2")).status,200);
assert.equal((await call("GET")).status,200);
assert.equal((await call("POST",sample,{...game,transaction:"private"})).status,400);
assert.equal((await call("POST",sample,{...game,profile:"do not send"})).status,400);
assert.equal((await call("POST",sample,{...game,wordPack:"robot-rose-rose-rock"})).status,400);
assert.equal((await call("POST",sample,{...game,original:{...game.original,idea:"my child is Gary"}})).status,400);
assert.equal(calls,0);
const out=await call("POST",sample,game);
assert.equal(out.status,200);
assert.deepEqual((await out.json()).activity.steps.map(s=>s.word),game.wordPack.split("-"));
assert.equal(calls,2);assert.ok(held>0);
assert.match(JSON.parse(requests[0]).system,/compact phone scenes/);
assert.doesNotMatch(JSON.parse(requests[0]).system,/eight simple layers/);
assert.match(JSON.parse(requests[1]).system,/independent reviewer/);
const draft = JSON.parse(JSON.parse(requests[1]).messages[0].content).manuscript;
assert.ok(draft.pages.every(p => p.script.split("\n").length===7));
assert.equal(requests.some(s=>s.includes(sample)||s.includes(admin)||s.includes("offline-fixture")),false);
assert.equal((await call("HEAD",sample)).status,404);
assert.equal((await call("HEAD",admin)).status,200);
held=1900000; assert.equal((await call("GET")).status,503);
assert.equal((await call("POST",sample,game)).status,429);
assert.equal((await grant("0")).status,200);
assert.equal((await call("POST",sample,game)).status,503);
assert.equal(held,1900000);assert.equal(calls,2);
console.log("PASS preview isolation, typed requests, no private sibling data, separate spending control, lifetime cap, safety review and word order");

held=0;
assert.equal((await grant("2")).status,200);
const shortBook={original:{kind:"book",idea:"A robot takes a flower to a party by boat or by balloon.",sound:"R",length:4},wordPack:game.wordPack};
const longBook={original:{kind:"book",idea:"A rabbit takes a rocket to two gardens.",sound:"R",length:6}};
const story=(lines)=>({title:"A Garden Trip",left:"Sail away",right:"Float up",
  pages:lines.map(([text,script])=>({text,script}))});
const shortDraft=story([
  ["A robot found a party hat.","meadow 🤖 🎉 🌻"],
  ["She picked a rose for the party across the lake.","ocean 🤖 🌹 🌊"],
  ["She sailed around a rock in a tiny boat.","ocean 🤖 ⛵ 🪨"],
  ["Her friends tied a ribbon to the sail.","sunset 🤖 🎀 ⛵"],
  ["She flew past a rock in a balloon.","sky 🤖 🎈 🪨"],
  ["She gave the bear a ribbon and a flower.","meadow 🤖 🐻 🎀"],
]);
const longDraft=story([
  ["A rabbit wanted to visit the sky gardens.","meadow 🐰 🌷 🌿"],
  ["The rocket stopped at a fork in the clouds.","sky 🐰 🚀 ☁️"],
  ["She sailed through a ring of stars.","night 🐰 ⛵ ⭐"],
  ["She caught the rain in a cup.","ocean 🐰 🌧️ 💧"],
  ["A robot helped her water a seed.","forest 🐰 🤖 🌱"],
  ["A tiny rose opened under the trees.","forest 🐰 🌹 🌳"],
  ["She held the ring on a balloon.","sunset 🐰 💍 🎈"],
  ["She rose above the rain.","sky 🐰 🎈 🌧️"],
  ["A robot waved her into a moon garden.","night 🐰 🤖 🌙"],
  ["She danced with a rose in the starlight.","night 🐰 🌹 ⭐"],
]);
const vm=load("@/lib/studioRuntime/studio-script.js");
for(const [body,answer,words] of [
  [shortBook,shortDraft,["robot","rose","rock","ribbon","rock","ribbon"]],
  [longBook,longDraft,["rabbit","rocket","ring","rain","robot","rose","ring","rain","robot","rose"]]
]){
  const start=calls;
  replies.push(JSON.stringify(answer),"SAFE");
  const result=await call("POST",sample,body);
  assert.equal(result.status,200);
  const {activity,usage}=await result.json();
  assert.equal(calls-start,2);
  assert.equal(usage.inputTokens,200);assert.equal(usage.outputTokens,20);
  const [author,review]=requests.slice(start).map(s=>JSON.parse(s));
  assert.deepEqual(JSON.parse(author.messages[0].content).wordsInOrder,words);
  assert.match(author.system,new RegExp("exactly "+words.length+" page objects"));
  assert.doesNotMatch(author.system,/draw lines|put id|var name/);
  const full=activity.steps.concat(activity.fork.alternate);
  assert.deepEqual(full.map(p=>p.word),words);
  assert.deepEqual(full.map(p=>p.text),answer.pages.map(p=>p.text));
  assert.equal(activity.steps.length,body.original.length);
  assert.equal(activity.fork.alternate.length,body.original.length-2);
  assert.equal(new Set(full.map(p=>p.script)).size,words.length);
  for(const [i,page] of full.entries()){
    assert.ok(vm.inspect(page.script,true).ok);
    assert.deepEqual(vm.start(page.script,true).actors.map(a=>a.icon),answer.pages[i].script.split(" ").slice(1));
  }
  assert.match(review.system,/independent reviewer/);
  assert.deepEqual(JSON.parse(review.messages[0].content).manuscript,
    {...answer,pages:full.map(({text,script})=>({text,script}))});
}
const bad=structuredClone(shortDraft);
bad.pages[5].script="meadow 🤖 🌷 🎁\nput extra 🎁 10 10 20 bob";
replies.push(JSON.stringify(bad),JSON.stringify(bad));
const invalid=await call("POST",sample,shortBook);
assert.equal(invalid.status,422);
assert.equal((await invalid.json()).activity,undefined);
assert.equal(replies.length,0);
assert.doesNotMatch(invalid.headers.get("x-operator-step"),/review/);
replies.push(JSON.stringify(shortDraft),"REJECT");
const refused=await call("POST",sample,shortBook);
assert.equal(refused.status,422);
assert.equal((await refused.json()).activity,undefined);
assert.equal(refused.headers.get("x-operator-step"),"writer,review");
assert.equal(replies.length,0);
console.log("PASS preview books render six and ten distinct scenes, preserve word packs, review both complete paths and reject invalid art and unsafe drafts");
