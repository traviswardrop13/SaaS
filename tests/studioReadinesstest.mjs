// All credentials here are inert strings. No requests or files on preflight.
import assert from 'node:assert/strict';
import {benchmark} from '../scripts/studio-benchmark.mjs';
import {connect} from '../scripts/studio-author.mjs';
const env=process.env;
for(const k of Object.keys(env))if(/^(SONA_|KV_|UPSTASH_|VERCEL|ANTHROPIC_|SLP_AUTH_)/.test(k))delete env[k];
env.NODE_ENV='test';
let attempts=0;
globalThis.fetch=async()=>{attempts++;throw Error('Network must not be used');};
const check=()=>benchmark(['--check']);
const missing=await check();
assert.equal(missing.ready,false);
assert.equal(missing.mode,'preflight');
assert(missing.issues.includes('ANTHROPIC_API_KEY'));
assert(missing.issues.includes('SONA_STUDIO_MODEL'));
assert.equal(missing.maxRequiredMicros,null);
const mock='never-print-this-secret';
Object.assign(env,{SONA_STUDIO_OPERATOR:'staging',SONA_STUDIO_ENABLED:'1',SONA_STUDIO_ORIGINALS:'1',
  SONA_STUDIO_ORIGINAL_MAX_USD:'0.50',SONA_STUDIO_ORIGINAL_DAILY_USD:'20',SONA_STUDIO_INPUT_USD_PER_MTOK:'2',
  SONA_STUDIO_OUTPUT_USD_PER_MTOK:'10',SLP_AUTH_SECRET:mock,ANTHROPIC_API_KEY:mock,SONA_STUDIO_MODEL:'fixture',
  KV_REST_API_URL:'https://example.test',KV_REST_API_TOKEN:mock});
const full=await check();
assert.equal(full.ready,true);assert.equal(full.providerCalls,0);
assert.equal(full.minimumHourlyWindows,5);assert.equal(full.minimumDailyWindows,1);
assert.deepEqual(full.issues,[]);assert(full.maxRequiredMicros>0);
assert.equal(JSON.stringify(full).includes(mock),false);
for(const [key,value] of [['VERCEL','1'],['NODE_ENV','production'],['SONA_STUDIO_OPERATOR','production'],
    ['SONA_STUDIO_MODEL','  '],['SONA_STUDIO_HOURLY','0'],['SONA_STUDIO_INPUT_USD_PER_MTOK','0.0000001'],
    ['SONA_STUDIO_ORIGINAL_DAILY_USD','0.10'],['SONA_STUDIO_ORIGINAL_LONG_OUTPUT','true'],['KV_REST_API_URL','http://example.test']]){
  const before=env[key];env[key]=value;
  const report=await check();
  assert.equal(report.ready,false,key);
  assert(!JSON.stringify(report).includes(mock));
  if(before===undefined)delete env[key];else env[key]=before;
}
env.SONA_STUDIO_ORIGINAL_MAX_USD=((full.maxRequiredMicros-1)/1e6).toFixed(6);
const low=await check();
assert.equal(low.ready,false);assert(low.blockedIds.length>0);
assert(low.issues.includes('SONA_STUDIO_ORIGINAL_MAX_USD'));
env.SONA_STUDIO_ORIGINAL_MAX_USD=(full.maxRequiredMicros/1e6).toFixed(6);
assert.equal((await check()).ready,true);
env.SONA_STUDIO_ORIGINAL_LONG_OUTPUT='1';
const high=await check();assert(high.maxRequiredMicros>full.maxRequiredMicros);
assert.equal(high.ready,false);
env.SONA_STUDIO_ORIGINAL_MAX_USD='1';
env.SONA_STUDIO_HOURLY='50';env.SONA_STUDIO_DAILY='25';
const daily=await check();assert.equal(daily.minimumHourlyWindows,1);assert.equal(daily.minimumDailyWindows,2);
const {writer,release}=connect();
try{assert.equal(writer.originalsReady(),true);}finally{release();}
assert.equal(attempts,0);
console.log('PASS 50 preflight estimates, exact USD boundaries, quotas, environment gates and secret redaction with zero network access');
