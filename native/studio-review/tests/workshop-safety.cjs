// Node-only input tests. Neither eval nor code from a response gets passed to
// the player. Only the checked-in editor implementation runs in the context.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync(process.argv[2]||'Browser/originals-preview.html','utf8');
const game=require('../TrialApp/Content/TrialPairs.json')[15].entry;
const first=require('../fixtures/repeated-pickup.json');
const {kind,length,sound}=game.brief;
const c={projects:[],ticket:null,limit:128*1024,TextEncoder,
   SonaOriginal:require('../../../public/studio-original.js'),
   SonaScript:require('../../../public/studio-script.js'),
   catalog:require('../../../public/studio-catalog.json'),projectID:()=>require('crypto').randomUUID()};
c.tell=message=>{c.message=message;};
vm.runInNewContext(html.slice(html.indexOf('function trapMessage('),html.indexOf('function validate(run)'))+html.slice(html.indexOf('function fields(value'),html.indexOf("$('open-project').onclick=")),c);
const imported=(manuscript,stored=false)=>c.parseProject(JSON.stringify({kind,length,sound,manuscript}),stored);
assert(imported(game.manuscript));
assert(!imported(first),'The pizza truck can get stuck on a repeated pickup');
assert.match(c.message,/round 5/i);
assert.match(c.message,/box.*puff/i);
assert(imported(first,true),'Older saves must stay accessible for repair');
console.log('PASS a proven trap blocks new imports and identifies the steps. Existing saves remain readable.');
const edit=html.slice(html.indexOf('function validate(run)'),html.indexOf("$('source').oninput="));
const draft=first.pages[4];
const view={book:()=>false,step:{word:'pond'},$:id=>({value:id==='source'?draft.script:draft.text}),
  replaceSource:()=>game, page:4,SonaScript:c.SonaScript,status:m=>{view.message=m;}};
const globalCode=html.slice(0,html.indexOf('// Adult handoff.'));
const start=globalCode.indexOf('function trapMessage(');
vm.runInNewContext((start<0?'':globalCode.slice(start,globalCode.indexOf('\n}',start)+2))+edit+'\nvalidate(false);',view);
assert.match(view.message,/round 5/i);
console.log('PASS the source editor catches the repeated pickup too');
