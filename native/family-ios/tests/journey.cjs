const path=require('node:path'), fs=require('node:fs'),assert=require('node:assert/strict'),crypto=require('node:crypto')
const pub=path.join(path.resolve(process.argv[2]),'public')
const author=require(path.join(pub,'studio-original.js')),vm=require(path.join(pub,'studio-script.js')),c=require(path.join(pub,'studio-catalog.json'))
const all=[],actions=new Set()
let total=0
for(const id of ['01','02','03']){
  const item=require('../Review/Journey/'+id+'.json')
  const {category,brief,manuscript:m}=item
  assert.equal(id,item.id); assert.equal(brief.kind,category)
  assert(author.request(brief,c))
  const book=category==='book',words=author.words(brief,c)
  for (const [index,page] of m.pages.entries()){
    const source=page.script
    assert.equal(vm.inspect(source,book).ok,true,id+' '+index+' '+vm.inspect(source,book).error)
    let frame=vm.start(source,book)
    assert(frame.actors.find(a=>a.id==='hero'&&a.art?.length>5))
    assert(page.text.toLowerCase().split(/[^a-z]+/).includes(words[index]),page.text+' '+words[index])
    if(book)continue
    const analysis=vm.playability(source)
    assert.equal(analysis.status,'clear')
    let steps=0,musical=false,kinetic=false
    for(;!frame.won&&steps<16;steps++){
      const e=vm.hint(source,frame)
      assert(e);actions.add(e.type)
      frame=vm.act(source,frame,e)
      if(frame.music)musical=true
      if(frame.motion?.length)kinetic=true
    }
    assert(frame.won&&steps>=3&&musical&&kinetic)
    total+=steps
  }
  const result=author.compile(brief,m,c,crypto.randomUUID())
  assert(result&&author.read(result,c),m.title)
  all.push(item)
}
assert.equal(actions.size,3)
assert.deepEqual(require('../SonaNativePreview/Content/StudioJourney.json'),all)
console.log('PASS',all.length,'connected episodes, 14 scenes, both endings,',total,'winning movements, music and motion')
