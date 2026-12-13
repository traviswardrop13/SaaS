// Run from the Swift source root with the matching web checkout beside it.
// node tests/imagine-book.cjs [web checkout]
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const base = path.join(path.resolve(process.argv[2] || require('./studio-web.cjs')), 'public');
const author = require(path.join(base,'studio-original.js'));
const scene = require(path.join(base,'studio-script.js'));
const catalog = require(path.join(base,'studio-catalog.json'));
const book = require('../Review/imagine-book.js');
const art = require('../Review/imagine-art.js');
const sounds = Object.keys(catalog.words);
const plots = ['rescue','race','party','mystery'];
const settings = ['space','ocean','forest','city','sunset','snow','castle','farm','volcano','sky'];
const id = '98765432-1234-1234-1234-1234567890ab';
const browser = {window:{}};
for(const name of ['art','book']) vm.runInNewContext(fs.readFileSync(path.join(__dirname,'../Review/imagine-'+name+'.js'),'utf8'),browser);
const brief = sound=>({idea:'A new adventure with a dragon',kind:'book',sound,length:4});
const example = {hero:'trex',friend:'robot',object:'cupcake',plot:'mystery',setting:'space',color:'F27648'};
const sampleWords = author.words(brief('R'),catalog);
const m = book.create(example,sampleWords);
assert.deepEqual(m,book.create(example,sampleWords.slice(0,4)));
assert.deepEqual(m,JSON.parse(JSON.stringify(browser.window.SonaImagineBook.create(example,sampleWords))));
for(const [k,v] of Object.entries({hero:'astronaut',friend:'trex',object:'dragon',setting:'ocean',plot:'rescue',color:'3390F2'})){
  const updated = {...example,[k]:v};
  if(k==='friend') updated.hero='shark';
  const revised = book.create(updated,sampleWords);
  assert.notEqual(revised.pages[0].script,m.pages[0].script,k+' had no visual effect');
  if(k!=='color')assert.notDeepEqual(revised.pages.map(x=>x.text),m.pages.map(x=>x.text),k+' had no story effect');
}
for(const k of ['hero','friend','object','plot','setting','color']){
  for(const value of ['__proto__','constructor','name@example.com','sky\nput fake 🐱 5 5 5 bob']){
    assert.throws(()=>book.create({...example,[k]:value},sampleWords));
  }
}
assert.throws(()=>book.create(example,['anything','can','go','here']));
assert.throws(()=>book.create(example,[...sampleWords.slice(0,5),'anything']));
assert.deepEqual(m,book.create({...example,idea:'name@example.com'},sampleWords));
let count=0, max=0, longest=0, longestSentence=0;
const cast = art.keys, signatures = new Set();
assert.equal(sounds.length,18);
for(const plot of plots) for(const [i,sound] of sounds.entries()) for(const [j,setting] of settings.entries()){
  const idx = i*settings.length+j;
  const plan={...example,hero:cast[(idx+1)%cast.length],friend:cast[(idx+7)%cast.length],object:cast[(idx+13)%cast.length],
    setting,plot,color:j%2?'945BCF':''};
  const b = brief(sound), words = author.words(b,catalog);
  const story=book.create(plan,words);
  assert.equal(story.pages.length,6);
  assert.notEqual(story.left,story.right);
  assert.notEqual(story.pages[2].text,story.pages[4].text);
  assert.notEqual(story.pages[3].text,story.pages[5].text);
  assert.equal(new Set(story.pages.map(x=>x.script)).size,6);
  signatures.add(story.pages.map(x=>x.text).join('|'));
  let total=0;
  for(const [n,page] of story.pages.entries()){
    const label=[plot,sound,setting,n,page.text].join(' ');
    assert.equal(page.text.toLowerCase().split(/[^a-z]+/).filter(w=>w===words[n]).length,1,label);
    assert.ok(!/undefined|\s\s|[{}]|\b(?:say|repeat|practice|try again|click)\b/i.test(page.text),label);
    assert.ok(page.text.length<=150,label);
    assert.ok(!/\b(?:a rain|a milk|a soup|a juice|a three|a zero|a paint|a think|a cheese)\b[.!?,]/i.test(page.text),label);
    assert.ok(page.script.length<=3200,label);
    const f=scene.start(page.script,true);
    assert.ok(f, label+' '+scene.inspect(page.script,true).error);
    const hero=f.actors.find(a=>a.id==='hero');
    assert.ok(hero && hero.visible && hero.art && hero.art.length>=4,label);
    for(const a of f.actors) assert.ok(Math.min(a.x*1.3,(100-a.x)*1.3,a.y,100-a.y)>=a.size/2-0.01,label+' '+a.id+' clipped');
    total+=page.script.length;
    longest=Math.max(longest,page.script.length);
    longestSentence=Math.max(longestSentence,page.text.length);
  }
  assert.ok(total<=16000);
  max=Math.max(max,total);
  const result=author.compile(b,story,catalog,id);
  assert.ok(result,[plot,sound,setting,story.title,JSON.stringify(story.pages.map(p=>p.text))].join(' '));
  assert.ok(author.read(result,catalog));
  assert.deepEqual(author.manuscript(result),story);
  count++;
}
assert.equal(signatures.size,count);
// Worst-case cast for the 48-layer cap, plus names that might intercept the
// highlighted cue if the speaker is practicing shark, fire, ball or pizza.
const heavy=cast.slice().sort((a,b)=>art.draw(b,'hero',50,50,20).length-art.draw(a,'hero',50,50,20).length);
for(const plot of plots)for(const [sound,hero] of [...sounds.map(x=>[x,heavy[0]]),['SH','shark'],['F','fireengine'],['B','soccer'],['P','pizza']]){
  const [friend,object]=heavy.filter(k=>k!==hero);
  const b=brief(sound),words=author.words(b,catalog);
  const story=book.create({...example,hero,friend,object,plot},words);
  story.pages.forEach((p,i)=>assert.equal(p.text.toLowerCase().split(/[^a-z]+/).filter(w=>w===words[i]).length,1,p.text));
  assert.ok(author.compile(b,story,catalog,id),[hero,friend,object,sound,plot]);
}
console.log('PASS',count,'books,',2*count,'routes,',count*6,'illustrations,',sounds.length,'sound sets');
console.log('Peak script lengths',longest,'per page,',max,'per book. Longest page text',longestSentence);
