// Exercise the dashboard and family routes with real signatures and compiler.
// The only service available is a disposable, in-memory roster.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url), ts = require("typescript");
const { NextRequest, NextResponse } = require("next/server");
const root = fileURLToPath(new URL("../", import.meta.url));
for (const key of Object.keys(process.env)) {
  if (/^(SONA_STUDIO_|ANTHROPIC_|STRIPE_)/.test(key)) delete process.env[key];
}
const owner = "teacher@example.test", code = "unit1";
Object.assign(process.env, {
  SONA_STUDIO_ENABLED:"1", SLP_AUTH_SECRET:"local-test-secret", SONA_STUDIO_CLINICIANS:owner,
  KV_REST_API_URL:"https://store.invalid", KV_REST_API_TOKEN:"test-token",
});
let unlocked = true, limited = false;
const modules = new Map(Object.entries({
  "@/lib/proGate":{dashboardGate:async () => unlocked ? null : NextResponse.json({}, {status:402})},
  "@/lib/rateLimit":{rateLimit:async () => limited ? NextResponse.json({}, {status:429}) : null},
}));
function load(name) {
  if (!name.startsWith("@/")) return require(name);
  if (name.startsWith("@/public/")) return require(root + name.slice(2));
  if (modules.has(name)) return modules.get(name);
  const source = readFileSync(root + name.slice(2) + ".ts","utf8");
  const js = ts.transpileModule(source,{compilerOptions:{
    module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,esModuleInterop:true,
  }}).outputText;
  const mod = {exports:{}};
  modules.set(name,mod.exports);
  new Function("require","module","exports",js)(load,mod,mod.exports);
  return mod.exports;
}

const records = new Map([["slpacct:"+owner,JSON.stringify({code})],["slpcode:"+code,owner]]);
const index = new Map(), writes = [], unexpected = [];
globalThis.fetch = async (url,init) => {
  if (url !== process.env.KV_REST_API_URL) { unexpected.push("network"); throw Error("Network blocked"); }
  const [op,key,...args] = JSON.parse(init.body);
  if (op==="GET") return Response.json({result:records.get(key) ?? null});
  if (op==="HGET") return Response.json({result:index.get(args[0]) ?? null});
  if (op==="HEXISTS") return Response.json({result:Number(key===roster.metaKey(code))});
  if (op==="EVAL" && key.startsWith("-- studio:shelf")) {
    const [,login,shelf,codeKey,, ,previous,raw,next,,email,field,user]=args;
    assert.equal(records.get(login),previous);
    assert.equal(records.get(shelf) || "",raw);
    assert.equal(records.get(codeKey),email);
    assert.equal(index.get(field),user);
    writes.push(shelf);
    records.set(shelf,next);
    return Response.json({result:1});
  }
  unexpected.push(op);
  throw Error("Unexpected ledger or store access");
};
const auth=load("@/lib/slpAuth"), family=load("@/lib/familyLogin"), roster=load("@/lib/roster");
function profile(user,ref) {
  const rec={v:1,user,owner,code,hash:"mock-hash",createdAt:"new",usedAt:"now",inv:"",cid:"",...ref};
  records.set(family.loginKey(user),JSON.stringify(rec));
  if (rec.inv) records.set(roster.invDataKey(code,rec.inv),JSON.stringify({
    token:rec.inv, expiresAt:new Date(Date.now()+86400000).toISOString(),
  }));
  index.set(family.refField(rec),user);
  return {
    target:{...ref,recipient:family.studioRecipient(rec)},
    access:{code,ticket:auth.signTicket(code,1,"device_1",{login:family.studioLoginProof(rec)})},
  };
}
const first=profile("onefox",{cid:"profile_1"}), second=profile("twocats",{inv:"ABCD2345EJKM"});
async function post(body,status=200,channel="slp",authenticated=true) {
  const path="/api/"+channel+"/studio",headers={"content-type":"application/json"};
  if (channel==="slp"&&authenticated) headers.cookie="slp_session="+auth.signSession({email:owner,iat:Date.now(),exp:Date.now()+60000});
  const response=await load("@/app"+path+"/route").POST(new NextRequest("https://app.invalid"+path,{
    method:"POST",headers,body:JSON.stringify(body),
  }));
  assert.equal(response.status,status,path+" "+(body.action||"read")+" returned "+response.status);
  if (status===200) assert.equal(response.headers.get("cache-control"),"no-store");
  return response.json().catch(()=>({}));
}
const plan={hero:"trex",friend:"racecar",object:"cupcake",setting:"space",color:"9B65EC",difficulty:2,
  music:true,actions:["drag","tap","swipe","paint"],plot:"mystery",kind:"game",sound:"R"};
const list={action:"list",...first.target};
const create={action:"create",...first.target,imagine:plan};
assert.equal((await post(list)).canImagine,undefined);
process.env.SONA_STUDIO_IMAGINE="1";
const caps=await post(list);
assert.equal(caps.canImagine,true,"Creator plan can make a local project without hosted writing");
assert.equal(caps.canCreateOriginal,false);
delete process.env.SONA_STUDIO_IMAGINE;
await post(create,404);
process.env.SONA_STUDIO_IMAGINE="1";
await post(create,401,"slp",false);
limited=true;await post(create,429);limited=false;
await post({...create,recipient:second.target.recipient},409);
await post({...create,inv:second.target.inv},400);
delete process.env.SONA_STUDIO_CLINICIANS;
assert.equal((await post(list)).canImagine,undefined);
await post(create,402);
process.env.SONA_STUDIO_CLINICIANS=owner;
unlocked=false;await post(create,402);unlocked=true;
for (const extra of [{brief:{}},{original:{}},{script:"play"},{idea:"do not echo"},{draft:"raw"},{action:"list"},{action:"publish"}]) {
  await post({...create,...extra},400);
}
for (const imagine of [
  null,"raw text",[],{...plan,name:"do not echo"},{...plan,hero:"robot\non tap"},{...plan,hero:"racecar"},
  {...plan,actions:["tap"]},{...plan,actions:["drag","paint","tap","unsupported"]},{...plan,difficulty:"2"},
  {...plan,music:1},{...plan,sound:"ZZ"},{...plan,color:"abc"},{...plan,kind:"video"},{...plan,manuscript:{}},
  {...plan,plot:"do not echo"},{...plan,object:"".padStart(4096,"a")},{...plan,setting:"constructor"},
]) {
  const rejection=await post({...create,imagine},400);
  assert(!JSON.stringify(rejection).includes("do not echo"));
}
assert.deepEqual(writes,[]);
console.log("PASS explicit feature gate, creator access, roster binding, rate limits and closed input");

const generated=await post(create);
assert.deepEqual(Object.keys(generated).sort(),["activity","draft","ok","source"]);
assert.equal(generated.source,"imagine");
const {activity,draft}=generated;
assert.equal(activity.play,"script");
assert.equal(activity.sound,"R");
assert.equal(activity.steps.length,4);
assert.match(activity.id,/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-/);
const again=await post(create);
assert.notEqual(again.activity.id,activity.id);
assert.deepEqual(again.activity.steps,activity.steps);
const author=require("../public/studio-original.js"), catalog=require("../public/studio-catalog.json");
assert(author.read(activity,catalog));
const story=await post({...create,...second.target,inv:second.target.inv,cid:undefined,imagine:{...plan,kind:"book"}});
assert.equal(story.activity.fork.alternate.length,2);
assert(author.read(story.activity,catalog));
assert.deepEqual((await post(first.access,200,"family")).activities,[]);
assert.deepEqual(writes,[],"Preview never publishes");
const publish={...first.target,action:"publish",draft};
await post({...publish,draft:draft+"x"},400);
await post({...second.target,action:"publish",draft},400);
const now=Date.now;
try {
  Date.now=()=>now()+31*60000;
  await post(publish,400);
} finally {Date.now=now;}
delete process.env.SONA_STUDIO_CLINICIANS;
await post(publish,402);
process.env.SONA_STUDIO_CLINICIANS=owner;
assert.deepEqual((await post(publish)).activities,[activity]);
await post(publish,409);
assert.deepEqual((await post({...second.target,action:"publish",draft:story.draft})).activities,[story.activity]);
console.log("PASS rebuilt games and stories, unique IDs, private preview and expiring family-specific signatures");

delete process.env.SONA_STUDIO_CLINICIANS;
delete process.env.SONA_STUDIO_IMAGINE;
unlocked=false;
assert.deepEqual((await post(first.access,200,"family")).activities,[activity]);
assert.deepEqual((await post(second.access,200,"family")).activities,[story.activity]);
await post({...first.target,action:"remove",id:activity.id});
assert.deepEqual((await post(first.access,200,"family")).activities,[]);
assert.deepEqual((await post(second.access,200,"family")).activities,[story.activity]);
records.delete(family.loginKey("twocats"));
await post(second.access,401,"family");
assert.equal(writes.length,3);
assert.deepEqual(unexpected,[]);
console.log("PASS no model or usage ledger, shared playback without creator access, revocation and login removal");
