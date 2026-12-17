// Pure composer checks. Exercise the same ES5 file bundled for JavaScriptCore.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const require = createRequire(import.meta.url);
const api = require('../lib/studioRuntime/studio-brief.js');
const catalog = require('../lib/studioRuntime/studio-catalog.json');
const normal = {kind:'game',play:'world',tone:'adventure',sound:'L',interests:[],length:6,revision:0};
const parse = (text,prior,defaults=normal) => api.parse(text,prior,catalog,defaults);
const build = b=>api.guided(b,catalog,'12345678-9876-4cba-a1d2-000000000000');
const intro = parse("Make a four-stop world for the letter R. My kid likes Pikachu and space. A purple rocket rescue with a fox pilot!");
assert.equal(intro.play,'world');
assert.equal(intro.length,4);
assert.equal(intro.sound,'R');
assert.equal(intro.interests[0],'lightning');
assert.deepEqual(intro.design,{vehicle:'rocket',palette:'berry',difficulty:'regular',mission:'rescue',hero:'fox'});
const original = build(intro);
assert.equal(original.buddy,'fox');
assert.deepEqual(api.route(original),['build','color','trail','race']);
assert.ok(!JSON.stringify(original).toLowerCase().includes('pikachu'));
const change = parse("Keep the fox. Turn this into six stops. A tricky delivery by train in mint.",intro);
assert.equal(change.design.vehicle,'train');
assert.equal(change.design.hero,'fox');
assert.equal(change.design.palette,'mint');
assert.equal(change.design.mission,'deliver');
assert.equal(change.design.difficulty,'tricky');
assert.equal(change.length,6);
assert.deepEqual(api.route(build(change)),['build','color','match','trail','sequence','race']);
const color=parse("A coloring book with dinosaurs, robots and pirates",intro);
assert.equal(color.kind,'game');
assert.equal(color.play,'color');
assert.deepEqual([0,1,2].map(i=>api.picture(build(color),i)),['dino','robot','boat']);
const read=parse("Give me a book instead",intro);
assert.equal(read.kind,'book');
assert.equal(read.design,undefined);
assert.ok(build(read).steps[0].text.includes("rocket"));
assert.equal(parse("A matching game",intro).design,undefined);
assert.equal(parse("A submarine to drive",null).design.vehicle,'sub');
assert.equal(parse("Try a jet with a panda as the pilot",intro).design.hero,'panda');
assert.equal(parse("Actually make a race with cars",intro).play,'race');
assert.equal(parse("Build a toy boat",intro).play,'build');
assert.equal(parse("Make a maze for mermaids",intro).play,'trail');
assert.equal(parse("A coloring page with horses",intro).play,'color');
assert.equal(parse("Make it an adventure",color).play,'world');
assert.equal(parse("A world with dinosaurs",null,{...normal,play:'match'}).play,'world');
assert.equal(parse("Just sharks instead",parse("A world with trains")).design.vehicle,'sub');
assert.equal(parse("No boats. Pick a rocket instead.",parse("Pirate boats")).design.vehicle,'rocket');
assert.equal(parse("Draw a dinosaur",intro).interests[0],'dinosaurs');
assert.equal(parse("Create a racing game with a dinosaur").interests[0],'dinosaurs');
assert.equal(parse("He has a hard time with R and loves penguins").design.difficulty,'regular');
assert.equal(parse("A build game about airplanes").play,'build');
assert.equal(parse("Rockets",null,{...normal,kind:'book'}).play,'find');
assert.match(build(parse("A dinosaur train that delivers pizza. Make it a delivery world.")).steps[5].text,/pizza box/);
assert.match(build(parse("A rocket adventure to rescue a kitten")).steps[0].text,/lost kitten/);
assert.equal(parse("Use SH now",intro).sound,'SH');
assert.equal(parse("Make a dino world with a mint green rocket").design.palette,'mint');
assert.equal(api.design({interests:[]},catalog).vehicle,'rocket');
assert.equal(api.design({interests:['space'],design:{vehicle:'__proto__',hero:'Zoë',name:'raw text'}},catalog).hero,'auto');
assert.equal(api.design({interests:['space'],design:{vehicle:'__proto__'}},catalog).vehicle,'rocket');
assert.equal(parse("My child is named Great Person, 555-9191. They like space.").interests.length,1);
for(const key of ['berry','sunset','lagoon','mint']){
  const colors=api.colors(key);
  assert.equal(new Set(colors).size,8);
  assert.ok(colors.every(c=>/^[0-9a-f]{6}$/i.test(c)));
}
const empty=parse('She loves Xyzz and also has a brother named Aaron');
assert.equal(empty.interests.length,0);
assert.equal(build(empty),null);
const kinds=['world','color','build','trail','race'];
// Names in the Swift app’s built-in art pack.
const pictures=["rocket", "rover", "sub", "train", "plane", "boat", "dino", "cat", "castle", "flower", "fish", "robot", "puppy", "soccer", "unicorn", "butterfly", "pizza", "guitar"];
assert.equal(pictures.length,18);
for(const [topic,pic] of Object.entries({puppies:"puppy",soccer:"soccer",unicorns:"unicorn",butterflies:"butterfly",pizza:"pizza",guitars:"guitar"})){
  const album=build(parse("A coloring book about "+topic));
  assert.equal(api.picture(album,0),pic);
}
let count=0;
for(const {tag} of catalog.interests) {
  for(const sound of Object.keys(catalog.words)) {
    for(const play of kinds) {
      const b={...normal,play,sound,interests:[tag,'construction','lightning','mountains','football'].filter((v,i,a)=>i===a.indexOf(v))};
      b.design=api.design(b,catalog);
      for(const mission of ['rescue','deliver','explore']){
        b.design.mission=mission;
        b.tone=['calm','silly','adventure'][count%3];
        b.revision=count%100;
        b.length=count%2?4:6;
        const a=build(b);
        assert.deepEqual(a.design,b.design);
        assert.ok(a.title.length<=52 && a.title.length>0, a.title);
        assert.equal(a.steps.length,b.length);
        assert.equal(new Set(a.steps.map(s=>s.word)).size,b.length);
        for(const [i,step] of a.steps.entries()) {
          assert.ok(catalog.words[sound].some(w=>w.word===step.word && w.emoji===step.emoji));
          assert.ok(step.text.length<=150 && !/undefined|[^a-zA-Z '‘’“”,.!?…—–-]/.test(step.text),step.text);
          assert.ok(step.text.toLowerCase().split(/[^a-z]+/).includes(step.word),step.text);
          assert.ok(pictures.includes(api.picture(a,i)));
          if(play!=='color')assert.equal(api.picture(a,i),b.design.vehicle);
        }
        if(play==='color') assert.equal(new Set(a.steps.map((_,i)=>api.picture(a,i))).size,b.length);
        count++;
      }
    }
  }
}
console.log('PASS Studio guided worlds, revisions, albums and '+count+' themed activities');
