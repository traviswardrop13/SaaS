// A clinician and a parent must receive the same scenes from the same choices.
// Run standalone with node tests/studioImagineParitytest.mjs [optional Swift checkout].
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {join} from 'node:path';
import {createContext,runInContext} from 'node:vm';
const require=createRequire(import.meta.url);
const src=path=>readFileSync(new URL('../public/'+path,import.meta.url),'utf8');
const names=['imagine-art.js','imagine-game.js','imagine-book.js','imagine.js'];
const sources=names.map(src);
if(process.argv[2]){
  assert.equal(sources.join('\n;\n'),readFileSync(join(process.argv[2],'SonaNativePreview/Content/StudioImagine.txt'),'utf8'));
}
const catalog=require('../public/studio-catalog.json');
const server=require('../public/imagine.js');
server.configure(catalog,require('../public/studio-original.js'),require('../public/studio-script.js'));
const context=createContext({window:{}},{codeGeneration:{strings:false,wasm:false}});
for(const js of [src('studio-script.js'),src('studio-original.js'),...sources])runInContext(js,context);
const browser=context.window.SonaImagine;
browser.configure(catalog);
let count=0;
for(const sound of Object.keys(catalog.words)){
  let previous=null;
  for(const phrase of ['A dragon, a race car and a cupcake on the farm','Make the second round a swipe','No more swiping','Put them in space','Turn this into a rescue book','Turn this into a mystery book','Turn this into a coloring game']){
    const request=browser.interpret(phrase,previous,sound);
    assert(request.ok,request.note);
    const plan=JSON.parse(JSON.stringify(request.plan));
    const draft=server.render(plan,null),preview=browser.reply(phrase,previous,sound);
    assert(draft.ok,draft.note);assert(preview.ok,preview.note);
    assert.deepEqual(draft.project,JSON.parse(JSON.stringify(preview.project)));
    assert(!JSON.stringify(draft.project).includes(phrase));
    previous=plan;count++;
  }
}
console.log('PASS',count,'matching Imagine builds across the server and offline interpreter');
