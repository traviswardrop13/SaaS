// Run from the Swift project. Inputs are artificial and stay offline.
// node Review/Trial/replay.cjs ../sona-studio-web /new/folder
const assert=require("node:assert/strict");
const {randomUUID,createHash}=require("node:crypto");
const fs=require("node:fs"),path=require("node:path");
const web=path.resolve(process.argv[2]),out=path.resolve(process.argv[3]);
const manifest=require(path.join(web,"scripts/studio-benchmark.json"));
const catalog=require(path.join(web,"public/studio-catalog.json"));
const compiler=require(path.join(web,"public/studio-original.js"));
const vm=require(path.join(web,"public/studio-script.js"));
const {audit}=require(path.join(web,"public/studio-playtest.js"));
const drafts=require("./Drafts.json");
const projects=require("../../SonaNativePreview/Content/StudioShowcase.json");
assert.equal(drafts.length,50);
assert.equal(projects.length,50);
assert.deepEqual(projects.map(({id,category,brief})=>({id,category,brief})),manifest);
function inspect(brief,manuscript){
  const activity=compiler.compile(brief,manuscript,catalog,randomUUID());
  if (!activity) return {status:"compiler"};
  assert(compiler.read(activity,catalog));
  if(brief.kind==="book") return {status:"clear"};
  for(const [index,step] of activity.steps.entries()){
    const result=vm.playability(step.script);
    if(result.status!=="clear") return {page:index+1,...result};
  }
  return {status:"clear"};
}
function digest(x){return createHash("sha256").update(JSON.stringify(x)).digest("hex")}
const seen=new Set();
const rows=projects.map(({id,category,brief,manuscript},index)=>{
  const draft=drafts[index];
  assert.equal(id,draft.id);
  const first=inspect(brief,draft.first);
  const final=inspect(brief,manuscript);
  assert.equal(final.status,"clear",id);
  const report=audit(brief,manuscript,catalog);
  assert(report.valid);
  assert.deepEqual(report.warnings,[]);
  const words=compiler.words(brief,catalog);
  const scenes=manuscript.pages.map((page,i)=>{
    assert(page.text.toLowerCase().split(/[^a-z]/).includes(words[i]),id);
    assert.match(page.script,/^draw /m);
    const key=digest(page.script);
    assert(!seen.has(key),id+" duplicate scene "+i);
    seen.add(key);
    return key;
  });
  const changed=digest(draft.first)!==digest(manuscript);
  return {id,category,sound:brief.sound,title:manuscript.title,first,changed,final,scenes:scenes.length,
    bytes:Buffer.byteLength(JSON.stringify(manuscript)),fingerprint:digest(manuscript),notes:draft.notes};
});
const summary={projects:rows.length,firstCompiled:rows.filter(r=>r.first.status!=="compiler").length,
  firstClear:rows.filter(r=>r.first.status==="clear").length,changed:rows.filter(r=>r.changed).length,
  finalClear:rows.filter(r=>r.final.status==="clear").length,uniqueScenes:seen.size};
console.log(summary);
fs.mkdirSync(out);
fs.mkdirSync(path.join(out,"projects"));
for(const project of projects)fs.writeFileSync(path.join(out,"projects",project.id+".json"),JSON.stringify(project,null,2)+"\n");
fs.writeFileSync(path.join(out,"results.json"),JSON.stringify({summary,rows},null,2)+"\n");
