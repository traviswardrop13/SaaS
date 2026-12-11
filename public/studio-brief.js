// Bundled unchanged as StudioBrief.txt on iOS, offline and never downloaded.
// Only a short list of known tags and preferences crosses the device boundary.
(function (host) {
  'use strict';
  function clean(text) {
    return String(text || '').slice(0, 600).toLowerCase().replace(/é/g,'e')
      .replace(/[’']s\b/g,'').replace(/[^a-z0-9]+/g,' ').trim();
  }

  function parse(message, previous, catalog, defaults) {
    var prior = previous || defaults;
    var result = {kind:prior.kind, sound:prior.sound, play:prior.play, length:prior.length,
      tone:prior.tone, revision:previous ? (prior.revision + 1) % 100 : 0, interests:[]};
    var line = ' ' + clean(message) + ' ';
    var hits = [], removed = [], added = [];
    catalog.interests.forEach(function (interest) {
      [interest.tag].concat(interest.aliases).forEach(function (name) {
        var phrase = clean(name);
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

    if (/\b(book|books|storybook|storybooks|story|stories|read|picture book)\b/.test(line)) result.kind='book';
    else if (/\b(game|games|play|puzzle|hunt|matching|sequence)\b/.test(line)) result.kind='game';
    if (/\b(short|shorter|quick|four pages|four turns|4 pages|4 turns|easy|easier|fewer|simpler)\b/.test(line)) result.length=4;
    if (/\b(long|longer|six pages|six turns|6 pages|6 turns|harder|more pages|more turns)\b/.test(line)) result.length=6;
    if (/\b(quiet|calm|calmer|bedtime|gentle|soothing|cozy|sleepy|peaceful|soft|relaxing)\b/.test(line)) result.tone='calm';
    else if (/\b(silly|sillier|funny|funnier|goofy|giggles|make me laugh|wacky)\b/.test(line)) result.tone='silly';
    else if (/\b(exciting|adventure|adventurous|brave|quest|epic|mystery|action|not silly)\b/.test(line)) result.tone='adventure';
    if (/\b(matching|match|pairs|pair|memory)\b/.test(line)) result.play='match';
    else if (/\b(sequence|sequences|pattern|patterns|repeat|follow the lights|in order)\b/.test(line)) result.play='sequence';
    else if (/\b(find|hunt|search|spot|hide and seek|hidden|seek)\b/.test(line)) result.play='find';
    return result;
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
      title=label.replace(/\b[a-z]/g,function(c){return c.toUpperCase();})+
        ({find:' Treasure Hunt',match:' Match',sequence:' Trail'})[brief.play];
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
  var api={parse:parse,guided:guided};
  if (typeof module==='object' && module.exports) module.exports=api;
  else host.SonaBrief=api;
})(typeof window==='undefined'?{}:window);
