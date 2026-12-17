import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const require = createRequire(import.meta.url);
const api = require('../lib/studioRuntime/studio-script.js');
const example = [
  'scene 213552 419C91',
  'put bee 🐝 20 50 18 bob',
  'put bloom 🌻 79 60 22 still',
  'var pollen 0',
  'say Tap the flower then carry the bee over!',
  'on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!',
  'on drop bee bloom if pollen = 1 -> move bee 76 28; icon bloom 🍯; score 2; say Honey!; win'
].join('\n');
const book = 'scene AAD6FF F2DAA8\nput sun 🌞 20 23 22 spin\nput cloud ☁️ 72 20 16 drift\nput fox 🦊 30 64 30 bob\nput star ⭐ 65 59 18 pulse\nput tree 🌳 83 65 32';
const tap = id => ({type:'tap',id,target:''});
const drop = (id,target) => ({type:'drop',id,target});
const swipe = (id,target) => ({type:'swipe',id,target});
const start = api.start(example,false);
assert.equal(start.message,'Tap the flower then carry the bee over!');
assert.equal(start.won,false);
assert.deepEqual(start.memory,{pollen:0});
assert.deepEqual(api.hint(example,start),tap('bloom'));
assert.deepEqual(api.events(example,start),{events:[tap('bloom')]});
assert.equal(api.act(example,start,drop('bee','bloom')),null);
const moved = api.act(example,start,tap('bloom'));
assert.equal(moved.memory.pollen,1);
assert.equal(moved.actors[1].fx,'pulse');
assert.equal(moved.message,'Bring the bee!');
assert.deepEqual(api.hint(example,moved),drop('bee','bloom'));
assert.equal(api.act(example,moved,tap('bloom')),null);
const won = api.act(example,moved,drop('bee','bloom'));
assert.equal(won.won,true);
assert.equal(won.actors[0].x,76);
assert.equal(won.actors[0].y,28);
assert.equal(won.actors[1].icon,'🍯');
assert.equal(won.score,3);
assert.equal(won.message,'Honey!');
assert.deepEqual(api.events(example,won),{events:[]});
assert.equal(api.hint(example,won),null);
assert.equal(api.act(example,won,drop('bee','bloom')),null);
assert.deepEqual(api.start(example,false),start);
assert.equal(moved.actors[1].icon,'🌻');
const illustration=api.start(book,true);
assert.equal(illustration.actors[4].fx,'still');
assert.equal(illustration.actors.length,5);
assert.equal(api.start(example,true),null);
assert.equal(api.start(book,false),null);
console.log('PASS mutable variables, conditions, ordered effects, winning, replay and book scenes');
assert.ok(api.start(book.replace('⭐','💍'),true));
for (const icon of api.icons) {
  assert.ok(api.start(book.replace('⭐',icon),true),icon);
}
for (const phrase of ['Tap https://bad.example','Meet me','Your address','Your name','Call me','Bring a weapon','You are stupid','Tell me your password','Come over','Ask to take a photo of you','Ask for their login','A private message']) {
  assert.equal(api.start(example.replace('Honey!',phrase),false),null,phrase);
}

const moon = [
  'scene bbeeff 775533',
  'put rocket 🚀 20 75 20',
  'put moon 🌙 75 22 24',
  'put key 🔑 17 23 14 drift',
  'put ring 💍 75 69 13 still hidden',
  'var fuel 1',
  'say Get the key!',
  'on swipe rocket up if rocket.y >= 60 and fuel > 0 -> shift rocket 0 -31; add fuel -1; size rocket 16; score 5',
  'on drop key rocket if fuel = 0 and score != 0 -> swap rocket key; hide key; sky 123456; ground 101010; show ring; say Visit the moon!',
  'on drop rocket moon if ring.visible = 1 and key.visible = 0 and rocket.x <= 30 -> fx ring pulse; score 9; say Take the ring!',
  'on tap ring if score > 9 -> size ring 26; icon rocket ✨; move ring 50 50; win'
].join('\n');
let live=api.start(moon,false);
const path=[swipe('rocket','up'),drop('key','rocket'),drop('rocket','moon'),tap('ring')];
assert.equal(api.act(moon,live,swipe('rocket','right')),null);
assert.equal(api.act(moon,live,tap('ring')),null);
for (let i=0; i<path.length; i++) {
  const e=api.hint(moon,live);
  assert.deepEqual(e,path[i]);
  assert.ok(api.events(moon,live).events.some(input=>JSON.stringify(input)===JSON.stringify(e)));
  const before=structuredClone(live);
  const changed=api.act(moon,live,e);
  assert.deepEqual(before,live,'events must not mutate the source state');
  if (i===0) {
    assert.equal(changed.actors[0].y,44);
    assert.equal(changed.memory.fuel,0);
    assert.equal(changed.score,5);
    assert.equal(changed.actors[0].size,16);
  }
  if (i===1) {
    assert.equal(changed.actors[0].x,17);
    assert.equal(changed.actors[2].y,44);
    assert.equal(changed.actors[2].visible,false);
    assert.equal(changed.actors[3].visible,true);
    assert.equal(changed.sky,'123456');
    assert.equal(changed.ground,'101010');
    assert.equal(api.act(moon,changed,e),null,'cannot drop a hidden item');
  }
  if (i===2) assert.deepEqual(changed.actors[3].fx,'pulse');
  assert.equal(changed.won,i===path.length-1);
  live=JSON.parse(JSON.stringify(changed));
}
assert.equal(live.actors[3].size,26);
assert.equal(live.actors[0].icon,'✨');
assert.equal(live.score,14);
assert.equal(api.hint(moon,live),null);

// The compiler verifies that the actual event handlers can achieve the
// goal. A visually complete board with an unreachable goal is not playable.
const shell=['scene 000000 FFFFFF','put seed 🌱 31 57 21','put sun ☀️ 63 29 17','say Grow a tree!'].join('\n')+'\n';
const spin=shell+'on tap seed if score = 15 -> win\non tap seed -> score 1; shift seed 45 -50; fx seed spin';
const cycle=shell+'on tap seed -> move seed 55 55; score 1\non tap seed if score = 2 -> win';
assert.equal(api.start(cycle,false),null,'first match shadows the apparent win');
assert.equal(api.start(spin.replace('15','16'),false),null,'17 event journey exceeds the bound');
let growing=api.start(spin,false);
for (let i=0;i<16;i++) {
  assert.equal(growing.score,i);
  assert.equal(growing.won,false);
  growing=api.act(spin,growing,api.hint(spin,growing));
}
assert.equal(growing.won,true);
assert.deepEqual([growing.actors[0].x,growing.actors[0].y],[100,0]);
assert.equal(api.start(shell+'on tap seed if score < 0 -> win',false),null);
assert.equal(api.start(shell+'on tap sun -> hide seed\non tap seed if seed.visible = 0 -> win',false),null);
const sidePath=shell+'on tap seed -> hide sun\non tap sun -> win';
let offPath=api.start(sidePath,false);
assert.deepEqual(api.hint(sidePath,offPath),tap('sun'));
offPath=api.act(sidePath,offPath,tap('seed'));
assert.equal(api.hint(sidePath,offPath),null,'dead-end should offer replay, never manufacture a victory');

// Model text is parsed as data only. No HTML, script, filenames, URLs,
// arbitrary art or new event primitives can be smuggled into children’s play.
const invalid=[
  null,{},'',0,undefined,Array(321).fill('0123456789').join(''),example+'\n'.repeat(81),
  shell+'on tap seed -> read location; win',shell+'on tap seed -> sound rain; win',
  shell+'on tap seed -> microphone; win', shell+'on tap seed -> set score 999; win',
  shell+'on tap seed -> open https://example.com; win',shell+'on tap seed -> win 1',
  shell+'on swipe seed sideways -> win',shell+'on tap seed if score >= 1 or score <= 0 -> win',
  shell+'on tap sun -> score 1; '.repeat(13)+'win',
  shell+'on tap seed -> '+('fx seed bob; '.repeat(12))+'win',
  shell+'on tap seed -> win\n'.repeat(33),
  shell+'on tap seed -> win\non tap seed if score = 1 and score = 1 and score = 1 and score = 1 and score = 1 -> win',
  shell+'on tap seed -> add counter 1; win',
  shell+'on tap seed -> show constructor; win',
  shell+'on drop seed seed -> win',
  shell+'on tap seed -> swap seed none; win',
  shell+'on tap seed -> size seed 501; win',
  shell+'on tap seed -> say '+('H'.repeat(91))+'; win',
  shell+'on tap seed -> move seed 12.5 36; win',
  shell+'on tap seed -> move seed -1 70; win',
  shell+'on tap seed -> shift seed Infinity 0; win',
  shell+'on tap seed -> score 1000; win',
  shell+'on tap seed -> location.href; win',
  shell+'on tap seed -> win; ground #fff',
  shell+'on tap seed -> score 1; win; execute',
  shell+'on tap seed -> win\nput extra 🐝 40 40 10',
  shell+'on tap seed -> fx seed rotate; win',
  example.replace('🍯','A'),example.replace('🌻','🔫'),example.replace('🌻','🐝🐝'),
  example.replace('🌻','🐝\u202e'), example.replace('20 50','20 50'),
  example.replace('flower','flow\u0000er'),example.replace('213552','red'),
  example.replace('pollen','__proto__'),example.replaceAll('pollen','constructor'),
  example.replaceAll('pollen','bee'),example.replaceAll('pollen','prototype'),
  example.replace('var pollen 0','var pollen true'),example.replace('var pollen 0','var pollen -1'),
  example.replace('var pollen 0','var pollen 0\nvar pollen 1'),
  example.replace('put bloom','put bee'),example.replace('put bee','put key/location'),
  example.replace('18 bob','18 stranger'),example.replace('18 bob','18 bob hidden'),
  example.replace('18 bob','18 bob extra'),example.replace('18 bob','18 bob hidden hidden'),
  example.replace('Bring the bee!', '<script>'),example.replace('Bring the bee!', 'Bee@example.com'),
  example.replace('Bring the bee!','Ask for a secret'),example.replace('Bring the bee!','Call me tomorrow'),
  example.replace('Bring the bee!', 'Use an app.abc URL'),example.replace('pollen = 0','pollen.y = 0'),
  example.replace('pollen = 0','pollen = 100'),example.replace('pollen = 0','bee.visible = 3'),
  example.replace('pollen = 0','pollen = 1'),example.replace('tap bloom','timer bloom'),
  example.replace('tap bloom','tap bloom 7'),example.replace('tap bloom','drop bloom'),
  example.replace('on drop bee bloom','on drop bee beam'),example.replace('on tap','later tap'),
  example.replace('var pollen 0',Array.from({length:9},(_,i)=>'var v'+i+' 0').join('\n')+'\nvar pollen 0'),
  example.replace('var pollen 0',Array.from({length:13},(_,i)=>'put v'+i+' 🌻 11 22 15').join('\n')+'\nvar pollen 0'),
  'scene 112233 334455\nput a 🐕 50 40 16\nsay Tap!\non tap a -> win'
];
for(const source of invalid) {
  assert.equal(api.start(source,false),null,String(source).slice(-120));
  assert.equal(api.inspect(source,false).ok,false);
  assert.ok(api.inspect(source,false).error.length>0);
  assert.equal(api.act(source,start,tap('bloom')),null);
  assert.equal(api.hint(source,start),null);
}
for (const bad of [null,[],{},'abc',true,1,{...start,html:'abc'},
    {...start,score:NaN},{...start,score:Infinity},{...start,memory:{pollux:1}},
    {...start,memory:{pollen:-1}},{...start,memory:{pollen:1,unknown:1}},
    {...start,message:'Visit a site https://example.com'},{...start,sky:'#ff0000'},
    {...start,actors:start.actors.slice().reverse()},
    {...start,actors:[...start.actors,start.actors[0]]},
    ...[{id:'z'},{x:-1},{size:128},{y:110},{fx:'secret'},{visible:1},{icon:'evil'}, {prop:true}]
      .map(replace=>({...start,actors:[{...start.actors[0],...replace},start.actors[1]]}))]){
  assert.equal(api.act(example,bad,tap('bloom')),null);
  assert.equal(api.hint(example,bad),null);
  assert.equal(api.events(example,bad),null);
}
for (const bad of [null,1,[],{},'tap',tap('Bee'),tap('z'),{...tap('bloom'),score:99},
                  {type:'tap',id:'bloom'},{type:'timer',id:'bloom',target:''},
                  {type:'tap',id:'bloom',target:'bloom'}])
  assert.equal(api.act(example,start,bad),null);

const real=readFileSync(new URL('../lib/studioRuntime/studio-script.js',import.meta.url),'utf8');
const browser={window:{}};
vm.runInNewContext(real,browser,{codeGeneration:{strings:false,wasm:false}});
const client=browser.window.SonaScript;
const json=x=>JSON.stringify(x);
assert.equal(json(client.start(example,false)),json(start));
assert.equal(json(client.start(book,true)),json(illustration));
assert.equal(json(client.act(example,start,tap('bloom'))),json(moved));
assert.equal(json(client.hint(example,moved)),json(drop('bee','bloom')));
assert.equal(json(client.events(example,moved)),json({events:[drop('bee','bloom')]}));
assert.ok(api.instructions.includes('on drop'));
assert.equal(api.inspect(moon,false).ok,true);
console.log('PASS browser parity, controls, transforms, bounded hints, replay, '+api.icons.length+' icons and '+invalid.length+' invalid programs');

// Procedurally author new rule sets, replay a solver's hints against a
// known minimum path length, then mutate each program to make it unwinnable.
// This exercises branching, transformations, repeated moves and serialization.
let generated=0, inputs=0;
for (let n=0;n<192;n++) {
  const vars=1+n%5, initial=Array.from({length:vars},(_,i)=>'var v'+i+' 0');
  const lines=['scene B8F0FF EFF7D2'];
  for (let i=0;i<vars;i++) lines.push('put a'+i+' '+api.icons[(n*17+i)%api.icons.length]+' '+(10+i*18)+' 60 15 bob');
  lines.push('put gate 🏰 45 19 24',...initial,'say Light every lantern!');
  for (let i=0;i<vars;i++) {
    const name='a'+i, step=['swipe '+name+' left','drop '+name+' gate','tap '+name][(n+i)%3];
    const sprite=api.icons[(n*9+i)%api.icons.length];
    lines.push('on '+step+' if v'+i+' = 0 -> set v'+i+' 1; score 1; icon '+name+' '+sprite+'; fx '+name+' pulse');
    lines.push('on '+step+' -> set v'+i+' 0; score -1; fx '+name+' still');
  }
  const source=lines.join('\n')+'\non tap gate if score = '+vars+' -> win';
  assert.equal(api.start(source.replace('score = '+vars,'score = '+(1+vars)),false),null);
  let current=api.start(source,false);
  assert.ok(current);
  for(let i=0;i<vars+1;i++) {
    const next=api.hint(source,current);
    assert.ok(next);
    assert.equal(current.score,i);
    current=api.act(source,current,next);
    assert.ok(current);
    assert.equal(current.won,i===vars);
    inputs++;
  }
  generated++;
}

// Reachability takes a fixed amount of work even when there are many more
// possible states than a child could explore or a device could store.
const many=['scene 334455 885577'];
for(let i=0;i<12;i++) many.push('put p'+i+' ⭐ '+(15+20*(i%4))+' '+(20+30*Math.floor(i/4))+' 13');
many.push('say Light the sky!');
for(let i=0;i<12;i++) many.push('on tap p'+i+' if p'+i+'.x < 100 -> shift p'+i+' 1 0; score 1');
many.push('on swipe p0 up if score = 999 -> win');
assert.match(api.inspect(many.join('\n'),false).error,/winning route/);
assert.match(api.inspect(example.replace('on tap bloom','on tap missing'),false).error,/Line 6/);
console.log('PASS '+generated+' newly authored puzzles, '+generated+' impossible variants, '+inputs+' winning-path events and a bounded search');

// The flower is now an invented lantern, drawn by the author in layers.
// Child interactions still use its stable actor id. Its drawing disappears
// only when that object changes into a honey pot.
const drawing=[
  'draw bloom poly 6150A5 18 46 50 6 82 46',
  'draw bloom rect ECF3FF 24 45 52 38',
  'draw bloom oval FcCA22 50 56 13 15'
].join('\n');
const painted=example.replace('var pollen',drawing+'\nvar pollen');
const startArt=api.start(painted,false);
assert.ok(startArt);
assert.ok(!('art' in startArt.actors[0]));
assert.deepEqual(startArt.actors[1].art,[
  {kind:'poly',color:'6150A5',points:[18,46,50,6,82,46]},
  {kind:'rect',color:'ECF3FF',points:[24,45,52,38]},
  {kind:'oval',color:'FCCA22',points:[50,56,13,15]}
]);
assert.ok(Object.isFrozen(startArt.actors[1].art));
assert.ok(Object.isFrozen(startArt.actors[1].art[0]));
assert.ok(Object.isFrozen(startArt.actors[1].art[0].points));
const validCopy=structuredClone(startArt);
const artTurn=api.act(painted,validCopy,tap('bloom'));
assert.deepEqual(artTurn.actors[1].art,startArt.actors[1].art);
assert.equal(artTurn.actors[1].fx,'pulse');
validCopy.actors[1].art[0].points[0]=99;
assert.equal(artTurn.actors[1].art[0].points[0],18);
assert.equal(api.act(painted,validCopy,tap('bloom')),null);
const artWin=api.act(painted,artTurn,drop('bee','bloom'));
assert.ok(artWin.won);
assert.equal(artWin.score,3);
assert.ok(!('art' in artWin.actors[1]));
assert.ok('art' in artTurn.actors[1]);
assert.equal(artWin.actors[1].icon,'🍯');
const bookArt=book+'\ndraw sun oval ffffa0 50 50 50 50';
assert.equal(api.start(bookArt,true).actors[0].art.length,1);
assert.equal(json(client.start(painted,false)),json(startArt));
assert.equal(json(client.act(painted,startArt,tap('bloom'))),json(artTurn));

const invalidShapes=[
  'draw sun oval 12345 50 50 12 7',
  'draw sun oval #123456 50 50 12 7',
  'draw sun oval red 50 50 12 7',
  'draw sun oval url(foo) 50 50 12 7',
  'draw sun oval ABC123 50 50 12 7 1',
  'draw sun oval ABC123 50 50 12',
  'draw sun oval ABC123 50 -1 12 7',
  'draw sun oval ABC123 50 50 12 0',
  'draw sun oval ABC123 50 50 0 1',
  'draw sun oval ABC123 50 50 51 3',
  'draw sun oval ABC123 31 64 6 37',
  'draw sun oval ABC123 30 20 31 2',
  'draw sun rect ABC123 20 10 0 3',
  'draw sun rect ABC123 30 20 7 0',
  'draw sun rect ABC123 0 0 101 6',
  'draw sun rect ABC123 30 30 6 71',
  'draw sun rect ABC123 0 22 3.5 10',
  'draw sun poly ABC123 0 0 3 3',
  'draw sun poly ABC123 0 0 3 3 0 0',
  'draw sun poly ABC123 0 0 3 3 6 6',
  'draw sun poly ABC123 0 0 0 3 3 0 0',
  'draw sun poly ABC123 0 0 -1 3 3 0',
  'draw sun poly ABC123 0 0 3 3 6 0 0 0',
  'draw sun poly ABC123 0 0 0 1 1 2 2 4 4 6 6 8 8 9 10 0 3 0',
  'draw sun line ABC123 0 0 12 7',
  'draw sun image ABC123 0 0 12 7',
  'draw hidden rect ABC123 0 0 12 7',
  'draw sun rect ABC123 0 0 12 7; on tap sun -> win',
  'draw constructor poly ABC123 0 0 1 1 2 0'
];
for (const shape of invalidShapes) {
  assert.equal(api.start(book+'\n'+shape,true),null,shape);
  assert.equal(api.start(example.replace('say Tap',shape.replace('draw sun','draw bee')+'\nsay Tap'),false),null,shape);
}
assert.equal(api.start(bookArt+'\nput more 🐝 24 27 23',true),null);
assert.equal(api.start(example.replace('say Tap',drawing+'\nsay Tap'),false),null);
assert.equal(api.start(example+'\n'+drawing,false),null);
assert.equal(api.start(example.replace('score 2','draw bee oval ABC123 30 20 1 4'),false),null);
const firstLayer='\ndraw sun rect 123FFF 0 0 100 100';
const secondLayer='\ndraw fox poly 00CDEF 0 0 70 0 100 20 100 50 80 70 50 90 20 70 0 40';
const full=book+firstLayer.repeat(24)+secondLayer.repeat(24);
const loaded=api.start(full,true);
assert.equal(loaded.actors[0].art.length,24);
assert.equal(loaded.actors[2].art.length,24);
assert.equal(api.start(book+firstLayer.repeat(25),true),null);
assert.equal(api.start(full+'\ndraw cloud rect 122FFF 20 30 5 5',true),null);
assert.equal(api.start(full,false),null);
for (const art of [
    [],null,{},new Array(25).fill(startArt.actors[1].art[0]),
    ...[{kind:'image'},{color:'#000000'},{points:[0,0,0,1,1,1]},{points:[NaN]}, {href:'https://example.com'}]
      .map(shape=>[{...startArt.actors[1].art[0],...shape},...startArt.actors[1].art.slice(1)])
]) {
  const forged=structuredClone(startArt);
  forged.actors[1].art=art;
  assert.equal(api.events(painted,forged),null);
  assert.equal(api.act(painted,forged,tap('bloom')),null);
  assert.equal(api.hint(painted,forged),null);
}
const layered=shell.replace('say Grow',firstLayer.repeat(24)+'\n'+secondLayer.replace('fox','seed').repeat(24)+'\nsay Grow')+
  'on tap seed if score >= 999 -> score -999; shift seed -14 10; swap seed sun; win\non tap seed -> score 600; size seed 30; fx seed drift';
const firstFrame=api.start(layered,false);
assert.ok(firstFrame);
let currentFrame=firstFrame;
for (const expected of [600,999,0]) {
  currentFrame=api.act(layered,currentFrame,api.hint(layered,currentFrame));
  assert.ok(currentFrame);
  assert.equal(currentFrame.score,expected);
  assert.deepEqual(currentFrame.actors[0].art,firstFrame.actors[0].art);
  assert.deepEqual(currentFrame.actors[1].art,firstFrame.actors[1].art);
}
assert.equal(currentFrame.won,true);
assert.equal(currentFrame.actors[0].x,firstFrame.actors[1].x);
assert.equal(currentFrame.actors[0].fx,'drift');
assert.equal(firstFrame.actors[0].fx,'still');
assert.equal(firstFrame.score,0);
assert.ok(api.instructions.includes('draw id oval'));
console.log('PASS original vector art, 48 ordered layers, 29 invalid shapes, immutable device rounds, score bounds and icon changes');

// Coloring actions target a particular actor and a 1-based draw layer.
// A localized palette survives JSON round trips without accepting new art.
const coloring = [
  'scene 232250 FDF5EB',
  'put house 🏠 45 45 38',
  'put brush 🖌️ 12 80 15',
  'put moon 🌙 85 15 24',
  'draw house rect FFFFFF 16 35 68 60',
  'draw moon oval FDE619 50 50 36 36',
  'draw house poly CCCCCD 2 35 50 5 98 35',
  'draw house oval 5658A4 50 56 12 12',
  'var step 0',
  'say Carry the brush to the house.',
  'on drop brush house if step = 0 -> paint house 1 fe907B; paint house 3 0DC5E4; set step 1; say Tap the moon!',
  'on tap moon if step = 1 -> paint moon 1 F29710; sky F6ADBC; ground 1FCBA2; set step 2',
  'on tap house if step = 2 -> paint house 2 A289FA; paint house 1 AA2F3B; paint house 2 9A27ED; set step 3',
  'on swipe brush left if step = 3 -> paint house 3 5658a4; set step 4',
  'on tap house if step = 4 -> icon house 🏰; set step 5',
  'on tap brush if step = 5 -> paint house 1 FE907B; say Done!; win'
].join('\n');
const paper = api.start(coloring,false);
assert.ok(paper,api.inspect(coloring,false).error);
const houseColors = s => s.actors[0].art?.map(part=>part.color);
const paletteSteps = [
  [drop('brush','house'), ['FE907B','CCCCCD','0DC5E4']],
  [tap('moon'), ['FE907B','CCCCCD','0DC5E4']],
  [tap('house'), ['AA2F3B','9A27ED','0DC5E4']],
  [swipe('brush','left'), ['AA2F3B','9A27ED','5658A4']],
  [tap('house'), undefined],
  [tap('brush'), undefined]
];
const paintings = [paper];
for (const [event,colors] of paletteSteps) {
  const before=paintings.at(-1), copy=JSON.parse(json(before));
  assert.deepEqual(api.hint(coloring,copy),event);
  assert.deepEqual(api.events(coloring,copy),{events:[event]});
  const next=api.act(coloring,copy,event);
  assert.deepEqual(copy,before,'the input is immutable even when its art came through a bridge');
  assert.equal(json(client.act(coloring,copy,event)),json(next));
  assert.deepEqual(houseColors(next),colors);
  if (colors) {
    assert.ok(Object.isFrozen(next.actors[0].art));
    for (const part of next.actors[0].art) {
      assert.ok(Object.isFrozen(part) && Object.isFrozen(part.points));
    }
    copy.actors[0].art[1].points[1]=99;
    copy.actors[0].art[1].color='111111';
    assert.equal(next.actors[0].art[1].points[1],35);
    assert.deepEqual(houseColors(next),colors);
  } else {
    assert.equal(next.actors[0].icon,'🏰');
    assert.ok(!('art' in next.actors[0]),'paint cannot resurrect a drawing after icon replacement');
  }
  paintings.push(next);
}
assert.equal(paintings.at(-1).won,true);
assert.equal(paintings[2].actors[2].art[0].color,'F29710');
assert.deepEqual(houseColors(paper),['FFFFFF','CCCCCD','5658A4']);
assert.deepEqual(api.start(coloring,false),paper);
assert.deepEqual(api.act(coloring,paintings[1],tap('moon')),paintings[2]);
assert.deepEqual(api.events(coloring,structuredClone(paintings.at(-1))),{events:[]});
for (const corrupt of [
  s=>s.actors[0].art[0].color='120006',
  s=>s.actors[0].art[0].color='CCCCCD',
  s=>s.actors[0].art[0].color='9A27ED',
  s=>s.actors[0].art[0].color='F29710',
  s=>s.actors[0].art[0].color='232250',
  s=>s.actors[0].art[0].color='#FFFFFF',
  s=>s.actors[0].art[0].color=['FFFFFF'],
  s=>s.actors[0].art[0].color='constructor',
  s=>s.actors[0].art[0].kind='oval',
  s=>s.actors[0].art[0].points[0]=7,
  s=>s.actors[0].icon='🏰',
  s=>delete s.actors[2].art,
  s=>s.sky='FEDCBA',
  s=>s.ground='F6ADBC'
]) {
  const s=structuredClone(paintings[1]);
  corrupt(s);
  assert.equal(api.events(coloring,s),null);
  assert.equal(api.hint(coloring,s),null);
  assert.equal(api.act(coloring,s,tap('moon')),null);
}
for (const bad of ['paint','paint house','paint house 1','paint house 1 FE907B extra',
  'paint house 0 FE907B','paint house 4 FE907B','paint house -1 FE907B',
  'paint house 1.5 FE907B','paint house step FE907B','paint nowhere 1 FE907B',
  'paint brush 1 FE907B','paint house 1 FF0','paint house 1 #FE907B',
  'paint house 1 FFFFFG','paint house 1 url(x)','paint house 1 FFFFFFFF']) {
  const source=coloring.replace('paint house 1 fe907B',bad);
  assert.equal(api.start(source,false),null,bad);
  assert.match(api.inspect(source,false).error,/Line 11/);
}
const edgePaint=layered.replace('size seed 30','paint seed 24 AAC030');
const edgeFrame=api.act(edgePaint,api.start(edgePaint,false),tap('seed'));
const edgeLayers=edgeFrame.actors.find(a=>a.id==='seed').art;
assert.equal(edgeLayers[23].color,'AAC030');
assert.notEqual(edgeLayers[22].color,'AAC030');
assert.equal(api.start(edgePaint.replace('paint seed 24','paint seed 25'),false),null);
assert.equal(api.start(bookArt+'\npaint sun 1 ABCDEF',true),null);
assert.ok(api.instructions.includes('paint id'));
console.log('PASS per-layer coloring, frozen geometry, bridge replay, icon replacement and palette validation');

// A winning route from the start does not prevent traps after a detour.
// Legacy shelf playback stays valid. Preflight only judges new drafts.
{
  const stuck = example+'\non tap bee -> set pollen 2; hide bloom';
  assert.ok(api.start(stuck,false));
  const r=api.playability(stuck);
  assert.equal(r.status,'trapped');
  assert.ok(r.trapped>0);
  assert.deepEqual(r.path,[tap('bee')]);
  assert.equal(api.playability(example).status,'clear');
  assert.equal(api.playability(stuck+'\non tap bloom -> set pollen 0').status,'trapped');
  const reset=stuck+'\non swipe bee left if pollen = 2 -> set pollen 0; show bloom';
  assert.equal(api.playability(reset).status,'clear');
  const branching=example.replace('var pollen 0','var pollen 0\nvar many 0\nvar other 0')+
    '\non tap bee if many <= 99 -> add many 1\non swipe bee left if other <= 99 -> add other 1';
  assert.equal(api.playability(branching).status,'partial');
  assert.equal(api.playability('invalid').status,'invalid');
  console.log('PASS recovery checks, nonwinning loops, reversible mistakes and bounded partial results');
}
