// This is an adult, offline authoring surface. Only a validated portable
// project crosses into the player or the explicit save and export flows.
imagine=(()=>{
  const engine=window.SonaImagine, artwork=window.SonaImagineArt;
  engine.configure(catalog);
  const section=$('imagine'), idea=$('ip-idea'), send=$('ip-send'), sound=$('ip-sound');
  const nav=$('ip-nav'), back=$('ip-return'), brand=document.querySelector('.brand');
  const actions=document.querySelector('.top .actions');
  const starters=[
    ['trex','Space race','My kid loves dinosaurs and race cars. Make a space game.'],
    ['whale','Sea mystery','Write a mystery book about a whale and an octopus in the ocean.'],
    ['puppy','Puppy paints','Make a coloring game with a puppy and a kitten in the forest.']
  ];
  const labels={trex:'dinosaur',racecar:'race car',fireengine:'fire engine',soccer:'soccer ball',lightning:'lightning sprite'};
  const revisions=[];
  let cursor=-1,fromChat=false;
  const current=()=>revisions[cursor];
  const keyText=s=>'/'+s.toLowerCase()+'/';
  const drawing=new Map();
  function face(key){
    if(!drawing.has(key)){
      const program=['scene 224466 665599',...artwork.draw(key,'hero',50,50,30)].join('\n');
      const art=figure(SonaScript.start(program,true).actors[0]);
      art.setAttribute('aria-hidden','true');drawing.set(key,art);
    }
    return drawing.get(key).cloneNode(true);
  }
  function place(key,id){
    const pic=face(key);
    pic.setAttribute('width','100');pic.setAttribute('height','100');
    $(id).append(...pic.children);
  }
  function button(label,action){
    const b=make('button','',label);b.onclick=action;return b;
  }
  let seed=1719;
  function random(){seed=seed*16807%2147483647;return seed/2147483647;}
  for(let i=0;i<145;i++){
    const dot=document.createElementNS(svgNS,'circle');
    dot.setAttribute('cx',random()*630);dot.setAttribute('cy',random()*450);
    dot.setAttribute('r',random()*1.9+.4);dot.setAttribute('fill','#fff6dd');
    dot.setAttribute('opacity',random()*.7+.26);$('ip-stars').append(dot);
  }
  place('trex','ip-dino');place('robot','ip-copilot');
  $('ip-journey').prepend(glyph('baystar'));
  for(const [key,label,prompt] of starters){
    const b=button(label,()=>build(prompt));b.prepend(face(key));b.title=prompt;
    $('ip-starters').append(b);
  }
  for(const k of Object.keys(catalog.words).sort())sound.add(new Option(keyText(k),k));
  sound.value='R';
  function controls(){
    send.disabled=!idea.value.trim();
    send.replaceChildren(current()?'Update':'Make it',glyph('arrow'));
    $('ip-selected').textContent='Sound '+keyText(sound.value);
  }
  sound.onchange=()=>{
    controls();
    if(current()&&current().plan.sound!==sound.value)build('Practice '+sound.value,true);
  };
  function warn(note=''){
    $('ip-warning').hidden=!note;
    $('ip-warning').textContent=note;
  }
  idea.oninput=()=>{warn();controls();};
  idea.onkeydown=e=>{
    if(!e.isComposing&&e.key==='Enter'&&!e.shiftKey&&!e.repeat){
      e.preventDefault();if(!send.disabled)build(idea.value.trim());
    }
  };
  send.onclick=()=>build(idea.value.trim());
  function insert(text){
    $('ip-guide').close();
    warn();idea.value=text.slice(0,600);controls();idea.focus();
    idea.setSelectionRange(idea.value.length,idea.value.length);
  }
  $('ip-help').onclick=()=>{$('ip-guide').showModal();$('ip-guide').scrollTop=0;};
  $('ip-close').onclick=()=>$('ip-guide').close();
  for(const k of artwork.keys){
    const word=labels[k]||k;
    const b=button(word,()=>{
      const prefix=idea.value.trim();
      insert(prefix?prefix+' '+word:current()?'Make the hero '+(/^[aeio]/.test(word)?'an ':'a ')+word:word);
    });
    b.prepend(face(k));$('ip-cast').append(b);
  }
  for(const word of ['A dinosaur game in space','An underwater rescue book','Make the hero purple',
    'Make round 2 a swipe','Put them on a farm','Add a robot','Turn it into a coloring game',
    'Make it easier','Turn it into a mystery book','Music off']){
    $('ip-examples').append(button(word,()=>insert(word)));
  }
  function build(message,preserve=false){
    const fallback='This idea needs another pass. Try a favorite from the guide.';
    const failure=note=>{
      if(current())sound.value=current().plan.sound;
      warn(note||fallback);controls();
      $('ip-warning').scrollIntoView({block:'nearest'});
    };
    let reply;
    try{
      reply=engine.reply(message,current()?.plan||null,sound.value);
      if(!reply?.ok)return failure(reply?.note);
      const checked=parseProject(JSON.stringify(reply.project));
      if(!checked)return failure();
      reply.activity=checked.activity;
    }catch(_){return failure();}
    if(!preserve)idea.value='';
    // A single-round change opens directly on its new scene. Whole-game
    // changes and sound switches start with the first prompt.
    const prior=current()?.plan;
    const changed=reply.plan.actions.map((move,i)=>move===prior?.actions[i] ? -1 : i).filter(i=>i!==-1);
    const selected=prior?.kind==='game'&&reply.plan.kind==='game'&&changed.length===1?changed[0]:0;
    // The transcript and plan never enter the project or its creator brief.
    revisions.splice(cursor+1);
    revisions.push({...reply,message,selected,player:null});
    if(revisions.length>12)revisions.shift();
    cursor=revisions.length-1;
    showRevision();
    if(innerWidth<=820){idea.blur();$('ip-name').focus({preventScroll:true});window.scrollTo(0,0);}
  }
  function displayScene(n){
    const item=current(),a=item.activity,book=a.kind==='book';
    const list=a.steps.concat(a.fork?.alternate||[]);
    item.selected=n;
    $('ip-play').replaceChildren(glyph(book?'book':'play'),book?'Read the book':n?'Play round '+(n+1):'Play the game');
    $('ip-move').hidden=book;
    if(!book){
      const move=item.plan.actions[n]==='swipe'?'tap':'swipe';
      const prompt='Make round '+(n+1)+' a '+move;
      $('ip-move').replaceChildren(glyph(move==='tap'?'hand':'swipe'),prompt);
      $('ip-move').onclick=()=>build(prompt,true);
    }
    $('ip-board').replaceChildren();
    route.still($('ip-board'),list[n],book,null,n);
    $('ip-lines').textContent=list[n].text;
    for(const [i,node] of Array.from($('ip-scenes').children).entries())node.setAttribute('aria-pressed',String(n===i));
  }
  function renderResult(){
    const entry=current(),a=entry.activity,isBook=a.kind==='book';
    const list=a.steps.concat(a.fork?.alternate||[]);
    $('ip-name').textContent=a.title;
    $('ip-meta').replaceChildren(glyph(isBook?'book':'game'),entry.summary);
    $('ip-scenes').replaceChildren(...list.map((s,n)=>{
      const page=isBook&&n>=2?String(n>=4?n-1:n+1)+(n>=4?'B':'A'):String(n+1);
      const b=button(page,()=>displayScene(n));
      b.setAttribute('aria-label',isBook?'Page '+page:'Round '+page);
      return b;
    }));
    $('ip-pin').disabled=!route.hasRoom();
    $('ip-pin').title=route.hasRoom()?'Add this version to the current journey':'Remove a chapter to make room';
    displayScene(entry.selected);
  }
  function showRevision(){
    warn();
    const entry=current();
    const ready=!!entry;
    section.setAttribute('aria-labelledby',ready?'ip-name':'ip-title');
    section.classList.toggle('ip-built',ready);
    $('ip-result').hidden=$('ip-thread').hidden=$('ip-next').hidden=!ready;
    $('ip-intro').hidden=$('ip-art').hidden=$('ip-start').hidden=ready;
    idea.placeholder=ready?'What would you like to change?':'My kid loves dinosaurs and race cars. Make a game in space.';
    idea.setAttribute('aria-label',ready?'Describe your changes':'Describe a game or story');
    if(!ready){
      $('ip-talk').replaceChildren();$('ip-board').replaceChildren();controls();return;
    }
    sound.value=entry.plan.sound;
    $('ip-history').disabled=revisions.length<=1;
    $('ip-undo').disabled=cursor<=0;
    $('ip-redo').disabled=cursor>=revisions.length-1;
    const log=$('ip-talk');
    log.replaceChildren();
    for(const r of revisions.slice(Math.max(0,cursor-1),cursor+1)){
      const line=make('div','ip-reply');
      const avatar=make('div','ip-face');
      avatar.append(face(r.plan.hero));line.append(avatar,make('p','',r.note));
      log.append(make('p','ip-request',r.message),line);
    }
    const plan=entry.plan;
    const suggestions=[
      plan.kind==='game'?'Turn it into a mystery book':'Turn it into a game',
      plan.kind==='book'?(plan.plot==='party'?'Make it a rescue story':'Make it a party story'):
        (plan.difficulty===1?'Make it harder':'Make it easier'),
      plan.setting==='ocean'?'Take them to space':'Put them underwater',
      plan.color==='9B65EC'?'Make the hero green':'Make the hero purple'
    ];
    $('ip-next').replaceChildren(...suggestions.map(t=>button(t,()=>build(t,true))));
    controls();renderResult();log.scrollTop=log.scrollHeight;
  }
  const transcript=$('ip-talk');
  window.addEventListener('resize',()=>{transcript.scrollTop=transcript.scrollHeight;});
  $('ip-history').onclick=()=>{
    const list=$('ip-versions');
    list.replaceChildren();
    for(let i=revisions.length-1;i>=0;i--){
      const draft=revisions[i],item=button('',()=>{
        $('ip-timeline').close();cursor=i;showRevision();
        if(innerWidth<=820)window.scrollTo(0,0);
      });
      const text=make('div');
      text.append(make('strong','',draft.activity.title),make('span','',draft.message));
      item.append(face(draft.plan.hero),text);
      if(cursor===i){
        item.setAttribute('aria-current','true');
        item.append(glyph('check'));
      }
      list.append(item);
    }
    $('ip-timeline').showModal();
    $('ip-timeline').scrollTop=0;
  };
  $('ip-done').onclick=()=>$('ip-timeline').close();
  function travel(n){
    cursor+=n;showRevision();
  }
  $('ip-undo').onclick=()=>travel(-1);
  $('ip-redo').onclick=()=>travel(1);
  $('ip-new').onclick=()=>$('ip-fresh').showModal();
  $('ip-cancel').onclick=()=>$('ip-fresh').close();
  $('ip-confirm').onclick=()=>{
    $('ip-fresh').close();$('ip-versions').replaceChildren();
    revisions.length=0;cursor=-1;idea.value='';
    showRevision();$('ip-title').focus({preventScroll:true});window.scrollTo(0,0);
  };
  function launch(pin){
    const r=current();
    // If an external scene edit or a save replaced a project on the shelf,
    // keep its edits safe. A chat version always opens its own program.
    if(r.player===null||!projects[r.player]||activities[r.player]!==originals[r.player]){
      const parsed=parseProject(JSON.stringify(r.project));
      if(!parsed)return warn('This version could not open. Try undoing the last change.');
      r.player=addProject(parsed);
    }
    if(!pin&&r.selected&&r.plan.kind==='game'){
      if(index===r.player)state=null;
      saved[r.player]={page:r.selected,alt:false,undo:[]};
    }
    showPersonalCopy(r.player);choose(r.player);
    if(pin)fileDialog(r.player,'pin');
  }
  $('ip-play').onclick=()=>launch(false);
  $('ip-pin').onclick=()=>launch(true);
  $('ip-export').onclick=()=>{
    const a=current().activity;
    const name=a.title.replace(/[^a-z]+/gi,'-').replace(/^-|-$/g,'')||'Sona';
    saveFile(name+'.json',JSON.stringify(portable(a),null,2),'application/json');
  };
  function leave(){
    section.hidden=nav.hidden=true;
    back.hidden=actions.hidden=false;
    fromChat=false;
  }
  function home(){
    route.leave();clearGesture();
    $('studio').hidden=$('shelf').hidden=actions.hidden=back.hidden=true;
    section.hidden=nav.hidden=false;
    delete document.body.dataset.medium;
    document.body.classList.remove('collection-game');
    document.title='Sona · Create a game or book';
    showRevision();
    $(current()?'ip-name':'ip-title').focus({preventScroll:true});
    window.scrollTo(0,0);
  }
  function enterPlayer(i){
    fromChat=!route.active()&&i===current()?.player;
    if(fromChat)$('shelf-link').replaceChildren(glyph('back'),'Back to chat');
  }
  const logo=brand.querySelector('img').cloneNode();
  back.append(logo,'Creator');back.title='Back to creator';
  brand.after(back);actions.after(nav);
  $('ip-journey').onclick=()=>route.home();
  $('ip-shelf').onclick=()=>{returnY=0;shelf();};
  back.onclick=home;
  return {home,leave,enterPlayer,inPlayer:()=>fromChat};
})();
