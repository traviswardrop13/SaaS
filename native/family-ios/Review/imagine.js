// Local conversation compiler shared by the JavaScriptCore and browser editors.
// Only this small value object crosses from the interpreter into the illustrators.
(function(root) {
  'use strict';
  var common=typeof module==='object' && module.exports;
  var words,writer,vm;
  var subjects={
    trex:'t rex|trex|tyrannosauruses|tyrannosaurus|tyrannosaur|dinosaurs?|dinos?',
    triceratops:'triceratops?',dragon:'dragons?',robot:'robots?|bots?',unicorn:'unicorns?',
    racecar:'race ?cars?|racing cars?|racecars?|fast cars?|cars?',truck:'monster trucks?|dump trucks?|trucks?|lorr(?:y|ies)',
    tractor:'tractors?',train:'trains?|choo choos?|locomotives?',puppy:'puppy|puppies|doggies|dogs?|doggy|pups?',
    kitten:'kittens?|cats?|kitties|kitty',astronaut:'astronauts?|space explorers?',mermaid:'mermaids?',fairy:'fairy|fairies',
    shark:'sharks?',turtle:'turtles?|tortoises?',whale:'whales?',octopus:'octopus(?:es)?|octopi',
    butterfly:'butterfl(?:y|ies)',elephant:'elephants?',horse:'horses?|ponies|pony',fireengine:'fire ?engines?|fire ?trucks?',
    airplane:'airplanes?|planes?|aeroplanes?|jets?',pizza:'pizzas?',cupcake:'cup ?cakes?',basketball:'basket ?balls?',
    soccer:'soccer(?: balls?)?|football(?:s| balls?)?',planet:'planets?',treasure:'treasures?|treasure chests?|gold|gems?',
    rainbow:'rainbows?',lightning:'lightning(?: sprite)?|electric(?:ity| sparks?)?|thunderbolts?',bee:'bees?|bumblebees?'
  };
  var labels={trex:'dinosaur',racecar:'race car',fireengine:'fire engine',soccer:'soccer ball',lightning:'lightning sprite'};
  var places={
    space:'outer space|space|stars?|moon|mars|galaxy|rockets?|cosmos|universe',
    ocean:'ocean|sea|beach|underwater|under water|coral reef|submarine',
    forest:'forests?|jungles?|woods?|trees?|woodland',city:'city|town|street|downtown|roads?|racetrack|track',
    sunset:'sunset|dusk',snow:'snow(?:y|ing)?|winter|arctic|ice|frozen',castle:'kingdom|castles?|palace',
    farm:'farms?|barn|farmyard|ranch',volcano:'volcano(?:es)?|lava|volcanic',sky:'clouds?|skies|sky|flying'
  };
  var colors={red:'EF5654',orange:'FA9038',yellow:'FFD151',green:'52BA6A',teal:'29BAB2',blue:'3986ED',purple:'9B65EC',pink:'FF7DAF',navy:'2F477C',golden:'FBC437',mint:'6ADBAD',violet:'8955D7',turquoise:'27CFCA',coral:'FF786C',white:'FFF9EB',black:'35314B'};
  var plots={party:'party|celebration|celebrate|birthday',mystery:'mystery|mysteries|detective|clues?|find the|lost|missing',rescue:'rescue|helps?|save|saving',race:'race|racing|races|fastest'};
  var verbs={tap:'tap(?:s|ping)?|click(?:s|ing)?|press(?:es|ing)?|pop(?:s|ping)?',drag:'drag(?:s|ging)?|drops?|dropping|carry|drag and drop|deliver(?:y|ing)?|match(?:ing)?',swipe:'swipe(?:s)?|swiping|flick(?:s|ing)?|slide|sliding',paint:'paint(?:s|ing)?|colou?r(?:ing)?|recolou?r(?:ing)?'};
  var fields=['hero','friend','object','setting','color','difficulty','music','actions','plot','kind','sound'];
  var colorNames={};
  Object.keys(colors).forEach(function(k){colorNames[k]=k;});
  function own(obj,k){return Object.prototype.hasOwnProperty.call(obj,k);}
  function matches(text,map){
    var re=Object.keys(map).map(function(k){return '('+map[k]+')';});
    var pattern=new RegExp('\\b(?:'+re.join('|')+')\\b','g'), out=[],m;
    while((m=pattern.exec(text))!==null) {
      var key=Object.keys(map)[m.slice(1).findIndex(function(x){return !!x;})];
      out.push({key:key,index:m.index,end:pattern.lastIndex,value:m[0]});
    }
    return out;
  }
  function pick(t,map){var m=matches(t,map);return m.length ? m[m.length-1].key : null;}
  function distinct(list){return list.filter(function(k,i){return list.indexOf(k)===i;});}
  function name(key){return labels[key]||key;}
  function issue(note){return {ok:false,note:note};}
  var privacy='Use fictional interests only. Leave out names, medical information and contact details.';
  var rights='Try an original character, such as a lightning sprite, a dinosaur or a robot.';
  var help='Try a dinosaur in space, a shark under the sea or a unicorn at a castle.';
  function configure(c,w,v){words=c;writer=w||root.SonaOriginal;vm=v||root.SonaScript;}
  function soundOK(x){return !!words && typeof x==='string' && own(words.words,x);}
  function valid(p){
    return !!p && typeof p==='object' && Object.keys(p).length===fields.length && fields.every(function(k){return own(p,k);}) &&
      ['hero','friend','object'].every(function(k){return typeof p[k]==='string'&&own(subjects,p[k]);}) &&
      distinct([p.hero,p.friend,p.object]).length===3 && typeof p.setting==='string' && own(places,p.setting) &&
      typeof p.color==='string' && /^(?:[A-F0-9]{6})?$/.test(p.color) && [1,2,3].indexOf(p.difficulty)>=0 &&
      typeof p.music==='boolean' && Array.isArray(p.actions) && p.actions.length===4 &&
      [0,1,2,3].every(function(i){return typeof p.actions[i]==='string'&&own(verbs,p.actions[i]);}) &&
      typeof p.plot==='string' && own(plots,p.plot) && (p.kind==='game'||p.kind==='book') && soundOK(p.sound);
  }
  function getSound(t, fallback){
    var list=[],m,rg=/(?:\/(\w{1,4})\/|\b(?:practice|practicing|practise|practising|working on|work on|letter|focus on|target|for|switch to|change (?:it )?to|sound(?: to)?)\s+(?:the )?([a-z]{1,2})\b|\b([a-z]{1,2})\s+sounds?\b)/gi;
    while((m=rg.exec(t))){
      var key=(m[1]||m[2]||m[3]).toUpperCase();
      if(soundOK(key))list.push(key);
      else if(!/^(?:A|AN|IT|IN|TO|ON|ME|MY|OF|IS|NO|OR|UP|GO|HE|US|AT|BY|WE|BE)$/.test(key)||m[1])return null;
    }
    return distinct(list).length>1?null:list[0]||fallback;
  }
  function preflight(input,selected) {
    if(typeof input!=='string'||input.length>600)return issue('Try one idea at a time, up to 600 characters.');
    var t=input.trim();
    if(!t||!/[a-z]/i.test(t))return issue(help);
    var sound=getSound(t,selected);
    if(!soundOK(sound))return issue('Choose one available practice sound.');
    var brief={kind:'game',sound:sound,length:4,idea:'Create '+t.replace(/\bbirthday party\b/gi,'party')};
    if(brief.idea.length>600||!writer.validate(brief,words)||/\b(?:my (?:son|daughter|child|kid) is called|i am called|his name|her name|our address|hospital|patient|medications?|real names?|school|passwords?|email)\b/i.test(t))return issue(privacy);
    if(/\b(?:pi+k[a-z]*chu|pok[eé]mon|bluey|disney|paw patrol|spider[ -]?man|batman|minecraft|mario|elsa|superman|peppa pig|sonic the hedgehog|harry potter|copy|replicate)\b/i.test(t))return issue(rights);
    if(/\b(?:naked|nude|violence|hate|blood|death|dead|guns?|shoot|kill|die|scary|attack|hurt|porn|sex|drugs?|abuse|weapons?|shame|stupid|insult|ugly|hit him|punish)\b/i.test(t))return issue('Try a gentle adventure about helping, exploring or celebrating.');
    return {ok:true,sound:sound};
  }
  var companions={space:['astronaut','robot','planet'],ocean:['whale','turtle','treasure'],forest:['butterfly','puppy','rainbow'],city:['racecar','truck','soccer'],sunset:['horse','fairy','rainbow'],snow:['puppy','train','cupcake'],castle:['dragon','unicorn','treasure'],farm:['tractor','horse','pizza'],volcano:['trex','triceratops','lightning'],sky:['airplane','bee','rainbow']};
  function home(k){
    if(/^(?:whale|shark|octopus|mermaid|turtle)$/.test(k))return 'ocean';
    if(/^(?:astronaut|planet|robot)$/.test(k))return 'space';
    if(/^(?:dragon|unicorn|fairy)$/.test(k))return 'castle';
    if(/^(?:trex|triceratops)$/.test(k))return 'volcano';
    if(/^(?:horse|tractor)$/.test(k))return 'farm';
    if(/^(?:racecar|fireengine|truck|train|basketball|soccer)$/.test(k))return 'city';
    if(/^(?:airplane|rainbow|lightning)$/.test(k))return 'sky';
    return 'forest';
  }
  function initial(keys,setting) {
    var items=['pizza','cupcake','planet','treasure','rainbow','soccer','basketball','lightning'];
    var primary=keys[0]||companions[setting][0];
    var tail=keys.slice(1), prop=tail.find(function(k){return items.indexOf(k)>=0;});
    var candidates=distinct(tail.concat(companions[setting],['robot','puppy','treasure','rainbow','cupcake'])).filter(function(k){return k!==primary;});
    var pal=candidates.find(function(k){return items.indexOf(k)<0 && k!==prop;});
    if(tail.length>=2 && tail.indexOf(pal)<0)pal=tail.find(function(k){return k!==prop;});
    prop=prop||candidates.find(function(k){return k!==pal && (tail.indexOf(k)>=0||items.indexOf(k)>=0);});
    return {hero:primary,friend:pal,object:prop,setting:setting,color:'',difficulty:2,music:true,actions:['tap','drag','swipe','paint'],plot:'rescue',kind:'game',sound:'R'};
  }
  function cast(p,key,role){
    var prior=['hero','friend','object'].find(function(k){return p[k]===key;});
    if(prior)p[prior]=p[role];
    p[role]=key;
  }
  function interpret(input,old,selected,hints){
    if(old!=null&&!valid(old))return issue('Start a new project to keep editing.');
    var gate=preflight(input,selected||(old&&old.sound));
    if(!gate.ok)return gate;
    var t=input.toLowerCase().replace(/[-–—]/g,' ').replace(/\s+/g,' ').trim();
    var hits=matches(t,subjects), keys=distinct(hits.map(function(m){return m.key;})), location=pick(t,places);
    var tint=pick(t,colorNames), plot=pick(t.replace(/\b(?:race ?cars?|racing cars?)\b/g,''),plots);
    // Optional on-device predictions can fill gaps on the first turn only.
    // Never substitute model text for a word, sound or explicit direction.
    if(!old&&hints){
      if(!keys.length&&typeof hints.hero==='string'&&own(subjects,hints.hero))keys.push(hints.hero);
      if(!location&&typeof hints.setting==='string'&&own(places,hints.setting))location=hints.setting;
      if(!plot&&typeof hints.plot==='string'&&own(plots,hints.plot))plot=hints.plot;
    }
    if(keys.length>3)return issue('Choose up to three things for this scene.');
    if(!old&&!keys.length&&!location&&!plot)return {ok:false,note:help,needsTheme:true};
    if(/\b(?:timers?|timed|countdown|multiplayer|leaderboard|player vs player|chatbot|high score)\b/.test(t))
      return issue('This editor makes untimed rounds. Try a harder round or a race through space.');
    if(/\b(?:remove|delete|without|no more|no|exclude|take away)\s+(?:the |a |an )?/.test(t) && hits.some(function(h){return /\b(?:remove|delete|without|no more|no|exclude|take away)\s+(?:the |a |an )?$/.test(t.slice(0,h.index));}))
      return issue('Pick a new character to take that role. Try “replace the dinosaur with a robot”.');
    var p=old?JSON.parse(JSON.stringify(old)):initial(keys,location||home(keys[0]));
    p.sound=gate.sound;
    var coloring=/\b(?:painting|colou?ring|paint) (?:book|pages?|sheets?)\b/.test(t);
    var book=!coloring&&/\b(?:books?|story|stories|storybooks?|picture book|fairy tale|bedtime)\b/.test(t);
    var moveText=t.replace(/\b(?:change|make|switch) (?:the |its )?colou?r (?:to )?[a-z]+\b/g,'');
    if(tint&&!/\b(?:painting|colou?ring|paint game)\b/.test(t))moveText=moveText.replace(/\b(?:paint|colou?r|recolou?r)\b/g,'');
    var moves=matches(moveText,verbs);
    var except=/\b(?:no more|no|without|remove|skip|stop|exclude|avoid|do not|don['’]t)\s+(?:any |the |all |more )?$/;
    var replaceMoves=/\b(?:instead of|rather than|replace|swap|change all|switch all)\b/.test(t);
    var avoid=moves.filter(function(m){return except.test(moveText.slice(0,m.index));});
    if(avoid.length || (replaceMoves && moves.length===2)){
      if(!old||old.kind!=='game')return issue('Start with a game, then tell me which moves to replace.');
      var unwanted,desired;
      if(avoid.length){
        unwanted=avoid[0].key;
        desired=(moves.find(function(m){return m.key!==unwanted;})||{}).key || (unwanted==='tap'?'drag':'tap');
      }else{
        var reverse=/\b(?:instead of|rather than)\b/.test(moveText.slice(moves[0].end,moves[1].index));
        unwanted=moves[reverse?1:0].key;
        desired=moves[reverse?0:1].key;
      }
      if(p.actions.indexOf(unwanted)<0)return issue('That move is not in the game. Try changing a different move.');
      p.actions=p.actions.map(function(a){return a===unwanted?desired:a;});
      moves=[];
    }
    if(book)p.kind='book';
    else if(/\b(?:games?|playable|activity|activities|levels?|rounds?)\b/.test(t)||moves.length)p.kind='game';
    if(location)p.setting=location;
    if(plot)p.plot=plot;
    else if(!old && keys.indexOf('racecar')>=0)p.plot='race';
    if(old&&keys.length){
      var slots=['hero','friend','object'];
      if(keys.length===2&&/\bswap\b/.test(t)&&/\band\b/.test(t)&&keys.every(function(x){return slots.some(function(k){return old[k]===x;});})){
        cast(p,keys[1],slots.find(function(k){return old[k]===keys[0];}));
      }else if(keys.length>1&&/\b(?:replace|instead of|swap|change|switch|turn)\b/.test(t)&&/\b(?:with|for|to|into|instead of)\b/.test(t)){
        var backwards=/\binstead of\b/.test(t),from=keys[backwards?1:0],to=keys[backwards?0:1];
        var role=slots.find(function(k){return old[k]===from;});
        if(!role)return issue('Choose a character that is already in this project.');
        cast(p,to,role);
      }else if(keys.length===1){
        var target=/\b(?:friend|buddy|add|pal|partner|companion|sidekick|join)\b/.test(t)?'friend':/\b(?:object|prop|item|collect|find|prize|reward|gift)\b/.test(t)?'object':'hero';
        if(!tint||slots.every(function(k){return p[k]!==keys[0];}))cast(p,keys[0],target);
        if(tint&&p.hero!==keys[0])return issue('Choose the lead character to recolor.');
      }else{
        var newCast=initial(keys,p.setting);
        p.hero=newCast.hero;p.friend=newCast.friend;p.object=newCast.object;
      }
    }
    if(tint)p.color=colors[tint];
    if(/\b(?:original colou?r|reset (?:the )?colou?r)\b/.test(t))p.color='';
    if(/\b(?:easy|easier|simpler|simple|gentle|beginner|slow(?:er)?|less tricky)\b/.test(t))p.difficulty=1;
    else if(/\b(?:hard|harder|tougher|tricky|challenging|difficult|advanced|challenge)\b/.test(t))p.difficulty=3;
    else if(/\b(?:normal|medium|regular)\b/.test(t))p.difficulty=2;
    if(/\b(?:quiet|mute|silent|no music|without music|stop the music|turn (?:the )?music off|turn off (?:the )?music|music off|no sound|no sounds)\b/.test(t))p.music=false;
    else if(/\b(?:music|melody|unmute|musical)\b/.test(t))p.music=true;
    var rounds=/\b(?:round|level|turn)\s*(one|two|three|four|five|six|seven|eight|nine|ten|\d+)\b|\b(first|second|third|fourth|fifth|sixth|\d+(?:st|nd|rd|th)) (?:round|level|turn)\b/g, m, specified=[];
    if(/\b(?:last|final) (?:round|level|turn)\b/.test(t))specified.push(3);
    while((m=rounds.exec(t))){
      var value=m[1]||m[2],r=parseInt(value,10)||Math.max(['one','two','three','four'].indexOf(value),['first','second','third','fourth'].indexOf(value))+1;
      if(!r||r>4)return issue('Choose a round from one to four.');
      specified.push(r-1);
    }
    if(!old&&hints&&p.kind==='game'&&!moves.length&&typeof hints.move==='string'&&own(verbs,hints.move)){
      // Preserve the other three mechanics unless the parent asked for a specific round.
      if(specified.length)moves=[{key:hints.move}];
      else {var index=p.actions.indexOf(hints.move);p.actions[index]=p.actions[0];p.actions[0]=hints.move;}
    }
    if(specified.length&&!moves.length)return issue('Try “make round two a swipe” or “make round four a painting round”.');
    if(moves.length&&p.kind==='game'){
      if(specified.length){
        if(moves.length!==1&&moves.length!==specified.length)return issue('Choose one move for each round you listed.');
        specified.forEach(function(r,i){p.actions[r]=moves[i%moves.length].key;});
      }else if(moves.length<=4){
        p.actions=p.actions.map(function(_,i){return moves[i%moves.length].key;});
      }else return issue('Give me up to four moves, one per round.');
    }
    if(!valid(p))return issue('Try a shorter idea with a hero and a place.');
    if(old&&fields.every(function(k){return JSON.stringify(old[k])===JSON.stringify(p[k]);})&&!(/\b(?:practice|for|sound)\b/.test(t)&&gate.sound===p.sound))
      return issue('Try changing the hero, place, color, kind of activity or a move in one round.');
    return {ok:true,plan:p};
  }
  function render(p,old){
    if(!valid(p))return issue('That change needs another look. Try a different idea.');
    var brief={kind:p.kind,sound:p.sound,length:4,idea:'Create an original adventure.'};
    try {
      var generator=common ? (p.kind==='game'?require('./imagine-game.js'):require('./imagine-book.js')) : (p.kind==='game'?root.SonaImagineGame:root.SonaImagineBook);
      var manuscript=generator.create(p,writer.words(brief,words));
      var activity=writer.compile(brief,manuscript,words,'1796c4cb-5a45-4502-9881-53e04db8a799');
      if(!activity||!writer.read(activity,words))return issue('That combination did not fit. Try another character or a shorter change.');
      if(p.kind==='game'&&manuscript.pages.some(function(page){return vm.playability(page.script).status!=='clear';}))return issue('I could not check every move. Try making this game easier.');
      var description=name(p.hero)+' and '+name(p.friend)+' · '+p.setting+' · /'+p.sound.toLowerCase()+'/';
      var project={kind:p.kind,sound:p.sound,length:4,manuscript:manuscript};
      var note=p.kind==='book'?'A '+p.plot+' story with two endings.':'A 4-step puzzle adventure. '+p.actions.join(' → ')+'.';
      if(valid(old)&&old.kind===p.kind){
        var differences=p.actions.map(function(a,i){return a!==old.actions[i]?i+1:0;}).filter(Boolean);
        if(p.kind==='game'&&differences.length===1&&fields.every(function(k){return k==='actions'||p[k]===old[k];})){
          note='Round '+differences[0]+' now uses '+p.actions[differences[0]-1]+'. The other three stayed the same.';
        }else if(old.color!==p.color)note='I changed the color of the '+name(p.hero)+'.';
        else if(old.setting!==p.setting)note='I moved the adventure to the '+p.setting+'.';
      }
      return {ok:true,plan:p,project:project,summary:description.charAt(0).toUpperCase()+description.slice(1),note:note};
    }catch(_){return issue('I could not build those scenes. Try another combination.');}
  }
  function reply(input,prior,sound){var r=interpret(input,prior,sound);return r.ok?render(r.plan,prior):r;}
  var api={configure:configure,preflight:preflight,interpret:interpret,valid:valid,render:render,reply:reply};
  if(common)module.exports=api;else root.SonaImagine=api;
})(typeof window==='undefined'?{}:window);
