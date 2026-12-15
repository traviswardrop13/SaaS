// The operator runs the real TypeScript writer with simulated HTTP. No live
// provider, credentials, personal data, roster or family publishing.
import assert from "node:assert/strict";
import Module from "node:module";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {existsSync, readFileSync, writeFileSync, mkdtempSync, rmSync} from "node:fs";
import {authorProject} from "../scripts/studio-author.mjs";
const temp=mkdtempSync(join(tmpdir(),"sona-author-"));
const brief=join(temp,"idea.json"), result=join(temp,"out.json"), args=[brief,"--live-usd","0.50","--out",result];
const env=process.env;
for(const key of Object.keys(env))if(/^(?:SONA_|VERCEL|ANTHROPIC_|KV_|UPSTASH_|SLP_AUTH_)/.test(key))delete env[key];
const input={kind:"game",sound:"R",length:4,idea:"Design an orchard above the clouds."};
const candidate={title:"Sky Orchard",left:"",right:"",pages:["rabbit","rocket","ring","rain"].map((w,i)=>({
  text:"Here comes the "+w+"!",
  script:["scene 80DDFF 8CBB66","put fruit 🍎 "+(15+5*i)+" 40 15","put bowl 🥣 70 80 24",
    "say Shake the fruit and catch it in the bowl!","on tap fruit -> score 1; fx fruit bob",
    "on drop fruit bowl if score >= 1 -> hide fruit; win"].join("\n")
}))};
let model=0,kv=0,approved=true;
globalThis.fetch=async(url,init)=>{
  if(String(url)==="https://ledger.example.test"){
    const [op,script]=JSON.parse(init.body);
    assert.equal(op,"EVAL");assert.match(script,/-- (?:studio:original-|rl:spend)/);
    kv++;
    return Response.json({result:1});
  }
  assert.equal(String(url),"https://api.anthropic.com/v1/messages");
  const task=JSON.parse(init.body);
  model++;
  const text=task.output_config?JSON.stringify(candidate):approved?"SAFE":"REJECT";
  return Response.json({id:"fixture",type:"message",role:"assistant",model:task.model,stop_reason:"end_turn",stop_sequence:null,
    content:[{type:"text",text}],usage:{input_tokens:100,output_tokens:40}});
};
try {
  writeFileSync(brief,JSON.stringify(input));
  assert.match(await authorProject([brief]),/Offline format check/);
  const saved=join(temp,"local.json");
  const portable={kind:"game",sound:"R",length:4,manuscript:candidate};
  writeFileSync(saved,JSON.stringify(portable));
  const audit=await authorProject(["--check-project",saved]);
  assert.match(audit,/Offline playtest/);
  assert.match(audit,/Round 1  2 winning inputs/);
  assert.doesNotMatch(audit,/Sky Orchard|fruit|bowl/);
  writeFileSync(saved,JSON.stringify({...portable,private:true}));
  await assert.rejects(authorProject(["--check-project",saved]),/Sona project/);
  const missing=structuredClone(portable);
  missing.manuscript.pages[2].text="Missed this one.";
  writeFileSync(saved,JSON.stringify(missing));
  await assert.rejects(authorProject(["--check-project",saved]),/word on scene 3/);
  await assert.rejects(authorProject(["--check-project",saved,...args.slice(1)]));
  assert.equal(model+kv,0);
  await assert.rejects(authorProject(args),/isolated local staging/);
  Object.assign(env,{NODE_ENV:"test",SONA_STUDIO_OPERATOR:"staging",SONA_STUDIO_ENABLED:"1",SONA_STUDIO_ORIGINALS:"1",
    SONA_STUDIO_ORIGINAL_MAX_USD:"0.50",SONA_STUDIO_ORIGINAL_DAILY_USD:"5", SONA_STUDIO_INPUT_USD_PER_MTOK:"2",
    SONA_STUDIO_OUTPUT_USD_PER_MTOK:"10",SLP_AUTH_SECRET:"local-only",ANTHROPIC_API_KEY:"mock",
    SONA_STUDIO_MODEL:"mock",KV_REST_API_URL:"https://ledger.example.test",KV_REST_API_TOKEN:"mock"});
  await assert.rejects(authorProject([brief,"--live-usd","1","--out",result]));
  env.VERCEL="1";await assert.rejects(authorProject(args));delete env.VERCEL;
  assert.equal(model+kv,0);
  if(typeof Module.registerHooks==="function"){
    await assert.rejects(authorProject([...args.slice(0,4),brief]),/unused output/);
    assert.equal(model+kv,0);
    const report=await authorProject(args);
    assert.match(report,/0\.001200 USD/);
    assert.equal(model,2);assert.equal(kv,4);
    const doc=JSON.parse(readFileSync(result,"utf8"));
    assert.deepEqual(doc,{kind:"game",length:4,sound:"R",manuscript:candidate});
    assert.ok(!JSON.stringify(doc).includes(input.idea));
    await assert.rejects(authorProject(args),/unused output/);
    assert.equal(model,2);
    const second=join(temp,"new.json");
    approved=false;
    await assert.rejects(authorProject([...args.slice(0,4),second]),/No export/);
    assert.equal(model,4); assert.equal(kv,8);assert.ok(!existsSync(second));
    console.log("PASS private metered writer, compiler, cost estimate, validated export, rejection cleanup and no overwrites.");
  } else {
    await assert.rejects(authorProject(args),/Node 24/);
    console.log("PASS paid mode unavailable with earlier Node, offline checks only.");
  }
  writeFileSync(brief,JSON.stringify({...input,idea:"Email me at example@test.org."}));
  await assert.rejects(authorProject([brief]),/Invalid JSON/);
  console.log("PASS offline idea check, staging guard and exact spend confirmation.");
} finally {rmSync(temp,{recursive:true,force:true});}
