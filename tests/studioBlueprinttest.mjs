import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {randomUUID} from 'node:crypto';
const require=createRequire(import.meta.url);
const catalog=require('../public/studio-catalog.json'), a=require('../public/studio-brief.js');
const defaults={kind:'game',play:'world',interests:[],sound:'R',tone:'adventure',length:6,revision:0};
const parse=(message,prior)=>a.parse(message,prior,catalog,defaults);
const make=b=>a.guided(b,catalog,randomUUID());
assert.equal(parse("A coloring book with basketball and dinosaurs").play,"color");
assert.equal(parse("An adventure story about cooking with a lion").kind,"book");
assert.equal(parse("Make a matching game about basketball").play,"match");
assert.equal(parse("A racing game about skateboarding").play,"race");
assert.equal(parse("A coloring book with the ocean and fishing").kind,"game");
const chain=parse('Make a world with dinosaurs and trucks near volcanoes. First dig for fossils, cook and then play mini golf for the R sound.');
assert.deepEqual(chain.engines,['dig','cook','putt']);
assert.deepEqual(parse('Add bowling',chain).engines,['dig','cook','putt','bowling']);
assert.deepEqual(parse('Replace cooking with pet care',chain).engines,['dig','pet','putt','crane','color','trail']);
// Check what a family can actually open, including the automatic stops.
const asBook=parse("Make a storybook adventure with dinosaurs for R",chain);
assert.equal(asBook.kind,"book");
assert.equal(asBook.engines,undefined);
assert.ok(make(asBook).fork);
assert.equal(parse("A coloring book adventure with robots and cooking").play,"color");
assert.equal(parse("A book about a magical world with a fox").kind,"book");
assert.equal(parse("A world with a storybook stop and a paint stop").play,"world");
assert.equal(parse("Build an adventure with coloring and bowling").play,"world");
assert.equal(parse("Add a cooking scene",asBook).kind,"book");
assert.equal(parse("Make a matching game with dinosaurs and basketball").play,"match");
assert.equal(parse("Make a matching game, then play basketball").play,"world");
const lightning=parse("Can I make a piikachu game for the R sound?");
assert.deepEqual(lightning.interests,["lightning"]);
assert.equal(make(lightning).buddy,"fox");
assert.equal(make(lightning).sound,"R");
assert.ok(!/pi+kachu|pokemon/i.test(JSON.stringify(make(lightning))));
const courseOf=b=>a.route(make(b));
for (const n of [4,6]) {
  const automatic=parse("A world with dinosaurs, "+n+" stops");
  const without=parse("A world with dinosaurs, no fossil dig, "+n+" stops");
  assert.equal(courseOf(without).length,n);
  assert.ok(!courseOf(without).includes("dig"));
  const swap=parse("Replace the fossil dig with bowling",automatic);
  assert.deepEqual(courseOf(swap),["bowling",...courseOf(automatic).slice(1)]);
  const dropped=parse("Drop the fossil dig",chain);
  assert.deepEqual(courseOf(dropped).slice(0,2),["cook","putt"]);
  assert.ok(!courseOf(dropped).includes("dig"));
  assert.ok(!courseOf(parse("Make it windy",dropped)).includes("dig"));
  assert.equal(courseOf(parse("Add bowling",dropped)).at(-1),"bowling");
  assert.equal(parse("Skip the cooking",chain).interests[0],"dinosaurs");
  assert.ok(!courseOf(parse("Skip the painting",automatic)).includes("color"));
  assert.equal(courseOf(parse("Reset the route",without))[0],"dig");
}

assert.equal(parse('A book about cooking',chain).engines,undefined);
assert.deepEqual(parse('Just bowling',chain).engines,['bowling']);
assert.deepEqual(parse('Make it shorter',chain).engines,chain.engines);
assert.deepEqual(parse('Build a world with basketball, then paint, then a race').engines,['hoops','color','race']);
assert.equal(parse('A book about fishing on the ocean').kind,'book');
assert.equal(Object.keys(a.engineNames).length,22);
const pictureBook=parse("A story about a rocket and a dragon for R");
const another=parse("Tell me another story",pictureBook);
assert.notEqual(make(another).title,make(pictureBook).title);
assert.equal(make(parse("Shorter please",another)).title,make(another).title);
const selectedRules=parse("Make a windy world with skateboarding and three rounds. Collect shells.",chain);
assert.deepEqual(selectedRules.rules,{goal:3,reward:"shell",obstacle:"wind"});
assert.deepEqual(parse("",selectedRules).rules,selectedRules.rules);
assert.deepEqual(parse("use gems as prizes",selectedRules).rules,{goal:3,reward:"gem",obstacle:"wind"});
assert.deepEqual(parse("No obstacles and two rounds",selectedRules).rules,{goal:2,reward:"shell",obstacle:"none"});
assert.equal(parse("Reset rules",selectedRules).rules,undefined);
assert.deepEqual(parse("Reset rules",selectedRules).engines,selectedRules.engines);
assert.deepEqual(parse("Reset the route",selectedRules).rules,selectedRules.rules);
assert.equal(parse("Turn it into a book",selectedRules).rules,undefined);
assert.ok(make(selectedRules).levels.every(level=>level.goal===3 && level.reward==="shell" && level.obstacle==="wind"));
assert.ok(make(parse("Make it easy with five rounds",selectedRules)).levels.every(level=>level.goal===3 && level.obstacle==="none"));
let count=0;
for(const sound of Object.keys(catalog.words)) for(const length of [4,6]){
  for (const engine of Object.keys(a.engineNames)){
    const b={...chain,sound,length,engines:[engine]};
    const act=make(b);
    assert.equal(a.route(act)[0],engine);
    assert.equal(act.levels.length,length);
    assert.deepEqual(make(b).levels,act.levels);
    assert.notDeepEqual(make({...b,revision:2}).levels,act.levels);
    for (const [i,level] of act.levels.entries()) {
      assert.deepEqual(act.steps[i].scene,level.scene);
      assert.ok(level.seed>=1 && level.seed<=999999 && level.goal>=2 && level.goal<=5 && level.variant>=0 && level.variant<=2);
      assert.ok(Object.hasOwn(a.engineNames,level.engine));
      assert.match(act.steps[i].text,new RegExp('\\b'+act.steps[i].word+'\\b','i'));
    }
    count++;
  }
  const {fork,steps}=make({...parse('A story about dinosaurs and trucks'),length,sound});
  assert.notEqual(fork.left,fork.right);
  assert.equal(fork.alternate.length,length-2);
  assert.notEqual(steps.at(-1).text,fork.alternate.at(-1).text);
  for(const [i,page] of fork.alternate.entries()) {
    assert.equal(page.word,steps[i+2].word);
    assert.match(page.text,new RegExp('\\b'+page.word+'\\b','i'));
    assert.ok(page.text.length<=150 && page.scene && !page.text.includes('{'));
  }
}
console.log('Passed '+count+' sound, length and engine combinations, plus 36 branching books.');

// The page shown before each game must follow its actual board, including
// repeats and last-minute changes. A route edit used to leave all six
// captions describing the fixed workshop → race route.
const tells={
  dig:/fossil/,cook:/kitchen|chef|spoon/,farm:/garden|seed|crop/,pet:/pet|paw/,
  fish:/fish/,bake:/cookie|bakery/,volley:/net|volley/,bowling:/pin|bowling/,
  putt:/putt|golf/,skate:/skate|ramp/,hoops:/hoop|basketball|basket/,
  crane:/crane/,circuits:/circuit|wire/,band:/band|tune|melody/,sail:/sail/,
  build:/built|assembled|workshop/,color:/paint|color/,trail:/path|trail/,
  race:/race|raced|finish line/,match:/pair|match/,sequence:/pattern/,find:/clue|search|hunt/
};
for(const engine of Object.keys(a.engineNames)){
  const single=make({...chain,engines:Array(6).fill(engine)});
  for(const step of single.steps)assert.match(step.text,tells[engine],engine+' caption: '+step.text);
}
const revised=make(parse('Replace cooking with pet care',chain));
assert.match(revised.steps[1].text,tells.pet);
assert.doesNotMatch(revised.steps[1].text,tells.cook);
console.log('PASS every stage of all 22 single-game routes describes the matching activity.');
const withArt=make({...chain,engines:['color','cook','color','color','color','race']});
assert.equal(a.picture(withArt,0),withArt.design.vehicle);
assert.equal(a.picture(withArt,5),withArt.design.vehicle);
assert.equal(new Set([0,2,3,4].map(i=>a.picture(withArt,i))).size,4,'Extra coloring stations need their own pictures');
const album=make({...chain,engines:Array(6).fill("color")});
assert.equal(new Set(album.steps.map((_,i)=>a.picture(album,i))).size,6);
console.log("PASS per-stop coloring continuity in mixed routes");
