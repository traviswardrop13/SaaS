// Exercises both production TypeScript paths. No external service is used.
// The only code loaded is from the checked-out project, never a manuscript.
const assert=require("node:assert/strict"), fs=require("node:fs"), path=require("node:path");
const web=path.resolve(process.argv[2]), file=process.argv[3];
const local=require("node:module").createRequire(path.join(web,"package.json"));
const ts=local("typescript");
const author=local("./public/studio-original.js"), bank=local("./public/studio-catalog.json");
const samples=require("../SonaNativePreview/Content/StudioOriginals.json");
const collection=require("../SonaNativePreview/Content/StudioShowcase.json");
assert.equal(collection.length,50);
const modules={};
let response, full, sends=0;
class Client {
  messages={create:async task=>{
    sends++;
    const input=JSON.parse(task.messages[0].content);
    assert.ok(!JSON.stringify(input).includes("private-account-fixture"));
    if(task.output_config) {
      assert.ok(Array.isArray(input.wordsInOrder));
      assert.ok(!('engines' in input || 'worlds' in input || 'interests' in input));
    } else assert.deepEqual(input.manuscript,full);
    return {stop_reason:"end_turn",usage:{input_tokens:123,output_tokens:45},
      content:[{type:"text",text:task.output_config?JSON.stringify(response):"SAFE"}]};
  }};
}
function fixture(id) {
  if(id==="@anthropic-ai/sdk")return Client;
  if(id==="@/lib/slpAuth")return {kvConfigured:()=>true,kvCmd:async()=>1};
  if(id==="@/lib/rateLimit")return {RL_SPEND_SCRIPT:"test"};
  if(id==="node:crypto")return require(id);
  if(["@/public/studio-script.js","@/public/studio-original.js","@/public/studio-brief.js","@/public/studio-catalog.json"].includes(id))return local("."+id.slice(1));
  if(!["@/lib/studioOriginal","@/lib/studio"].includes(id))throw Error("Unexpected dependency "+id);
  if(modules[id])return modules[id].exports;
  const src=fs.readFileSync(path.join(web,id.slice(2)+".ts"),"utf8");
  const js=ts.transpileModule(src,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,esModuleInterop:true}}).outputText;
  const mod=modules[id]={exports:{}};
  new Function("require","module","exports",js)(fixture,mod,mod.exports);
  return mod.exports;
}
async function main(){
  Object.assign(process.env,{SONA_STUDIO_ENABLED:"1",SONA_STUDIO_ORIGINALS:"1",SLP_AUTH_SECRET:"synthetic",
    ANTHROPIC_API_KEY:"fake",SONA_STUDIO_MODEL:"fixture",SONA_STUDIO_INPUT_USD_PER_MTOK:"2",
    SONA_STUDIO_OUTPUT_USD_PER_MTOK:"10",SONA_STUDIO_ORIGINAL_MAX_USD:"2",SONA_STUDIO_ORIGINAL_DAILY_USD:"100",
    SONA_STUDIO_DAILY:"250",SONA_STUDIO_HOURLY:"12"});
  const {readActivity}=fixture("@/lib/studio");
  if(process.argv[4]==="return"){
    const rows=JSON.parse(fs.readFileSync(file));
    for(const row of rows)assert.deepEqual(readActivity(row),row);
    assert.equal(sends,0);
    console.log("PASS "+rows.length+" original Swift activities accepted by the server without generation.");
    return;
  }
  const {generateOriginal}=fixture("@/lib/studioOriginal");
  const rows=[];
  async function write(brief,manuscript) {
    full=manuscript;
    response=brief.pageIndex===undefined?manuscript:manuscript.pages[brief.pageIndex];
    const result=await generateOriginal(brief,"private-account-fixture");
    assert.equal(result.ok,true,JSON.stringify([brief,result.error]));
    assert.deepEqual(result.usage,{inputTokens:246,outputTokens:90,estimatedMicros:1392});
    assert.deepEqual(readActivity(result.activity),result.activity);
    assert.equal(JSON.stringify(result.activity).includes(brief.idea),false);
    rows.push(result.activity);
  }
  for (const {brief,manuscript} of samples.concat(collection))await write(brief,manuscript);
  for(const sound of Object.keys(bank.words))for(const length of [4,6])for(const kind of ["game","book"]){
    const book=kind==="book", brief={sound,kind,length,idea:"A lantern that fills with surprises."};
    const pages=author.words(brief,bank).map((word,i)=>({
      text:i<length?"Here is the "+word+".":"There goes the "+word+"!",
      script:["scene 112233 448899","put light 💡 42 "+(35+3*i)+" 32 bob",
        "put star ⭐ 76 45 20 pulse","draw light oval FFD058 50 50 30 42",
        ...book?[]:["var count 0","say Tap the star.","on tap star if count = 0 -> set count 1; paint light 1 66EEAA; say Carry the star to the light!",
          "on drop star light if count = 1 -> hide star; score 2; win"]].join("\n")
    }));
    await write(brief,{title:"Star Light",left:book?"See the stars":"",right:book?"Stay on land":"",pages});
  }
  const whale=require("../Review/Revisions/Whale.json");
  const base=require("../Review/Originals/CloudPost.json");
  await write({...whale.brief,previous:base.manuscript,pageIndex:3},whale.manuscript);
  assert.deepEqual(author.manuscript(rows.at(-1)),whale.manuscript);
  assert.equal(sends,2*rows.length);
  fs.writeFileSync(file,JSON.stringify(rows));
  console.log("PASS "+rows.length+" original projects, explicit metering and independent simulated review.");
}
main().catch(err=>{console.error(err);process.exitCode=1});
