// Offline regression for the real Workshop input handlers at phone widths.
// The browser smoke test (workshop-touch.cjs) separately covers DOM hit boxes.
const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');
const html=fs.readFileSync(process.argv[2]||'Browser/originals-preview.html','utf8');
const code=html.slice(html.indexOf("$('stage').onpointerdown="),html.indexOf('function cancelGesture()'));
assert.ok(code.includes('onpointerup'));
const actor=(id,x,y,width)=>({dataset:{actor:id},closest(){return this;},setPointerCapture(){},
  getBoundingClientRect:()=>({left:x-width/2,top:y-width/2,width,height:width})});
for(const expanded of [false,true]){
  const a=actor('a',100,75,30),b=actor('b',116,75,30),cat=actor('cat',206,150,40),moon=actor('moon',70,150,43),art=actor('halo',70,150,46);
  const stage={},hits=[];
  const ctx={expanded,gesture:null,selection:'',help:null,state:{won:false},book:()=>false,$:()=>stage,
    nodes:new Map([a,b,cat,moon,art].map(n=>[n.dataset.actor,n])),
    events:[{type:'tap',id:'a'},{type:'tap',id:'b'},{type:'drop',id:'cat',target:'moon'}],
    guide(){},hint(){},perform(e){hits.push(e.id);ctx.selection='';},clearGesture(){ctx.gesture=null;}};
  vm.runInNewContext(code,ctx);
  function tap(target,clientX,clientY){
    const e={target,button:0,clientX,clientY,pointerId:1};
    stage.onpointerdown(e);stage.onpointerup(e);
  }
  tap(b,100,75);tap(a,116,75);tap(cat,206,150);tap(art,70,150);
  assert.deepEqual(hits,['a','b','cat'],expanded?'collection':'standalone imported game');
}
console.log('PASS nearby targets, artwork and tap-to-drop in both Workshop editions');
