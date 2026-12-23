// Exercise the actual project switch, move, undo and re-entry handlers with
// inert view functions. No browser, network, layout assertions or speaker.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const src=Array.from(fs.readFileSync(process.argv[2],'utf8').matchAll(/<script>([\s\S]*?)<\/script>/g),x=>x[1])[2];
assert(src.includes('function take(earlier)'), 'Player must support returning to either version');
const bucket=new Map(),$=id=>{
  if(!bucket.has(id))bucket.set(id,{setAttribute(k,v){this[k]=v},focus(){},replaceChildren(){}});
  return bucket.get(id);
};
const ctx={$: $,SonaScript:require('../../../public/studio-script.js'),SonaOriginal:require('../../../public/studio-original.js'),
   window:{scrollTo(){}},document:{body:{dataset:{}},activeElement:{closest(){return null;}}},
   reduce:{matches:true},render(){},fileStatus(){},stopTones(){},themeFor(){},clearGesture(){},
   playInstrument(){return false;},chime(){},celebrate(){},assert};
function section(a,b){
  const i=src.indexOf(a),j=src.indexOf(b,i+1);assert(i>=0&&j>i,a);return src.slice(i,j);
}
const code=src.slice(0,src.indexOf('const $=id=>'))+
 section('function compile(i,manuscript)','// Preserve decorative scenery')+
 section('function medium(a)','function portable(a)')+
 section('function pairInfo()', 'function heading()')+
 'function heading(){pairInfo();}\n'+section('function openPage(position,restore)','function hint(force=')+
 section("$('undo').onclick=", "$('moves-button').onclick=")+
 `
 for(let n=0;n<50;n++){
   choose(offset+n);
   const original=index,id=projects[index].id;
   assert.equal($('pair-switch').hidden,false);
   assert.equal($('brief-note').open,false);
   $('brief-note').open=true;
   if(book()){alt=true;openPage(2);}
   else{perform(SonaScript.hint(step.script,state));assert.equal(undo.length,1);}
   const first=state,firstUndo=undo;
   $('prior-take').onclick();
   assert.equal(index,peers.get(original));
   assert.equal($('brief-note').open,true);
   assert.equal($('prior-take')['aria-pressed'],'true');
   assert.equal(page,0);assert.equal(alt,false);assert.equal(undo.length,0);
   if(book())openPage(1);else perform(SonaScript.hint(step.script,state));
   const other=state;
   $('trial-take').onclick();
   assert.equal(index,original);assert.equal(state,first);assert.equal(undo,firstUndo);
   assert.equal($('trial-take')['aria-pressed'],'true');
   if(book()){assert.equal(alt,true);assert.equal(page,2);}
   else{$('undo').onclick();assert.equal(undo.length,0);assert.notEqual(state,first);}
   $('prior-take').onclick();assert.equal(state,other);
   if(book())assert.equal(page,1);else assert.equal(undo.length,1);
   $('trial-take').onclick();
 }
 choose(0);assert.equal($('pair-switch').hidden,true);take(true);assert.equal(index,0);
 `;
vm.runInNewContext(code,ctx);
console.log('PASS version switching, move history, branch and progress for all 50 pairs');
