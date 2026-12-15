// node tests/check-showcase.cjs /path/to/web /new/test/directory [projects directory]
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),cp=require('node:child_process');
const web=path.resolve(process.argv[2]), publicDir=path.join(web,'public'), q=path.resolve(process.argv[3]);
const {round}=require('./check-original-graphs.cjs');
const C=require(path.join(publicDir,'studio-catalog.json'));
const A=require(path.join(publicDir,'studio-original.js')), V=require(path.join(publicDir,'studio-script.js'));
const root=path.resolve(__dirname,'..'),src=path.join(root,'SonaNativePreview','Sources');
const projects=process.argv[4]?fs.readdirSync(process.argv[4]).filter(f=>/^\d\d\.json$/.test(f)).sort()
  .map(f=>JSON.parse(fs.readFileSync(path.resolve(process.argv[4],f)))):
  JSON.parse(fs.readFileSync(path.join(root,'SonaNativePreview','Content','StudioShowcase.json')));
const manifest=require(path.join(web,'scripts','studio-benchmark.json'));
if(!process.argv[4])assert.equal(projects.length,manifest.length);
assert.equal(new Set(projects.map(x=>x.id)).size,projects.length);
assert.equal(new Set(projects.map(x=>x.manuscript.title)).size,projects.length);
fs.mkdirSync(q,{recursive:false});
const states=[],stats=[],errors=[];
for(const {id,category,brief,manuscript} of projects){
  const entry=manifest.find(t=>t.id===id);
  assert.deepEqual({id,category,brief},entry);
  const built=A.compile(brief,manuscript,C,require('crypto').randomUUID());
  assert.ok(built&&A.read(built,C),id);
  const scenes=built.steps.concat(built.fork?.alternate||[]);
  const data={id,category,scenes:scenes.length,layers:0,drawnScenes:0,states:0,transitions:0,hints:0,stuck:0,moves:0,unused:[]};
  for(const [i,step] of scenes.entries()){
    const s=step.script,book=brief.kind==='book';
    const layers=(s.match(/^draw /gm)||[]).length;
    data.layers+=layers;data.drawnScenes+=Number(layers>0);
    if(book){assert.ok(V.start(s,true));continue;}
    const r=round(s,i+1,(state,moves,index)=>{
      const actors=state.actors.map(({art,...rest})=>rest);
      states.push({id,page:i+1,index,state:{...state,actors},moves});
    }).result;
    if(r.canWin!==r.states||r.hintsVerified!==r.states) errors.push([id,i+1,r.problems.slice(0,2)]);
    data.states+=r.states; data.transitions+=r.transitions; data.hints+=r.hintsVerified;
    data.stuck+=r.deadEnds+r.softLocks;data.moves+=r.shortestWin;
    data.unused.push(...r.unusedEvents.map(e=>[i+1,e]));
    const check=V.playability(s);
    if(check.status!=='clear') errors.push([id,i+1,check.status]);
  }
  console.log(id,manuscript.title,data.states,data.transitions,data.stuck,data.unused.length);
  stats.push(data);
}
fs.writeFileSync(path.join(q,'stats.json'),JSON.stringify(stats,null,2));
const test=path.join(q,'states.json');
fs.writeFileSync(test,JSON.stringify(states));
const board=fs.readFileSync(path.join(src,'StudioScriptBoard.swift'),'utf8');
const start=board.indexOf('struct StudioScriptGeometry {'),end=board.indexOf('private extension StudioOriginal.State',start);
assert.ok(end>start&&start>0);
const geometry=path.join(q,'Geometry.swift');
fs.writeFileSync(geometry,'import Foundation\n'+board.slice(start,end));
const bin=path.join(q,'check');
cp.execFileSync('swiftc',['-DDEBUG','-swift-version','5','-module-cache-path',path.join(q,'cache'),
   path.join(src,'StudioModels.swift'),geometry,path.join(__dirname,'StudioShowcaseChecks.swift'),'-o',bin],{stdio:'inherit'});
const replay=cp.spawnSync(bin,[test],{stdio:'inherit'});
if(errors.length)console.log('Graph failures',JSON.stringify(errors));
if(errors.length||replay.status!==0)process.exitCode=1;
