// A four-stage, closed-world game writer. It receives already resolved subjects
// and practice words, never the adult's conversation. No example project input.
(function (host, factory) {
  'use strict';
  if (typeof module==='object' && module.exports) module.exports=factory(require('./imagine-art.js'));
  else host.SonaImagineGame=factory(host.SonaImagineArt);
})(typeof window==='object' ? window : globalThis, function (art) {
  'use strict';
  const ids=['hero','pal','gift'];
  const labels={trex:'dinosaur',racecar:'race car',fireengine:'fire engine',soccer:'soccer ball',
    treasure:'treasure chest',lightning:'lightning sprite'};
  const modes=['tap','drag','swipe','paint'];
  const campaigns={
    rescue:{title:'Rescue',trail:['🧊','☁️','⛅','🌤️','💧','✨','🌞'],ends:['The ice cracked!','The ice is melting!','One last drop!','The sun is free!']},
    race:{title:'Race',ends:['A flying start!','Made the turn!','One more lap!','Over the line!']},
    mystery:{title:'Mystery',trail:['🔍','💌','🗺️','🧩','🔑','📦','💎'],ends:['A tiny clue!','A hidden map!','The last key!','Treasure!']},
    party:{title:'Party',trail:['🎈','🎀','🎤','🎶','🎁','🎂','🎉'],ends:['All dressed up!','Ready for music!','Time for cake!','Party time!']}
  };
  // Each destination has its own landmarks, light as the day passes, and key.
  const places={
    space:['Comet Cove','🪐','🌙',59,'343677 918AD3','374EA0 60B7D5','6749AB B6ACF7','212655 628EBE'],
    ocean:['Coral Cove','🐚','🫧',62,'66D1EC 11A4BE','36B7C6 167DA5','418ECB 22498B','4865A2 143D67'],
    forest:['Fern Woods','🌲','🍄',57,'9CD8D2 57B276','96E3EB 9BCF66','FED990 4BA466','536D98 297969'],
    city:['Glitter Street','🏠','🚦',64,'9BCEF2 867DD3','A4D9EF 5081B2','FFAF90 BC7595','3A3F82 7451A9'],
    sunset:['Peach Bay','🌞','⛵',60,'FFC758 F98974','FF9D86 D6708E','FC9D7E A36FBE','7766B2 43418B'],
    snow:['Frost Hill','❄️','⛄',65,'94CEF9 DBF5FF','6AACE0 BEE4F4','957CCB F4DFED','40589E B7DDEB'],
    castle:['Bell Castle','🏰','👑',58,'93CAFB 81B5CA','BBA5EF 6FB6D6','FFAD9E 967CCF','414589 8060AE'],
    farm:['Clover Fields','🌻','🏡',55,'A4DEFA 9EC968','76CEE3 D2DE60','FFC371 8EBA5B','739BC5 579B73'],
    volcano:['Ember Peak','🌋','💎',61,'FFD592 CC7B61','FF966B B46373','ED7690 8A5678','6A478C 572B61'],
    sky:['Cloud Circus','☁️','🎡',63,'7BD8F0 F3E1FB','71BBF2 B5EBF8','F5ADCF BAACEF','565FBB 9081DA']
  };
  // Tiny four-beat tales for the assigned starting-word sequences. Placeholders
  // are closed subject labels. Never use the game to instruct or score speech.
  const story={
    sand:'A tower of sand beside G fills up with bubbles!',
    lock:'G opens the lock on a box of parade flags.',
    cookie:'The box opens. Inside is a cookie shaped like G!',
    gate:'A silver gate swings open. Out comes G!',
    farm:'On the farm, G waves a rainbow of ribbons.',
    shower:'G spots a tiny fin in a shower of wool.',
    pan:'The chef flips a pancake shaped like G in a pan.',
    bee:'A bee circles G and lands on the circus tent.',
    boat:'The circus crew takes a bow on a bright red boat!',
    mug:'A mug of cocoa warms G at the picnic.',
    nine:'G spots nine feathers leading to a tiny bird.',
    turtle:'A turtle helps G put up a sail.',
    table:'They set a table on deck for a feast at sea!',
    desk:'G taps a beat on a little desk.',
    dad:'A proud dad steps up to lead the band.',
    giraffe:'A giraffe leans down to wave at G.',
    robot:'A robot rolls up with a tiny map of L.',
    rose:'P spots a trail of rose petals.',
    rock:'Behind a rock, G is waiting with a flag.',
    ribbon:'Everyone shares the shiny blue ribbon!',
    raccoon:'A raccoon leads H over the hill to L.',
    river:'P finds a little bridge over the river.',
    seal:'A seal wakes H just in time for a picnic at L.',
    sandwich:'P opens a sandwich basket. Bubbles float out!',
    lamp:'H lights a lamp to welcome the parade at L.',
    lollipop:'P twirls a giant lollipop like a baton.',
    king:'The king sends H a puzzle box from L.',
    cow:'A cow nudges the lid with a soft nose.',
    guitar:'H plays a guitar at the fair in L.',
    goose:'A goose waddles over with a big box.',
    foot:'H taps one foot to the party music in L.',
    fork:'P waves a fork to start the party.',
    shell:'H finds a tiny shell with a tuft of wool in L.',
    shirt:'P sees more wool on a tiny shirt.',
    chocolate:'Who took the chocolate at L? H finds a crumb.',
    chips:'P follows a trail of chocolate chips.',
    thirty:'H spots thirty tiny dots on a map of L.',
    thorn:'P uses a thorn to draw a line between them.',
    pumpkin:'H opens a pumpkin cafe at L.',
    pie:'P puts a big pie in the window.',
    bed:'H jumps out of bed to join the show at L.',
    book:'P finds a funny book of circus tricks.',
    monkey:'A monkey waves H over for a picnic in L.',
    mountain:'P spreads a blanket on the mountain.',
    noodle:'H follows a twisty noodle across L.',
    nail:'P finds a feather stuck on a nail.',
    toy:'H brings a toy boat to L.',
    ten:'P finds ten tiny flags for its sail.',
    deer:'A deer brings H a little drum at L.',
    dinosaur:'A dinosaur taps along with P.',
    volcano:'H hears a bouncy tune near a volcano in L.',
    vegetable:'P hears it coming from the vegetable stand.',
    zigzag:'H spots a zigzag path at L.',
    zip:'P and H zip along the path to a tiny tent.',
    jar:'H packs a jar of jelly for a picnic at L.',
    jacket:'P spreads a blue jacket on the grass.',
    rabbit:'A rabbit slips H a map of L.',
    rocket:'A little rocket carries P to the first stop.',
    ring:'A ring of golden lights appears around G.',
    rain:'Out of the rain comes a whole sky full of colors!',
    sun:'The sun is just peeking over L. H is up first.',
    soap:'P mixes soap and water in a giant bowl.',
    sock:'A bubble as big as G floats out of a tiny sock!',
    soup:'Pop! The whole team is covered in bubble soup.',
    lion:'A lion asks H to join the parade at L.',
    leaf:'P folds a leaf into a tiny green hat.',
    lemon:'G sparkles like a lemon in the light.',
    ladder:'At the top of a ladder, a crowd cheers for the parade!',
    cat:'A cat gives H a puzzle box from L.',
    key:'P spots a tiny key tucked under the ribbon.',
    cake:'The box opens. There is a little cake shaped like G!',
    kite:'The ribbon and the box become a flying kite.',
    goat:'A goat invites H to the fun fair at L.',
    girl:'A girl saves a front row seat for P.',
    gift:'A gift opens on stage. Out pops G!',
    game:'Everyone joins in for one last game.',
    fish:'A fish sends H an invitation to L.',
    fox:'A fox and P get the party ready.',
    fan:'One little fan blows ribbons all around G.',
    fire:'Friends gather by a cozy fire to see the ribbons glow.',
    shoe:'H finds a tiny shoe on the way to L.',
    ship:'P sets off in a ship to find its owner.',
    shark:'A little shark swims past G, waving one bare fin.',
    sheep:'It fits! A sheep knits a mitten for the other fin.',
    cheese:'Who took the cheese at L? H finds a tiny crumb.',
    chair:'P follows the crumbs under a rocking chair.',
    cherry:'Beside G sits a pie with a cherry on top.',
    chicken:'A chicken made a pie for everyone. The mystery is solved!',
    thumb:'A purple thumb print leads H to L.',
    three:'P spots three bright dots along the path.',
    thread:'A line of thread curls around G.',
    think:'What do you think it makes? A picture of the whole team!',
    pig:'A pig asks H to help open a cafe in L.',
    pizza:'P tosses a pizza high into the air.',
    pen:'With a pen, the chef draws G on the menu.',
    paint:'A splash of paint and the cafe is open!',
    ball:'H rolls a shiny ball into L.',
    banana:'P spots a little yellow trail of banana peels.',
    bear:'Behind G, a bear is juggling fruit.',
    bus:'All aboard the circus bus for one last show!',
    moon:'The moon lights a path to L for H.',
    mouse:'A mouse shares a picnic basket with P.',
    milk:'A splash of milk makes a white mustache on G.',
    mom:'The little picnic ends with a wave to mom.',
    nose:'H follows a tickle on the nose all the way to L.',
    nest:'P finds a feather beside an empty nest.',
    net:'A soft net catches G and a cloud of feathers.',
    nut:'A tiny bird peeks out of a nut shell. Home at last!',
    top:'H sees a flag at the top of L.',
    toe:'P tiptoes up the path, one toe at a time.',
    tiger:'A tiger and G turn the flag into a sail.',
    tooth:'A grinning sailor shows off a wiggly tooth as they set off!',
    dog:'A dog drops a little drum beside H in L.',
    duck:'P and a duck try a new rhythm.',
    door:'The music opens a door just big enough for G.',
    doll:'A tiny doll steps out to lead the band.',
    van:'H arrives in L in a bright blue van.',
    violin:'P hears a violin playing a bouncy tune.',
    vase:'A little vase beside G starts to sway.',
    vest:'A cricket in a red vest takes a bow!',
    zebra:'A zebra and H find a striped ticket to L.',
    zoo:'P opens the gate to a tiny toy zoo.',
    zipper:'G bumps a zipper on a striped tent.',
    zero:'Zip! The show begins when the clock reaches zero.',
    jam:'H takes a jar of jam to L.',
    juice:'P brings a jug of juice for the team.',
    jet:'A tiny jet circles high above G.',
    jeep:'The last picnic guests arrive in a jeep!'
  };
  // In smaller banks some words can also be a clue or a finale.
  // Keep the original captions when they start the adventure.
  const clues={
    chocolate:'Beside G sits a pie with a chocolate swirl.',
    thirty:'G spots thirty dots making a picture.',
    volcano:'A toy volcano beside G starts to dance.',
    zigzag:'G follows a zigzag trail to a striped tent.'
  };
  const finales={
    sandwich:'A bubble pops. A tiny sandwich lands on the picnic blanket!',
    lollipop:'Everyone cheers as a giant lollipop floats by!',
    cow:'A happy cow gives the surprise a big moo!',
    goose:'A goose takes a bow and the crowd cheers!',
    fork:'A tiny fork lifts a ribbon of cake for each friend.',
    shirt:'A soft wool shirt is just the right size for a fin!',
    chips:'The mystery is solved! Time for pie with tiny sweet chips.',
    thorn:'A rose with one tiny thorn completes the picture.',
    pie:'The cafe opens just in time for pie!',
    mountain:'Everyone waves from the top of the mountain.',
    nail:'A tiny bird hangs a welcome sign on a nail.',
    vegetable:'A tiny vegetable band takes a bow!',
    zip:'The curtains zip open. Time for the show!',
    jacket:'A jacket pocket holds a picnic treat for everyone!'
  };
  const inks=[
    ['🔴','F94F58'],['🔵','2382EE'],['🟣','A15DE7'],
    ['🟢','52BB5F'],['🟠','FF9537'],['🟡','FFD145']
  ];
  function caption(cast,where,word,i) {
    const extra=i===2?clues:i===3?finales:null;
    const lines=extra&&Object.prototype.hasOwnProperty.call(extra,word)?extra:story;
    const s=Object.prototype.hasOwnProperty.call(lines,word)?lines[word]:'A pennant in L spells “'+word+'”.';
    return s.replace(/\b[HPGL]\b/g, token=>{
      if(token==='L')return where;
      const label=cast[['H','P','G'].indexOf(token)];
      return label.toLowerCase().split(/[^a-z]+/).includes(word)?'the team':'the '+label;
    });
  }
  function ensure(valid) {
    if(!valid)throw new Error('Choose three different subjects, a setting and four supported moves.');
  }
  // Keep a change to one move local to that round. Difficulty, sound and
  // palette changes should also leave the cast and their positions intact.
  function seedOf(names,setting) {
    let h=135;
    for(const c of names.concat(setting).join('/'))h=(h*31+c.charCodeAt(0))%65521;
    return h;
  }
  function create(p,words) {
    ensure(p&&Object.prototype.hasOwnProperty.call(places,p.setting)&&typeof p.setting==='string'&&
      (p.color===undefined||p.color===''||typeof p.color==='string'&&/^[a-f0-9]{6}$/i.test(p.color))&&
      typeof p.music==='boolean'&&[1,2,3].includes(p.difficulty)&&
      Array.isArray(p.actions)&&p.actions.length===4&&Array.from(p.actions).every(x=>modes.includes(x))&&
      Array.isArray(words)&&words.length===4&&Array.from(words).every(w=>typeof w==='string'&&/^[a-z]{1,16}$/.test(w)));
    const keys=[p.hero,p.friend,p.object];
    ensure(keys.every(k=>art.keys.includes(k))&&new Set(keys).size===3);
    const theme=places[p.setting];
    const plot=p.plot===undefined?'rescue':p.plot;
    ensure(typeof plot==='string'&&Object.prototype.hasOwnProperty.call(campaigns,plot));
    const seed=seedOf(keys,p.setting+plot),quest=campaigns[plot];
    const cast=keys.map(k=>labels[k]||k);
    return {title:'The '+cast[0].replace(/\b[a-z]/g,c=>c.toUpperCase())+' '+quest.title+' at '+theme[0],left:'',right:'',
      pages:words.map((word,i)=>({text:caption(cast,theme[0],word,i),script:round(i,p,cast,keys,theme,seed,quest)}))};
  }
  function round(r,p,cast,keys,theme,seed,quest) {
    const mode=p.actions[r];
    const steps=2+p.difficulty+Math.floor(r/2);
    const h=(seed+7919*r)%65521;
    // A permutation controls the entrance and the melody. The mutable track
    // holds actor indices in left-to-right order as the player swaps them.
    const order=ids.map((_,i)=>(h+i*(1+h%2))%3);
    const track=order.slice();
    const spots=ids.map((_,i)=>[18+32*i,55+(r*7+seed+11*i)%18]);
    const pieces=keys.map((k,i)=>{
      const [x,y]=spots[track.indexOf(i)];
      return art.draw(k,ids[i],x,y,i===0?36:33,i===0&&p.color?p.color.toUpperCase():undefined);
    });
    const key=theme[3]+[0,2,5,0][r];
    const notes=[0,4,7,2,9,5];
    const moves=[],extras=[];
    const cue=(v)=>'the '+cast[v];
    function stage(message,options){moves.push({message,options});}
    function swap(a,b) {
      const from=track.indexOf(a),to=track.indexOf(b);
      const [x,y]=spots[to],[xx,yy]=spots[from];
      track[from]=b; track[to]=a;
      return ['arc '+ids[a]+' '+x+' '+y+' 23 570','spring '+ids[b]+' '+xx+' '+yy+' 640'];
    }
    function dance(a) {
      const id=ids[a],pos=spots[track.indexOf(a)];
      if(['racecar','truck','tractor','train','fireengine','airplane'].includes(keys[a]))return 'shake '+id+' 5 410';
      if(['planet','basketball','soccer','pizza','rainbow','lightning'].includes(keys[a]))return 'spin '+id+' 1 490';
      return 'arc '+id+' '+pos.join(' ')+' 13 440';
    }
    function land(a,variation) {
      return [dance(a),'fx '+ids[a]+' pulse','sky '+theme[4+(r+1+variation)%4].split(' ')[0]];
    }
    function finale(a,b) {
      stage('Tap '+cue(a)+' or '+cue(b)+'!',[
        ['tap '+ids[a],land(a,0)],['tap '+ids[b],land(b,1)]
      ]);
    }
    function tapSequence(count) {
      for(let j=0;j<count;j++){
        const a=order[j%3];
        const reactions=[dance(a)];
        if(j+1<count) reactions.push('fx '+ids[order[(j+1)%3]]+' pulse');
        reactions.push('fx '+ids[a]+' still');
        stage('Tap '+cue(a)+'.',[['tap '+ids[a],reactions]]);
      }
    }
    // Hand-offs move both pieces, so a successful drop never hides the
    // next playable object under the courier. The last destination is open.
    if(mode==='drag'){
      let a=order[0];
      for(let j=0;j<steps-1;j++){
        const b=(a+1+((j<2?h:h>>j)&1))%3;
        stage('Drag '+cue(a)+' to '+cue(b)+'.',[['drop '+ids[a]+' '+ids[b],swap(a,b)]]);
        a=b;
      }
      const targets=track.filter(i=>i!==a);
      const prompt=r%2?'Drag either friend to '+cue(a)+'.':'Drag '+cue(a)+' to either friend.';
      stage(prompt,targets.map((b,n)=>{
        const [mover,receiver]=r%2?[b,a]:[a,b];
        const pos=spots[track.indexOf(receiver)],old=spots[track.indexOf(mover)];
        return ['drop '+ids[mover]+' '+ids[receiver],['arc '+ids[mover]+' '+pos.join(' ')+' 23 570',
          'spring '+ids[receiver]+' '+old.join(' ')+' 640','sky '+theme[4+(r+n+1)%4].split(' ')[0]]];
      }));
    }else if(mode==='swipe'){
      // Each instruction sends one piece past its neighbor. The last
      // performer always starts in the middle and can take either route.
      for(let j=0;j<steps-1;j++){
        const side=(j+h)%2===0?0:2;
        const goOut=((h>>(j+2))&1)===1;
        const from=goOut?1:side,to=goOut?side:1,dir=to>from?'right':'left';
        const a=track[from],b=track[to];
        stage('Swipe '+cue(a)+' '+dir+'.',[['swipe '+ids[a]+' '+dir,swap(a,b)]]);
      }
      const middle=track[1];
      const prompt=r%2?'Swipe either side toward the middle!':'Swipe '+cue(middle)+' left or right!';
      stage(prompt,[0,2].map(x=>{
        const from=r%2?x:1,to=r%2?1:x;
        return ['swipe '+ids[track[from]]+(to<from?' left':' right'),
          ['arc '+ids[track[from]]+' '+spots[to].join(' ')+' 22 590','spring '+ids[track[to]]+' '+spots[from].join(' ')+' 610']];
      }));
    }else if(mode==='tap'){
      pieces[order[0]][0]=pieces[order[0]][0].replace(/ still$/,' pulse');
      tapSequence(steps-1);
      finale(order[(steps-1)%3],order[(steps+r%2)%3]);
    }else{
      const brushes=['ink','dye'];
      const near=(a,b)=>[0,2,4].reduce((sum,k)=>sum+Math.pow(parseInt(a.slice(k,k+2),16)-parseInt(b.slice(k,k+2),16),2),0);
      const paints=Math.min(3,steps-1);
      const fills=order.slice(0,paints).map(i=>pieces[i][art.tints(keys[i])[0]].split(' ')[3]);
      // Maximize contrast with the current fills, including a chosen hero color.
      const options=inks.map((_,i)=>inks[(i+r+h)%inks.length]);
      const selected=[];
      for(let n=0;n<2;n++){
        const merit=ink=>Math.min(...fills.concat(selected.map(v=>v[1])).map(c=>near(c,ink[1])));
        selected.push(options.sort((a,b)=>merit(b)-merit(a))[0]);
        extras.push('put '+brushes[n]+' '+selected[n][0]+' '+(n?68:32)+(quest.trail?' 18 23 pulse':' 28 21 pulse'));
      }
      for(let j=0;j<paints;j++){
        const a=order[j],id=ids[a];
        stage('Pick a dot for '+cue(a)+'.',brushes.map((brush,k)=>{
          const changes=art.tints(keys[a]).map(n=>'paint '+id+' '+n+' '+selected[k][1]);
          return ['tap '+brush,[dance(a),...changes]];
        }));
      }
      tapSequence(steps-1-paints);
      if(r%2){
        stage('Pick a dot to paint the sky!',brushes.map((brush,i)=>
          ['tap '+brush,[dance(order[i]),'sky '+selected[i][1]]]));
      }else finale(order[2],order[0]);
    }
    // A second tiny scene across the sky records the team's progress. Each
    // successful action moves the runner, uncovers a clue, melts the ice or
    // sets up the party. It never advances on its own.
    const headers=['scene '+theme[4+r]].concat(pieces.map(s=>s[0]),extras);
    const drawings=pieces.reduce((out,lines)=>out.concat(lines.slice(1)),[]);
    const decor=['put near '+theme[1]+' 11 15 16 still','put far '+theme[2]+' 89 14 16 bob'];
    if(quest.trail)headers.push('put clue '+quest.trail[0]+' 50 15 18 bob');
    else {
      headers.push('put racer 🏎️ 90 10 15','put flag 🏁 10 10 15');
      decor.length=0;
    }
    function write(level){
      const rules=['say '+moves[0].message];
      moves.forEach(({options},j)=>{
        const last=j===moves.length-1;
        options.forEach(([gesture,reactions],branch)=>{
          let painted=false;
          const ops=reactions.filter(command=>{
            if(command.startsWith('paint ')) {
              if(level>=1&&painted)return false;
              painted=true;
            }
            return level<2||!command.startsWith('fx ');
          });
          if(quest.trail)ops.push('icon clue '+quest.trail[Math.floor((j+1)*6/steps)]);
          else if(last)ops.push('hide racer','icon flag 🏆');
          else ops.push('shift racer -'+Math.floor(78/steps)+' 0');
          const note=key+notes[(h+j+branch)%notes.length];
          ops.push(last?'chord 460 '+key+' '+(key+(branch?5:4))+' '+(key+(branch?9:7)):
            'melody 114 '+note+(level>=2?'':' '+(note+3)));
          ops.push('score 1','say '+(last?quest.ends[r]:moves[j+1].message));
          if(last)ops.push('win');
          rules.push('on '+gesture+' if score='+j+' -> '+ops.join(';'));
        });
      });
      let scene=headers.concat(level>=2?[]:decor,drawings,rules).join('\n');
      if(level>=1)scene=scene.replace(/ still$/gm,'');
      if(level>=2)scene=scene.replace(/Pick a dot for the /g,'Dot for the ').replace(/Pick a dot to paint the sky!/g,'Paint the sky!');
      if(level>=3)scene=scene.replace(/arc (hero|pal|gift) \d+ \d+ 13 440/g,'shake $1 3 410')
        .replace(/Dot for the /g,'Paint ').replace(/Tap the /g,'Tap ').replace(/ or the /g,' or ')
        .replace(/\bink\b/g,'u').replace(/\bdye\b/g,'v').replace(/ pulse$/gm,'').replace(/ -> /g,'->')
        .replace(/\bracer\b/g,'car');
      return scene;
    }
    // Reserve the same space for audio in both versions. Muting the game
    // must not alter a color, remove a choice or change a rule.
    for(let level=0;level<=3;level++){
      const result=write(level);
      if(result.length<=3200)return p.music?result:result.replace(/(?:chord|melody) [0-9 ]+;/g,'');
    }
    throw new Error('This scene has too many details.');
  }
  return {create};
});
