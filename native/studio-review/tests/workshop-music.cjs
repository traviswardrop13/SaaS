const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const src=fs.readFileSync(process.argv[2]||'Browser/originals-preview.html','utf8');
const section=src.slice(src.indexOf('function chime('),src.indexOf('function sound()'));
const pitches=[],stops=[];
let gain=()=>({setValueAtTime(){},exponentialRampToValueAtTime(){}});
const ctx={audio:{currentTime:0,state:'running',createGain:()=>({connect(){},gain:gain()}),
  createOscillator:()=>({frequency:gain(),connect(){},start(){pitches.push(this.frequency.value);},stop(at){stops.push(at);}})},
  enabled:false,projects:[{category:'game',id:'25'}],index:0,state:{won:false},page:1};
vm.runInNewContext(section,ctx);
assert.equal(typeof ctx.playInstrument,'function','The music requests need distinct notes for each control');
const play=id=>ctx.playInstrument({type:'tap',id});
play('blue');assert.equal(pitches.length,0);ctx.enabled=true;
play('red');const low=pitches.at(-1);play('blue');assert(pitches.at(-1)>low);
ctx.page=3;ctx.state.won=true;const n=pitches.length;play('goat');assert(pitches.length>=n+4);
ctx.projects[0].earlier=true;assert(!play('goat'));
ctx.projects[0]={id:'11',category:'game'};play('red');const first=pitches.at(-1);
play('blue');assert.notEqual(first,pitches.at(-1));
ctx.stopTones();assert.equal(stops.at(-1),0);
console.log('PASS silent default, pitch choices, goat response, percussion, version isolation and stopping scheduled notes');
