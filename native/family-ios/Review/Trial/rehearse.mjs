// Offline integration only. Exercise the actual SDK transport, compiler,
// validation feedback, review and portable export with saved drafts.
// The fake token counts below are only for checking receipt arithmetic.
import {strict as assert} from 'node:assert';
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';

const require=createRequire(import.meta.url);
const web=path.resolve(process.argv[2]);
const examples=require('../../SonaNativePreview/Content/StudioShowcase.json');
const drafts=require('./Drafts.json');
const expected=require('./results.json');
const manifest=require(path.join(web,'scripts/studio-benchmark.json'));
assert.deepEqual(examples.map(({id,category,brief})=>({id,category,brief})),manifest);
const testDir=fs.mkdtempSync(path.join(os.tmpdir(),'sona-rehearsal-'));
const dest=path.join(testDir,'replay');
const env=process.env;
for (const k of Object.keys(env)) if(/^(SONA_|KV_|UPSTASH_|VERCEL|ANTHROPIC_|SLP_AUTH_)/.test(k)) delete env[k];
Object.assign(env,{
  NODE_ENV:'test',SONA_STUDIO_OPERATOR:'staging',SONA_STUDIO_ENABLED:'1',SONA_STUDIO_ORIGINALS:'1',
  SONA_STUDIO_ORIGINAL_MAX_USD:'1',SONA_STUDIO_ORIGINAL_DAILY_USD:'2',SONA_STUDIO_INPUT_USD_PER_MTOK:'2',
  SONA_STUDIO_OUTPUT_USD_PER_MTOK:'10',SLP_AUTH_SECRET:'stub',ANTHROPIC_API_KEY:'mock',
  SONA_STUDIO_MODEL:'test',KV_REST_API_URL:'https://ledger.example.test',KV_REST_API_TOKEN:'stub'
});
let index=0,authorCalls=0,attempt=0;
globalThis.fetch=async (url,init)=>{
  if(String(url)==='https://ledger.example.test'){
    assert.equal(JSON.parse(init.body)[0],'EVAL');
    return Response.json({result:1});
  }
  assert.equal(String(url),'https://api.anthropic.com/v1/messages');
  const body=JSON.parse(init.body);
  const prompt=JSON.parse(body.messages[0].content);
  const {id,brief,manuscript}=examples[index];
  assert.equal(id,drafts[index].id);
  assert.equal(id,expected.rows[index].id);
  assert.equal(prompt.idea,brief.idea);
  const needsRewrite=expected.rows[index].first.status!=='clear';
  let text;
  if(body.output_config){
    authorCalls++;
    attempt++;
    assert(attempt<3);
    if(attempt===2){
      assert(needsRewrite,id+' unexpected rewrite');
      assert.match(body.system,/last version failed validation/);
      if(id==='01')assert.match(body.system,/Page 4.*stuck/);
    }
    text=JSON.stringify(attempt===1?drafts[index].first:manuscript);
  }else{
    assert.equal(attempt,needsRewrite?2:1,id);
    assert.deepEqual(prompt.manuscript,needsRewrite?manuscript:drafts[index].first,id);
    text='SAFE';
    index++;
    attempt=0;
  }
  return Response.json({id:'test',type:'message',role:'assistant',model:'fixture',stop_reason:'end_turn',stop_sequence:null,
    content:[{type:'text',text}],usage:{input_tokens:100,output_tokens:40}});
};
try {
  const {benchmark}=await import(pathToFileURL(path.join(web,'scripts/studio-benchmark.mjs')));
  const result=await benchmark(['--live-usd','2','--per-build-usd','1','--out',dest]);
  assert.equal(index,examples.length,'incorrect review count at '+index);
  assert.equal(result.approved,examples.length);
  assert.equal(authorCalls,examples.length*2-expected.summary.firstClear);
  assert.equal(result.repairs,examples.length-expected.summary.firstClear);
  assert.equal(result.status,'complete');
  assert.equal(result.calls,authorCalls+index);
  for(const [i,row] of result.rows.entries()){
    assert.equal(row.checks,'clear');
    assert(row.settled && !row.uncertain);
    const project=JSON.parse(fs.readFileSync(path.join(dest,row.id+'.json')));
    assert.deepEqual(project.manuscript,row.repairs?examples[i].manuscript:drafts[i].first);
    assert.deepEqual(Object.keys(project).sort(),['kind','length','manuscript','sound']);
  }
  console.log('PASS',index,'offline SDK replays,',result.repairs,'rewrite requests,',result.calls,'simulated calls. No provider usage.');
} finally {
  fs.rmSync(testDir,{recursive:true,force:true});
}
