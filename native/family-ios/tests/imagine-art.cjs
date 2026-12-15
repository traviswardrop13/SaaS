// node tests/imagine-art.cjs [optional atlas.png for visual review]
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs'),path = require('node:path'),vm = require('node:vm');
const catalog = require('../SonaNativePreview/Content/StudioCatalog.json');
const sandbox = {window:{}};
vm.createContext(sandbox,{codeGeneration:{strings:false,wasm:false}});
for (const file of ['StudioScript','StudioOriginal']) {
  vm.runInContext(fs.readFileSync(path.join(__dirname,'../SonaNativePreview/Content/'+file+'.txt'),'utf8'),sandbox);
}
const {SonaScript: engine,SonaOriginal: compiler} = sandbox.window;
const art = require('../Review/imagine-art.js');
vm.runInContext(fs.readFileSync(require.resolve('../Review/imagine-art.js'),'utf8'),sandbox);
const expected = 'trex triceratops dragon robot unicorn racecar truck tractor train puppy kitten astronaut mermaid fairy shark turtle whale octopus butterfly elephant horse fireengine airplane pizza cupcake basketball soccer planet treasure rainbow lightning bee'.split(' ');
assert.deepEqual([...art.keys].sort(),expected.slice().sort());
const sizes=[], fingerprints=new Set(),pictures=[];
const scene = (parts,rules=[]) => ['scene 87D3FF A8D685',...parts.map(x=>x[0]),...parts.flatMap(x=>x.slice(1)),...rules].join('\n');
function visibleLayers(layers){
  // Last painted layer wins. Sample inside pixels to ignore shared borders.
  function contains({kind,points:p},x,y){
    const [u,v,a,b]=p;
    if(kind==='rect')return x>=u&&x<u+a&&y>=v&&y<v+b;
    if(kind==='oval')return ((x-u)/a)**2+((y-v)/b)**2 < 1;
    let inside=false;
    for(let i=0,j=p.length-2;i<p.length;j=i,i+=2){
      if((p[i+1]>y)!==(p[j+1]>y)&&x<(p[j]-p[i])*(y-p[i+1])/(p[j+1]-p[i+1])+p[i])inside=!inside;
    }
    return inside;
  }
  const count=Array(layers.length+1).fill(0);
  for(let y=.5;y<100;y+=2)for(let x=.5;x<100;x+=2){
    let i=layers.length;
    while(i&&!contains(layers[i-1],x,y))i--;
    count[i]++;
  }
  return count;
}
function sprite(name, color) {
  const lines = art.draw(name,'player',100,100,40,color);
  assert(lines.length<=16 && lines.length>=8, name+' layer count '+(lines.length-1));
  const len=Buffer.byteLength(lines.join('\n'));
  sizes.push(len);
  assert(len<=700, name+' size '+len);
  const s=scene([lines]);
  const data=engine.start(s,true);
  assert(data, name+' '+engine.inspect(s,true).error);
  return data.actors[0].art;
}
for (const [i,name] of expected.entries()) {
  const base=sprite(name);
  const other=sprite(name,'00CABB');
  assert.deepEqual(art.draw(name,'hero',23,42,16),Array.from(sandbox.window.SonaImagineArt.draw(name,'hero',23,42,16)));
  const tints=art.tints(name);
  assert(tints.length>0 && tints.length<=3 && new Set(tints).size===tints.length,name+' tints');
  for (const n of tints) assert.equal(other[n-1].color,'00CABB',name+' tint '+n);
  const count=visibleLayers(base),area=2500-count[0];
  assert(area>850,name+' small silhouette');
  assert(count.slice(1).every(n=>n>0),name+' hidden detail');
  assert(count[tints[0]]>=area*.10,name+' main paint is hard to see');
  assert(tints.reduce((sum,n)=>sum+count[n],0)>=area*.15,name+' not enough visible paint');
  assert.notDeepEqual(base,other);
  const geometry=base.map(({kind,points})=>[kind,points]);
  assert.deepEqual(geometry,other.map(({kind,points})=>[kind,points]));
  fingerprints.add(JSON.stringify(geometry));
  pictures.push({name,base,dark:sprite(name,'392451'),light:sprite(name,'FFD569')});
  const brief={kind:'game',sound:'R',length:4,idea:'Make a game with three friends.'};
  const pages=compiler.words(brief,catalog).map((word,j)=>{
    const lines=[art.draw(name,'hero',20,55,33),art.draw(expected[(i+1+j)%32],'pal',50,50,32),art.draw(expected[(i+13+j)%32],'gift',80,50,32)];
    const steps=tints.map(n=>'paint hero '+n+' 00CABB');
    const src=scene(lines,['say Tap to change the color.','on tap hero -> '+steps.join('; ')+'; win']);
    const start=engine.start(src,false);
    assert(start,name+' '+engine.inspect(src,false).error);
    const after=engine.act(src,start,engine.hint(src,start));
    assert(after.won);
    assert(tints.every(n=>after.actors[0].art[n-1].color==='00CABB'));
    return {text:'Find the '+word+'.',script:src};
  });
  const project=compiler.compile(brief,{title:'Three Friends',left:'',right:'',pages},catalog,'11111111-2222-3333-4444-555555555555');
  assert(project && compiler.read(project,catalog),name);
}
assert.equal(fingerprints.size,expected.length);
for (const bad of ['toString','__proto__','constructor','unknown','trex\nwin',null,['bee']]) {
  assert.throws(()=>art.draw(bad,'hero',30,40,20));
}
for (const arg of [['x\nwin',40,30,20],['score',40,30,20],['hero',-1,30,20],['hero',30,101,20],['hero',30,40,41],['hero',30,40,15.5],['hero',30,40,20,'FF0000\nwin']]) {
  assert.throws(()=>art.draw('robot',...arg));
}
console.log('PASS',pictures.length,'unique subjects, 128 three-actor scenes, recoloring, import, browser parity and bounds. Max bytes per subject',Math.max(...sizes));
async function atlas(out) {
  const {chromium}=require('node:module').createRequire(path.join(require('./studio-web.cjs'),'package.json'))('playwright');
  const browser=await chromium.launch({headless:true});
  try{
    const page=await browser.newPage({viewport:{width:1120,height:800}});
    await page.context().setOffline(true);
    const shape=({kind,color,points:p})=>{
      const [x,y,a,b]=p;
      if(kind==='oval')return '<ellipse fill="#'+color+'" cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'"/>';
      if(kind==='rect')return '<rect fill="#'+color+'" x="'+x+'" y="'+y+'" width="'+a+'" height="'+b+'"/>';
      return '<polygon fill="#'+color+'" points="'+p.join(' ')+'"/>';
    };
    const svg=(layers,w)=>'<svg viewBox="0 0 100 100" width="'+w+'">'+layers.map(shape).join('')+'</svg>';
    await page.setContent('<style>body{display:grid;grid-template-columns:repeat(8,1fr);margin:0;color:#233145;font:14px -apple-system;text-align:center}section{height:200px;background:linear-gradient(#cbebff 58%,#fcf9f2 58%)}section>svg:first-child{display:block;margin:0 auto 4px}div{margin-bottom:5px}</style>'+pictures.map(p=>'<section>'+svg(p.base,116)+'<div>'+p.name+'</div>'+svg(p.base,44)+svg(p.dark,44)+svg(p.light,44)+'</section>').join(''));
    await page.screenshot({path:out,fullPage:true});
  } finally { await browser.close(); }
}
if(process.argv[2])atlas(process.argv[2]).catch(err=>{console.error(err);process.exitCode=1;});
