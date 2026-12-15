// Entirely offline. Trap the production SDK, rate gate and ledger at HTTP.
import {strict as assert} from "node:assert";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {createRequire} from "node:module";
import Module from "node:module";
import {benchmark} from "../scripts/studio-benchmark.mjs";
const require=createRequire(import.meta.url);
const cases=require("../scripts/studio-benchmark.json");
const dir=fs.mkdtempSync(path.join(os.tmpdir(),"studio-trial-"));
const env=process.env;
for(const k of Object.keys(env)) if(/^(SONA_|KV_|UPSTASH_|VERCEL|ANTHROPIC_|SLP_AUTH_)/.test(k)) delete env[k];
let calls=0, requests=0, reject=false, drop=false, settle=true, limit=false;
globalThis.fetch=async (url,init)=>{
  if(String(url)==="https://ledger.example.test"){
    const [op,script]=JSON.parse(init.body);
    assert.equal(op,"EVAL");
    return Response.json({result:(limit && script.includes("rl:spend")) || (!settle && script.includes("original-settle")) ? 0 : 1});
  }
  assert.equal(String(url),"https://api.anthropic.com/v1/messages");
  calls++;
  if(drop)throw Error("uncertain");
  const body=JSON.parse(init.body), prompt=JSON.parse(body.messages[0].content);
  let text=reject?"REJECT":"SAFE";
  if(body.output_config){
    requests++;
    const book=prompt.medium==="book";
    text=JSON.stringify({title:"Moon Parade",left:book?"Turn left":"",right:book?"Turn right":"",
      pages:prompt.wordsInOrder.map((word,i)=>({text:(i<prompt.mainPathLength?"Here is a ":"There goes a ")+word+".",
        script:["scene 435AAD 12BBAA","put star ⭐ "+(12+7*i)+" 24 22","put fox 🦊 55 78 22",
          "draw star oval CCF892 50 50 30 23",...(book?[]:["say Tap the star then move the fox."]),
          ...(book?[]:["on tap star -> hide star","on swipe fox up if star.visible = 0 -> win"])].join("\n")}))});
  }
  return Response.json({id:"test",type:"message",role:"assistant",model:"fixture",stop_reason:"end_turn",stop_sequence:null,
    content:[{type:"text",text}],usage:{input_tokens:100,output_tokens:40}});
};
try{
  assert.equal(cases.length,50);
  assert.equal(new Set(cases.map(t=>t.brief.sound)).size,18);
  const dry=await benchmark([]);
  assert.equal(dry.total,50);assert.equal(dry.mode,"offline");assert.equal(calls,0);
  const out=path.join(dir,"run");
  const run=(dest=out,resume=false,max="1.00")=>benchmark(["--live-usd",max,"--per-build-usd","0.50",resume?"--resume":"--out",dest]);
  await assert.rejects(run());
  Object.assign(env,{NODE_ENV:"test",SONA_STUDIO_OPERATOR:"staging",SONA_STUDIO_ENABLED:"1",SONA_STUDIO_ORIGINALS:"1",
    SONA_STUDIO_ORIGINAL_MAX_USD:"0.50",SONA_STUDIO_ORIGINAL_DAILY_USD:"5", SONA_STUDIO_INPUT_USD_PER_MTOK:"2",
    SONA_STUDIO_OUTPUT_USD_PER_MTOK:"10",SLP_AUTH_SECRET:"stub",ANTHROPIC_API_KEY:"mock",
    SONA_STUDIO_MODEL:"test",KV_REST_API_URL:"https://ledger.example.test",KV_REST_API_TOKEN:"stub"});
  env.VERCEL="1";await assert.rejects(run());delete env.VERCEL;
  env.NODE_ENV="production";await assert.rejects(run());env.NODE_ENV="test";
  for(const bad of ["0","-1","0.49","5.01","0.5000001","5.0e-1","NaN"])await assert.rejects(run(out,false,bad));
  assert.equal(calls,0);
  if(typeof Module.registerHooks==="function"){
    // A reader can open the checkpoint between requests. Only mark a
    // settled 50/50 run complete, even if the process stops between files.
    const progress=[],rename=fs.renameSync;
    let full;
    try {
      fs.renameSync=(from,to)=>{
        rename(from,to);
        if(path.basename(to)==="checkpoint.json"){
          const {pending,summary}=JSON.parse(fs.readFileSync(to,"utf8"));
          if(!pending && summary.attempted<50)progress.push(summary.status);
        }
      };
      full=await run();
    } finally { fs.renameSync=rename; }
    assert.equal(progress.length,49);
    assert.equal(progress.filter(s=>s==="complete").length,0);
    assert.equal(full.approved,50);assert.equal(full.mode,"staging");assert.equal(requests,50);
    assert.equal(full.calls,100);assert.equal(full.estimatedMicros,60000);
    assert.equal(full.inputTokens,10000);assert.equal(full.outputTokens,4000);
    assert.equal(full.allocatedMicros,60000);assert.equal(full.status,"complete");
    assert.equal(calls,100);
    const first=JSON.parse(fs.readFileSync(path.join(out,"01.json")));
    assert.deepEqual(Object.keys(first).sort(),["kind","length","manuscript","sound"]);
    assert.ok(!JSON.stringify(first).includes(cases[0].brief.idea));
    assert.ok(!JSON.stringify(full).includes(cases[0].brief.idea));
    assert.equal((await run(out,true)).approved,50);assert.equal(calls,100);
    await assert.rejects(run(out,false));await assert.rejects(run(out,true,"2"));
    env.SONA_STUDIO_MODEL="other";await assert.rejects(run(out,true));env.SONA_STUDIO_MODEL="test";
    fs.writeFileSync(path.join(out,"01.json"),"{}");await assert.rejects(run(out,true));assert.equal(calls,100);
    reject=true;
    const one=await run(path.join(dir,"cap"),false,"0.50");
    assert.equal(one.status,"budget");assert.equal(one.approved,0);assert.equal(one.attempted,1);assert.equal(one.estimatedMicros,1200);assert.equal(calls,102);
    reject=false;
    limit=true;
    const gate=await run(path.join(dir,"limit"));
    assert.equal(gate.status,"limited");assert.equal(gate.attempted,0);assert.equal(calls,102);
    limit=false;
    const again=await run(path.join(dir,"limit"),true,"1.00");
    assert.equal(again.approved,50);assert.equal(calls,202);
    drop=true;
    const unknown=await run(path.join(dir,"drop"));
    assert.equal(unknown.status,"uncertain");assert.equal(unknown.allocatedMicros,500000);
    assert.equal(calls,203);drop=false;
    await assert.rejects(run(path.join(dir,"drop"),true));assert.equal(calls,203);
    settle=false;
    const unsettled=await run(path.join(dir,"settle"));
    assert.equal(unsettled.status,"uncertain");assert.equal(unsettled.allocatedMicros,500000);
    await assert.rejects(run(path.join(dir,"settle"),true));assert.equal(calls,205);
    console.log("PASS all 50 simulated SDK runs, isolated budget, denied quota, interrupted holds, integrity and resume");
  }
  console.log("PASS 50 synthetic briefs, 18 sounds, no paid requests");
} finally { fs.rmSync(dir,{recursive:true,force:true}); }
