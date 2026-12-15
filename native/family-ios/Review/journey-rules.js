// Offline, explicit rule compiler. No prompt text enters the program.
// The vocabulary is mirrored from StudioJourneyRules.swift. The native
// parity fixture checks each illustration and the example programs.
const JourneyRules = (() => {
  "use strict";
  const {sprites,colors,aliases,examples,help,skies} = {"aliases":{"automobile":"car","dinosaur":"dino","fishy":"fish","froggy":"frog","hare":"bunny","kitten":"cat","kitty":"cat","puppy":"dog","puppydog":"dog","rabbit":"bunny","sailboat":"boat","saturn":"planet","seashell":"shell","spaceship":"rocket","sunshine":"sun","teddy":"bear"},"colors":{"black":"394866","blue":"328AFF","brown":"B8784A","coral":"FF756C","gold":"FFBD26","gray":"A6B1C7","green":"45CC72","mint":"88F3B6","orange":"FF934C","pink":"FF89C6","purple":"AE72F9","red":"F54D62","teal":"29C7BC","turquoise":"47E1D8","white":"FFFBE9","yellow":"FFD34B"},"examples":["Tap the star twice, drag the bunny to the moon, then swipe the bunny up.","Underwater, swipe the teal fish right, then drag it to the pink shell.","In space, tap the red star or the blue star, then drag the rocket to the moon.","In the forest, tap the mushroom, swipe the fox up, then drag it to the apple.","Paint the bunny purple, then swipe the bunny up.","Tap the frog | Drag the frog to the leaf | Swipe the frog left | Tap the leaf three times"],"help":"Write up to eight moves with five objects. Tap, drag to, swipe up, down, left or right, or paint an object a color. Add “twice” or “three times” to a tap. Try “tap the sun or the moon” for a choice. Separate moves with commas or “then”.\nStart with In space, Underwater, At sunset, At night or In the forest. One idea makes four layouts. For four different rounds, separate them with |.\nObjects include apple, ball, bear, bee, bell, bird, boat, bunny, car, carrot, cat, cloud, dino, dog, dragon, drum, fish, flower, fox, frog, heart, key, leaf, moon, mouse, mushroom, planet, robot, rocket, shell, star, sun, tree, whale.\nColors include black, blue, brown, coral, gold, gray, green, mint, orange, pink, purple, red, teal, turquoise, white, yellow.","skies":{"at night":["152D58 485D90","252851 6C538D","28366A 575A9B","1D355E 526BAC"],"at sunset":["72589A F59778","584686 FBA775","545B9A E8868D","433C88 CF73A3"],"in space":["251E55 5A4EAA","172E61 5C57A0","26375E 5579BD","332356 99548C"],"in the forest":["86D7DF 38966D","5FACBA 2D7059","99DCD2 369B88","73B9DD 42816C"],"underwater":["48C7CB 116494","51C7E5 1955A1","5BD8CC 176C95","73DCE3 4C5AA7"]},"sprites":{
    "apple":{"character":false,"fill":"FA5F5A","icon":"🍎","layers":["rect 67432F 45 10 7 29","oval 74D769 62 16 15 8","oval @ 34 58 30 35","oval @ 66 58 30 35","oval FFA48A 21 47 5 9","oval 182843 37 54 4 6","oval 182843 63 54 4 6","poly 182843 44 60 56 60 50 66"],"tinted":[3,4]},
    "ball":{"character":false,"fill":"FA6053","icon":"⚽","layers":["oval @ 50 50 43 43","poly FFFFF1 21 16 37 9 67 89 52 93","poly FFD864 10 36 17 23 87 72 78 83","oval FFF7E4 30 26 8 5","oval 306AB2 73 52 10 10"],"tinted":[1]},
    "bear":{"character":true,"fill":"CE8657","icon":"🐻","layers":["oval @ 21 26 17 17","oval @ 79 26 17 17","oval @ 50 57 43 37","oval FFF1D5 50 70 23 17","oval 362849 50 66 6 4","oval 182843 37 53 4 6","oval 182843 63 53 4 6","poly 182843 44 59 56 59 50 65"],"tinted":[1,2,3]},
    "bee":{"character":true,"fill":"FFD23D","icon":"🐝","layers":["oval E5FCFF 30 28 22 18","oval E5FCFF 70 28 22 18","oval @ 50 58 45 33","oval 5F3F42 24 56 7 22","oval 5F3F42 76 56 7 22","oval 182843 37 53 4 6","oval 182843 63 53 4 6","poly 182843 44 59 56 59 50 65"],"tinted":[3]},
    "bell":{"character":false,"fill":"FFBE40","icon":"🔔","layers":["oval FFE186 50 20 11 13","oval 57374C 50 80 10 12","oval @ 50 49 28 33","poly @ 23 45 77 45 90 77 10 77","oval FFEAA6 50 76 41 6","oval FFF0AD 38 37 6 10"],"tinted":[3,4]},
    "bird":{"character":true,"fill":"48B5F8","icon":"🐦","layers":["oval @ 50 53 37 40","oval 80DBFD 18 58 15 12","oval 80DBFD 82 58 15 12","oval E8FFFF 50 71 21 16","poly FFBA31 38 56 50 48 62 56 50 64","oval 182843 37 41 4 6","oval 182843 63 41 4 6","poly 182843 44 47 56 47 50 53"],"tinted":[1]},
    "boat":{"character":true,"fill":"FF675D","icon":"⛵","layers":["rect 573E52 47 10 5 64","poly FFFCE2 10 59 45 12 45 59","poly @ 55 17 85 59 55 59","poly @ 4 64 96 64 76 87 24 87","rect FFDA53 33 72 35 5","oval 85E7F4 50 91 43 4"],"tinted":[3,4]},
    "bunny":{"character":true,"fill":"FFF4E8","icon":"🐰","layers":["oval @ 30 32 13 30","oval @ 70 32 13 30","oval FF9CB1 30 28 6 18","oval FF9CB1 70 28 6 18","oval @ 50 64 43 32","oval FFACB1 50 73 11 8","oval 182843 37 60 4 6","oval 182843 63 60 4 6","poly 182843 44 66 56 66 50 72"],"tinted":[1,2,5]},
    "car":{"character":true,"fill":"FF6359","icon":"🚗","layers":["oval @ 50 46 34 28","oval C7EEFF 50 44 27 19","oval @ 50 61 48 21","rect @ 46 25 7 25","oval 263458 27 77 12 12","oval 263458 73 77 12 12","oval E6F9FF 27 77 6 6","oval E6F9FF 73 77 6 6","oval FFF174 89 59 5 5"],"tinted":[1,3,4]},
    "carrot":{"character":false,"fill":"FF8C39","icon":"🥕","layers":["poly 5DCE73 40 37 19 9 43 15 51 1 59 15 80 9 62 37","poly @ 25 43 75 43 50 99","oval @ 50 39 26 14","rect FFD67E 34 47 21 5","rect FFD67E 49 62 10 4"],"tinted":[2,3]},
    "cat":{"character":true,"fill":"FFBB69","icon":"🐱","layers":["poly @ 12 9 42 32 58 32 88 9 93 60 8 60","oval @ 50 58 43 34","poly FF9DAE 19 20 32 32 18 35","poly FF9DAE 81 20 68 32 82 35","oval FF9FA9 22 67 7 4","oval FF9FA9 78 67 7 4","oval 182843 37 55 4 6","oval 182843 63 55 4 6","poly 182843 44 61 56 61 50 67"],"tinted":[1,2]},
    "cloud":{"character":false,"fill":"FFFEF4","icon":"☁️","layers":["oval @ 23 60 22 19","oval @ 45 44 26 28","oval @ 72 49 20 20","oval @ 72 61 27 18","rect @ 23 49 50 30","oval 182843 37 52 4 6","oval 182843 63 52 4 6","poly 182843 44 58 56 58 50 64"],"tinted":[1,2,3,4,5]},
    "dino":{"character":true,"fill":"7AD76E","icon":"🦕","layers":["poly FFBA53 15 42 17 14 35 23 49 3 64 23 82 14 85 42","oval @ 50 52 45 35","oval E2F8B0 50 74 37 19","oval 5E9B57 37 72 3 3","oval 5E9B57 63 72 3 3","oval 182843 37 44 4 6","oval 182843 63 44 4 6","poly 182843 44 50 56 50 50 56"],"tinted":[2]},
    "dog":{"character":true,"fill":"F5B678","icon":"🐶","layers":["oval @ 50 55 40 38","oval A35C45 17 47 13 32","oval A35C45 83 47 13 32","oval FFF1D5 50 71 22 15","oval F78D9F 50 84 6 9","oval 182843 37 53 4 6","oval 182843 63 53 4 6","poly 182843 44 59 56 59 50 65"],"tinted":[1]},
    "dragon":{"character":true,"fill":"53CDB8","icon":"🐲","layers":["poly FFC653 15 39 6 5 36 26 66 26 94 5 85 39","oval @ 50 51 42 35","oval A5F0C4 50 73 35 21","oval 348977 36 69 3 4","oval 348977 64 69 3 4","poly FFF7D8 55 82 64 81 60 91","oval 182843 37 43 4 6","oval 182843 63 43 4 6","poly 182843 44 49 56 49 50 55"],"tinted":[2]},
    "drum":{"character":false,"fill":"F36E79","icon":"🥁","layers":["rect @ 10 30 80 47","oval @ 50 77 40 13","rect FFD978 28 39 6 42","rect FFD978 66 39 6 42","oval FFD978 50 30 42 16","oval FFF1D0 50 29 36 11","oval F3D188 50 31 13 4"],"tinted":[1,2]},
    "fish":{"character":true,"fill":"FF9850","icon":"🐠","layers":["poly @ 41 49 3 21 7 50 3 79","poly @ 30 34 43 11 76 31","oval @ 57 52 41 30","oval FFF3D5 64 65 21 12","oval FFCA61 33 57 14 8","oval 182843 37 45 4 6","oval 182843 63 45 4 6","poly 182843 44 51 56 51 50 57"],"tinted":[1,2,3]},
    "flower":{"character":false,"fill":"FC7CB9","icon":"🌻","layers":["oval @ 50 23 22 22","oval @ 24 43 23 22","oval @ 76 43 23 22","oval @ 33 74 23 22","oval @ 67 74 23 22","oval FFDE71 50 50 23 23","oval 182843 37 46 4 6","oval 182843 63 46 4 6","poly 182843 44 52 56 52 50 58"],"tinted":[1,2,3,4,5]},
    "fox":{"character":true,"fill":"FF8748","icon":"🦊","layers":["poly @ 9 4 43 30 57 30 91 4 95 63 50 96 5 63","oval @ 50 51 43 31","poly FFF1D5 5 61 22 57 50 72 78 57 95 61 50 96","oval 282141 50 76 7 4","oval 182843 37 51 4 6","oval 182843 63 51 4 6","poly 182843 44 57 56 57 50 63"],"tinted":[1,2]},
    "frog":{"character":true,"fill":"74DA77","icon":"🐸","layers":["oval @ 30 36 18 20","oval @ 70 36 18 20","oval @ 50 58 47 33","oval DAFDB9 50 76 32 13","oval FF9FA9 22 67 7 4","oval FF9FA9 78 67 7 4","oval 182843 37 43 4 6","oval 182843 63 43 4 6","poly 182843 44 49 56 49 50 55"],"tinted":[1,2,3]},
    "heart":{"character":false,"fill":"FF5E84","icon":"❤️","layers":["oval @ 29 36 26 26","oval @ 71 36 26 26","poly @ 6 48 94 48 50 95","oval 182843 37 43 4 6","oval 182843 63 43 4 6","poly 182843 44 49 56 49 50 55"],"tinted":[1,2,3]},
    "key":{"character":false,"fill":"FFDE65","icon":"🔑","layers":["oval @ 30 39 24 24","oval 61475F 30 39 11 11","rect @ 46 34 50 12","rect @ 82 43 11 19","rect @ 63 43 10 12","oval FFF4BE 25 23 9 4"],"tinted":[1,3,4,5]},
    "leaf":{"character":false,"fill":"62D875","icon":"🍃","layers":["poly @ 13 83 15 43 39 16 95 6 85 52 57 76","poly 33845D 7 93 75 24 12 98","poly A9ED74 25 61 27 43 55 22"],"tinted":[1]},
    "moon":{"character":false,"fill":"FFDD84","icon":"🌙","layers":["oval @ 50 49 44 44","oval F9CA68 27 26 7 7","oval F9CA68 40 19 4 4","oval F9CA68 72 75 9 7","oval FFF5D7 21 42 4 7","oval F9CA68 30 73 6 4","oval 182843 37 48 4 6","oval 182843 63 48 4 6","poly 182843 44 54 56 54 50 60"],"tinted":[1]},
    "mouse":{"character":true,"fill":"BDA7E9","icon":"🐭","layers":["oval @ 24 28 23 23","oval @ 76 28 23 23","oval F5A8C3 24 28 15 15","oval F5A8C3 76 28 15 15","oval @ 50 60 35 34","oval E37290 50 75 6 4","oval 182843 37 59 4 6","oval 182843 63 59 4 6","poly 182843 44 65 56 65 50 71"],"tinted":[1,2,5]},
    "mushroom":{"character":false,"fill":"F85760","icon":"🍄","layers":["oval FFECCA 50 66 25 29","oval @ 50 36 46 29","oval FFFCEE 27 36 8 8","oval FFFCEE 52 23 11 9","oval FFFCEE 76 42 7 6","oval 182843 37 73 4 6","oval 182843 63 73 4 6","poly 182843 44 79 56 79 50 85"],"tinted":[2]},
    "planet":{"character":false,"fill":"DA88F8","icon":"🪐","layers":["oval @ 50 50 35 35","oval F9BEEC 39 31 11 6","poly FFD46D 1 67 14 56 12 63 89 34 87 30 99 32 93 42 10 73","oval FFE9A4 80 16 5 5","oval FFF5E0 21 84 3 3"],"tinted":[1]},
    "robot":{"character":true,"fill":"8DC8FF","icon":"🤖","layers":["rect FFE09A 47 11 6 21","oval FF6359 50 12 9 9","rect @ 9 27 82 58","oval @ 50 80 41 14","rect E4FCFF 19 36 62 39","rect FFCC59 22 80 12 6","oval 182843 37 49 4 6","oval 182843 63 49 4 6","poly 182843 44 55 56 55 50 61"],"tinted":[3,4]},
    "rocket":{"character":true,"fill":"FF664E","icon":"🚀","layers":["poly @ 37 53 13 83 38 76","poly @ 64 53 87 83 62 76","poly FFC64A 39 75 50 100 61 75","oval FFF5E6 50 46 23 38","poly @ 30 30 50 3 70 30","oval 355D8B 50 49 13 13","oval 7AE0F5 50 49 9 9","oval FFFFFF 47 45 3 3"],"tinted":[1,2,5]},
    "shell":{"character":false,"fill":"FF99BC","icon":"🐚","layers":["oval @ 50 47 45 32","poly @ 6 52 94 52 65 86 35 86","oval @ 50 84 18 7","poly FFF2E4 23 28 29 26 43 72","poly FFF2E4 47 19 53 19 50 62","poly FFF2E4 72 27 77 30 58 70"],"tinted":[1,2,3]},
    "star":{"character":false,"fill":"FFD04C","icon":"⭐","layers":["poly @ 50 2 65 33 98 39 74 62 80 95 50 79 20 95 26 62","poly @ 2 39 37 33 50 2 50 69 26 62","oval FFE994 49 55 22 22","oval 182843 37 51 4 6","oval 182843 63 51 4 6","poly 182843 44 57 56 57 50 63"],"tinted":[1,2]},
    "sun":{"character":false,"fill":"FFC83F","icon":"🌞","layers":["poly @ 50 1 60 34 99 50 60 63 50 99 40 63 1 50 40 34","poly @ 14 13 50 32 86 13 68 50 86 87 50 68 14 87 32 50","oval @ 50 50 32 32","oval FFE486 50 50 25 25","oval 182843 37 47 4 6","oval 182843 63 47 4 6","poly 182843 44 53 56 53 50 59"],"tinted":[1,2,3]},
    "tree":{"character":false,"fill":"5ECB83","icon":"🌳","layers":["rect 905734 42 40 16 55","oval @ 26 48 24 21","oval @ 74 48 24 21","oval @ 50 34 31 30","oval 9EE684 33 28 9 6","oval 9EE684 18 48 7 5"],"tinted":[2,3,4]},
    "whale":{"character":true,"fill":"4EB0FF","icon":"🐳","layers":["poly @ 34 69 12 69 1 38 16 44 18 26 27 36 21 53","oval @ 58 56 40 32","oval CDF8FE 61 74 29 13","oval BDEBFA 44 13 4 10","oval BDEBFA 56 14 4 7","oval 182843 37 54 4 6","oval 182843 63 54 4 6","poly 182843 44 60 56 60 50 66"],"tinted":[1,2]}
  }};
  const own=(dict,key)=>Object.prototype.hasOwnProperty.call(dict,key);
  const no=message=>{throw new RecipeError(message);};
  class RecipeError extends Error {}
  const imperative="Start a move with tap, drag, swipe or paint. Separate the moves with commas.";
  const unknown="Choose an object from the list, such as a bunny, a star or a blue rocket.";
  const trim=x=>x.replace(/^[ .!]+|[ .!]+$/g,"");
  function parse(source) {
    let text=trim(source.replace(/\s+/g," ")).replace(/^please /,"");
    let theme=Object.keys(skies).find(t=>text.startsWith(t+" ")||text.startsWith(t+","));
    if(theme) text=text.slice(theme.length).replace(/^[ ,]+|[ ,]+$/g,"");
    if(!text) no(imperative);
    const actors=[], moves=[], painted=new Map();
    let last=null;
    function resolve(words){
      if(words.length===1&&words[0]==="it") {
        if(last===null) no("Use the object name instead of “it” here.");
        return last;
      }
      if(["a","an","the"].includes(words[0]))words.shift();
      if(words.length<1||words.length>2)no(unknown);
      const raw=words.pop(),name=own(aliases,raw)?aliases[raw]:raw;
      if(!own(sprites,name))no(unknown);
      const sprite=sprites[name], color=words[0]||null;
      if(color&&!own(colors,color))no("Use a color from the list, such as blue, red or teal.");
      const matches=actors.filter((a,i)=>a.name===name&&(!color||a.color===color||painted.get(i)===color));
      if(matches.length>1)no("Use the color to tell matching objects apart.");
      if(matches.length)return actors.indexOf(matches[0]);
      if(actors.some((a,i)=>a.name===name&&painted.has(i)))no("Use the color you painted or the original object name.");
      if(actors.some(a=>a.name===name&&(!a.color||a.fill===colors[color])))no("Give both matching objects different colors from the start.");
      if(actors.length>=5)no("Use up to five objects in each round.");
      actors.push({name,color,label:color?color+" "+name:name,sprite,fill:color?colors[color]:sprite.fill});
      return actors.length-1;
    }
    function append(words){
      const command=words.shift();
      let count=1,item,other=null,verb,value;
      if(["tap","doubletap","touch","press"].includes(command)){
        if(words[0]==="on")words.shift();
        const suffix=words[words.length-1];
        if(command==="doubletap") count=2;
        else if(["once","twice","thrice"].includes(suffix)){
          count=["once","twice","thrice"].indexOf(words.pop())+1;
        }else if(words.length>=2&&["times","time"].includes(suffix)){
          words.pop();
          const n=words.pop();
          count=["one","two","three","four","five","six","seven","eight"].indexOf(n)+1 || (/^[0-9]{1,8}$/.test(n)?Number(n):0);
          if(count<1||count>8) no("Use a single tap, twice or up to eight taps in total.");
        }
        const split=words.indexOf("or");
        if(split>=0) {
          if(count!==1) no("For a choice, tap one of two objects once.");
          item=resolve(words.slice(0,split));
          other=resolve(words.slice(split+1));
          if(item===other)no("Choose two different objects for the tap.");
        }else item=resolve(words);
        verb="tap";
      }else if(["drag","drop","move"].includes(command)){
        const split=words.findIndex(t=>["to","on","onto","into"].includes(t));
        if(split<0) no("Give the drag a destination, such as “drag the fox to the moon”.");
        item=resolve(words.slice(0,split));
        value=resolve(words.slice(split+1));
        if(item===value)no("Drag to a different object.");
        verb="drag";
      }else if(["swipe","slide"].includes(command)){
        const dirs=["up","down","left","right"];
        if(dirs.includes(words[words.length-1]))value=words.pop();
        else if(dirs.includes(words[0])){
          value=words.shift();if(words[0]==="on")words.shift();
        }else no("Swipe an object up, down, left or right.");
        item=resolve(words);
        verb="swipe";
      }else if(["paint","color","colour"].includes(command)){
        value=words.pop();
        if(!own(colors,value)) no("Name the object and color, such as “paint the star red”.");
        item=resolve(words);
        if(actors.some(a=>a.name===actors[item].name&&a!==actors[item]))no("Paint just one of each kind of object in a round.");
        painted.set(item,value);
        verb="paint";
      }else no(imperative);
      if(moves.length+count>8)no("Use eight or fewer moves in each round.");
      last=other===null?item:null;
      for(let i=0;i<count;i++)moves.push({item,other,verb,value});
    }
    const normalized=text.replace(/drag and drop /g,"drag ").replace(/double tap /g,"doubletap ").replace(/and then /g,"then ");
    normalized.split(/[,.;!]/).forEach((part,i)=>{
      const w=part.trim().split(/ +/);
      if(i&&["and","then"].includes(w[0]))w.shift();
      let words=[];
      for(const word of w){
        if(word==="and"||word==="then"){append(words);words=[];}
        else words.push(word);
      }
      append(words);
    });
    if(!moves.length)no(imperative);
    if(!theme){
      const has=(...names)=>actors.some(a=>names.includes(a.name));
      theme=has("fish","shell","whale","boat")?"underwater":
          has("rocket","planet","moon","star","robot")?"in space":
          has("fox","leaf","tree","apple","mushroom")?"in the forest":"at sunset";
    }
    const character=actors.findIndex(a=>a.sprite.character);
    const lead=character<0?moves[0].item:character;
    const friend=actors.find(a=>a!==actors[lead]);
    const titleCase=str=>str.replace(/\b[a-z]/g,c=>c.toUpperCase());
    const title=titleCase(actors[lead].label)+(friend?" and the "+titleCase(friend.label):" Parade");
    return {actors,moves,theme,lead,title};
  }
  const layouts=[
    [[50,53]],[[24,38],[76,64]],[[22,68],[50,29],[78,68]],
    [[24,27],[76,27],[76,72],[24,72]],[[20,28],[50,28],[80,28],[66,72],[34,72]]
  ];
  function page({actors,moves,theme,lead},round,word){
    const layout=layouts[actors.length-1];
    const spots=layout.map((_,i)=>{
      const [x,y]=layout[(i+round)%layout.length];
      return [x+[0,3,-3,1][round],(round>=2&&layout.length>1?100-y:y)+[0,-1,2,3][round]];
    });
    const anchors=spots.slice(),positions=spots.slice(),labels=actors.map(a=>a.label);
    const id=i=>i===lead?"hero":"p"+i;
    function prompt({item,other,verb,value}){
      const label=labels[item];
      if(other!==null)return "Tap the "+label+" or the "+labels[other]+".";
      if(verb==="drag")return "Drag the "+label+" to the "+labels[value]+".";
      if(verb==="swipe")return "Swipe the "+label+" "+value+".";
      if(verb==="paint")return "Tap the "+label+" to paint it "+value+".";
      return "Tap the "+label+".";
    }
    const rules=["var beat 0","say "+prompt(moves[0])];
    moves.forEach(({item,other,verb,value},i)=>{
      const end=i===moves.length-1;
      for(const a of other===null?[item]:[item,other]){
        const who=id(a),p=positions[a];
        let event="tap "+who;
        const actions=[];
        if(verb==="drag"){
          event="drop "+who+" "+id(value);
          actions.push("arc "+who+" "+positions[value].join(" ")+" 14 560","spring "+id(value)+" "+p.join(" ")+" 620");
          [positions[a],positions[value]]=[positions[value],positions[a]];
          [anchors[a],anchors[value]]=[anchors[value],anchors[a]];
        }else if(verb==="tap"){
          if(actors[a].sprite.character)actions.push("arc "+who+" "+p.join(" ")+" "+Math.min(12,p[1]-14)+" 410");
          else if(actors[a].name==="bell")actions.push("shake "+who+" 4 380");
          else actions.push("spin "+who+" "+((i+a+round)%2===0?1:-1)+" 480");
        }else if(verb==="swipe"){
          event="swipe "+who+" "+value;
          const horizontal=value==="left"||value==="right",sign=value==="left"||value==="up"?-1:1;
          const dest=horizontal?[anchors[a][0]+sign*5,p[1]]:[p[0],anchors[a][1]+sign*7];
          if(dest[0]===p[0]&&dest[1]===p[1])
            actions.push(horizontal?"spin "+who+" "+sign+" 450":"arc "+who+" "+p.join(" ")+" 5 360");
          else {actions.push("spring "+who+" "+dest.join(" ")+" 570");positions[a]=dest;}
        }else{
          for(const layer of actors[a].sprite.tinted)actions.push("paint "+who+" "+layer+" "+colors[value]);
          actions.push("arc "+who+" "+p.join(" ")+" 5 330");
          labels[a]=value+" "+actors[a].name;
        }
        const key=[60,62,65,67][round],note=key+[0,2,4,7,9,12][(a+i)%6];
        actions.push(end?"chord 420 "+key+" "+(key+4)+" "+(key+7):"melody 120 "+note+" "+(note+3));
        if(end)actions.push("say You did it!","win");
        else actions.push("add beat 1","say "+prompt(moves[i+1]));
        rules.push("on "+event+" if beat = "+i+" -> "+actions.join("; "));
      }
    });
    const size=[37,36,33,31,29][actors.length-1];
    const scene=["scene "+skies[theme][round]],art=[];
    actors.forEach((actor,a)=>{
      scene.push("put "+id(a)+" "+actor.sprite.icon+" "+spots[a].join(" ")+" "+size+" still");
      actor.sprite.layers.forEach(layer=>art.push("draw "+id(a)+" "+layer.replace("@",actor.fill)));
    });
    let lines=scene.concat(art,rules);
    if(actors.length<=4){
      const xy=["19 20","50 20",round>=2?"17 73":"17 27","50 48"][actors.length-1];
      const ornament=theme==="underwater"?["oval B4F0ED 43 61 26 26","oval 65CDCF 43 61 21 21","oval F5FFFB 35 52 5 5","oval C8F5F2 70 23 9 9"]:
        theme==="in the forest"?["poly 3E806A 50 2 79 41 66 41 93 89 8 89 34 41 20 41","poly 72BF84 50 2 50 89 8 89 34 41 20 41","rect 3E806A 44 89 12 10"]:
        theme==="at sunset"?["oval F9C59E 51 51 41 25","oval FFD8BE 37 41 19 20","oval FFD8BE 60 40 18 17"]:
        ["poly FFE8A7 38 6 45 36 70 43 46 51 38 80 30 51 6 43 30 36","oval FFE8A7 80 77 5 5","oval FFFBDE 73 20 8 8"];
      const rich=scene.concat("put glow ✨ "+xy+" 21 still",art,ornament.map(s=>"draw glow "+s),rules);
      if(rich.length<=80&&art.length+ornament.length<=48&&rich.join("\n").length<=3200)lines=rich;
    }
    const script=lines.join("\n");
    if(script.length>3200||lines.length>80||art.length>48)no("This round needs too many details. Try fewer objects or moves.");
    const subject="The "+actors[lead].name;
    const text=[subject+" finds the word “"+word+"” on a tiny map.",
      "A trail of lights spells “"+word+"” for the "+actors[lead].name+".",
      subject+" follows a sign that reads “"+word+"”.",
      "The last little flag says “"+word+"”."][round];
    return {text,script};
  }

  function build(idea,sound,length=4){
    try{
      if(length!==4)no("Choose four rounds to build a local game.");
      if(typeof idea!=="string"||idea.length>600||/[^a-zA-Z0-9 ,.\n\t\r;!|]/.test(idea))no("Use short English play directions. Leave out names, links and private details.");
      const lines=idea.toLowerCase().split("|");
      if(lines.length!==1&&lines.length!==4)no("Write one sequence, or four rounds separated by |.");
      const recipes=lines.map(parse);
      if(typeof sound!=="string")no("Select a supported speech sound first.");
      const brief={kind:"game",sound:sound.toUpperCase(),length:4,idea:"Play a local sequence."};
      const words=SonaOriginal.words(brief,catalog);
      if(words.length!==4)no("Select a supported speech sound first.");
      const manuscript={title:recipes[0].title,pages:words.map((word,i)=>page(recipes[i]||recipes[0],i,word)),left:"",right:""};
      if(!SonaOriginal.compile(brief,manuscript,catalog,"11111111-2222-3333-4444-555555555555"))no("The game could not pass its local checks. Try a shorter sequence.");
      return {brief,manuscript};
    }catch(error){return {error:error instanceof RecipeError?error.message:"The game could not pass its local checks. Try a shorter sequence."};}
  }
  return {build,examples,help,nouns:Object.keys(sprites).sort(),colors:Object.keys(colors).sort()};
})();
