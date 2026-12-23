// Contract for the offline paired edition, including its real event programs.
// DOM operations are tested separately from model or compiler acceptance.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const html=fs.readFileSync(process.argv[2],'utf8');
const scripts=Array.from(html.matchAll(/<script>([\s\S]*?)<\/script>/g),m=>m[1]);
assert.equal(scripts.length,3);
assert(html.includes("connect-src 'none'"));
for(const src of scripts){
  new vm.Script(src);
  assert(html.includes("'sha256-"+crypto.createHash('sha256').update(src).digest('base64')+"'"));
}
const main=scripts[2];
assert(html.includes('id="pair-switch"'),'no in-player switch between the two works');
assert.equal((html.match(/id="pair-switch"/g)||[]).length,1);
const ctx={window:{}};
let start=main.slice(0,main.indexOf('const $=id=>'));
vm.runInNewContext(start+'\nthis.rows=projects;this.compare=peers;this.statistics=trial;',ctx);
assert.equal(ctx.statistics.totals.projects,50);
assert.equal(ctx.compare.size,100);
const old=require('../TrialApp/Content/StudioShowcase.json');
const bank=require('../../../public/studio-catalog.json');
const a=require('../../../public/studio-original.js'),v=require('../../../public/studio-script.js');
const clean=o=>JSON.parse(JSON.stringify(o));
for(let n=0;n<50;n++){
  const i=7+n,alt=ctx.compare.get(i);
  assert.equal(ctx.compare.get(alt),i);
  const x=clean(ctx.rows[i]),y=clean(ctx.rows[alt]);
  assert.equal(y.earlier,true);
  assert.deepEqual(x.brief,y.brief);
  assert.deepEqual(x,require('../TrialApp/Content/TrialPairs.json')[n].entry);
  assert.deepEqual(y.manuscript,old[n].manuscript);
  assert.equal(x.id,y.id);assert.notDeepEqual(x.manuscript,y.manuscript);
  for(const item of [x,y]){
    const p=a.compile(item.brief,item.manuscript,bank,crypto.randomUUID());
    assert(p&&a.read(p,bank),x.id);
    for(const page of p.steps.concat(p.fork?.alternate||[])){
      if(p.kind==='book')assert(v.start(page.script,true));
      else assert.equal(v.playability(page.script).status,'clear');
    }
  }
}
console.log('PASS 50 matched pairs, 100 independent projects, both book paths, game completion and offline script hashes');
