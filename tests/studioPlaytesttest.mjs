// This is a local, deterministic review of the actual runtime. The checker
// must never turn an incomplete search into an impossible-level verdict.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const require = createRequire(import.meta.url);
const engine = require('../public/studio-script.js');
const writer = require('../public/studio-original.js');
const catalog = require('../public/studio-catalog.json');
const { audit } = require('../public/studio-playtest.js');
const brief = { kind:'game', sound:'R', length:4, idea:'A bee and the moon trade places.' };
const id = '11111111-2222-3333-4444-555555555555';
const scene = 'scene 111122 338855\nput bee 🐝 18 60 24 bob\nput moon 🌙 71 33 21 pulse';
const board = (rules, declarations='', picture=scene) =>
  [picture, declarations, 'say Play with the moon!', rules].join('\n');
const simple = board('on tap bee -> win');
const changed = board('on swipe bee up -> win');
function game(scripts) {
  const cues = writer.words(brief,catalog);
  return {title:'Across the Moon',left:'',right:'',pages:cues.map((word,i)=>({
    script:scripts[i] ?? '=',text:'See the '+word+'.'
  }))};
}
function check(scripts) {
  const draft = game(scripts);
  const before = JSON.stringify(draft);
  const result = audit(brief,draft,catalog);
  assert.equal(result.valid,true);
  assert.equal(JSON.stringify(draft),before);
  assert.ok(!JSON.stringify(result).includes(brief.idea));
  assert.ok(!JSON.stringify(result).includes('Play with the moon'));
  const project = writer.compile(brief,draft,catalog,id);
  for (const [i,level] of result.levels.entries()) {
    const source = project.steps[i].script;
    assert.equal(level.page, i+1);
    assert.equal(level.wordPresent,true);
    const replay = steps => steps.reduce((state,e)=>{
      assert.ok(engine.events(source,state).events.some(event=>JSON.stringify(event)===JSON.stringify(e)));
      return engine.act(source,state,e);
    },engine.start(source,false));
    assert.ok(level.winningMoves.length>0);
    assert.ok(replay(level.winningMoves).won);
    if (level.deadEnds) assert.deepEqual(engine.events(source,replay(level.deadEndPath)).events,[]);
    if (level.softLocks) {
      const stuck=replay(level.softLockPath);
      assert.ok(engine.events(source,stuck).events.length);
      assert.equal(engine.hint(source,stuck),null);
    }
  }
  return result;
}

const repaint=board('on tap bird -> sky ABCDEF; fx bird pulse; say Hello!; score 1; win','',
  'scene ABCDEF 333333\nput leaf 🌱 40 22 32\nput bird 🐧 50 63 34\ndraw bird oval FFAABB 48 48 35 35');
const variety=check([simple,repaint,changed,'=']);
assert.deepEqual(variety.levels.map(v=>v.gameplay),['first','same','changed','same']);
assert.deepEqual(variety.levels.map(v=>v.sameGameplayAs),[null,1,null,3]);
assert.deepEqual(variety.levels.map(v=>v.sameArtAs),[null,null,1,1]);
assert.equal(variety.summary.distinctArt,2);
assert.equal(variety.summary.distinctGameplay,2);
assert.equal(variety.levels[1].layers,1);
assert.equal(variety.summary.totalMoves,4);
assert.equal(variety.summary.unused,0); // Static scenery is allowed.
const ordered = board('on tap bee -> win\non tap moon -> say Almost!');
const reordered = board('on tap moon -> say Wait!\non tap bee -> win');
const counted = board('on tap bee if effort = 2 -> win\non tap bee -> add effort 1','var effort 0');
const renamed = board('on tap bee if n = 2 -> win\non tap bee -> add n 1','var n 0');
const mechanics = check([ordered,reordered,counted,renamed]);
assert.deepEqual(mechanics.levels.map(v=>v.sameGameplayAs),[null,1,null,3]);
assert.equal(mechanics.levels[2].winningMoves.length,3);
console.log('PASS replayable solutions, normalized rule comparisons, cosmetic reskins, repeat shorthand and no prompt echo.');

const dead = board('on tap bee -> hide moon; hide bee\non tap moon -> win');
const loop = board('on tap bee -> set latched 1\non tap moon if latched = 0 -> win','var latched 0');
const escape = board('on tap bee -> set latch 1\non tap moon if latch = 0 -> win\non tap moon -> set latch 0','var latch 0');
const afterSwap = board('on tap bee -> swap bee moon\non drop bee moon if bee.x > 20 -> win');
const branches = check([dead,loop,escape,afterSwap]);
assert.deepEqual(branches.levels.map(v=>v.deadEnds),[1,0,0,0]);
assert.deepEqual(branches.levels.map(v=>v.softLocks),[0,1,0,0]);
assert.equal(branches.levels[3].winningMoves.length,2);
assert.equal(branches.summary.truncated,0);
assert.ok(branches.warnings.includes('dead-end') && branches.warnings.includes('soft-lock'));
const longEscape = board('on tap bee -> score 1\non tap moon if score = 0 -> win\non tap moon if score = 99 -> win');
const some = check([longEscape,dead,loop,escape]);
assert.ok(some.levels[0].truncated && some.warnings.includes('truncated'));
assert.equal(some.levels[0].gameplay,'unverified');
assert.equal(some.levels[0].deadEnds+some.levels[0].softLocks,0);
assert.equal(some.summary.deadEnds,1);
assert.equal(some.summary.softLocks,1);
const mixed = board('on tap bee -> score 1\non tap moon if score = 0 -> win\non swipe bee up -> hide bee; hide moon');
const mixedReport=check([mixed,changed,'=','=']);
assert.ok(mixedReport.levels[0].truncated);
assert.ok(mixedReport.levels[0].deadEnds>0);
assert.equal(mixedReport.levels[0].softLocks,0);
console.log('PASS dead ends and soft locks are proven by edges, with separate results for recoverable and incomplete branches.');

const collide = board('on tap bee -> win\non tap moon -> win','',scene.replace('71 33','18 60'));
const unused = board('on tap bee -> win\non tap moon if score > 50 -> win');
const together = board('on drop bee moon -> win\non drop bee cloud -> win','',scene+'\nput cloud ☁️ 71 33 22');
const separate = board('on tap bee -> show moon; hide bee\non tap moon -> win','',scene.replace('71 33 21 pulse','18 60 21 pulse hidden'));
const hits = check([collide,unused,together,separate]);
assert.deepEqual(hits.levels[0].overlapPairs,[['bee','moon']]);
assert.deepEqual(hits.levels[1].unused,['moon']);
assert.deepEqual(hits.levels[2].overlapPairs,[['cloud','moon']]);
assert.equal(hits.levels[3].overlapPairs.length,0);
assert.equal(hits.summary.overlaps,2);
assert.equal(hits.summary.unused,1);
console.log('PASS only simultaneous hotspots overlap, including drop choices and a permanently inactive actor.');

const bookBrief={...brief,kind:'book'};
const book={title:'The Moon Returns',left:'Home',right:'Away',pages:writer.words(bookBrief,catalog).map((word,i)=>({
  text:(i<4?'Look at the ':'Come back to the ')+word+'.',
  script:scene.replace('18 60',String(20+i*3)+' 60')
}))};
book.pages[4].script=book.pages[2].script.replace('bee','bug');
const read=audit(bookBrief,book,catalog);
assert.equal(read.valid,true);
assert.equal(read.book.sharedOpening,2);
assert.equal(read.book.alternatePages,2);
assert.equal(read.book.divergent,true);
assert.equal(read.book.distinctEndings,true);
assert.equal(read.book.distinctScenes,5);
assert.equal(read.levels[4].sameArtAs,3);
assert.ok(read.levels.every(v=>v.wordPresent && v.gameplay==='book' && !v.winningMoves.length));
assert.equal(read.summary.distinctGameplay,0);
const punctuation=structuredClone(book);
punctuation.pages[5].text=punctuation.pages[3].text.replace('.','!');
assert.equal(audit(bookBrief,punctuation,catalog).book.distinctEndings,false);
const corrupt=structuredClone(book);
corrupt.pages[2].text='A spring came back.'; // "ring" only appears as a substring
const rejected=audit(bookBrief,corrupt,catalog);
assert.equal(rejected.valid,false);
assert.equal(rejected.levels[2].wordPresent,false);
assert.equal(rejected.summary.missingWords,1);
assert.equal(rejected.levels[2].transitions,0);
console.log('PASS both book paths, repeated art despite renaming, distinct endings and missing words.');

for(const args of [
  [null,null,null],[brief,undefined,catalog],[{},book,catalog],[brief,game([simple,changed]),null],
  [brief,game(['scene 111111 111111\nwindow.location',changed]),catalog],
  [brief,game(['x'.repeat(100000),changed]),catalog],
  [brief,{pages:Array(10000).fill({})},catalog],[brief,game([simple,'=','=','=']),catalog],
  [{...brief,idea:'Never print this! me@example.com'},game([simple,changed]),catalog]
]){
  const r=audit(...args);
  assert.equal(r.valid,false);
  assert.ok(!JSON.stringify(r).includes('me@example'));
  assert.equal(r.summary.totalMoves,0);
}
const context=vm.createContext({window:{}});
for(const name of ['studio-script','studio-original','studio-playtest']){
  const src=readFileSync(new URL('../public/'+name+'.js',import.meta.url),'utf8');
  vm.runInContext(src,context,{filename:name+'.js'});
}
const browser=context.window.SonaPlaytest.audit(brief,game([simple,repaint,changed,'=']),catalog);
assert.deepEqual(JSON.parse(JSON.stringify(browser)),variety);
console.log('PASS bounded malformed inputs and byte-equivalent browser and server results.');

// Accepted scripts can use CR or CRLF. Dropping a guard dependency can
// otherwise merge two positions or make a real win look impossible.
const reversed = board('on tap moon -> say Almost!\non tap bee -> win','',
  'scene 111122 338855\nput moon 🌙 71 33 21 pulse\nput bee 🐝 18 60 24 bob');
const variants=check([counted.replaceAll('\n','\r'),renamed.replaceAll('\n','\r\n'),ordered,reversed]);
assert.deepEqual(variants.levels.map(v=>v.sameGameplayAs),[null,1,null,3]);
const moved=board('on tap bee -> move bee 71 33\non tap moon -> win');
const expanded=board('on tap bee -> size bee 40; size moon 40\non tap moon -> win','',
  scene.replace('71 33 21','28 60 11').replace('60 24','60 11'));
const moving=check([moved,expanded,changed,'=']);
assert.deepEqual(moving.levels.slice(0,2).map(l=>l.overlapPairs),[[['bee','moon']],[['bee','moon']]]);
assert.equal(moving.levels[0].states,1);
console.log('PASS equivalent actor order, line endings and overlaps after cosmetic position or scale changes.');

// A six-turn draft with many possible positions. A real win exists, though
// enumerating every tap/swipe combination exceeds our diagnostic budget.
const grid=board([
  'on swipe bee left -> shift bee -1 0',
  'on swipe bee up -> shift bee 0 -1',
  'on swipe bee down -> shift bee 0 1',
  'on swipe bee right -> shift bee 1 0',
  'on tap moon if bee.x >= 24 -> win'
].join('\n'));
const six={...brief,length:6};
const wide=game([grid,changed,simple,counted]);
for (const word of writer.words(six,catalog).slice(4)) wide.pages.push({text:'Find the '+word+'.',script:'='});
// Hold the clock still to exercise only the deterministic graph limits.
context.Date={now:()=>0};
const gridReview=context.window.SonaPlaytest.audit(six,wide,catalog);
assert.equal(gridReview.valid,true);
const turn=gridReview.levels[0];
assert.equal(turn.truncated,true);
assert.ok(turn.states<=64 && turn.transitions<=160);
assert.equal(turn.winningMoves.length,7);
assert.ok(turn.winningMoves.reduce((s,e)=>engine.act(grid,s,e),engine.start(grid,false)).won);
assert.equal(turn.deadEnds+turn.softLocks,0);
assert.equal(gridReview.summary.truncated,1);
assert.equal(gridReview.levels.length,6);
let tick=0;
context.Date={now:()=>tick+=500};
const expired=context.window.SonaPlaytest.audit(six,wide,catalog);
assert.ok(expired.valid);
assert.equal(expired.summary.truncated,6);
assert.equal(expired.summary.deadEnds+expired.summary.softLocks+expired.summary.totalMoves,0);
assert.ok(expired.levels.every(l=>l.gameplay==='unverified' && l.unused.length===0));
console.log('PASS six turns, bounded search, replayed hint recovery and inconclusive timeout handling.');

// A linked turn is copied before editing its parent. Round zero is a
// valid target, and an unchanged reply never produces a new draft.
{
  const previous=game([simple,"=",changed,"="]);
  const frozen=JSON.stringify(previous);
  const scope={...brief,previous,pageIndex:0};
  const prompt=JSON.parse(writer.request(scope,catalog).prompt);
  assert.equal(prompt.changePage,1);
  assert.deepEqual(prompt.wordsInOrder,["rabbit"]);
  assert.ok(!JSON.stringify(prompt).includes("swipe bee"));
  const patch={text:"A rabbit flew by.",script:board("on tap moon -> win")};
  const edited=writer.replacePage(scope,patch,catalog);
  assert.equal(edited.pages[1].script,simple);
  assert.equal(edited.pages[3].script,changed);
  assert.equal(JSON.stringify(previous),frozen);
  const item=writer.compile(scope,edited,catalog,id);
  assert.ok(item && writer.read(item,catalog));
  assert.deepEqual(writer.manuscript(item),edited);
  assert.equal(writer.compile(scope,previous,catalog,id),null);
  assert.equal(writer.compile(scope,{...edited,title:"Switched title"},catalog,id),null);
  assert.equal(writer.replacePage(scope,{...patch,script:"="},catalog),null);
  assert.equal(writer.replacePage(scope,{...patch,title:"Bad"},catalog),null);
  edited.pages[1].script="=";
  assert.equal(writer.compile(scope,edited,catalog,id),null);
  for(const value of [false,true,-1,null,"0",0.5,4,1e99]) {
    assert.equal(writer.validate({...scope,pageIndex:value},catalog),false);
  }
  assert.equal(writer.validate({...brief,pageIndex:1},catalog),false);
  console.log("PASS round locks, stable linked scenes, unchanged and malformed replacements");
}
