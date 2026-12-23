// This preview has two optional, browser-local play trails. No account, charge,
// microphone, generated activity request or progress write to Sona is involved.
route=(()=>{
  const key='sona.journey.v1.lantern';
  const minChapters=episodes.length,maximum=18;
  const starterIDs=episodes.map(e=>'bay-'+e.id);
  const blank=key=>({key,position:0,complete:false,right:false,ending:null,role:'hero'});
  const fresh=()=>({chapters:starterIDs.map(blank),other:[],custom:false,image:'',at:null,otherAt:null});
  const worldTitle=()=>memory.custom?'My world':'Lantern Bay';
  let memory=fresh(),stored=null,damaged=null,live=null,launching=null,loadProblem='',artVersion=0;
  const identity=p=>!p||p.demo?null:p.episode?'bay-'+p.id:p.key||(p.category?'shelf-'+p.id:p.slug?'feat-'+p.slug:null);
  const locate=k=>projects.findIndex(p=>identity(p)===k);
  const rowFor=k=>memory.chapters.find(row=>row.key===k);
  const pinned=i=>rowFor(identity(projects[i]));
  const active=()=>!!live&&live.key===identity(projects[index]);
  const rolesFor=i=>{
    const p=projects[i],a=activities[i];
    if(p.episode)return ['hero'];
    const ids=new Set();
    for(const s of a.steps.concat(a.fork?.alternate||[])){
      for(const match of s.script.matchAll(/^\s*put\s+([a-z][a-z0-9_]*)\s+/gm))ids.add(match[1]);
    }
    return [...ids];
  };
  function load(){
    try{
      stored=localStorage.getItem(key);
      if(!stored)return;
      if(stored.length>1800000)throw Error();
      const m=JSON.parse(stored);
      if(!fields(m,['chapters','other','custom','image','at','otherAt'])||typeof m.custom!=='boolean'||
         ![m.chapters,m.other].every(group=>Array.isArray(group)&&group.length<=maximum)||
         ![m.at,m.otherAt].every(name=>name===null||typeof name==='string')||typeof m.image!=='string'||
         (m.image&&!/^data:image\/png;base64,iVBORw0KGgo[A-Za-z0-9+/]+=*$/.test(m.image)))throw Error();
      if(m.image){
        // Only the 512-pixel, metadata-free drawing canvas format is read.
        const b=atob(m.image.split(',')[1].slice(0,32));
        const header=new DataView(Uint8Array.from(b,c=>c.charCodeAt(0)).buffer);
        if(header.getUint32(16)!==512||header.getUint32(20)!==512)throw Error();
      }
      for(const [group,custom] of [['chapters',m.custom],['other',!m.custom]]){
        const seen=new Set();
        m[group]=m[group].filter((r,n)=>{
          if(!fields(r,['key','position','complete','right','ending','role'])||
             typeof r.key!=='string'||seen.has(r.key)||(!custom&&n<minChapters&&r.key!==starterIDs[n])||
             ((custom||n>=minChapters)&&starterIDs.includes(r.key)))throw Error();
          seen.add(r.key);
          const i=locate(r.key);
          if(i===-1){loadProblem='A saved chapter is unavailable. Other projects are still here.';return false;}
          if(!readyProject(i))return false;
          if(!Number.isInteger(r.position)||r.position<0||r.position>=activities[i].steps.length||
             typeof r.complete!=='boolean'||typeof r.right!=='boolean'||![null,false,true].includes(r.ending)||
             typeof r.role!=='string'||(r.role&&!rolesFor(i).includes(r.role)))throw Error();
          return true;
        });
        if(!custom&&m[group].length<minChapters)throw Error();
      }
      memory=m;
    }catch(e){
      loadProblem='Your journey could not be loaded. You can still play here in this tab.';
      damaged=stored;stored=null;
    }
  }
  function commit(force=false){
    if(stored===null&&!force)return true;
    try{
      if(localStorage.getItem(key)!==stored){
        loadProblem='A different copy is in this browser. Reload before saving progress.';return false;
      }
      const raw=JSON.stringify(memory);
      localStorage.setItem(key,raw);
      if(localStorage.getItem(key)!==raw)throw Error();
      stored=raw;loadProblem='';return true;
    }catch(e){
      loadProblem='This browser could not save your changes. They are still here in this tab.';return false;
    }
  }
  function prune(){
    let changed=false;
    for(const [group,focus] of [['chapters','at'],['other','otherAt']]){
      const rows=memory[group].filter(r=>locate(r.key)>=0);
      if(rows.length!==memory[group].length){
        memory[group]=rows;if(!rows.some(row=>row.key===memory[focus]))memory[focus]=null;
        changed=true;
      }
    }
    if(changed)commit();
  }
  function button(label,icon,action,style=''){
    const b=make('button',style,label);
    if(icon)b.prepend(glyph(icon));
    b.onclick=action;return b;
  }
  function message(value){
    $('j-notice').textContent=loadProblem||value||'';
    $('j-notice').classList.toggle('error',!!loadProblem);
  }
  function showStorage(){
    $('js-explain').textContent=stored===null?
      'Save both maps, progress, choices, keepsakes and a small copy of your finished drawing in this browser. Anyone who uses it can see them. Check your artwork for personal details first.':
      'Changes to this journey save automatically in this browser. Erasing it clears the drawing and progress on both maps. Saved project files stay on the shelf.';
    $('confirm-save-journey').hidden=stored!==null;
    $('js-state').textContent=loadProblem;
    $('journey-save').showModal();
  }
  $('save-journey').onclick=showStorage;
  $('confirm-save-journey').onclick=()=>{
    if(!commit(true)){$('js-state').textContent=loadProblem;return;}
    $('journey-save').close();home('Saved here. Your next chapter and your drawing will be here when you return.');
  };
  $('reset-journey').onclick=()=>{
    if(!confirm('Erase your drawing and progress on both maps and start over? Saved projects will stay on the shelf.'))return;
    try{
      if(localStorage.getItem(key)!==(damaged??stored)){
        $('js-state').textContent='This journey changed in another tab. Reload before erasing it.';return;
      }
      localStorage.removeItem(key);
      if(localStorage.getItem(key)!==null)throw Error();
    }catch(e){
      if(stored!==null||damaged!==null){$('js-state').textContent='Could not confirm deletion. Try again with browser storage enabled.';return;}
    }
    for(const row of [...memory.chapters,...memory.other])saved[locate(row.key)]=null;
    stored=damaged=null;memory=fresh();loadProblem='';artVersion++;state=null;undo=[];
    $('paper').replaceChildren();$('objects').replaceChildren();
    $('journey-save').close();home('Journey erased. You can start fresh.');
  };
  document.querySelectorAll('[data-dismiss]').forEach(b=>b.onclick=()=>b.closest('dialog').close());
  window.addEventListener('storage',e=>{
    if(e.key===null||e.key===key){
      loadProblem='Your journey changed in another tab. Reload before saving changes.';
      message();
    }
  });
  function image(src){
    const img=make('img');img.alt='';img.draggable=false;img.src=src;return img;
  }
  function defaultHero(){
    const first=SonaScript.start(episodes[0].manuscript.pages[0].script,false);
    return figure(first.actors.find(a=>a.id==='hero'));
  }
  const paints=(a,item=live)=>!!(memory.image&&item&&a.id===item.role);
  const character=(a,item=live)=>paints(a,item)?image(memory.image):null;
  function still(target,scene,isBook,row,n){
    const start=SonaScript.start(scene.script,isBook);
    if(!start)return;
    landscape(target,start,isBook,false,n);
    for(const a of start.actors){
      if(!a.visible)continue;
      const node=make('span','actor'),inner=make('span','figure');
      node.style.left=a.x+'%';node.style.top=a.y+'%';node.style.height=a.size+'%';
      inner.append(character(a,row)||figure(a));node.append(inner);target.append(node);
    }
  }
  let seed=702;
  for(let n=0;n<87;n++){
    seed=seed*16807%2147483647;
    const star=make('i'),size=(n%3)+1;
    star.style.cssText='left:'+(seed%99)+'%;top:'+((seed>>8)%78)+'%;opacity:'+(.22+seed%49/100)+';width:'+size+'px;height:'+size+'px';
    document.querySelector('.j-sky').append(star);
  }
  const awards=['Beacon star','Song bubble','Chiming bell'];
  const chapterHint=[
    'Catch the stars and light the way',
    'Choose who will find the lost song',
    'Ring the bells and wake the bay'
  ];
  function card(item,n){
    const i=locate(item.key);
    const a=activities[i],isBook=a.kind==='book';
    const section=make('div','j-episode'+(item.complete?' done':item===upNext()?' next':''));
    const jump=button('',null,()=>open(item),'launch-episode');
    const cover=make('span','artwork');cover.id='j-cover-'+n;cover.setAttribute('aria-hidden','true');
    const position=item.complete?0:item.position;
    const s=isBook&&item.right&&position>=2?a.fork.alternate[position-2]:a.steps[position];
    still(cover,s,isBook,item,position);
    const tag=make('span','j-label',(item.complete?'✓  ':'')+(n+1)+'  ·  '+(item.complete?'Replay':position?'Continue':isBook?'Story':projectMedium(i)==='art'?'Coloring':'Game'));
    const info=make('span','j-episode-copy');
    const hint=item.position&&!item.complete?(isBook?'Page ':'Round ')+(item.position+1)+' of '+a.steps.length:
      item.complete&&isBook?'You chose “'+(item.ending?a.fork.right:a.fork.left)+'”':
      (!memory.custom&&chapterHint[n])||('/'+a.sound.toLowerCase()+'/  ·  '+a.steps.length+(isBook?' pages':' rounds'));
    info.append(make('strong','',a.title),make('span','',hint),glyph(item.complete?'restart':isBook?'book':'play'));
    jump.append(cover,tag,info);
    section.append(jump);
    if(memory.custom||n>=minChapters){
      section.append(button('Remove from journey','close',()=>{
        if(!confirm('Remove this chapter and its progress? Its project will stay on the shelf.'))return;
        memory.chapters.splice(n,1);
        if(memory.at===item.key)memory.at=null;
        commit();home('Chapter removed.');
      },'unpin'));
    }
    return section;
  }
  function upNext(){
    return rowFor(memory.at)||memory.chapters.find(r=>!r.complete)||memory.chapters[0];
  }
  function home(text=''){
    leave();clearGesture();prune();
    $('studio').hidden=$('sound').hidden=$('shelf').hidden=true;
    $('journey').hidden=$('shelf-link').hidden=$('import').hidden=false;
    document.title=worldTitle()+' · Sona Workshop';
    $('bay-name').textContent=worldTitle();
    $('journey').classList.toggle('personal',memory.custom);
    $('world-switch').replaceChildren(glyph('baystar'),memory.custom?'Lantern Bay':'My world');
    $('create').replaceChildren(glyph('plus'),'Build a game');
    $('create').onclick=()=>instant();
    document.body.classList.remove('collection-game');
    delete document.body.dataset.medium;
    for(const r of memory.chapters)if(!readyProject(locate(r.key))){message('An episode needs an updated program.');return;}
    const next=upNext(),list=memory.chapters,n=list.indexOf(next),count=list.filter(r=>r.complete).length;
    $('j-progress').textContent=!list.length?'Your own adventure':count===list.length?'All '+count+' chapters complete':'My journey   /   Chapter '+(n+1)+' of '+list.length;
    $('journey-invite').textContent=!next?'Build from your own rules, or add a game or book from your shelf.':memory.custom?
      (next.complete?'You finished your adventure! Replay it or add another chapter.':'Ready for “'+projectTitle(locate(next.key))+'”?'):next.complete?
      'The bay has its song again. Play a favorite chapter, or make up the next adventure.':
      n===0?'Help Lumi find a missing song. Bring your own drawing to play the lead.':
      n===1?'The lighthouse is shining. Dive below the waves or fly above the clouds to find the lost song.':
      n===2?'Bring the song back to Lantern Bay. Turn on sound to hear each bell.':
      'Your next stop is “'+projectTitle(locate(next.key))+'”.';
    $('continue-journey').replaceChildren(glyph(next?'play':'plus'),!next?'Build a game':next.complete?'Play again':next.position?'Continue':activities[locate(next.key)].kind==='book'?'Read story':n===0?'Start playing':'Play chapter');
    $('continue-journey').onclick=()=>next?open(next):instant();
    $('j-captain').replaceChildren(memory.image?image(memory.image):defaultHero());
    $('draw-hero').replaceChildren(glyph('art'),memory.image?'Edit hero':'Draw your hero');
    $('save-journey').replaceChildren(glyph(stored?'check':'bookmark'),stored?'Saved here':'Save journey');
    $('j-collection').replaceChildren(...awards.map((label,id)=>{
      const earned=list[id]?.complete;
      const medal=make('span','j-keepsake'+(earned?' earned':''),earned?'':'·');
      medal.title=earned?label:'Finish chapter '+(id+1)+' for the '+label.toLowerCase();
      medal.setAttribute('aria-label',medal.title);
      if(earned)medal.append(glyph(['baystar','bubble','bell'][id]));return medal;
    }));
    $('journey').classList.toggle('lit',!!list[0]?.complete);
    $('chapters').replaceChildren(...list.map(card));
    $('add-chapter').disabled=list.length>=maximum;
    $('sequel').replaceChildren(glyph('plus'),memory.custom&&!count?'Write a story':'Create a sequel');
    document.querySelector('.j-make p').textContent=memory.custom&&!count?
      'Prepare a story request for an AI tool, or add a chapter from your shelf.':
      'Create a new chapter from the ending you chose, or add a project of your own.';
    message(text);
    $('bay-name').focus({preventScroll:true});
    window.scrollTo(0,0);
  }
  icons.baystar='M12 2l3 7 7 .5-5.5 5 1.5 7-6-3.5-6 3.5 1.5-7-5.5-5L9 9Z';
  icons.bubble='M17 5a9 9 0 1 1-12 1A9 9 0 0 1 17 5ZM8 11q1-3 4-4';
  icons.bell='M3 17q3-4 3-8 0-6 6-6t6 6q0 4 3 8ZM9 20q3 3 6 0';
  $('world-switch').onclick=()=>{
    const m=memory;
    [m.chapters,m.other]=[m.other,m.chapters];
    [m.at,m.otherAt]=[m.otherAt,m.at];
    m.custom=!m.custom;commit();home();
  };
  $('journey-link').onclick=()=>home();
  function open(item){
    const i=locate(item.key);
    if(!readyProject(i))return;
    // The regular shelf may hold an unrelated undo stack. Resume only the
    // saved chapter boundary. A reload never fabricates an in-progress win.
    if(index===i)state=null;
    saved[i]={page:item.position,alt:item.right,undo:[]};
    launching=item;
    choose(i);
  }
  function leave(){
    imagine?.leave();live=null;stopMedia();$('journey').hidden=true;
    $('create').replaceChildren(glyph('plus'),'New project');
    $('create').onclick=()=>showBuilder('new');
    $('shelf-link').replaceChildren(glyph('back'),'Project shelf');
  }
  function enter(){
    leave();
    live=launching;launching=null;
    if(live){
      $('shelf-link').replaceChildren(glyph('back'),'My journey');
      memory.at=live.key;commit();
    }
  }
  function advance(){
    if(!active())return false;
    // The editor can jump to any scene. Only stepping through the complete
    // route earns a keepsake. This is story progress, never a speech score.
    if(page>live.position||(page>=2&&book()&&live.right!==alt)){
      if(last()){
        home('Finish the earlier scenes to collect the keepsake.');return true;
      }
      return false;
    }
    if(!last()){
      live.position=page+1;
      live.right=alt;
      commit();return false;
    }
    live.complete=true;live.position=0;live.ending=book()?alt:null;live.right=false;
    const n=memory.chapters.indexOf(live);
    memory.at=null;
    const award=!memory.custom&&awards[n];
    commit();home(award?'You found the '+award.toLowerCase()+'!':'Chapter complete.');
    return true;
  }
  function add(i){
    const id=identity(projects[i]);
    if(!id||rowFor(id)||!readyProject(i)||memory.chapters.length>=maximum)return;
    const item=blank(id);
    const ids=rolesFor(i);
    // Don't guess which prop to replace. Keep user art opt-in if the
    // writer did not supply a designated hero in this project.
    if(!ids.includes('hero')||changesArtwork(i,'hero'))item.role='';
    memory.chapters.push(item);memory.at=item.key;commit();
    $('chapter-picker').close();
    home('Added “'+projectTitle(i)+'”.'+(!item.role&&memory.image?' Pick a role for your drawing when you open the chapter.':''));
  }
  function changesArtwork(i,id){
    const a=activities[i];
    return a.steps.concat(a.fork?.alternate||[]).some(s=>
      [...s.script.matchAll(/(?:;|->)\s*(?:paint|icon)\s+(\w+)\s/g)].some(m=>m[1]===id));
  }
  $('add-chapter').onclick=()=>{
    const select=$('episode-picker');select.replaceChildren();
    for(const group of ['Mine','Originals','Collection']){
      const list=make('optgroup');list.label=group;
      projects.forEach((p,i)=>{
        if(!p||p.demo||p.episode||!identity(p)||pinned(i)||dirty(i)||
           (p.key?'Mine':p.category?'Collection':'Originals')!==group)return;
        list.append(new Option(projectTitle(i),String(i)));
      });
      if(list.children.length)select.append(list);
    }
    $('pin-chapter').disabled=!select.options.length;
    $('pick-status').textContent=select.options.length?'Only saved versions appear here.':'Save another project to add a chapter.';
    $('chapter-picker').showModal();
  };
  $('pin-chapter').onclick=()=>add(Number($('episode-picker').value));
  $('choose-episode').onclick=()=>{$('chapter-picker').close();showBuilder('import');};
  $('sequel').onclick=()=>{
    if((ticket||$('idea').value||$('answer').value)&&!confirm('Replace the current draft request and pasted reply to make a sequel?'))return;
    clearDraft();
    const rows=memory.chapters;
    const recent=[...rows].reverse().find(r=>r.complete);
    const story=[...rows].reverse().find(r=>r.complete&&activities[locate(r.key)].kind==='book');
    const sound=recent?activities[locate(recent.key)].sound:'R';
    const parts=[memory.custom?'Use the actor id hero for the main character in each scene.':'In Lantern Bay, Lumi is a mint sky courier with a gold star. Use the actor id hero for Lumi in each scene.'];
    if(!memory.custom&&rows[0].complete)parts.push('Lumi lit the lighthouse.');
    if(story){
      const a=activities[locate(story.key)],end=story.ending?a.fork.alternate:a.steps;
      parts.push('The chosen path was “'+(story.ending?a.fork.right:a.fork.left)+'”. '+end.at(-1).text);
    }
    if(!memory.custom&&rows[2].complete)parts.push('Three bells brought the song home.');
    if(recent&&recent!==story&&(memory.custom||rows.indexOf(recent)>=minChapters))parts.push('The last chapter was “'+projectTitle(locate(recent.key))+'”.');
    parts.push(memory.custom?'Now the hero takes a trip to a city in the clouds.':'Now a message in a seashell leads to a floating garden. Give Lumi a new problem to solve.');
    $('kind').value=memory.custom&&!recent?'book':'game';$('phoneme').value=sound;$('length').value='4';
    $('idea').value=parts.join(' ').slice(0,600);
    showBuilder('new');
    $('idea').focus({preventScroll:true});
    $('idea').setSelectionRange($('idea').value.lastIndexOf('Now '),$('idea').value.length);
  };
  // The rule builder is deterministic and local. Its output always goes
  // back through the workshop compiler. Only validated projects can open.
  let design=null,selectedRound=0;
  const directions=$('game-directions');
  function updateDesign(){
    const raw=directions.value.trim(),sound=$('local-sound').value;
    const built=JourneyRules.build(raw,sound,4);
    const candidate=built.error?null:SonaOriginal.compile(built.brief,built.manuscript,catalog,projectID(projects.length));
    const status=$('local-status'),art=$('game-art'),code=$('generated-code');
    $('play-design').disabled=!candidate;
    $('instant-rounds').hidden=$('generated').hidden=!candidate;
    status.classList.toggle('error',!candidate&&!!raw);
    design=null;art.replaceChildren();code.textContent='';
    if(!candidate){
      $('game-label').textContent='';
      status.textContent=raw?(built.error||'This sequence did not pass the scene checks. Try a shorter version.'):'Try an example, or use Add a move to get started.';
      return;
    }
    design={activity:candidate,brief:built.brief,input:raw};
    const round=candidate.steps[selectedRound];
    still(art,round,false,null,selectedRound);
    $('game-label').textContent=candidate.title;
    code.textContent=round.script;
    status.textContent=round.text;
    $('instant-rounds').replaceChildren(...candidate.steps.map((s,n)=>{
      const b=button('Round '+(n+1),null,()=>{selectedRound=n;updateDesign();$('instant-rounds').children[n].focus({preventScroll:true});});
      b.setAttribute('aria-pressed',String(n===selectedRound));
      return b;
    }));
  }
  function instant(i=null){
    const modal=$('make-game');
    if(i!==null){
      directions.value=projects[i].directions;
      $('local-sound').value=activities[i].sound;
    }else if(!directions.value){
      directions.value=JourneyRules.examples[0];
      $('local-sound').value=memory.chapters.length?projects[locate(upNext().key)].brief.sound:'R';
    }
    $('instant-title').textContent=i===null?'What should happen?':'Change the moves';
    for(const d of modal.querySelectorAll('details'))d.open=false;
    selectedRound=0;stopMedia();
    updateDesign();
    modal.showModal();
    modal.scrollTop=0;
  }
  $('game-directions').oninput=()=>{selectedRound=0;updateDesign();};
  $('local-sound').onchange=updateDesign;
  for(const key of Object.keys(catalog.words).sort())$('local-sound').add(new Option('/'+key.toLowerCase()+'/',key));
  $('supported-words').textContent=JourneyRules.help;
  const chips=['Star hop','Underwater','Space','Forest','Paint','Four rounds'];
  for(const [n,phrase] of JourneyRules.examples.entries()){
    const b=button(chips[n]||'Try '+(n+1),null,()=>{
      directions.value=phrase;selectedRound=0;
      updateDesign();
    });
    b.title=phrase;
    $('rule-examples').append(b);
  }
  const action=$('move-action'),piece=$('move-actor'),target=$('move-target');
  for(const noun of JourneyRules.nouns)piece.add(new Option(noun,noun));
  piece.value='bunny';
  action.onchange=()=>{
    const names={tap:['once','twice','three times'],swipe:['up','down','left','right'],drag:JourneyRules.nouns,paint:JourneyRules.colors};
    target.replaceChildren(...names[action.value].map(item=>new Option((action.value==='drag'?'to ':'')+item,item)));
    if(action.value==='drag')target.value=piece.value==='moon'?'star':'moon';
  };
  action.onchange();
  $('move-add').onclick=()=>{
    const lead=directions.value.trim().replace(/[,;.!]+$/,'');
    const verb=action.value,details=target.value==='once'?'':(verb==='drag'?' to the ':' ')+target.value;
    const phrase=lead+(lead?', then ':'')+verb+' the '+piece.value+details+'.';
    if(phrase.length>600){
      $('local-status').textContent='Use up to 600 characters. Shorten the sequence before adding another move.';return;
    }
    directions.value=phrase;directions.scrollTop=directions.scrollHeight;
    updateDesign();
  };
  $('play-design').onclick=()=>{
    updateDesign();if(!design)return;
    const i=addProject(design);
    // Keep exact directions only in the tab for local follow-ups. The
    // existing exporter persists just the generated scenes and captions.
    projects[i].directions=design.input;
    showPersonalCopy(i);$('make-game').close();choose(i);
  };
  $('long-idea').onclick=()=>{
    $('make-game').close();showBuilder('new');
  };

  // Motion is a rendering cue. The sandbox has already produced the final
  // state, so cancelling an animation never advances or rewinds a game.
  const moving=new Map(),notes=new Set();
  function stopMotion(){
    for(const [node,anim] of moving){
      anim.onfinish=null;anim.cancel();delete node.dataset.tween;
    }
    moving.clear();
  }
  function track(tone){
    notes.add(tone);
    tone.onended=()=>{notes.delete(tone);tone.disconnect();};
  }
  function stopSounds(){
    for(const tone of notes){
      try{tone.stop();tone.disconnect();}catch(e){}
    }
    notes.clear();
  }
  function playNotes(effect){
    if(!audio||!enabled||document.hidden)return;
    stopSounds();
    const chord=effect.kind==='chord',duration=effect.ms/1000;
    const peak=chord?.12/effect.notes.length:.09;
    if(audio.state==='suspended')audio.resume().catch(()=>{});
    for(const [i,pitch] of effect.notes.entries()){
      const start=audio.currentTime+.015+(chord?0:i*duration);
      const freq=440*Math.pow(2,(pitch-69)/12);
      // A quiet octave transient behind each bell note.
      for(const [scale,power,decay] of [[1,peak,duration+.16],[2,.19*peak,duration*.55+.05]]){
        const tone=audio.createOscillator(),gain=audio.createGain();
        tone.frequency.value=freq*scale;
        gain.gain.setValueAtTime(.0001,start);
        gain.gain.linearRampToValueAtTime(power,start+.01);
        gain.gain.exponentialRampToValueAtTime(.0001,start+decay);
        tone.connect(gain);gain.connect(audio.destination);track(tone);
        tone.start(start);tone.stop(start+decay+.01);
      }
    }
  }
  function effects(result){
    stopMotion();
    if(result.music)playNotes(result.music);
    if(reduce.matches||document.hidden)return;
    for(const cue of result.motion||[]){
      const node=nodes.get(cue.id),end=actor(cue.id);
      if(!node||!end||!end.visible||!node.animate)continue;
      const count=Math.ceil(cue.ms/12);
      const frames=Array.from({length:count+1},(_,n)=>{
        const pose=SonaScript.sampleMotion(cue,end.x,end.y,cue.ms*n/count);
        return {left:pose.x+'%',top:pose.y+'%',transform:'translate(-50%,-50%) rotate('+pose.rotation+'deg)'};
      });
      node.dataset.tween=cue.kind;
      const anim=node.animate(frames,{duration:cue.ms,easing:'linear'});
      moving.set(node,anim);
      anim.onfinish=()=>{if(moving.get(node)===anim){moving.delete(node);delete node.dataset.tween;}};
    }
  }

  // Read one page at a time. Never fall back to a voice that might send
  // text to a service. A browser that exposes no local voice stays silent.
  let voice=null,utterance=null;
  function localVoices(){
    try{
      const list=speechSynthesis.getVoices().filter(v=>v.localService===true&&/^en(?:-|_|$)/i.test(v.lang));
      return list.sort((a,b)=>Number(b.default)-Number(a.default)||a.name.localeCompare(b.name));
    }catch(e){return [];}
  }
  function readLabel(reading=false){
    $('narrate').replaceChildren(glyph(reading?'mute':'sound'),reading?'Stop reading':'Read aloud');
  }
  function hush(){
    if(!utterance)return;
    const old=utterance;utterance=null;
    old.onend=old.onerror=null;
    try{speechSynthesis.cancel();}catch(e){}
    readLabel();
  }
  function stopMedia(){
    stopMotion();stopSounds();hush();
  }
  document.addEventListener('visibilitychange',()=>{if(document.hidden)stopMedia();});
  window.addEventListener('pagehide',stopMedia);
  reduce.addEventListener?.('change',()=>{if(reduce.matches)stopMotion();});
  $('narrator').onchange=()=>{hush();voice=$('narrator').value;};
  $('voice-rate').onchange=hush;
  $('narrate').onclick=()=>{
    if(utterance){hush();return;}
    const list=localVoices();
    const narrator=list.find(v=>v.voiceURI===voice)||list[0];
    if(!narrator||typeof SpeechSynthesisUtterance==='undefined'){
      $('voice-status').textContent='No English voice is available offline. Install a local voice or try again once voices load.';
      return;
    }
    $('voice-status').textContent='Uses the selected voice on this device.';
    $('voice-controls').hidden=false;
    $('narrator').replaceChildren(...list.map(v=>new Option(v.name,v.voiceURI)));
    $('narrator').value=voice=narrator.voiceURI;
    const u=new SpeechSynthesisUtterance(step.text);
    u.voice=narrator;u.lang=narrator.lang;u.rate=Number($('voice-rate').value);
    utterance=u;readLabel(true);
    u.onend=()=>{if(utterance===u){utterance=null;readLabel();}};
    u.onerror=()=>{if(utterance===u){utterance=null;readLabel();$('voice-status').textContent='This voice could not play. Choose another local voice.';}};
    try{speechSynthesis.speak(u);}catch(e){u.onerror();}
  };
  function printBook(){
    if(!book())return;
    stopMedia();
    const a=activities[index];
    const all=a.steps.concat(a.fork.alternate);
    const pages=all.map((s,i)=>{
      const first=a.steps.length,number=i<first?i+1:i-first+3;
      const sheet=make('section','j-sheet');
      const art=make('div','artwork');art.id='print-scene-'+i;
      still(art,s,true,live,number-1);
      const label=i<2?'':i<first?a.fork.left:a.fork.right;
      const line='Page '+number+' of '+first+(label?'   ·   '+label:'');
      sheet.append(make('h2','',a.title),make('p','j-line',line),art,make('p','',s.text));
      if(i===1)sheet.append(make('p','j-line','Choose your path — '+a.fork.left+' or '+a.fork.right+'.'));
      return sheet;
    });
    $('paper').replaceChildren(...pages);
    $('paper').hidden=false;
    window.print();
  }
  $('print-story').onclick=printBook;
  window.addEventListener('afterprint',()=>{$('paper').hidden=true;$('paper').replaceChildren();});
  function scene(){
    $('book-tools').hidden=!book();
    $('voice-status').textContent='';
    $('chapter-strip').hidden=!active();
    if(active())$('chapter-strip').textContent=worldTitle()+'   ·   Chapter '+(memory.chapters.indexOf(live)+1)+' of '+memory.chapters.length+
      (loadProblem?'  ·  '+loadProblem:'');
    const tools=$('journey-tools');
    tools.replaceChildren();
    if(projects[index].directions){
      const revise=button('Change the moves','game',()=>instant(index));
      revise.id='revise-design';tools.append(revise);
    }
    if(active()){
      if(memory.image&&!projects[index].episode){
        const select=make('select');
        select.id='hero-role';
        select.add(new Option('Use original art',''));
        for(const id of rolesFor(index))select.add(new Option(changesArtwork(index,id)?id+' (hides color changes)':id,id));
        select.value=live.role;
        select.onchange=()=>{
          live.role=select.value;commit();stopMotion();backdrop();
        };
        const label=make('label','','My drawing plays');
        label.append(select);tools.append(label);
      }
      tools.append(button(memory.image?'Edit hero':'Draw your hero','art',draw));
    }else if(!projects[index].demo){
      if(!pinned(index)&&identity(projects[index])&&!dirty(index)&&memory.chapters.length<maximum){
        tools.append(button('Add to journey','plus',()=>add(index)));
      }else if(!identity(projects[index])&&memory.chapters.length<maximum){
        const pin=button('Save to journey','bookmark',()=>fileDialog(index,'pin'));
        pin.id='pin-design';tools.append(pin);
      }
      tools.append(button('My journey','baystar',()=>home()));
    }
    tools.hidden=!tools.children.length;
  }
  const canvas=$('hero-canvas'),size=canvas.width,ink=canvas.getContext('2d',{willReadFrequently:true});
  let stroke=null,color='#293152',erase=false,history=[],future=[],photo=null,preview='',serial=0;
  const artNote='Use a drawing without faces or personal details. The image stays here.';
  const pixels=()=>ink.getImageData(0,0,size,size);
  function artMessage(text,error=false){
    $('art-status').textContent=text;
    $('art-status').classList.toggle('error',error);
  }
  function snapshot(){
    history.push(pixels());
    if(history.length>16)history.shift();
    future=[];
  }
  // Crop around opaque marks and keep transparent padding around the shape
  // so it fits exactly in the actor's original square and hit area.
  function cutout(){
    const data=pixels().data;
    let x0=size,y0=size,x1=-1,y1=-1,count=0;
    for(let y=0;y<size;y++)for(let x=0;x<size;x++){
      if(data[(y*size+x)*4+3]<40)continue;
      count++;x0=Math.min(x0,x);y0=Math.min(y0,y);x1=Math.max(x1,x);y1=Math.max(y1,y);
    }
    if(count<24)return '';
    const width=x1-x0+1,height=y1-y0+1;
    const scale=(size-32)/Math.max(width,height);
    const out=make('canvas');out.width=out.height=size;
    const c=out.getContext('2d');
    c.imageSmoothingQuality='high';
    c.drawImage(canvas,x0,y0,width,height,(size-width*scale)/2,(size-height*scale)/2,width*scale,height*scale);
    return out.toDataURL('image/png');
  }
  function paintTools(){
    preview=cutout();
    $('hero-undo').disabled=!!photo||!history.length;
    $('hero-redo').disabled=!!photo||!future.length;
    $('hero-clear').disabled=!!photo||!preview;
    $('use-hero').disabled=!preview;
    $('use-paper').disabled=!preview;
    $('doodle-guide').hidden=!!preview||!!photo;
    $('paper-settings').hidden=!photo;
    $('sample-avatar').replaceChildren(preview?image(preview):defaultHero());
    $('ink-colors').hidden=$('erase').parentElement.hidden=$('ink-actions').hidden=!!photo;
  }
  function palette(){
    $('erase').setAttribute('aria-pressed',String(erase));
    for(const b of $('ink-colors').children)b.setAttribute('aria-pressed',String(!erase&&b.dataset.ink===color));
  }
  for(const [label,hex] of Object.entries({Navy:'293152',Violet:'7250cf',Blue:'3788ed',Teal:'0ea9aa',Mint:'68ddbc',Green:'5ea831',Yellow:'ffdb49',Orange:'ff9031',Red:'ed435c',Pink:'f58ccd',Brown:'965541',White:'ffffff'})){
    const b=button('',null,()=>{color='#'+hex;erase=false;palette();});
    b.setAttribute('aria-label',label);b.title=label;b.style.setProperty('--stroke','#'+hex);
    b.dataset.ink='#'+hex;$('ink-colors').append(b);
  }
  function point(e){
    const box=canvas.getBoundingClientRect();
    return [(e.clientX-box.left)*size/box.width,(e.clientY-box.top)*size/box.height];
  }
  canvas.onpointerdown=e=>{
    if(photo||stroke||e.button!==0||$('hero-desk').hasAttribute('aria-busy'))return;
    e.preventDefault();canvas.setPointerCapture(e.pointerId);snapshot();
    stroke={id:e.pointerId,point:point(e)};
    ink.globalCompositeOperation=erase?'destination-out':'source-over';
    ink.lineWidth=Number($('brush-size').value);ink.lineCap=ink.lineJoin='round';
    ink.strokeStyle=ink.fillStyle=color;
    ink.beginPath();ink.arc(...stroke.point,ink.lineWidth/2,0,Math.PI*2);ink.fill();
    $('doodle-guide').hidden=true;
  };
  canvas.onpointermove=e=>{
    if(!stroke||stroke.id!==e.pointerId)return;
    const batch=e.getCoalescedEvents?.()||[];
    for(const data of batch.length?batch:[e]){
      const pt=point(data);
      ink.beginPath();ink.moveTo(...stroke.point);ink.lineTo(...pt);ink.stroke();stroke.point=pt;
    }
  };
  canvas.onpointerup=canvas.onlostpointercapture=canvas.onpointercancel=e=>{
    if(!stroke||stroke.id!==e.pointerId)return;
    stroke=null;ink.globalCompositeOperation='source-over';
    paintTools();
  };
  $('erase').onclick=()=>{erase=!erase;palette();};
  $('hero-undo').onclick=()=>{
    if(!history.length)return;
    future.push(pixels());ink.putImageData(history.pop(),0,0);paintTools();
  };
  $('hero-redo').onclick=()=>{
    if(!future.length)return;
    history.push(pixels());ink.putImageData(future.pop(),0,0);paintTools();
  };
  $('hero-clear').onclick=()=>{snapshot();ink.clearRect(0,0,size,size);paintTools();};
  function discard(){
    serial++;ink.clearRect(0,0,size,size);
    photo=stroke=null;preview='';history=[];future=[];
    $('sample-avatar').replaceChildren();
    $('hero-desk').removeAttribute('aria-busy');
  }
  function closeArt(){
    if((history.length||photo)&&!confirm('Discard your changes to this drawing?'))return;
    $('hero-desk').close();
  }
  async function draw(){
    discard();artMessage(artNote);erase=false;palette();
    $('hero-desk').showModal();$('hero-desk').scrollTop=0;
    paintTools();
    if(!memory.image)return;
    const lock=serial;
    $('hero-desk').setAttribute('aria-busy','true');
    try{
      const previous=image(memory.image);await previous.decode();
      if(serial!==lock)return;
      ink.globalCompositeOperation='source-over';
      ink.drawImage(previous,0,0);paintTools();
    }catch(e){if(serial===lock)artMessage('The drawing could not be opened. You can start a new one.',true);}
    finally{if(serial===lock)$('hero-desk').removeAttribute('aria-busy');}
  }
  $('draw-hero').onclick=draw;
  $('close-art').onclick=closeArt;
  $('hero-desk').oncancel=e=>{e.preventDefault();closeArt();};
  $('hero-desk').onclose=discard;
  function applyHero(src){
    memory.image=src;artVersion++;commit();
    $('hero-desk').close();
    $('paper').replaceChildren();
    if(active()){stopMotion();backdrop();scene();}
    else home(stored===null?'Your hero is ready. Choose Save journey to keep the drawing in this browser.':'Your hero is ready to play.');
  }
  $('use-hero').onclick=()=>{if(preview)applyHero(preview);};
  $('default-hero').onclick=()=>{
    if(!memory.image||confirm('Replace the current hero with Lumi?'))applyHero('');
  };
  // Only accept browser-decodable raster formats. Refuse massive decoded
  // images before allocating a full-size bitmap. No EXIF metadata is stored.
  function dimensions(buf){
    const d=new DataView(buf);
    if(d.byteLength<30)return null;
    if(d.getUint32(0)===0x89504e47&&d.getUint32(4)===0x0d0a1a0a)return [d.getUint32(16),d.getUint32(20),'image/png'];
    if(d.getUint16(0)===0xffd8){
      let i=2;
      while(i+9<d.byteLength&&d.getUint8(i)===255){
        const tag=d.getUint8(i+1);
        if([192,193,194].includes(tag))return [d.getUint16(i+7),d.getUint16(i+5),'image/jpeg'];
        const len=d.getUint16(i+2);
        if(tag===218||len<2)break;
        i+=len+2;
      }
    }
    if(d.getUint32(0)===0x52494646&&d.getUint32(8)===0x57454250){
      const kind=d.getUint32(12);
      if(kind===0x56503858)return [1+(d.getUint32(24,true)&0xffffff),1+(d.getUint32(26,true)>>>8),'image/webp'];
      if(kind===0x5650384c){
        const v=d.getUint32(21,true);
        return [1+(v&0x3fff),1+((v>>>14)&0x3fff),'image/webp'];
      }
      if(kind===0x56503820)return [d.getUint16(26,true)&0x3fff,d.getUint16(28,true)&0x3fff,'image/webp'];
    }
    return null;
  }
  // Remove only paper connected to the exterior. A white eye or an
  // uncolored patch enclosed in a dark outline remains part of the hero.
  function trace(){
    if(!photo)return;
    const limit=Number($('paper-level').value);
    const layer=new ImageData(new Uint8ClampedArray(photo.raw.data),size,size);
    if(limit){
      const data=layer.data,seen=new Uint8Array(size*size),queue=new Uint32Array(size*size);
      let start=0,finish=0;
      function visit(id){
        if(seen[id])return;
        seen[id]=1;
        const p=id*4;
        const r=data[p],g=data[p+1],b=data[p+2];
        const darkness=255-Math.min(r,g,b),saturation=Math.max(r,g,b)-Math.min(r,g,b);
        if(!data[p+3]||(darkness<=limit+11&&saturation<Math.max(24,limit*.52))){
          data[p+3]*=Math.max(0,Math.min(1,(darkness-limit)/11));
          queue[finish++]=id;
        }
      }
      for(let n=0;n<size;n++){visit(n);visit(n+size*(size-1));visit(n*size);visit(n*size+size-1);}
      while(start<finish){
        const id=queue[start++];
        if(id%size)visit(id-1);if(id%size!==size-1)visit(id+1);
        if(id>=size)visit(id-size);if(id+size<seen.length)visit(id+size);
      }
    }
    ink.putImageData(layer,0,0);paintTools();
    artMessage(preview?'Slide to lift the paper. Keep only the drawing.':'No marks found. Lower the slider or choose another drawing.');
  }
  $('trace-paper').onclick=()=>$('paper-file').click();
  $('paper-file').onchange=async()=>{
    const file=$('paper-file').files[0];$('paper-file').value='';
    if(!file)return;
    const lock=++serial;
    $('hero-desk').setAttribute('aria-busy','true');
    try{
      if(file.size>16*1024*1024)throw Error();
      const [w,h,type]=dimensions(await file.slice(0,1024*1024).arrayBuffer())||[];
      if(!w||!h||w*h>32000000||w>12000||h>12000)throw Error();
      const src=await new Promise((resolve,reject)=>{
        const reader=new FileReader();reader.onload=()=>resolve(reader.result);reader.onerror=reject;
        reader.readAsDataURL(new Blob([file],{type}));
      });
      const tmp=image(src);await tmp.decode();
      if(lock!==serial||!$('hero-desk').open)return;
      const ratio=size/Math.max(tmp.naturalWidth,tmp.naturalHeight);
      const width=tmp.naturalWidth*ratio,height=tmp.naturalHeight*ratio;
      const previous=photo?.previous||pixels();
      ink.globalCompositeOperation='source-over';
      ink.clearRect(0,0,size,size);ink.imageSmoothingQuality='high';
      ink.drawImage(tmp,(size-width)/2,(size-height)/2,width,height);
      photo={previous,raw:pixels()};
      $('paper-level').value=38;trace();
    }catch(e){if(lock===serial)artMessage('Use a PNG, JPEG or WebP drawing under 16 MB and 32 megapixels.',true);}
    finally{if(lock===serial)$('hero-desk').removeAttribute('aria-busy');}
  };
  $('paper-level').oninput=trace;
  $('cancel-paper').onclick=()=>{
    ink.putImageData(photo.previous,0,0);photo=null;paintTools();artMessage(artNote);
  };
  $('use-paper').onclick=()=>{
    history.push(photo.previous);if(history.length>16)history.shift();
    future=[];photo=null;paintTools();artMessage('Add color or erase stray marks before choosing Use my hero.');
  };
  load();
  return {home,add,enter,leave,prune,active,scene,advance,still,hasRoom:()=>memory.chapters.length<maximum,stopMedia,effects,stopSounds,track,character,paintKey:a=>paints(a)?artVersion:-1};
})();
