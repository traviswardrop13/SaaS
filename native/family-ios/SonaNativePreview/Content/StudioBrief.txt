// Bundled unchanged as StudioBrief.txt on iOS, offline and never downloaded.
// Only a short list of known tags and preferences crosses the device boundary.
(function (host) {
  'use strict';
  function clean(text) {
    return String(text || '').slice(0, 600).toLowerCase().replace(/é/g,'e')
      .replace(/[’']s\b/g,'').replace(/[^a-z0-9]+/g,' ').trim();
  }

  // Only these combinations can leave the composer. The album order and
  // swatches are also implemented by the SwiftUI player for saved projects.
  var vehicles = ['rocket','rover','sub','train','plane','boat'];
  var modes = ['world','color','build','trail','race'];
  var buddies = ['auto','bee','bunny','cat','dino','dragon','fox','frog','lion','octopus','panda','penguin','unicorn'];
  var swatches = {
    sunset:['FF7354','2BBAC3','FFAD4B','A775EB','9CE8F4','FFDD62','34466C','FFF8E6'],
    lagoon:['2EABEE','2BD4BB','506DE4','FF8860','98F1F1','FFDA4F','253C74','F4FFFA'],
    berry:['F05892','9273ED','54CEE0','FF9873','F5BBE9','FFDF74','4D356F','FFF6FA'],
    mint:['2EC49B','54ABEE','FA8456','9AC846','B9F5C9','FFDC59','225167','F9FFF3']
  };
  var motifsByTag = {
    space:'rocket',lightning:'rocket',robots:'robot',science:'robot',dinosaurs:'dino',dragons:'dino',
    puppies:'puppy',cats:'cat',lions:'cat',forest:'flower',gardens:'flower',butterflies:'butterfly',
    rainbows:'flower',bees:'flower',ocean:'fish',beach:'fish',fish:'fish',mermaids:'fish',
    dolphins:'fish',sharks:'fish',whales:'fish',pirates:'boat',boats:'boat',trains:'train',
    airplanes:'plane',cars:'rover',trucks:'rover',construction:'rover',
    princesses:'castle',castles:'castle',fairies:'castle',unicorns:'unicorn',magic:'castle',
    pizza:'pizza',music:'guitar',guitars:'guitar',soccer:'soccer',sports:'soccer',bugs:'butterfly',horses:'unicorn'
  };
  function colors(key) {
    return (Object.prototype.hasOwnProperty.call(swatches,key) ? swatches[key] : swatches.sunset).slice();
  }
  function route(activity) {
    if (activity.play === "world" && activity.levels) return activity.levels.map(function(l){return l.engine;});
    var length = activity.steps ? activity.steps.length : activity.length;
    var stops = length === 6 ? ['build','color','match','trail','sequence','race'] : ['build','color','trail','race'];
    return activity.play === 'world' ? stops : stops.map(function(){return activity.play;});
  }
  function picture(activity,index,planned) {
    var vehicle = activity.design && activity.design.vehicle;
    if (vehicles.indexOf(vehicle)<0) vehicle='rocket';
    // In a mixed journey, paint the ride first. Later paint stops use
    // different canvases. A race or puzzle still sees the original ride.
    var world = activity.play === 'world';
    if (world) {
      var itinerary=planned||route(activity);
      if (itinerary[index]!=='color') return vehicle;
      index=itinerary.slice(0,index).filter(function(id){return id==='color';}).length;
    } else if (activity.play !== 'color') return vehicle;
    var album = world ? [vehicle] : [];
    function add(id) { if (typeof id==='string' && album.indexOf(id)<0) album.push(id); }
    (activity.interests||[]).forEach(function(tag){ add(motifsByTag[tag]); });
    add(vehicle);
    ['dino','robot','castle','fish','cat','flower'].forEach(add);
    return album[index] || vehicle;
  }
  function design(brief,catalog) {
    var picks = brief.design || {};
    var tags = brief.interests || [];
    var tag = tags[0], theme = catalog.interests.filter(function(t){return t.tag===tag;})[0];
    var world = theme && theme.world;
    var vehicle = {sea:'sub',beach:'boat',mountain:'rover',jungle:'rover',forest:'train',
      sky:'plane',candy:'train',space:'rocket',snow:'rover'}[world] || 'rocket';
    var palette = {sea:'lagoon',beach:'lagoon',mountain:'sunset',jungle:'mint',forest:'mint',
      sky:'sunset',candy:'berry',space:'berry',snow:'lagoon'}[world] || 'sunset';
    var mission = 'explore';
    if (tag==='lightning') vehicle='rocket';
    if (['pizza','fruit','baking','ice cream','candy','birthdays','buses','trains','libraries'].indexOf(tag)>=0) mission='deliver';
    if (['puppies','cats','fire trucks','superheroes','turtles','zoo'].indexOf(tag)>=0) mission='rescue';
    if (tags.indexOf('space')>=0) vehicle='rocket';
    // Explicit transport interests win over the setting.
    tags.some(function(name) {
      var option=motifsByTag[name];
      if (name!=='lightning' && vehicles.indexOf(option)>=0) { vehicle=option; return true; }
      return false;
    });
    function pick(key,list,fallback) { return list.indexOf(picks[key])>=0 ? picks[key] : fallback; }
    return {
      vehicle:pick('vehicle',vehicles,vehicle), palette:pick('palette',Object.keys(swatches),palette),
      difficulty:pick('difficulty',['easy','regular','tricky'],'regular'),
      mission:pick('mission',['explore','deliver','rescue'],mission),
      hero:pick('hero',buddies,'auto')
    };
  }

  var engineNames = {
    cook:'Chef’s kitchen',farm:'Garden grower',pet:'Pet care',fish:'Fishing pond',bake:'Bakery',
    volley:'Volley',bowling:'Bowling',putt:'Mini golf',skate:'Skate park',hoops:'Hoops',
    crane:'Crane yard',dig:'Fossil dig',circuits:'Circuit lab',band:'Band practice',sail:'Sailing',
    build:'Workshop',color:'Paint',trail:'Trail',race:'Race',match:'Pairs',sequence:'Pattern',find:'Find'
  };
  var intents = {
    cook:'cook|cooking|chef|kitchen',farm:'gardening|garden grower|farming|grow crops|plant seeds|farm game',
    pet:'pet care|pet spa|pet salon|grooming|wash a puppy|feed the pets',
    fish:'go fishing|fishing|catch fish',bake:'bake|baking|bakery|cupcake shop',
    volley:'volley ?ball|volley|bounce the ball',bowling:'bowl|bowling',putt:'mini ?golf|putt|golf',
    skate:'skateboarding|skateboard|skate park|skating|skate',hoops:'hoops|basketball|shoot baskets',
    crane:'crane(?: yard)?|cranes|lift blocks',dig:'fossil dig|fossils?|dig(?:ging)?(?: for fossils?)?|excavate',
    circuits:'circuits?|circuit lab|connect wires|wire up',band:'band practice|band|play music|play drums|music game',
    sail:'sailing|sail|steer a boat',build:'workshop|build game|assembly',
    color:'color|colour|paint|painting|coloring|colouring',trail:'trails?|mazes?|trace',
    race:'races?|racing',match:'matching|pairs|match',sequence:'sequence|patterns?',find:'treasure hunt|hide and seek|find game'
  };
  var engineTopics={cook:'pizza',farm:'farm',pet:'puppies',fish:'ocean',bake:'baking',volley:'sports',bowling:'sports',
    putt:'sports',skate:'skating',hoops:'basketball',crane:'construction',dig:'dinosaurs',circuits:'science',band:'music',sail:'boats'};
  function editRoute(line,prior,format,remove) {
    if (format==='book' || /\b(automatic route|reset (?:the )?route|surprise me|pick the games)\b/.test(line)) return [];
    if (format && format!=='world' && (/\b(?:coloring|colouring) (?:book|page)\b/.test(line) ||
        /\b(?:game about|game featuring|page about|book about)\b/.test(line))) return [];
    // The activity in "a matching game with basketball" is matching.
    // "Matching, then basketball" still asks for two separate stops.
    if (format && format!=='world' && /\b(?:matching|memory|racing|drawing|coloring|colouring|sequence|pattern|maze) game (?:with|featuring|about)\b/.test(line) &&
        !/\b(?:then|next|after that|stops?|levels?)\b/.test(line)) return [];
    var hits=[], chosen=[], slot=-1, hasNew=false;
    Object.keys(intents).forEach(function(engine){
      var match, re=new RegExp('\\b(?:'+intents[engine]+')\\b','g');
      while ((match=re.exec(line))!==null) hits.push({index:match.index,id:engine});
    });
    var past=/\b(?:start over|reset(?! (?:the )?(?:rules|route))|forget everything)\b/.test(line)?[]:(prior.engines||[]).slice();
    hits.sort(function(a,b){return a.index-b.index;}).forEach(function(hit){
      var prefix=line.slice(0,hit.index);
      if (/\b(no|not|without|remove|drop|lose|skip|instead of|replace) (?:the |a )?$/.test(prefix)) {
        if (prior.play==='world' && prior.interests.length && past.indexOf(hit.id)<0 &&
            !/\b(start over|reset|forget everything)\b/.test(line)) past=course(prior);
        if (/\breplace (?:the |a )?$/.test(prefix)) slot=past.indexOf(hit.id);
        remove.push(hit.id);
      } else {
        chosen.push(hit.id);
        if (engineTopics[hit.id]) hasNew=true;
      }
    });
    if (slot>=0 && chosen.length) {
      past.splice(slot,1,chosen.shift());
      return past.concat(chosen);
    }
    if (remove.length) past=past.filter(function(v){return remove.indexOf(v)<0;});
    if (!hasNew && chosen.length && format!=='world' && chosen.length<2 && !/\b(add|append|then|next)\b/.test(line)) return [];
    if (chosen.length && !/\b(also|add|append|after that|next up|at the end)\b/.test(line)) {
      if (/\b(first|at the start|before the rest)\b/.test(line) && chosen.length===1) return chosen.concat(past);
      return chosen;
    }
    // A remixed or edited world can already have every stop pinned.
    // Keep the opening stops and make room at the end for explicit additions.
    if (chosen.length && past.length+chosen.length>prior.length &&
        /\b(add|append|also|next up|at the end)\b/.test(line) &&
        !/\b(six|6|longer|more turns)\b/.test(line)) {
      past=past.slice(0,Math.max(0,prior.length-chosen.length));
    }
    return past.concat(chosen);
  }
  var recommendations = {
    dinosaurs:['dig','crane','color','trail','match','race'],volcanoes:['dig','trail','crane','race'],
    robots:['circuits','build','band','sequence','crane','race'],construction:['crane','build','dig','race'],
    trucks:['crane','color','dig','race'],blocks:['crane','build','match','color'],
    farm:['farm','pet','cook','bake'],gardens:['farm','match','pet','cook'],pizza:['cook','farm','bake','race'],
    baking:['bake','cook','farm','color'],fruit:['farm','cook','bake','race'],puppies:['pet','color','farm','find'],
    cats:['pet','fish','color','find'],zoo:['pet','farm','trail','find'],music:['band','sequence','color','match'],
    guitars:['band','sequence','build','color'],piano:['band','sequence','match','race'],drums:['band','sequence','color','race'],
    ocean:['sail','fish','color','trail'],fish:['fish','sail','color','match'],beach:['volley','sail','fish','putt'],
    boats:['sail','fish','trail','color'],pirates:['sail','find','dig','trail'],sports:['volley','bowling','putt','skate','hoops','race'],
    basketball:['hoops','volley','putt','bowling'],tennis:['volley','bowling','putt','hoops'],skating:['skate','race','putt','hoops'],
    science:['circuits','dig','build','band'],lightning:[],space:[]
  };
  function course(brief,excluded) {
    var count=brief.length;
    function allowed(id){ return !excluded || excluded.indexOf(id)<0; }
    var result=(brief.engines||[]).filter(allowed);
    function add(engine){if(allowed(engine) && result.indexOf(engine)<0 && result.length<count) result.push(engine);}
    if (!excluded && !result.length && !(recommendations[brief.interests[0]]||[]).length) return route(brief);
    for (var i=0;i<6;i++) brief.interests.forEach(function(tag) {
      var options=recommendations[tag];
      if (options && options[i]) add(options[i]);
    });
    route(brief).concat(['color','find','match','sequence','trail','race']).forEach(add);
    if (excluded && result.length<count) {
      Object.keys(engineNames).forEach(add);
      var available=result.slice();
      while (available.length && result.length<count) result.push(available[result.length%available.length]);
    }
    return result.slice(0,count);
  }
  function hash(s) {
    var h=137;
    for(var j=0;j<s.length;j++) h=(h*131+s.charCodeAt(j))%999983;
    return h+1;
  }
  var engineArt={farm:'flower',cook:'pizza',pet:'puppy',fish:'fish',bake:'pizza',sail:'boat',volley:'soccer',skate:'rover',
    hoops:'soccer',putt:'soccer',bowling:'soccer',crane:'rover',dig:'dino',band:'guitar',circuits:'robot'};
  var sceneOptions={
    motifs:['rocket','rover','sub','train','plane','boat','dino','cat','castle','flower','fish','robot','puppy','soccer','unicorn','butterfly','pizza','guitar'],
    weathers:['clear','rain','snow','stars','sunset','mist'],poses:['rest','cheer','sit','peek','run'],
    obstacles:['none','wind','fog','rocks','current'],rewards:['gem','egg','badge','seed','star','shell']
  };
  // Both paths reuse the same sound bank in the same order. The last two
  // pages of each continuation also stand on their own for a four-page book.
  var forks={
    R:['Try a little help','Hiccup along',
      'A rabbit hiccuped back. The rocket blinked its lamps in time.',
      '{hero} tapped a rock. Hic, hic, tap! The robot danced.',
      'The rain joined the hiccup band. Hic, hic, drip! The engine purred.',
      'They played an encore inside a ring of clouds. The moon clapped twice!'],
    S:['Look for clues','Follow a squeak',
      'The soup pot squeaked. Inside was a tiny boat made of toast.',
      'The boat slipped past a sandwich and headed for the shore.',
      'A squeak came from the sand. Two little mice were fast asleep.',
      'The sock was their sleeping bag! The seal brought a mitten to trade.'],
    L:['Lift the moon','Roll it home',
      'The lion gave it a gentle nudge. It rolled in a silver circle.',
      'It rolled around a lollipop and down a hill.',
      'It rolled under a ladder. A moth waved from a little red cart.',
      'Click! The moon fit the cart like a lamp. Off rolled the moth family!'],
    K:['Offer a snack','Fly the kite',
      'Up it flew, trailing a ribbon as pink as birthday cake.',
      'A cow looked up. The kite drew two long whiskers in the sky.',
      'Over the cookie shop, a tiny paw waved from the kite.',
      'A brave little cat sailed home with a cloud for a birthday pillow.'],
    G:['Play the strings','Honk back',
      'A goat honked high. The guitar answered low.',
      'A girl rolled out a red rug for the honking band.',
      'Honk, honk! A parade marched through the gate.',
      'A goose handed {hero} a golden feather. The band had a new leader!'],
    F:['Try a beat','Wind it backwards',
      'A little fish on the lid swam backwards.',
      'The clock hands turned into a fork and spun in a circle.',
      'A tiny foot popped out. The box began to walk backwards!',
      'It bowed to its biggest fan, the fox. The fox bowed backwards too.'],
    SH:['Set sail','Take to the sky',
      'The sheep put on a shell for a helmet.',
      'A striped shirt puffed into a great big balloon.',
      'A shower of bubbles lifted the shoe over the trees.',
      'The first flying ship with laces! The sheep tied them in a bow.'],
    CH:['Play a concert','Invite the ants',
      'A cherry rolled up with six singing ants on top.',
      'They built a little stage out of chips.',
      'The ants sang so high that the cheese bounced into the air.',
      'The chicken handed each ant a chocolate hat. Six tiny bows!'],
    TH:['Lead the march','Host a race',
      'One ant set up a thorn to mark the start.',
      'Two ants stretched a piece of thread across the finish.',
      'Who would win? Before {hero} could think, the ants linked arms.',
      'They crossed the line together in thirty tiny steps. Three winners!'],
    P:['Draw a feast','Draw a boat',
      'A pumpkin boat floated out of the pen.',
      'A wedge of pie made a fine sail.',
      'They drew a pizza sea and floated past islands of cheese.',
      'The pig lowered a pan for an anchor. Lunch was all around them!'],
    B:['Try some folds','Make wings',
      'A bus rolled by. The page fluttered in the breeze.',
      'The bee folded the corners around a ball of fluff.',
      'Two paper wings! The bee flew right over a toy boat.',
      'A bear asked for a flying lesson. They made two giant wings.'],
    M:['Scoop it out','Stir the moon',
      'A monkey brought a spoon with a star on it.',
      'One stir made a tiny mountain of foam.',
      'Round went the spoon. The moon in the mug broke into little stars.',
      'The mouse sipped the milk. A moonlit mustache shone on each cheek.'],
    N:['Catch the hats','Send them back',
      'One hat spun around like a nut on a string.',
      'Another danced around a curly noodle.',
      'A breeze lifted the hats like a net and carried them up a tree.',
      'A bird hung them around the nest. Nine little hammocks for nine eggs!'],
    T:['Catch the cake','Join the dance',
      'A tiger waved a napkin like a flag.',
      'The cake did a little spin on one toe.',
      'A turtle played a tiny drum. The cake jumped to the beat.',
      'With one last bounce it landed on ten plates in ten perfect pieces!'],
    D:['Bring chairs','Make a picnic',
      'A dog rolled out a tiny blanket.',
      'A duck brought a basket full of peas.',
      '{hero} set out doll cups on a soft green rug.',
      'A dinosaur poured tea from a thimble. A whole picnic fit on one leaf!'],
    V:['Find a string','Try a solo',
      'A beetle in a silver vest leaned in to listen.',
      'The vegetable cart stopped rolling. One low note filled the square.',
      'The note floated into a vase and came out as a tiny tune.',
      'A volcano hummed itself to sleep. The whole town whispered, “Bravo!”'],
    Z:['Catch the pocket','Tickle it',
      'It giggled all the way down a zigzag slide.',
      'It rolled into a round zero and bounced right back.',
      'One last tickle and zip! A tiny striped tent popped open.',
      'Inside, a zebra was telling jokes. There was a seat for {hero}!'],
    J:['Peek inside','Sing along',
      'The jar hummed as high as a jet in the sky.',
      'A little jeep rolled by and honked in time.',
      'The jar sang a song about jam. The toast jumped up to dance.',
      'A little juice glass rang like a bell. Breakfast had a brand new band!']
  };
  function enrich(a,b,catalog) {
    if(!a) return null;
    var root=hash([b.sound,b.interests.join(','),b.tone,b.revision,b.play,JSON.stringify(a.design||{}),(b.engines||[]).join(',')].join('|'));
    var engines=a.play==='world'?course(b):null;
    var mood={calm:['mist','stars','clear','sunset'],silly:['sunset','rain','clear','snow'],adventure:['clear','mist','rain','stars','sunset']}[b.tone];
    function scene(s,i,alt) {
      var id=hash(root+'/'+i+'/'+alt), engine=engines && engines[i], art=motifsByTag[b.interests[i%b.interests.length]];
      var motif=(engine && engineArt[engine]) || art || {space:'rocket',mountain:'rover',jungle:'butterfly',snow:'train',forest:'flower',
        beach:'boat',sea:'fish',sky:'plane',candy:'castle'}[s.world] || 'flower';
      if (a.play==='color'||engine==='color') motif=picture(a,i,engines);
      if (a.kind==='book' && sceneOptions.motifs.indexOf(s.word)>=0) motif=s.word;
      return {key:id,motif:motif,weather:s.world==='snow'?'snow':mood[(root+i+alt)%mood.length],
        pose:i===a.steps.length-1?(b.tone==='calm'?'sit':'cheer'):sceneOptions.poses[(root+i+alt)%5],layout:(root+i+alt)%4};
    }
    a.steps.forEach(function(step,i){ step.scene=scene(step,i,0); });
    if (engines) {
      var difficulty=a.design.difficulty, rules=b.rules||{};
      a.levels=engines.map(function(engine,i) {
        var seed=hash(root+'-'+engine+'-'+i), obstacles=sceneOptions.obstacles;
        return {engine:engine,variant:(root+i)%3,seed:seed,
          goal:Math.min(difficulty==='easy'?3:5,rules.goal||({easy:2,regular:3,tricky:4}[difficulty])+(i>=3?1:0)),
          obstacle:difficulty==='easy'?'none':rules.obstacle||obstacles[1+seed%4],
          reward:rules.reward||sceneOptions.rewards[(root+i)%6],scene:a.steps[i].scene};
      });
    }
    if (a.kind==='book') {
      var branch=storyFor(b,catalog).branch || forks[b.sound];
      var hero={bee:'Bim',bunny:'Pip',cat:'Miso',dino:'Dot',dragon:'Cinder',fox:'Flick',frog:'Puddle',lion:'Sunny',
        octopus:'Inky',panda:'Bao',penguin:'Pebble',unicorn:'Wisp'}[a.buddy];
      if (branch) a.fork={left:branch[0],right:branch[1],alternate:a.steps.slice(2).map(function(step,index){
        var line=branch[branch.length-(b.length-2)+index].replace(/\{hero\}/g,hero);
        return {word:step.word,emoji:step.emoji,item:step.item,world:step.world,text:line,scene:scene(step,index+2,1)};
      })};
    }
    return a;
  }

  function choosePlay(line,prior) {
    // Use the format the adult requested first. A story can be set in
    // a world, and a world can contain a coloring stop.
    var named=/\b(colou?ring (?:books?|pages?)|storybooks?|books?|story|stories|whole world|full world|world with|adventure with)\b/.exec(line);
    if (named) {
      if (/^colou?ring /.test(named[0])) return 'color';
      if (/world|adventure/.test(named[0])) return 'world';
      return 'book';
    }
    if (prior.kind==='book' && /\b(?:pages?|scenes?|endings?|plot|illustrations?|chapter)\b/.test(line) &&
        !/\b(game|games|world|play|puzzle|activity|coloring|colouring)\b/.test(line)) return 'book';
    if (/\b(coloring|colouring|color in|colour in|paint by|painting|paint a|paint the|color a|colour a|color the|colour the|color page|art studio|draw a|draw the|drawing game)\b/.test(line) ||
        /\b(?:let s|to|just|can|please|want to|make it) (?:color|colour|draw|paint)\b/.test(line) ||
        /^ (?:color|colour|draw|paint) $/.test(line)) return 'color';
    if (/\b(book|books|storybook|storybooks|story|stories|read|picture book)\b/.test(line)) return 'book';
    if (/\b(world|worlds|adventure|quest|journey|mission map|mini app|mini world|everything together)\b/.test(line)) return 'world';
    if (/\b(matching|match|pairs|pair|memory)\b/.test(line)) return 'match';
    if (/\b(sequence|sequences|pattern|patterns|repeat|follow the lights|in order)\b/.test(line)) return 'sequence';
    if (/\b(maze|mazes|route|trail|trace|connect the dots|path|paths|road map)\b/.test(line)) return 'trail';
    if (/\b(races?|racing|racer|speedway|driving|racecar|racecars|drive a|drive the)\b/.test(line)) return 'race';
    if (/\b(build game|building game|construction game|build a toy|assemble a|building challenge)\b/.test(line)) return 'build';
    if (/\b(assemble|assembling|build|builder|building|workshop|put together)\b/.test(line) &&
        !/\b(build|building) (?:me |us )?(?:a |an |the )?(?:game|activity|app|new game|level|puzzle)\b/.test(line)) return 'build';
    if (/\b(find|hunt|search|spot|hide and seek|hidden|seek)\b/.test(line)) return 'find';
    if (/\b(game|games|play|puzzle|activity)\b/.test(line)) return prior.kind==='book' ? 'world' : prior.play;
    return null;
  }

  function reviseDesign(line,prior,brief,catalog) {
    var old = design({interests:prior.interests},catalog);
    var next = design(brief,catalog);
    var startOver = /\b(start over|reset(?! (?:the )?(?:rules|route))|forget everything|replace everything)\b/.test(line);
    // Keep deliberate choices when adding a theme, while a newly inferred
    // setting can take over if the previous option was just its default.
    if (prior.design && !startOver) {
      var previous = design(prior,catalog);
      Object.keys(old).forEach(function(key) {
        if (previous[key]!==old[key]) next[key]=previous[key];
      });
    }
    function choose(key,patterns) {
      var chosen = -1;
      Object.keys(patterns).forEach(function(option){
        var matcher = new RegExp('\\b(?:'+patterns[option]+')\\b','g');
        var m;
        while ((m=matcher.exec(line))!==null) {
          if (m.index>chosen && !/\b(no|remove|not|drop|without|skip|instead of|replace) (?:the |a |an )?$/.test(line.slice(0,m.index))) {
            chosen=m.index;
            next[key]=option;
          }
        }
      });
    }
    choose('vehicle',{
      rocket:'rockets?|spaceships?|space ships?|space shuttles?',
      rover:'rovers?|trucks?|race ?cars?|cars?|buggy|buggies|jeeps?',
      sub:'sub|submarines?|submersible',train:'trains?|locomotives?',
      plane:'planes?|airplanes?|aeroplanes?|jets?',boat:'boats?|pirate ships?|sailboats?|yachts?'
    });
    choose('palette',{
      sunset:'sunset|orange|coral|red|yellow|golden|warm colors?',
      lagoon:'lagoon|blue|turquoise|aqua|teal|cool colors?',
      mint:'mint|green|lime',berry:'berry|purple|violet|pink|lavender|lilac'
    });
    choose('difficulty',{
      easy:'easy|easier|easiest|simple|simpler|beginner|gentle|slow|slower|relaxed',
      regular:'regular|normal|medium|standard',
      tricky:'tricky|trickier|challenging|difficult|harder|hard(?! time| for| to| sound)|fast|faster|expert|more challenging'
    });
    choose('mission',{
      rescue:'rescue|save|saving|help a|help the|rescuing|lost friend',
      deliver:'deliver|delivering|delivery|post office|postman|mail carrier|drop off',
      explore:'explore|exploring|explorer|exploration|discover|discovery|sightseeing'
    });
    var hero = '(?:hero|pilot|driver|lead|captain|character|buddy|friend|main character|guide|sidekick|star)';
    var names = buddies.slice(1).concat(['dinosaur','rabbit','kitten']).join('|');
    var lead = new RegExp('\\b('+names+') (?:as (?:our |my |a |the )?|is (?:our |my |a |the )?)?'+hero+'\\b').exec(line);
    var direct = new RegExp('\\b(?:'+hero+' (?:is |to |as |to be )?|play as |star(?:ring)? |led by |make the |make it |be |use )(?:(?:a|the|an) )?('+names+')\\b').exec(line);
    var buddy = (lead || direct || [])[1];
    if (buddy) next.hero = {dinosaur:'dino',rabbit:'bunny',kitten:'cat'}[buddy] || buddy;
    if (/\b(auto hero|surprise me|pick the hero|choose my hero)\b/.test(line)) next.hero='auto';
    return next;
  }

  function editRules(line,prior) {
    var rules={}, saved=prior.play==='world' && prior.rules;
    if (saved && !/\b(reset rules|clear rules|reset(?! (?:the )?route)|start over|pick the rules)\b/.test(line)) {
      if (saved.goal>=2 && saved.goal<=5 && Math.floor(saved.goal)===saved.goal) rules.goal=saved.goal;
      if (sceneOptions.rewards.indexOf(saved.reward)>=0) rules.reward=saved.reward;
      if (sceneOptions.obstacles.indexOf(saved.obstacle)>=0) rules.obstacle=saved.obstacle;
    }
    var amount=/\b(two|three|four|five|[2-5]) (?:rounds?|targets?|baskets?|holes?|goals?|shots?|per game|of each)\b/.exec(line);
    if (amount) rules.goal=({two:2,three:3,four:4,five:5})[amount[1]]||Number(amount[1]);
    var gift=/\b(?:earn|collect|gather|reward|win|unlock|prize|give (?:me|them|her|him)|use) (?:us |with |some |a |an |the |golden |magic |little |shiny |[2-5] |two |three |four |five )*(gems?|eggs?|badges?|seeds?|stars?|shells?|seashells?|diamonds?|medals?)\b/.exec(line);
    if(gift) {
      var tag=gift[1].replace(/s$/,'');
      rules.reward=({seashell:'shell',diamond:'gem',medal:'badge'})[tag]||tag;
    }
    var challenge=/\b(no obstacles?|without obstacles?|no wind|windy|wind|foggy|fog|rocks|rocky|ocean current|strong current|currents)\b/.exec(line);
    if (challenge) {
      var token=challenge[1];
      rules.obstacle=/^no |^without /.test(token)?'none':/^wind/.test(token)?'wind':/^fog/.test(token)?'fog':/^rock/.test(token)?'rocks':'current';
    }
    if (/\b(varied rewards|surprise rewards|choose the prizes)\b/.test(line)) delete rules.reward;
    if (/\b(varied goals|auto goals)\b/.test(line)) delete rules.goal;
    if (/\b(varied obstacles|auto obstacles)\b/.test(line)) delete rules.obstacle;
    return Object.keys(rules).length?rules:null;
  }

  function parse(message, previous, catalog, defaults) {
    var prior = previous || defaults;
    var result = {kind:prior.kind, sound:prior.sound, play:prior.play, length:prior.length,
      tone:prior.tone, revision:previous ? (prior.revision + 1) % 100 : 0, interests:[]};
    var line = ' ' + clean(message) + ' ';
    var format = /\b(?:reset (?:the )?route|automatic route)\b/.test(line) ? 'world' : choosePlay(line,prior);
    var hits = [], removed = [], added = [];
    catalog.interests.forEach(function (interest) {
      [interest.tag].concat(interest.aliases).forEach(function (name) {
        var phrase = clean(name);
        // A format or role requested by the adult is not itself a second theme.
        if (phrase==='hero' || (format==='race' && phrase==='racing') ||
            (format==='trail' && /^(?:maze|mazes)$/.test(phrase)) || (format==='color' && /^(?:draw|drawing|paint|coloring|colour|colouring|painting|colors)$/.test(phrase))) return;
        var i = line.indexOf(' ' + phrase + ' ');
        if (i >= 0) hits.push({at:i, end:i + phrase.length + 1, name:interest.tag});
      });
    });
    // Longest match wins, so "fire trucks" doesn't add an unrelated truck.
    var end = -1;
    hits.sort(function(a,b){return a.at-b.at || b.end-a.end;}).forEach(function (hit) {
      if (hit.at < end) return;
      end = hit.end;
      var negative = /\b(no|no more|not|without|remove|drop|lose|skip|forget|minus|instead of|replace|do not include|don t like|doesn t like)(?: the| a| an)?$/.test(line.slice(0, hit.at));
      var list = negative ? removed : added;
      if (list.indexOf(hit.name) === -1) list.push(hit.name);
    });
    var clear = /\b(only|just|start over|instead|replace everything|change the theme|switch to|forget everything)\b/.test(line) && added.length > 0;
    result.interests = added.concat(clear ? [] : prior.interests.filter(function (name) {
      return removed.indexOf(name) < 0 && added.indexOf(name) < 0;
    })).slice(0,5);

    var soundKeys = Object.keys(catalog.words).join('|').toLowerCase();
    var slash = new RegExp('/(' + soundKeys + ')/','i').exec(String(message));
    var target = new RegExp('\\b(?:letter|sound|practice|practicing|working on|use|target|try|switch to|with|for) (?:the )?(' + soundKeys + ')\\b').exec(line);
    var label = new RegExp('\\b(' + soundKeys + ') (?:sound|words|practice|instead)\\b').exec(line);
    var lone = new RegExp('^ ('+soundKeys+') $').exec(line);
    var upper = new RegExp('\\b(' + soundKeys.toUpperCase() + ')\\b').exec(String(message).replace(/[’']S\b/g,''));
    var match = slash || target || label || lone || upper;
    if (match) result.sound = match[1].toUpperCase();

    var excluded=[];
    var engines=editRoute(line,prior,format,excluded);
    if ((engines.length || excluded.length) && format!=='book') format='world';
    if (format==='book') {
      result.kind='book';
      if (modes.indexOf(result.play)>=0) result.play='find';
    } else if (format) { result.kind='game'; result.play=format; }
    if (/\b(short|shorter|quick|four pages|four turns|4 pages|4 turns|easy|easier|fewer|simpler|four stops?|4 stops?|four levels?|4 levels?)\b/.test(line)) result.length=4;
    if (/\b(long|longer|six pages|six turns|6 pages|6 turns|harder|more pages|more turns|six stops?|6 stops?|six levels?|6 levels?)\b/.test(line)) result.length=6;
    if (/\b(not silly|less silly)\b/.test(line)) result.tone='adventure';
    else if (/\b(quiet|calm|calmer|bedtime|gentle|soothing|cozy|sleepy|peaceful|soft|relaxing)\b/.test(line)) result.tone='calm';
    else if (/\b(silly|sillier|funny|funnier|goofy|giggles|make me laugh|wacky)\b/.test(line)) result.tone='silly';
    else if (/\b(exciting|adventure|adventurous|brave|quest|epic|mystery|action|not silly)\b/.test(line)) result.tone='adventure';
    // Keep the same plot while changing settings. Asking for another
    // adventure deliberately switches to the second manuscript.
    if (result.kind==='book' && previous && prior.kind==='book') {
      var another=/\b(another|new story|different story|fresh plot|new plot|new book|surprise me|try again)\b/.test(line);
      result.revision=(prior.revision+(another?2:4))%100;
    }
    if (result.kind==='book' && modes.indexOf(result.play)>=0) result.play='find';
    if (result.kind==='game' && modes.indexOf(result.play)>=0) {
      if (!result.interests.length && format==='color') result.interests=['art'];
      if (!result.interests.length && format==='race') result.interests=['cars'];
      if (!result.interests.length && format==='trail') result.interests=['puzzles'];
      if(result.play==='world' && engines.length) {
        result.engines=engines.slice(0,result.length);
        if(!result.interests.length) result.interests=[engineTopics[engines[0]]||'puzzles'];
      }
      // Pin the visible itinerary after a removal. Otherwise a recommendation
      // could immediately restore the very stop the adult just ruled out.
      if (result.play==='world' && excluded.length) result.engines=course(result,excluded);
      var rules=result.play==='world'?editRules(line,prior):null;
      if (rules) result.rules=rules;
      result.design=reviseDesign(line,prior,result,catalog);
    }
    return result;
  }

  // Each sound has a little cast and its own way of finding the route.
  // The marked word must resolve to an exact initial word in the local bank.
  // Short journeys use beats 0,1,3,5 so the setup and payoff always survive.
  var beats = {
    R:['A *rabbit* brought the map.','A *robot* drew a curly stripe.','Two *rose* stamps matched!','A round *rock* pointed the way.','The *rain* tapped out a beat.','A *ring* of lights came on!'],
    S:['The *sun* peeked out.','A *seal* dabbed on dots.','Each *sock* found its twin.','An arrow appeared in the *sand*.','Bubbles of *soap* danced in a row.','Time for a picnic and a *sandwich*!'],
    L:['A *lion* waved the team over.','A *leaf* made a perfect stamp.','A pair of keys fit the *lock*.','A *ladder* led to a lookout.','A little *lamp* blinked twice.','A *lemon* cake waited for everyone!'],
    K:['A *cat* brought a tiny map.','A *cow* drew little spots.','Two prints made a *key*.','A *kite* tugged toward the trail.','A *king* tapped his toes.','Everyone shared a *cake*!'],
    G:['A *goat* trotted over.','A *girl* drew golden lines.','The pairs made a *game*.','A little *gate* swung wide.','A *goose* played a tune.','A *guitar* rang out!'],
    F:['A *fox* brought a letter.','A *fish* painted wavy lines.','Both prints came from one *foot*.','The trail curved past a *farm*.','A *fork* tapped a tin cup.','The whole *fan* club cheered!'],
    SH:['A *sheep* came to help.','A *shell* made a swirl.','Each *shoe* had a match.','A *ship* flashed a light.','A *shark* hummed along.','A *shower* of stars fell!'],
    CH:['A *chicken* had an idea.','A *cherry* made a round stamp.','Two *chocolate* coins matched.','A tiny *chair* marked the path.','A mouse tapped on a box of *chips*.','Even the mice shared their *cheese*!'],
    TH:['A tiny *thumb* tapped the map.','There were *three* shiny dots.','A *thorn* held two little notes.','A silver *thread* marked the trail.','Time to *think* about the pattern.','All *thirty* friends cheered!'],
    P:['A *pig* brought a map.','A *pen* made a curly line.','Two splashes of *paint* matched.','A *pumpkin* lit the trail.','A spoon tapped on a *pan*.','Time for a *pizza* party!'],
    B:['A *bear* found a map.','A *bee* painted tiny stripes.','Two stamps fit the *book*.','A little *boat* flashed a light.','A *ball* bounced to the beat.','A whole *bus* of friends waved!'],
    M:['A *mouse* brought a map.','A *monkey* painted little curls.','Two dots decorated a *mug*.','The trail curved past a *mountain*.','The *moon* blinked twice.','Time for warm *milk* and cookies!'],
    N:['A bird brought a map from its *nest*.','A little *nose* made a dot.','Two *nut* shells fit together.','A *noodle* made a squiggly arrow.','A *nail* tapped the bell.','All *nine* friends danced!'],
    T:['A *tiger* brought the map.','A *toe* made a funny stamp.','Two halves made a *toy*.','A *turtle* pointed ahead.','A little *top* spun to the beat.','All *ten* friends cheered!'],
    D:['A *dog* brought a letter.','A *duck* drew wavy lines.','Two keys fit one *door*.','A *deer* pointed ahead.','A *dinosaur* tapped a beat.','Even the little *doll* danced!'],
    V:['A *van* rolled up with a map.','A *vest* got matching stripes.','Twin flowers filled a *vase*.','A *volcano* puffed out a clue.','A *violin* played a tune.','A friend made a *video* of the parade!'],
    Z:['A *zebra* brought a map.','One stripe looked like a *zipper*.','There were *zero* pairs left.','A *zigzag* led the way.','Zip, *zip*, went the lights.','The whole *zoo* cheered!'],
    J:['A *jeep* brought a map.','A *jar* held shiny paint.','Two buttons fit a *jacket*.','A *giraffe* spotted the trail.','A *jet* blinked its lights.','Time for toast and *jam*!']
  };
  // One keepsake for each interest, with a small surprise when it opens.
  var treats = {
    lightning:'storm drum',space:'moon seed',dinosaurs:'speckled egg',ocean:'pearl shell',dragons:'dragon flute',
    puppies:'squeaky bone',cats:'ball of yarn',trains:'silver whistle',unicorns:'glitter comb',robots:'windup gear',
    trucks:'tall tire',cars:'checkered flag',construction:'golden brick',blocks:'star block',castles:'tower bell',
    princesses:'pearl crown',pirates:'treasure chest',fairies:'acorn lamp',magic:'wand',superheroes:'shiny cape',
    mermaids:'sea crown',sharks:'fin badge',whales:'whale whistle',dolphins:'wave hoop',fish:'bubble pearl',
    turtles:'shell button',octopuses:'ink bottle',beach:'sand bucket',boats:'sail',airplanes:'paper wing',
    'fire trucks':'little red bell',bikes:'wheel bell',soccer:'soccer ball',basketball:'golden hoop',
    baseball:'baseball cap',football:'lucky jersey',tennis:'tennis racket',hockey:'hockey puck',
    swimming:'pool float',sports:'gold medal',skating:'tiny skate',dancing:'dance ribbon',music:'music box',
    guitars:'guitar pick',piano:'piano key',drums:'drumstick',art:'paintbrush',rainbows:'rainbow ribbon',
    stars:'shooting star',weather:'rain cloud',snow:'snow globe',camping:'lantern',forest:'pine cone',
    jungle:'jungle drum',mountains:'mountain crystal',volcanoes:'lava stone',gardens:'flower seed',
    bugs:'ladybug badge',butterflies:'butterfly kite',bees:'honey pot',frogs:'lily pad',pandas:'bamboo flute',
    bears:'teddy bear',bunnies:'carrot cake',penguins:'ice crown',horses:'horseshoe',farm:'barn bell',
    birds:'golden feather',lions:'lion mask',foxes:'fluffy scarf',zoo:'paw print',pizza:'pizza box',
    baking:'cupcake', 'ice cream':'sprinkle cone',candy:'candy cane',fruit:'magic melon',birthdays:'birthday box',
    buses:'golden ticket',puzzles:'puzzle piece',bubbles:'bubble wand',kites:'kite tail',monsters:'fuzzy hat',
    science:'telescope',libraries:'storybook'
  };

  function journey(brief,catalog,id,topics,bank,names,places,motifs,label) {
    var main=topics[0], plan=design(brief,catalog), mission=plan.mission;
    var buddy=plan.hero==='auto'?main.buddy:plan.hero;
    var hero=names[buddy], ride=plan.vehicle, stop=places[main.world], thing=treats[main.tag];
    var variant=(brief.revision||0)%3;
    // Objects the child can carry or friends they can help can be secondary
    // interests, e.g. “a dinosaur train that delivers pizza”.
    var visitor='firefly';
    if (mission==='deliver') {
      topics.some(function(topic) {
        if (['pizza','baking','ice cream','fruit','candy','birthdays','libraries','soccer','baseball','basketball','art'].indexOf(topic.tag)<0) return false;
        thing=treats[topic.tag];
        return true;
      });
    }
    if (mission==='rescue') {
      var friends={puppies:'puppy',cats:'kitten',dinosaurs:'dinosaur',dragons:'baby dragon',penguins:'penguin',
        mermaids:'mermaid',whales:'whale',dolphins:'dolphin',turtles:'turtle',bunnies:'bunny',horses:'pony',robots:'robot',unicorns:'unicorn'};
      topics.some(function(topic) {
        if (!friends[topic.tag]) return false;
        visitor=friends[topic.tag];
        return true;
      });
    }
    var second=topics[1]||main, shapes=motifs[second.tag]||second.tag;
    // The picture on a vehicle is a motif, never a copy of the vehicle.
    if (motifsByTag[second.tag]===ride && ['trains','boats','airplanes'].indexOf(second.tag)>=0) {
      shapes={train:'tiny tracks',boat:'curly waves',plane:'fluffy clouds'}[ride];
    }
    var path=brief.play==='world'?course(brief):[];
    // The director can repeat a board or put it anywhere. Each beat
    // describes that board, independent of its position along the journey.
    var actions={
      dig:['brushed sand off a fossil','spotted a tiny fossil','dug up a shiny fossil'],
      crane:['lifted a block with the crane','swung the crane into place','stacked blocks with the crane'],
      cook:['hurried into the kitchen','picked up a wooden spoon','put on a chef’s hat'],
      pet:['washed a little pet','made a pet squeaky clean','gave a pet a treat'],
      bake:['mixed cookie dough','made a cookie at the bakery','decorated a cookie'],
      fish:['went fishing','spotted a fish','caught a wiggly fish'],
      farm:['planted a garden','watered the seeds','watched the garden grow'],
      putt:['lined up a putt','tapped the golf ball','made a tricky putt'],
      hoops:['aimed for the hoop','bounced a basketball','sent a ball through the hoop'],
      skate:['rolled down a ramp','tried a skateboard trick','zoomed through the skate park'],
      volley:['sent the ball over the net','started a volley','saved a ball by the net'],
      bowling:['rolled a bowling ball','aimed at the pins','sent the pins tumbling'],
      circuits:['lit up a circuit','joined two wires','traced a glowing circuit'],
      band:['played a tune','led the band','made up a melody'],
      sail:['set sail','raised the sail','sailed over a wave'],
      color:['painted the '+ride,'picked a bright color','added a splash of paint'],
      find:['found a clue','started a treasure hunt','searched for a hidden picture'],
      build:['built a '+ride,'assembled the '+ride,'opened the workshop'],
      match:['found a pair','matched two pictures','turned over a matching pair'],
      sequence:['copied a pattern','tapped out a pattern','worked out the pattern'],
      race:['raced around the bend','joined the race','zoomed past the finish line'],
      trail:['traced a path','took a winding trail','followed a dotted path']
    };
    var stages=brief.length===6?[0,1,2,3,4,5]:[0,1,3,5];
    var title=label+({world:{rescue:' Rescue',deliver:' Express',explore:' Expedition'}[mission],
      build:' Workshop',color:' Paint Party',race:' Rally',trail:' Trail'})[brief.play];
    var activity={id:id,kind:'game',sound:brief.sound,buddy:buddy,world:main.world,play:brief.play,
      title:title,interests:brief.interests.slice(),design:plan};
    var present=/^[aeiou]/.test(thing)?'An ':'A ';
    var first={build:'opened a '+ride+' shop',
      race:'hopped into a '+ride,trail:'set off in a '+ride}[brief.play];
    var goal={rescue:'to help a lost '+visitor,deliver:'to bring a parcel to '+stop,explore:'to find the hidden '+thing}[mission];
    var finish={rescue:'Home at last! The '+visitor+' did a happy dance.',
      deliver:'At '+stop+', the parcel popped open. '+present+thing+'!',
      explore:'There it was! The '+thing+' sparkled in the light.'}[mission];
    var turn={rescue:'The '+visitor+' knew that '+thing+'!',deliver:'The parcel began to wiggle.',explore:'Something twinkled up ahead.'}[mission];
    var reveal=['A trail of tiny stars appeared.','A bright dotted path curled away.','An arrow twinkled in the distance.'][variant];
    function chapter(stage,index) {
      var text;
      if (brief.play==='world') {
        var act=actions[path[index]][(index+variant)%3];
        if (path[index]==='color') {
          var painting=picture(activity,index,path);
          var topicName={sub:'submarine',dino:'dinosaur',soccer:'soccer ball'}[painting]||painting;
          act=['painted the ','added color to the ','mixed paints for the '][(index+variant)%3]+topicName;
        }
        var pictures=topics[index%topics.length], detail=motifs[pictures.tag]||pictures.tag;
        var beat=hero+' '+act;
        if (stage===0) return beat+' '+goal+'.';
        if (stage===5) return beat+'. '+finish;
        if (stage===1) return beat+'. '+(brief.tone==='calm'?'A soft glow appeared.':reveal);
        if (stage===2) return beat+'. A map of '+detail+' lit up!'+(brief.tone==='silly'?' A cloud sneezed!':'');
        if (stage===3) return beat+'. '+turn+(brief.tone==='calm'?' The wind whispered.':
            brief.length===4 && brief.tone==='silly'?' A cloud sneezed!':'');
        return beat+'. A flag with '+detail+' waved up ahead.';
      }
      if (stage===0) text=hero+' '+first+' '+goal+'.';
      if (stage===1) text=hero+' spotted a picture of '+shapes+'. '+reveal;
      if (stage===2) text='Matching pictures of '+(topics[2] ? motifs[topics[2].tag]||topics[2].tag : 'stars')+' lit up the map.';
      if (stage===3) text=turn;
      if (stage===4) text='A tune about '+(topics[4] ? motifs[topics[4].tag]||topics[4].tag : shapes)+' played over and over.';
      if (stage===5) text=finish;
      if (brief.play==='color') {
        var drawing=picture(activity,index);
        var pic={sub:'submarine',dino:'dinosaur',soccer:'soccer ball'}[drawing]||drawing;
        if (stage===0) text=hero+' painted a '+pic+' '+goal+'.';
        else if (stage===5) text='The painted '+pic+' came alive! '+finish;
        else text='The painted '+pic+' '+{1:'showed a map of '+stop,2:'pointed to a hidden door',
          3:'left a glow',4:'hummed a little tune'}[stage]+'.'+(stage===3?' '+turn:'');
      } else if (brief.play==='build') {
        if (stage===1) text='The first '+ride+' wore a badge with '+shapes+'.';
        if (stage===2) text='Another '+ride+' rolled out of the workshop.';
        if (stage===3) text='Click! The new parts fit. '+turn;
        if (stage===4) text='The crew fitted a little bell to the next '+ride+'.';
      } else if (brief.play==='race') {
        if (stage===1) text='Flags with '+shapes+' marked the first bend.';
        if (stage===2) text=hero+' zipped through a tunnel of twinkling lights.';
        if (stage===3) text='Around the bend! '+turn;
        if (stage===4) text='The finish line came into view.';
      } else if (brief.play==='trail') {
        if (stage===2) text='The winding trail led to a tunnel.';
        if (stage===3) text='The dots made a path through the mist. '+turn;
        if (stage===4) text='The path curled into a spiral.';
      }
      if (stage===2 && brief.tone==='silly') text+=' A cloud sneezed!';
      if (stage===3 && brief.tone==='calm') text+=' The wind whispered.';
      if (stage===3 && brief.length===4 && brief.tone==='silly') text+=' A cloud sneezed!';
      return text;
    }
    activity.steps=stages.map(function(stage,i){
      var topic=topics[i%topics.length], cue=beats[brief.sound][stage];
      var target=cue.split('*')[1];
      var entry=bank.filter(function(w){return w.word===target;})[0];
      return {word:entry.word,emoji:entry.emoji,text:chapter(stage,i)+' '+cue.replace(/\*/g,''),world:topic.world,item:topic.item};
    });
    return activity;
  }

  // Short readings omit the two middle beats. Each remaining page still
  // contains one of the sound bank's exact words in a complete sentence.
  function storyFor(brief,catalog) {
    var more=catalog.moreStories;
    return brief.kind==='book' && Math.floor((brief.revision||0)/2)%2===1 && more && more[brief.sound] || catalog.stories[brief.sound];
  }
  function base(brief, catalog, id) {
    function theme(tag) { return catalog.interests.filter(function(t){return t.tag===tag;})[0]; }
    var topics = brief.interests.map(theme), main=topics[0], bank=catalog.words[brief.sound];
    var script = storyFor(brief,catalog);
    if (!main || !bank || !script || topics.some(function(t){return !t;})) return null;
    var names = {bee:'Bim',bunny:'Pip',cat:'Miso',dino:'Dot',dragon:'Cinder',fox:'Flick',
      frog:'Puddle',lion:'Sunny',octopus:'Inky',panda:'Bao',penguin:'Pebble',unicorn:'Wisp'};
    var places = {space:'Moon Harbor',sky:'Cloud City',beach:'Seashell Bay',candy:'Sugar Hill',
      forest:'Fern Hollow',jungle:'Mango Falls',sea:'Coral Cove',snow:'Snowdrop Lake',mountain:'Echo Peak'};
    var motifs = {
      lightning:'lightning bolts',space:'planets',ocean:'ocean waves',construction:'cranes',
      magic:'magic wands',beach:'seashells',soccer:'soccer balls',basketball:'basketballs',
      baseball:'baseballs',football:'footballs',tennis:'tennis rackets',hockey:'hockey sticks',
      swimming:'swimmers',sports:'sports teams',skating:'skates',dancing:'dancers',
      music:'musical notes',piano:'piano keys',art:'paintbrushes',weather:'rain clouds',
      snow:'snowflakes',camping:'tents',forest:'pine trees',jungle:'jungle vines',farm:'farm animals',
      zoo:'zoo animals',baking:'cupcakes',birthdays:'birthday cakes',science:'magnets'
    };
    var subject = brief.interests.slice(0,2).map(function(tag){return motifs[tag]||tag;}).join(' and ');
    var values = {hero:names[main.buddy],place:places[main.world],theme:subject};
    function fill(line) {
      return line.replace(/\{(hero|place|theme)\}/g,function(full,key){return values[key];});
    }
    var title=fill(script.title);
    if (brief.kind==='game') {
      var special = {octopuses:'octopus',princesses:'princess',fairies:'fairy',superheroes:'superhero',
        volcanoes:'volcano',buses:'bus',foxes:'fox',libraries:'library',sports:'sports',tennis:'tennis'};
      var label = special[main.tag] || main.tag.replace(/ies$/,'y').replace(/s$/,'');
      label=label.replace(/\b[a-z]/g,function(c){return c.toUpperCase();});
      if (modes.indexOf(brief.play)>=0) return journey(brief,catalog,id,topics,bank,names,places,motifs,label);
      title=label+({find:' Treasure Hunt',match:' Match',sequence:' Trail'})[brief.play];
    }
    var indexes=brief.length===6?[0,1,2,3,4,5]:[0,1,4,5];
    var steps=indexes.map(function(index,i) {
      var scene=script.lines[index], topic=topics[i%topics.length];
      var entry=bank.filter(function(w){return w.word===scene[0];})[0];
      var text=fill(scene[1]);
      if (brief.tone==='silly' && i===1) text+=' Even the moon giggled.';
      if (brief.tone==='calm' && index===5) text+=' Good night, '+values.hero+'.';
      return {word:entry.word,emoji:entry.emoji,text:text,world:topic.world,item:topic.item};
    });
    return {id:id,kind:brief.kind,sound:brief.sound,buddy:main.buddy,world:main.world,play:brief.play,
      title:title,interests:brief.interests.slice(),steps:steps};
  }
  function guided(brief,catalog,id){return enrich(base(brief,catalog,id),brief,catalog);}
  var api={engineNames:engineNames,sceneOptions:sceneOptions,parse:parse,guided:guided,design:design,colors:colors,picture:picture,route:route};
  if (typeof module==='object' && module.exports) module.exports=api;
  else host.SonaBrief=api;
})(typeof window==='undefined'?{}:window);
