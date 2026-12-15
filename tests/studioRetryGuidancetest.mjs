// Node 24. Offline SDK transport. Successful reviews are fixtures, never safety assessments.
import assert from "node:assert/strict";
import {connect} from "../scripts/studio-author.mjs";
const env=process.env;
for (const k of Object.keys(env)) if (/^(SONA_|ANTHROPIC_|SLP_AUTH_|KV_|UPSTASH_|VERCEL)/.test(k)) delete env[k];
Object.assign(env,{NODE_ENV:"test", SONA_STUDIO_ENABLED:"1", SONA_STUDIO_ORIGINALS:"1",
  SONA_STUDIO_ORIGINAL_MAX_USD:"1", SONA_STUDIO_ORIGINAL_DAILY_USD:"100",
  SONA_STUDIO_INPUT_USD_PER_MTOK:"2", SONA_STUDIO_OUTPUT_USD_PER_MTOK:"10",
  SLP_AUTH_SECRET:"stub", ANTHROPIC_API_KEY:"stub", SONA_STUDIO_MODEL:"fixture",
  KV_REST_API_URL:"https://ledger.example.test", KV_REST_API_TOKEN:"stub"});
let requests=[], answers=[];
globalThis.fetch=async(url,init)=>{
  const body=JSON.parse(init.body);
  if (String(url)===env.KV_REST_API_URL) {
    assert.equal(body[0],"EVAL");
    return Response.json({result:1});
  }
  assert.equal(String(url),"https://api.anthropic.com/v1/messages");
  requests.push(body);
  const answer=body.output_config ? answers.shift() : "SAFE";
  assert.notEqual(answer,undefined);
  const text=typeof answer==="string" ? answer : JSON.stringify(answer);
  return Response.json({id:"fixture",type:"message",role:"assistant",model:"fixture",
    content:[{type:"text",text}],stop_reason:"end_turn",stop_sequence:null,
    usage:{input_tokens:100,output_tokens:40}});
};
const brief={kind:"game",length:4,sound:"R",idea:"Help a rabbit find stars."};
const work={title:"Rabbit Stars",left:"",right:"",pages:["rabbit","rocket","ring","rain"].map((word,i)=>({
  text:"The "+word+" glows.",
  script:["scene FFAACC 333366","put bun 🐇 15 65 24","put star ⭐ "+(75-i*5)+" 22 16",
    "say Tap the star.","on tap star -> hide star; say A sparkle!; win"].join("\n")
}))};
const {writer,release}=connect();
async function replay(task,...replies) {
  requests=[]; answers=replies;
  const result=await writer.generateOriginal(task,"operator:staging");
  assert.equal(answers.length,0);
  return result;
}
function retry() {
  assert.equal(requests.length,3);
  assert.deepEqual(requests[0].messages,requests[1].messages);
  assert(requests[1].system.startsWith(requests[0].system));
  assert.doesNotMatch(JSON.stringify(requests[1]),/Quillmarker/);
  return requests[1].system.slice(requests[0].system.length);
}
function guidance(system) {
  for (const token of ["camera","birthday","school","named"]) assert(system.includes(token),"Missing guidance for "+token);
  assert.match(system,/every say/i);
}
try {
  const price=writer.originalFirstAttemptMicros(brief);
  env.SONA_STUDIO_ORIGINAL_MAX_USD=((price-1)/1e6).toFixed(6);
  assert.equal((await replay(brief)).status,429); assert.equal(requests.length,0);
  env.SONA_STUDIO_ORIGINAL_MAX_USD=(price/1e6).toFixed(6);
  assert((await replay(brief,work)).ok);
  guidance(requests[0].system);
  env.SONA_STUDIO_ORIGINAL_MAX_USD="1";
  assert((await replay(brief,'{"title":"Quillmarker",',work)).ok);
  const json=retry();
  assert.match(json,/invalid JSON/i);assert.doesNotMatch(json,/page objects/);
  assert((await replay(brief,{...work,pages:work.pages.slice(1)},work)).ok);
  assert.match(retry(),/exactly 4 page objects/);
  let first;
  for (const term of ["birthday","camera","school"]) {
    const bad=structuredClone(work);
    bad.pages[2].script=bad.pages[2].script.replace("A sparkle!","Quillmarker "+term+"!");
    assert((await replay(brief,bad,work)).ok);
    const hint=retry();
    assert.match(hint,/Page 3.*say/); assert.doesNotMatch(hint,/integer limits/);
    first??=hint; assert.equal(hint,first);
    assert.equal((await replay(brief,bad,bad)).status,422);
    assert.equal(requests.length,2);
  }
  const bad={...work,title:"Quillmarker named a star"};
  assert((await replay(brief,bad,work)).ok);
  assert.match(retry(),/title.*reserved/i);
  const scoped={...brief,previous:work,pageIndex:0};
  assert((await replay(scoped,"{",{...work.pages[0],text:"A rabbit glows."})).ok);
  guidance(requests[0].system);
  assert.match(retry(),/invalid JSON.*only a changed text and script/i);
  assert((await replay({...brief,kind:"book"},{title:"",pages:[],left:"",right:""})).status===422);
  guidance(requests[0].system);assert.equal(requests.length,1);
  console.log("PASS offline writer guidance, distinct fixed diagnostics, no echo, bounded retries and exact preflight");
} finally { release(); }
