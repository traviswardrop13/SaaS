// Owner report coverage. Every KV request terminates in this process.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { studioCosts } from "../scripts/studio-costs.mjs";

const script = fileURLToPath(new URL("../scripts/studio-costs.mjs", import.meta.url));
const env = {
  KV_REST_API_URL:"https://example.invalid/",
  KV_REST_API_READ_ONLY_TOKEN:"read-test-only",
  KV_REST_API_TOKEN:"write-test-only",
  SONA_STUDIO_ORIGINAL_DAILY_USD:"5",
  SONA_STUDIO_ORIGINAL_MAX_USD:"0.5"
};
const fields=["builds","completed","calls","uncertain","inputTokens","outputTokens","estimatedMicros","allocatedMicros"];
const zero=()=>Array(8).fill(null);
const days=()=>Array.from({length:7},()=>({result:zero()}));
const when = new Date("2028-03-01T20:30:00-07:00");
let reads=0;
function fixture(rows, settings=env) {
  return {env:settings,now:when,fetch:async(url,opts)=>{
    reads++;
    assert.equal(url,"https://example.invalid/pipeline");
    assert.equal(opts.method,"POST");
    assert.equal(opts.redirect,"error");
    assert.equal(opts.headers.Authorization,"Bearer read-test-only");
    assert.ok(opts.signal instanceof AbortSignal);
    const keys=["2028-02-25","2028-02-26","2028-02-27","2028-02-28","2028-02-29","2028-03-01","2028-03-02"];
    assert.deepEqual(JSON.parse(opts.body),keys.map(day=>["HMGET","studio:original:"+day,...fields]));
    return Response.json(rows);
  }};
}
const blocked = new Proxy({}, {get(){throw new Error("Unexpected configuration read");}});
const demo=await studioCosts(["--monthly","500","--demo"],blocked);
assert.match(demo,/SYNTHETIC/);
assert.match(demo,/500 approved builds.*\$25\.000000/);
assert.doesNotMatch(demo,/read-test-only|write-test-only|example\.invalid/);
const run=spawnSync(process.execPath,[script,"--demo","--monthly","500"],{encoding:"utf8",env:{}});
assert.equal(run.status,0,run.stderr);
assert.equal(run.stdout.trim(),demo);
assert.match(await studioCosts(["--help"],blocked),/--monthly/);
for (const args of [["--monthly"],["--monthly","-1"],["--monthly","0"],["--monthly","2.2"],["--monthly","1e3"],
  ["--monthly","1000000001"],["--monthly","1","--monthly","1"],["--demo","--demo"],["--token","write-test-only"]]){
  await assert.rejects(studioCosts(args,blocked),/Usage/);
}
console.log("PASS synthetic scenario, isolated CLI and strict argument parsing");

const rows=days();
// Day one contains costs from one rejected and one successful build.
rows[0].result=["2","1","3","0","6000","2000","123457","123457"];
// Day two has a reservation before the first settlement initialized counters.
rows[1].result=["1",null,null,null,null,null,null,"500000"];
// Today includes two approved builds and a timeout with a full hold.
rows[6].result=[3,2,5,1,4000,1000,120001,620001];
const out=await studioCosts(["--monthly","1000"],fixture(rows));
assert.equal(reads,1);
assert.match(out,/2028-02-25\s+2\s+1\s+3\s+0\s+\$0\.123457\s+\$0\.000000/);
assert.match(out,/2028-02-26\s+1\s+0\s+0\s+0\s+\$0\.000000\s+\$0\.500000/);
assert.match(out,/2028-02-29\s+No ledger/);
assert.match(out,/7 days\s+6\s+3\s+8\s+1\s+\$0\.243458\s+\$1\.000000/);
assert.match(out,/10000 input.*3000 output/);
assert.match(out,/per approved build.*\$0\.081153/);
// Round the final scenario once. Multiplying the rounded average would overstate it.
assert.match(out,/1000 approved builds.*\$81\.152667/);
assert.match(out,/headroom.*\$4\.379999.*\$5\.000000/);
assert.match(out,/8 full/);
assert.doesNotMatch(out,/read-test-only|write-test-only|example\.invalid|pending:/);
for (const [prefix,suffix] of [["KV_REST_API","_TOKEN"],["UPSTASH_REDIS_REST","_READ_ONLY_TOKEN"],["UPSTASH_REDIS_REST","_TOKEN"]]){
  const credentials={[prefix+"_URL"]:"https://example.invalid",[prefix+suffix]:"read-test-only",
    SONA_STUDIO_ORIGINAL_MAX_USD:"0.5",SONA_STUDIO_ORIGINAL_DAILY_USD:"5"};
  assert.equal(await studioCosts(["--monthly","1000"],fixture(rows,credentials)),out);
}
const lower=await studioCosts([],fixture(rows,{...env,SONA_STUDIO_ORIGINAL_DAILY_USD:"0.50"}));
assert.match(lower,/headroom.*\$0\.000000/);
assert.match(lower,/over.*\$0\.120001/);
const none=await studioCosts(["--monthly","10"],fixture(days()));
assert.match(none,/per approved build.*unavailable/);
assert.match(none,/10 approved builds.*unavailable/);
assert.match(none,/headroom.*\$5\.000000/);
assert.doesNotMatch(none,/NaN|Infinity/);
const uncertain=days();
uncertain[6].result=[1,0,1,1,0,0,0,500000];
assert.match(await studioCosts([],fixture(uncertain)),/7 days\s+1\s+0\s+1\s+1\s+\$0\.000000\s+\$0\.500000/);
console.log("PASS seven UTC days, read-only fields, unsettled holds, weighted cost and current headroom");

const messageOnly=e=> !/test-only|invalid\.example|<html>|sensitive|Bearer|Unexpected/.test(e.message);
for(const bad of [
  {error:"sensitive"}, {result:[]}, {result:zero(),error:"sensitive"},
  {result:[1,null,1,null,null,null,null,500000]},
  {result:[1,null,null,null,null,null,null,null]},
  {result:[null,null,null,null,null,null,null,500000]},
  {result:[1,1,1,0,5,3,10,10]}, // a completion needs an author and reviewer
  {result:[1,1,3,1,5,3,10,10]}, // completed + uncertain exceeds attempts
  {result:[2,1,7,0,6,3,10,10]}, // impossible call count
  {result:[2,1,2,0,5,3,11,10]}, // allocation below known estimates
  {result:[1,1,2,0,5,3,10,11]}, // successful build cannot leave a hold
  {result:[1,0,1,0,0,0,0,0]}, // every known call has positive input usage
  {result:[1,0,1,1,10,0,1,1]}, // the only call has unknown usage
  {result:[1,0,3,0,4,1,1,3]}, // three settled calls leave no pending build
  {result:[1,0,0,0,4,0,1,1]},
  {result:[1,0,0,0,0,0,1,1]},
  ...[true,false,-1,1.5,Number.MAX_SAFE_INTEGER+1,"-2","2.0","1e4"," 3","sensitive","",{},[]]
    .map(v=>({result:[v,0,1,0,5,1,10,10]}))
]){
  const badRows=days();
  badRows[0]=bad;
  await assert.rejects(studioCosts([],fixture(badRows)),e=>messageOnly(e)&&/ledger/.test(e.message));
}
for (const response of [null,days().slice(1),{},[...days(),{}]]) {
  await assert.rejects(studioCosts([],fixture(response)),messageOnly);
}
for(const transport of [
  async()=>{throw Error("invalid.example sensitive test-only");},
  async()=>new Response("sensitive",{status:401}),
  async()=>new Response("<html>"),
  async()=>new Response("sensitive".repeat(5000))
]){
  await assert.rejects(studioCosts([],{env,now:when,fetch:transport}),messageOnly);
}
const before=reads;
for(const patch of [
  {KV_REST_API_URL:"http://invalid.example"},
  {KV_REST_API_URL:"https://sensitive@invalid.example"},
  {KV_REST_API_URL:"https://invalid.example?key=sensitive"},
  {KV_REST_API_URL:"https://invalid.example/foo"},
  {KV_REST_API_READ_ONLY_TOKEN:"bad\nheader"},
  {KV_REST_API_READ_ONLY_TOKEN:"",KV_REST_API_TOKEN:""},
  {KV_REST_API_READ_ONLY_TOKEN:undefined,KV_REST_API_TOKEN:undefined,UPSTASH_REDIS_REST_TOKEN:"sensitive"},
  {SONA_STUDIO_ORIGINAL_DAILY_USD:"1e4"},
  {SONA_STUDIO_ORIGINAL_DAILY_USD:"0.1"},
  {SONA_STUDIO_ORIGINAL_MAX_USD:"1000"}
]){
  await assert.rejects(studioCosts([],fixture(rows,{...env,...patch})),messageOnly);
}
assert.equal(reads,before);
console.log("PASS malformed or inconsistent counters, secret redaction and no transmission on bad settings");

// Rendering must work with the machine offline and a strict content policy.
const html=await studioCosts(["--demo","--html"],blocked);
const htmlRun=spawnSync(process.execPath,[script,"--html","--demo"],{encoding:"utf8",env:{}});
assert.equal(htmlRun.status,0,htmlRun.stderr);
assert.equal(htmlRun.stdout.trim(),html);
await assert.rejects(studioCosts(["--html","--html"],blocked),/Usage/);
const actual=await studioCosts(["--html","--monthly","1000"],fixture(rows));
assert.match(actual,/\$81\.152667/);
assert.match(actual,/\$0\.081153/);
assert.match(actual,/\$4\.379999/);
assert.doesNotMatch(actual,/SYNTHETIC|read-test-only|write-test-only|example\.invalid|Bearer|pending:|ANTHROPIC/);
assert.match(html,/SYNTHETIC/);
assert.match(html,/connect-src 'none'/);
const poisoned=days();
poisoned[0]={result:["<script>sensitive()",1,3,0,100,100,123,123]};
await assert.rejects(studioCosts(["--html"],fixture(poisoned)),messageOnly);

const {chromium,launchOpts}=await import("./_env.mjs");
const browser=await chromium.launch(launchOpts());
try {
  const page=await browser.newPage({offline:true});
  const errors=[];
  page.on("request",req=>errors.push(req.url().slice(0,40)));
  page.on("pageerror",e=>errors.push(e.message));
  page.on("console",m=>{if(m.type()==="error")errors.push(m.text());});
  const open=async source=>{
    await page.goto("about:blank");
    await page.setContent(source,{waitUntil:"load"});
    await page.evaluate(()=>document.fonts.ready);
  };
  const value=id=>page.locator("#"+id).textContent();
  const edit=(id,n)=>page.locator("#"+id).fill(String(n));
  await open(html);
  assert.equal(await value("monthlyCost"),"$69.00");
  assert.equal(await value("gross"),"$2,000.00");
  assert.equal(await value("unit"),"$0.069");
  assert.equal(await value("rateProjection"),"$50.00");
  assert.equal(await page.locator("tbody tr").count(),7);
  const ledger=await page.locator("table").textContent();
  for(const width of [320,375,730,820,1024,1440]) {
    await page.setViewportSize({width,height:850});
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),"Page overflow at "+width);
    assert.equal(await page.locator("input").count(),9);
    for(const el of await page.locator("input,button").all()) {
      const bounds=await el.boundingBox();
      assert.ok(bounds&&bounds.x>=0&&bounds.x+bounds.width<=width+1,"Clipped control at "+width);
    }
  }
  await edit("parents",250);
  await edit("builds",4);
  await edit("revisions",1);
  await edit("price",15);
  await edit("inTokens",20000);
  await edit("outTokens",10000);
  await edit("inRate",1.5);
  await edit("outRate",6);
  assert.equal(await value("monthlyCost"),"$112.50");
  assert.equal(await value("gross"),"$3,750.00");
  assert.equal(await value("rateProjection"),"$62.50");
  await edit("plays",900000);
  assert.equal(await value("monthlyCost"),"$112.50");
  assert.equal(await page.locator("table").textContent(),ledger);
  await edit("price",0.01);
  assert.match(await value("share"),/exceeds/);
  for(const [id,n] of [["parents",-1],["builds",2.5],["outRate",""],["inTokens",0],["revisions",1000000000]]){
    await edit(id,n);
    assert.equal(await value("monthlyCost"),"—");
    assert.equal(await page.locator("#"+id).getAttribute("aria-invalid"),"true");
    assert.ok((await value("warning")).length);
    await page.locator("#reset").click();
    assert.equal(await value("monthlyCost"),"$69.00");
  }
  await edit("parents",0);
  assert.equal(await value("monthlyCost"),"$0.00");
  assert.doesNotMatch(await page.locator("body").innerText(),/NaN|Infinity/);
  await page.setViewportSize({width:320,height:760});
  for(const [id,n] of Object.entries({parents:1000000,builds:10000,revisions:10000,
    inTokens:1000000,outTokens:1000000,inRate:1000,outRate:1000})) await edit(id,n);
  assert.equal(await value("monthlyCost"),"$40,000,000,000,000.00");
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  await open(actual);
  assert.equal(await value("monthlyCost"),"$69.00");
  assert.equal(await value("rateProjection"),"$81.15");
  await edit("outRate",4);
  assert.equal(await value("monthlyCost"),"$42.00");
  assert.equal(await value("rateProjection"),"$81.15");
  await open(await studioCosts(["--html"],fixture(days())));
  assert.match(await value("rateProjection"),/unavailable/i);
  assert.deepEqual(errors,[]);
} finally {await browser.close();}
console.log("PASS offline HTML events, narrow and wide layouts, metered comparison, no external requests or secrets");
