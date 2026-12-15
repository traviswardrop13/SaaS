// Optional JSON argument is the output path supplied to run-studio-journey-rules.sh.
const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm"),assert=require("node:assert/strict");
const content=path.resolve(__dirname,"../SonaNativePreview/Content");
const context={window:{},catalog:JSON.parse(fs.readFileSync(path.join(content,"StudioCatalog.json")))};
vm.createContext(context,{codeGeneration:{strings:false,wasm:false}});
for(const part of ["Script","Original"]){
  vm.runInContext(fs.readFileSync(path.join(content,"Studio"+part+".txt"),"utf8"),context);
}
const {SonaOriginal,SonaScript}=context.window;
context.SonaOriginal=SonaOriginal;
vm.runInContext(fs.readFileSync(path.resolve(__dirname,"../Review/journey-rules.js"),"utf8")+"\n;globalThis.JR=JourneyRules;",context);
const api=context.JR;
const clone=x=>JSON.parse(JSON.stringify(x));
const valid=(idea,sound="R")=>{
  const {brief,manuscript,error}=api.build(idea,sound,4);
  assert(!error,idea+": "+error);
  assert.equal(brief.sound,sound);
  assert.equal(brief.kind,"game");
  assert.equal(brief.length,4);
  assert.equal(new Set(manuscript.pages.map(p=>p.script)).size,4);
  const item=SonaOriginal.compile(brief,manuscript,context.catalog,"11111111-2222-3333-4444-555555555555");
  assert.ok(item&&SonaOriginal.read(item,context.catalog));
  for(const page of item.steps) {
    assert.equal(SonaScript.playability(page.script).status,"clear");
    let state=SonaScript.start(page.script,false),n=0;
    while(!state.won) {
      const next=SonaScript.hint(page.script,state);
      state=SonaScript.act(page.script,state,next);
      assert(state.music&&state.motion);
      assert(++n<=8);
    }
  }
  return item;
};
for(const example of api.examples)valid(example);
for(const noun of api.nouns)valid("Tap the "+noun);
for(const color of api.colors)valid("Paint the star "+color+", then swipe it up.");
for(const sound of Object.keys(context.catalog.words))valid(api.examples[0],sound);
assert.deepEqual(valid("Paint the bunny purple, then swipe the purple bunny up.").steps,
                 valid("Paint the bunny purple, then swipe it up.").steps);
assert.deepEqual(valid("Paint the red bunny blue, then tap the blue bunny.").steps,
                 valid("Paint the red bunny blue, then tap it.").steps);
for(const x of ["","tap it","tap the star; win","tap star three times then do something","tap moon or moon",
  "Paint the red bunny blue, then tap the green bunny",
  "tap constructor","tap __proto__","drag the robot to the robot","drag ABC","swipe the star east",
  "tap the moon and","tap the moon nine times","tap the rocket or the star then swipe it right",
  "tap the sun and add a picture of Timmy","tap the fox | drag it to the moon",
  "touch the moon or the blue moon","tap the moon then tap the blue moon","tap a fox twice and send a text",
  "tap a fox then email me","paint me green","tap the apple then open https://example.net",
  "a".repeat(1000),null,42,{},[]]){
  const output=api.build(x,"R",4);
  assert(output.error && !output.manuscript && !output.brief,String(x));
}
assert(api.build("Tap the fox","XX",4).error);
assert(api.build("Tap the fox","R",6).error);
if(process.argv[2]){
 const native=JSON.parse(fs.readFileSync(process.argv[2]));
 for(const {idea,activity} of native) {
   const {id,...actual}=clone(valid(idea,activity.sound));
   const {id:swiftID,...swift}=activity;
   assert.deepEqual(actual,swift,idea);
 }
 console.log("PASS",native.length,"identical native and browser programs");
}
console.log("PASS local authoring,",api.examples.length,"examples,",api.nouns.length,"drawings,",api.colors.length,"paint colors, all 18 sound banks and strict parsing");
