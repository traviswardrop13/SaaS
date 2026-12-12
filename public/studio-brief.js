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
    var length = activity.steps ? activity.steps.length : activity.length;
    var stops = length === 6 ? ['build','color','match','trail','sequence','race'] : ['build','color','trail','race'];
    return activity.play === 'world' ? stops : stops.map(function(){return activity.play;});
  }
  function picture(activity,index) {
    var vehicle = activity.design && activity.design.vehicle;
    if (vehicles.indexOf(vehicle)<0) vehicle='rocket';
    if (activity.play !== 'color') return vehicle;
    var album = [];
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

  function choosePlay(line,prior) {
    if (/\b(?:whole world|full world|world with|adventure with)\b/.test(line)) return 'world';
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
    var startOver = /\b(start over|reset|forget everything|replace everything)\b/.test(line);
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

  function parse(message, previous, catalog, defaults) {
    var prior = previous || defaults;
    var result = {kind:prior.kind, sound:prior.sound, play:prior.play, length:prior.length,
      tone:prior.tone, revision:previous ? (prior.revision + 1) % 100 : 0, interests:[]};
    var line = ' ' + clean(message) + ' ';
    var format = choosePlay(line,prior);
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
      var negative = /\b(no|no more|not|without|remove|drop|lose|forget|minus|instead of|replace|do not include|don t like|doesn t like)$/.test(line.slice(0, hit.at));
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
    if (result.kind==='book' && modes.indexOf(result.play)>=0) result.play='find';
    if (result.kind==='game' && modes.indexOf(result.play)>=0) {
      if (!result.interests.length && format==='color') result.interests=['art'];
      if (!result.interests.length && format==='race') result.interests=['cars'];
      if (!result.interests.length && format==='trail') result.interests=['puzzles'];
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
    var stages=brief.length===6?[0,1,2,3,4,5]:[0,1,3,5];
    var title=label+({world:{rescue:' Rescue',deliver:' Express',explore:' Expedition'}[mission],
      build:' Workshop',color:' Paint Party',race:' Rally',trail:' Trail'})[brief.play];
    var activity={id:id,kind:'game',sound:brief.sound,buddy:buddy,world:main.world,play:brief.play,
      title:title,interests:brief.interests.slice(),design:plan};
    var present=/^[aeiou]/.test(thing)?'An ':'A ';
    var first={world:'built a '+ride,build:'opened a '+ride+' shop',
      race:'hopped into a '+ride,trail:'set off in a '+ride}[brief.play];
    var goal={rescue:'to help a lost '+visitor,deliver:'to bring a parcel to '+stop,explore:'to find the hidden '+thing}[mission];
    var finish={rescue:'Home at last! The '+visitor+' did a happy dance.',
      deliver:'At '+stop+', the parcel popped open. '+present+thing+'!',
      explore:'There it was! The '+thing+' sparkled in the light.'}[mission];
    var turn={rescue:'The '+visitor+' knew that '+thing+'!',deliver:'The parcel began to wiggle.',explore:'Something twinkled up ahead.'}[mission];
    var reveal=['A trail of tiny stars appeared.','A bright dotted path curled away.','An arrow twinkled in the distance.'][variant];
    function chapter(stage,index) {
      var text;
      if (stage===0) text=hero+' '+first+' '+goal+'.';
      if (stage===1) text=hero+' spotted a picture of '+shapes+'. '+reveal;
      if (stage===2) text='Matching pictures of '+(topics[2] ? motifs[topics[2].tag]||topics[2].tag : 'stars')+' lit up the map.';
      if (stage===3) text=turn;
      if (stage===4) text='A tune about '+(topics[4] ? motifs[topics[4].tag]||topics[4].tag : shapes)+' played over and over.';
      if (stage===5) text=finish;
      if (brief.play==='world') {
        if (stage===1) text=hero+' painted '+shapes+' on the '+ride+'. '+reveal;
        if (stage===3) text=hero+' followed the dotted path. '+turn;
      } else if (brief.play==='color') {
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
      if (stage===1 && brief.play==='world' && brief.tone==='calm') text=hero+' painted '+shapes+' on the '+ride+'. A soft glow appeared.';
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
  function guided(brief, catalog, id) {
    function theme(tag) { return catalog.interests.filter(function(t){return t.tag===tag;})[0]; }
    var topics = brief.interests.map(theme), main=topics[0], bank=catalog.words[brief.sound];
    var script = catalog.stories[brief.sound];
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
  var api={parse:parse,guided:guided,design:design,colors:colors,picture:picture,route:route};
  if (typeof module==='object' && module.exports) module.exports=api;
  else host.SonaBrief=api;
})(typeof window==='undefined'?{}:window);
