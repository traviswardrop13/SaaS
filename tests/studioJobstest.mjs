// Entire stack through the normal SDK, without a live model, KV, store or accounts.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFileSync} from "node:fs";
import {fileURLToPath} from "node:url";
import {randomUUID} from "node:crypto";
import {spawn} from "node:child_process";
const require=createRequire(import.meta.url),ts=require("typescript"),{NextRequest}=require("next/server");
const root=fileURLToPath(new URL("../",import.meta.url));
for(const k of Object.keys(process.env)) if(/^(?:SONA_|SLP_AUTH_|ANTHROPIC_|KV_|UPSTASH_)/.test(k))delete process.env[k];
const env=Object.assign(process.env,{
  SONA_STUDIO_ENABLED:"1",SONA_STUDIO_ORIGINALS:"1",SONA_STUDIO_JOBS:"1",SONA_STUDIO_JOBS_KEY:"19".repeat(32),
  SONA_STUDIO_JOBS_WORKER:"1",SLP_AUTH_SECRET:"test-only",ANTHROPIC_API_KEY:"mock-only",SONA_STUDIO_MODEL:"test-only",
  SONA_STUDIO_INPUT_USD_PER_MTOK:"1",SONA_STUDIO_OUTPUT_USD_PER_MTOK:"5",SONA_STUDIO_ORIGINAL_MAX_USD:"1",SONA_STUDIO_ORIGINAL_DAILY_USD:"20"
});
const actor="private-subscriber", proof="test-receipt",owner="clinician@example.test", recipient="private-login";
const rec={owner,code:"test",user:"test-user",createdAt:"test-start"};
let now=Date.now(),allowed=true,loggedIn=true,current=recipient,canUse=true,quota=true,review=true;
let lostClaim=false,lostFinish=false,healthy=true,author=0,checks=0,holds=0,settles=0;
Date.now=()=>now;
const bag=new Map(),jobs=new Map(),history=[];
function set(k,v,ttl){bag.set(k,{v,until:now+ttl*1000});}
function get(k){const row=bag.get(k);return row?.until>now?row.v:null;}
const secrets=/private-subscriber|test-receipt|example\.test|private-login|honey garden|parent-original|rocket|studio-test-run/i;
const kv=async cmd=>{
  if(!healthy)return undefined;
  const [op,script,n,...rest]=cmd;
  if(op==="GET")return get(script);
  if(op==="MGET")return cmd.slice(1).map(get);
  assert.equal(op,"EVAL");
  if(script.startsWith("-- rl:spend"))return quota?1:-1;
  if(script.startsWith("-- studio:original-hold")){holds++;return 1;}
  if(script.startsWith("-- studio:original-settle")){settles++;return 1;}
  const keys=rest.slice(0,n),args=rest.slice(n);
  history.push(rest);
  assert.doesNotMatch(JSON.stringify(rest),secrets);
  // Emulate each atomic script. ISOLATED: each request runs synchronously
  // to its end inside KV, independent of the subsequent delivery of its reply.
  switch(script.split("\n")[0]){
    case "-- studio:jobs/enqueue":{
      const [meta,body,queue,pulse,counter]=keys;
      const [id,queued,box,stamp,wait,keep,limit]=args;
      if(get(meta))return get(meta);
      if(!get(pulse))return "offline";
      if(Number(get(counter))>=limit)return "full";
      set(counter,Number(get(counter))+1,3600);
      set(meta,queued,keep);set(body,box,wait);jobs.set(id,stamp);return queued;
    }
    case "-- studio:jobs/head":{
      set(keys[1],"1",165);
      for(const [k,t] of jobs)if(t<=args[0])jobs.delete(k);
      return jobs.keys().next().value??null;
    }
    case "-- studio:jobs/claim":{
      const [meta,body]=keys,[id,before,running,keep]=args;
      if(get(meta)!==before||!jobs.delete(id))return null;
      const data=get(body);bag.delete(body);if(!data)return null;
      set(meta,running,keep);
      if(lostClaim)return undefined;
      return data;
    }
    case "-- studio:jobs/finish":{
      const [meta,result]=keys,[before,after,data,keep,expires]=args;
      if(lostFinish)return undefined;
      if(get(meta)!==before)return 0;
      set(result,data,expires);set(meta,after,keep);return 1;
    }
  }
  throw Error("Unexpected operation");
};
const limits=[];
const mocks=new Map(Object.entries({
  "@/lib/slpAuth":{kvConfigured:()=>healthy,kvCmd:kv,readSession:()=>({email:owner}),liveSession:async s=>loggedIn?s:null,safeEqualStr:(a,b)=>a===b},
  "@/lib/studioAccess":{parentStudioActor:async p=>allowed&&p===proof?actor:p==="other"?"second":null, clinicianStudioAccess:async()=>canUse},
  "@/lib/proGate":{dashboardGate:async()=>null},
  "@/lib/rateLimit":{rateLimit:async(_req,options)=>{limits.push(options);return null;},RL_SPEND_SCRIPT:"-- rl:spend"},
  "@/lib/familyLogin":{studioRecipient:()=>current,studioSharingEnabled:()=>true,studioLoginProof:()=>current},
  "@/lib/roster":{cleanChildId:s=>s,cleanToken:s=>s}
}));
function load(name){
  if(!name.startsWith("@/"))return require(name);
  if(name.startsWith("@/public/"))return require(root+name.slice(2));
  if(mocks.has(name))return mocks.get(name);
  const js=ts.transpileModule(readFileSync(root+name.slice(2)+".ts","utf8"),
    {compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
  const mod={exports:{}};mocks.set(name,mod.exports);
  new Function("require","module","exports",js)(load,mod,mod.exports);
  return mod.exports;
}
const sharing=load("@/lib/studioSharing");
sharing.clinicianShelf=async()=>({rec,activities:[]});
const parent=load("@/app/api/studio/jobs/route"),slp=load("@/app/api/studio/jobs/slp/route");
const run=load("@/lib/studioJobs").runStudioJob;
const original={kind:"game",sound:"R",length:4,idea:"Grow a honey garden with bees and flowers."};
const data={title:"The Honey Garden",left:"",right:"",
  pages:["rabbit","rocket","ring","rain"].map((word,i)=>({text:"The "+word+" glowed in the garden.",
  script:["scene 213552 419C91","put bee 🐝 "+(18+i*2)+" 50 18 bob","put bloom 🌻 79 60 22 still","var pollen 0",
    "say Tap the flower then carry the bee over!","on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!",
    "on drop bee bloom if pollen = 1 -> move bee 76 28; icon bee 🍯; score 2; say Honey!; win"].join("\n")}))};
let gate,started;
globalThis.fetch=async(url,init)=>{
  assert.equal(String(url),"https://api.anthropic.com/v1/messages");
  assert.doesNotMatch(init.body,/private-subscriber|test-receipt|example\.test|private-login|private-row/);
  const req=JSON.parse(init.body);
  if(req.output_config){author++;if(gate){started();await gate;}}else checks++;
  const text=req.output_config?JSON.stringify(data):review?"SAFE":"REJECT";
  return Response.json({id:"test",type:"message",role:"assistant",model:req.model,content:[{type:"text",text}],
    stop_reason:"end_turn",stop_sequence:null,usage:{input_tokens:111,output_tokens:30}});
};
const admission=(id=randomUUID())=>({action:"create",jobId:id,transaction:proof,original});
const status=({jobId})=>({action:"status",jobId,transaction:proof});
async function call(body,expected=202,endpoint=parent,headers={}){
  const req=new NextRequest("https://app.speaksona.com/api/studio/jobs",{method:"POST",
    headers:{"Content-Type":"application/json",...headers},body:JSON.stringify(body)});
  const response=await endpoint.POST(req),out=await response.json();
  assert.equal(response.status,expected,JSON.stringify(out).slice(0,180));
  assert.match(response.headers.get("cache-control"),/no-store/);
  assert.equal(out.ok,expected<300);
  if(expected>=300)assert(!out.activity&&!out.draft&&!out.usage&&out.error);
  else assert.equal(out.jobId,body.jobId);
  return out;
}
const first=admission(randomUUID().toUpperCase());
for(const k of ["SONA_STUDIO_ENABLED","SONA_STUDIO_ORIGINALS","SONA_STUDIO_JOBS"]){
  env[k]="0";await call(first,404);env[k]="1";
}
const key=env.SONA_STUDIO_JOBS_KEY;
env.SONA_STUDIO_JOBS_KEY="test";await call(first,503);env.SONA_STUDIO_JOBS_KEY=key;
await call(first,503); // no worker heartbeat
assert.equal(await run(),false);
await call(first,403,parent,{Origin:"https://other.test"});
await call(first,415,parent,{"Content-Type":"text/plain"});
await call({...first,random:"p".repeat(65536)},413);
await call({...first,transaction:"denied"},401);
await call({...first,jobId:"A".repeat(36)},400);
await call({...first,extra:"not allowed"},400);
await call({...first,original:{...original,idea:"My daughter Alice likes rockets."}},400);
await call({...first,original:{...original,privatePhoto:"secret"}},400);
await call({...first,action:"status"},400);
await call(status(first),404);
assert.equal(history.length,2); // denied enqueue while offline, then the initial worker heartbeat
// A stale worker with different rates or key must never claim a new request.
for(const changed of ["SONA_STUDIO_JOBS_KEY","SONA_STUDIO_MODEL","SONA_STUDIO_OUTPUT_USD_PER_MTOK"]){
  const saved=env[changed];
  env[changed]=changed==="SONA_STUDIO_JOBS_KEY"?"39".repeat(32):"9";
  await call(first,503);
  env[changed]=saved;
}
assert.equal(author,0);
await Promise.all(Array.from({length:9},()=>call(first)));
assert.equal(jobs.size,1);
now+=110000; // an earlier job can spend 99 seconds in the writer
assert.equal((await call({...first,jobId:first.jobId.toLowerCase(),original:{idea:original.idea,length:4,sound:"R",kind:"game"}})).state,"queued");
await call({...first,original:{...original,idea:"Something different"}},409);
await call({...status(first),transaction:"other"},404);
let release,enter;
gate=new Promise(resolve=>{release=resolve;});
enter=new Promise(resolve=>{started=resolve;});
const race=Promise.all([run(),run(),run()]);
await Promise.race([enter,race.then(()=>Promise.reject(Error("No generation")))]);
assert.equal((await call(status(first))).state,"running");
assert.deepEqual(limits.at(-1),{key:"studio-jobs-parent-status",limit:120,windowSec:60,v6prefix:true});
assert.equal((await call(first)).state,"running");
assert.deepEqual(limits.at(-1),{key:"studio",limit:20,windowSec:60,v6prefix:true});
assert.equal(author,1);assert.equal(holds,1);
release();await race;gate=null;
assert.equal(author,1);assert.equal(checks,1);assert.equal(settles,1);
assert.equal(jobs.size,0);
const complete=await call(status(first),200);
assert.equal(complete.state,"ready");assert.equal(complete.activity.title,data.title);
assert.equal(complete.source,"ai");assert.equal(complete.usage.inputTokens,222);assert.equal(complete.draft,undefined);
assert.deepEqual((await call(first,200)).activity,complete.activity);
allowed=false;await call(status(first),401);allowed=true;
const job={jobId:randomUUID(),cid:"private-row",recipient,action:"create",original};
const poll={jobId:job.jobId,cid:job.cid,recipient,action:"status"};
loggedIn=false;await call(job,401,slp);loggedIn=true;
canUse=false;await call(job,402,slp);canUse=true;
await call({...job,recipient:"wrong"},409,slp);
await call({...job,inv:"other"},400,slp);
await call(job,202,slp);await run();
assert.deepEqual(limits.at(-1),{key:"studio-slp",limit:240,windowSec:3600,v6prefix:true});
const preview=await call(poll,200,slp);
assert.deepEqual(limits.at(-1),{key:"studio-jobs-slp-status",limit:120,windowSec:60,v6prefix:true});
assert.deepEqual(sharing.openDraft(rec,preview.draft),preview.activity);
await call(status(job),404);
current="replaced";await call(poll,409,slp);await call({...poll,recipient:current},404,slp);current=recipient;
const revoked={...job,jobId:randomUUID()};
await call(revoked,202,slp);canUse=false;await run();canUse=true;
await call({...poll,jobId:revoked.jobId},402,slp);assert.equal(author,2);
const capped=admission();await call(capped);quota=false;await run();quota=true;
await call(status(capped),429);assert.equal(author,2);
const rejected=admission();await call(rejected);review=false;await run();review=true;await call(status(rejected),422);
assert.equal(author,3);
const lost=admission();await call(lost);lostClaim=true;
await assert.rejects(run());lostClaim=false;
assert.equal(author,3);assert.equal(await run(),false);
now+=160000;await call(lost,503);
const stale=await call(status(lost),503);assert.equal(stale.state,"failed");assert.equal(stale.jobId,lost.jobId);
assert.equal(await run(),false);
const crashed=admission();await call(crashed);lostFinish=true;
await assert.rejects(run());lostFinish=false;assert.equal(author,4);
now+=160000;assert.equal(await run(),false);
await call(crashed,503);await call(status(crashed),503);assert.equal(author,4);
const expired=admission();await call(expired);
now+=180000;assert.equal(await run(),false);
await call(expired,410);await call(status(expired),410);
now+=1800000;await call(first,410);await call(status(first),410);assert.equal(author,4);
assert(![...bag].some(([k])=>k.endsWith(":result")&&get(k)));
// Verify the queue consumer can actually run in a different Node process.
// Replace fetch before the CLI imports the SDK. IPC is the only transport.
if(Number(process.versions.node.split(".")[0])>=24) {
  assert.equal(await run(),false);
  const sample=admission();await call(sample);
  let messages=0;
  const client=`Date.now=()=>${now};
    const pending=new Map();
    let id=0;
    process.on("message",m=>{
      const done=pending.get(m.id);
      pending.delete(m.id);
      if(m.shutdown)process.emit("SIGTERM");
      done(Response.json(m.payload));
      if(m.shutdown)process.disconnect();
    });
    globalThis.fetch=(url,init)=>new Promise(resolve=>{
      pending.set(++id,resolve);
      process.send({id,url:String(url),body:init.body});
    });`;
  const worker=spawn(process.execPath,["--import","data:text/javascript,"+encodeURIComponent(client),"lib/studioJobsWorker.ts","--serve"],{
    cwd:root,stdio:["ignore","pipe","pipe","ipc"],env:{
      ...Object.fromEntries(Object.entries(env).filter(([k])=>/^(SONA_STUDIO_|SLP_AUTH_|ANTHROPIC_)/.test(k))),
      KV_REST_API_URL:"https://ledger.example.test",KV_REST_API_TOKEN:"test-ledger",NODE_NO_WARNINGS:"1"
    }
  });
  const output=[];
  worker.stdout.on("data",data=>output.push(data));
  worker.stderr.on("data",data=>output.push(data));
  const timer=setTimeout(()=>worker.kill("SIGKILL"),15000);
  try {
    await new Promise((resolve,reject)=>{
      worker.on("message",async m=>{
        try {
          messages++;
          if(m.url==="https://ledger.example.test") {
            const command=JSON.parse(m.body);
            worker.send({id:m.id,payload:{result:await kv(command)},shutdown:command[1].startsWith("-- studio:jobs/finish")});
          }else{
            const response=await fetch(m.url,{body:m.body});
            worker.send({id:m.id,payload:await response.json()});
          }
        }catch(e){worker.kill("SIGKILL");reject(e);}
      });
      worker.on("error",reject);
      worker.on("exit",code=>code===0?resolve():reject(Error("Worker exited "+code)));
    });
  } finally {clearTimeout(timer);}
  assert(messages>=9);
  assert.doesNotMatch(Buffer.concat(output).toString(),secrets);
  assert.equal((await call(status(sample),200)).state,"ready");
  assert.equal(author,5);
  console.log("PASS standalone worker, production SDK and app server exchange encrypted jobs through simulated KV.");
}
assert.doesNotMatch(JSON.stringify(history),secrets);
healthy=false;await call(admission(),503);
console.log("PASS encrypted queue, duplicate requests and worker races, revocation, signed drafts, lost claim/reply, TTL and budget.");
