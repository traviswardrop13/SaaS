// Shared by JavaScriptCore and the offline workshop. Each illustration has
// one main paint region, up to two secondary fills and at most 15 layers.
// The surrounding program collects all put lines before any draw lines.
(function (root, create) {
  'use strict';
  var api=create();
  if (typeof module==='object' && module.exports) module.exports=api;
  else root.SonaImagineArt=api;
})(typeof window==='object' ? window : this,function () {
  'use strict';
  var subjects=Object.create(null);
  var navy='202C50', ivory='FFF8DB', white='FFFFFF', berry='FC6282', gold='FFBF36', ice='A0F0FF';
  // Swatches marked with @ and + accept flat paint in the game. The initial
  // drawing also derives shadow, light and contrasting face colors from RGB.
  var main='@', trim='+', shade='-', gleam='*', ink='?', glint='!';
  function oval(fill,x,y,w,h) { return ['oval',fill,x,y,w,h].join(' '); }
  function rect(fill,x,y,w,h) { return ['rect',fill,x,y,w,h].join(' '); }
  function poly() { return 'poly '+Array.prototype.join.call(arguments,' '); }
  function eye(x,y,color) {
    return [oval(color||ink,x,y,5,7),oval(color?white:glint,x+1,y-3,2,2)];
  }
  function smile(x,y,color) {
    return poly(color||ink,x-7,y-2,x-3,y,x+3,y,x+7,y-2,x+4,y+3,x,y+5,x-4,y+3);
  }
  function face(x,y,color) {
    return eye(x-14,y,color).concat(eye(x+14,y,color),smile(x,y+7,color));
  }
  function wheel(x,y,r) {
    return [oval(navy,x,y,r,r),oval(ivory,x,y,Math.round(r*0.53),Math.round(r*0.53))];
  }
  function subject(key,icon,fill,layers) {
    var lines=[].concat.apply([],layers);
    var tints=[];
    lines.forEach(function(line,i) {
      var color=line.split(' ')[1];
      if (color===main) tints.unshift(i+1);
      if (color===trim) tints.push(i+1);
    });
    subjects[key]={icon:icon,fill:fill,lines:lines,tints:Object.freeze(tints)};
  }

  // Friendly giants. The side-facing characters have a different pose and
  // silhouette from the rounder, front-facing friends.
  subject('trex','🦖','50CC92',[
    poly(shade,5,53,24,65,41,54,53,79,25,83,10,74),
    poly('FF9158',22,57,12,29,27,31,29,11,46,22,56,5,66,27,43,62),
    oval(shade,59,85,11,11),oval(trim,43,69,21,24),oval(ivory,50,69,15,19),
    oval(main,57,37,36,26),oval(trim,73,46,25,17),
    oval(shade,85,39,3,4),oval(gleam,53,20,10,4),
    poly(ink,52,48,67,52,91,49,82,56,64,57,57,54),
    poly(white,67,51,78,51,73,60),eye(46,35),
    oval(shade,36,88,13,9),oval(shade,60,68,9,5)
  ]);
  subject('triceratops','🦖','F08254',[
    poly(shade,2,40,11,14,31,16,50,3,69,16,89,14,98,40,50,82),
    oval(trim,50,40,45,32),oval(shade,50,42,33,26),
    poly(ivory,19,5,42,43,22,48),poly(ivory,81,5,78,48,58,43),
    oval(main,50,59,36,32),oval('FFD89A',50,75,28,19),
    poly(white,50,45,59,68,41,68),eye(30,54),eye(70,54),
    oval('B25739',39,75,3,4),oval('B25739',61,75,3,4),smile(50,81,navy)
  ]);
  subject('dragon','🐉','57BCCA',[
    poly('8467CB',34,63,5,41,6,72,15,68,21,80,34,75),
    poly('8467CB',66,63,95,41,94,72,85,68,79,80,66,75),
    oval(shade,50,78,25,20),oval(ivory,50,80,15,17),
    poly(gold,11,4,36,29,17,38),poly(gold,89,4,83,38,64,29),
    poly(shade,33,29,45,2,55,17,69,9,63,32),
    oval(main,50,44,40,29),oval(gleam,50,59,24,14),
    eye(30,40),eye(70,40),smile(50,57,navy),
    poly(white,54,57,63,56,60,65)
  ]);
  subject('robot','🤖','4F9CFF',[
    rect(navy,47,10,6,16),oval(berry,50,10,9,8),oval(white,47,7,3,2),
    rect(trim,31,68,38,26),rect(gold,38,82,24,5),
    rect(shade,2,36,96,22),rect(main,10,20,80,56),
    rect(gleam,15,24,70,5),rect(navy,16,32,68,34),
    oval(ice,35,47,5,8),oval(ice,65,47,5,8),
    smile(50,53,ivory),rect(berry,21,53,7,3),rect(berry,72,53,7,3)
  ]);
  function pony(horn) {
    return [
      oval(shade,50,59,36,37),
      poly(trim,20,40,10,6,25,10,39,30),
      poly(trim,80,40,90,6,75,10,61,30),
      oval(main,50,52,36,34),
      oval(horn?'FFD1DE':'FCD199',50,76,29,20),
      poly(horn?'9263E5':'824025',13,42,17,23,37,13,66,13,86,33,62,27,40,44,39,34),
      horn?poly(gold,51,1,61,30,40,30):poly('E57E51',22,31,46,13,70,16,49,19),
      eye(31,53),eye(69,53),
      oval('A56C70',40,72,3,4),oval('A56C70',60,72,3,4),smile(50,81,navy)
    ];
  }
  subject('unicorn','🦄','FAF5FF',pony(true));
  subject('horse','🐴','C67648',pony(false));

  // Workshop vehicles face right. Tires and windows stay readable even
  // when the player chooses a dark color for the bodywork.
  subject('racecar','🏎️','FF465F',[
    rect(navy,10,31,6,27),rect(trim,1,25,22,9),
    oval(trim,51,48,25,23),oval(navy,52,49,20,19),
    poly(ice,53,34,62,37,69,46,47,46),
    poly(main,2,48,77,48,97,57,99,71,4,71),
    rect(shade,6,67,86,7),
    poly(ivory,40,53,62,53,51,64,30,64),
    poly(gold,51,53,61,53,50,64,40,64),
    oval(ivory,91,58,6,3),wheel(22,70,17),wheel(78,71,15)
  ]);
  subject('truck','🚚','49A8F2',[
    rect(navy,6,61,88,14),rect(main,5,19,50,45),
    rect(gleam,9,23,42,8),rect(shade,5,58,50,6),
    poly(trim,59,30,78,30,90,51,98,55,98,67,59,67),
    poly(ice,64,34,75,34,83,49,64,49),
    rect(ivory,90,58,8,6),
    poly(ivory,19,49,29,34,43,34,33,49),
    poly(gold,28,49,38,34,46,34,36,49),
    wheel(23,73,15),wheel(77,73,15)
  ]);
  subject('tractor','🚜','7CBD30',[
    rect(navy,73,22,6,24),rect(navy,69,19,14,6),
    rect(trim,17,17,43,50),rect(ice,23,21,31,28),
    poly(white,26,23,43,23,26,39),rect(shade,10,12,54,8),
    rect(main,18,45,75,28),rect(gleam,58,49,31,5),
    rect(gold,87,55,9,9),wheel(28,68,26),oval(gold,28,68,8,8),
    wheel(79,76,17),oval(gold,79,76,4,4)
  ]);
  subject('train','🚂','F45368',[
    oval(ivory,67,17,10,8),oval(white,51,10,11,7),
    poly(navy,62,29,84,29,79,45,67,45),
    rect(trim,7,21,39,49),rect(ice,14,27,24,20),rect(gold,2,14,48,8),
    rect(main,36,42,51,28),rect(gleam,46,46,36,5),oval(gold,86,56,8,14),
    poly(shade,9,64,90,64,98,80,10,80),
    wheel(28,73,20),wheel(71,76,14),rect('E8944B',27,72,44,5)
  ]);
  subject('fireengine','🚒','F13B4E',[
    rect(shade,5,28,53,6),rect(shade,5,16,53,5),
    rect(navy,14,20,4,9),rect(navy,42,20,4,9),oval(gold,75,19,9,7),
    rect(main,3,33,94,39),rect(trim,60,23,37,32),rect(ice,65,28,27,19),
    rect(ivory,3,55,94,6),oval(navy,30,45,10,10),oval(ice,30,45,5,5),
    wheel(24,73,16),wheel(76,73,16)
  ]);
  subject('airplane','✈️','2C9EFF',[
    poly(shade,54,52,17,9,35,8,74,48),
    poly(trim,11,61,2,31,14,29,33,50),
    oval(main,52,52,46,17),poly(gleam,25,43,55,37,73,38,87,45),
    poly(navy,76,41,84,40,94,45,97,50,73,50),
    oval(ivory,33,49,4,4),oval(ivory,47,49,4,4),oval(ivory,61,49,4,4),
    poly(trim,52,54,74,54,39,91,22,91),poly(gold,34,77,52,77,40,89,24,89),
    oval(white,85,55,7,2)
  ]);

  // Pals, pilots and storybook visitors.
  subject('puppy','🐶','E89C52',[
    oval(main,50,49,38,39),oval(shade,15,46,13,32),
    oval(shade,85,46,13,32),oval(ivory,50,37,10,26),
    oval(ivory,50,66,28,21),oval(berry,50,83,10,12),
    eye(32,47),eye(68,47),oval(navy,50,63,10,7),
    oval(white,47,61,3,2),
    poly(navy,32,72,43,74,50,66,57,74,68,72,58,78,50,74,42,78),
    oval('F89580',25,60,6,3),oval('F89580',75,60,6,3)
  ]);
  subject('kitten','🐱','FFB149',[
    poly(trim,10,44,10,6,44,30),poly(trim,90,44,90,6,56,30),
    poly('FC8F8E',15,34,15,15,34,31),poly('FC8F8E',85,34,85,15,66,31),
    oval(main,50,56,45,36),
    poly(shade,34,23,45,22,41,37,50,25,59,37,55,22,66,23,50,42),
    oval(ivory,50,71,25,17),eye(30,55),eye(70,55),
    poly(berry,43,63,57,63,50,70),
    poly(navy,35,70,45,73,50,68,55,73,65,70,56,77,50,74,44,77),
    poly(navy,2,62,21,66,2,73,12,66),poly(navy,98,62,79,66,98,73,88,66)
  ]);
  subject('elephant','🐘','8486DD',[
    oval(trim,22,44,21,33),oval(trim,78,44,21,33),
    oval('FFAABA',18,44,12,22),oval('FFAABA',82,44,12,22),
    oval(main,50,41,34,33),oval(gleam,40,17,11,4),
    poly(ivory,34,59,29,79,43,65),poly(ivory,66,59,71,79,57,65),
    poly(gleam,40,60,60,60,58,83,70,80,69,92,53,97,43,88),
    rect(shade,43,72,9,3),rect(shade,44,79,8,3),
    eye(33,45),eye(67,45)
  ]);
  subject('astronaut','🚀','F6F0FF',[
    rect(shade,22,50,56,35),oval(trim,50,75,25,21),
    rect(navy,39,74,22,14),rect(gold,43,78,6,6),rect(berry,52,78,6,6),
    rect('4A92DD',5,26,90,24),oval(main,50,36,40,34),
    oval(navy,50,37,33,25),oval('365388',50,32,28,18),
    oval(white,37,20,8,3),face(50,38,ice)
  ]);
  subject('mermaid','🐚','23CBAF',[
    oval('783366',49,46,39,35),
    poly(trim,50,79,79,64,76,43,87,49,88,59,99,50,94,68,60,93),
    oval(main,52,77,23,18),oval('FFA882',49,58,16,15),
    oval(gleam,49,66,18,8),oval('A03B70',49,29,35,26),
    oval('FFBD92',49,34,26,22),
    poly('D44B7E',18,35,24,12,45,6,72,13,82,35,63,25,54,17,43,28),
    oval(gold,71,22,7,7),face(49,35,navy),
    oval(ivory,44,79,8,4)
  ]);
  subject('fairy','🪄','EA68B3',[
    oval('84DDF7',22,47,20,21),oval('84DDF7',78,47,20,21),
    oval('BCF5FF',24,69,16,13),oval('BCF5FF',76,69,16,13),
    poly('BD7657',40,76,60,76,64,95,57,97,50,81,43,97,36,95),
    poly('D89465',18,54,45,58,55,58,82,54,66,64,34,64),
    poly(main,42,46,58,46,74,83,49,78,26,83),
    oval('773F44',50,13,13,12),oval('733A3C',50,31,27,23),
    oval('D89465',50,35,22,19),face(50,34,navy)
  ]);
  subject('lightning','⚡','FFCB3F',[
    poly('A588E8',28,43,3,26,8,49,29,64),
    poly('A588E8',72,43,97,26,92,49,71,64),
    poly(shade,42,63,67,63,55,78,69,78,40,99,46,82,35,82),
    poly(trim,29,35,38,1,50,19,67,8,73,36),
    oval(main,50,49,33,27),oval(gleam,40,31,9,4),
    face(50,48),oval('FF9260',27,56,5,3),oval('FF9260',73,56,5,3),
    poly(white,83,6,86,14,94,17,86,20,83,28,80,20,72,17,80,14)
  ]);

  // Sea and sky.
  subject('shark','🦈','3F9DF5',[
    poly(shade,34,32,34,5,48,15,59,32),
    poly(trim,24,55,4,34,9,55,2,79,31,69),
    oval(main,57,52,41,29),oval('E8F8FF',62,67,32,14),
    poly(shade,47,64,21,72,28,82,38,77),
    oval(gleam,48,30,11,3),eye(66,45),
    poly(navy,54,54,74,60,95,54,88,65,76,70,65,67),
    poly(white,60,56,71,59,65,64),poly(white,75,59,86,56,82,64),
    poly(shade,40,43,38,52,42,59,35,53),poly(shade,47,43,45,52,49,59,42,53)
  ]);
  subject('turtle','🐢','57BB64',[
    oval('51C7A3',20,77,10,13),oval('51C7A3',57,77,10,13),
    poly('51C7A3',18,66,1,59,9,73),oval('51C7A3',79,49,20,22),
    oval(main,38,48,34,32),
    poly(shade,26,28,43,23,55,37,50,55,29,55,20,44),
    poly(gleam,25,35,37,27,45,31,34,33,28,42),
    oval('FFE493',38,67,36,10),oval(ivory,23,68,10,3),
    eye(84,45,navy),smile(88,55,navy),oval('FF9789',74,55,6,3)
  ]);
  subject('whale','🐳','339CEF',[
    poly(shade,27,60,7,53,1,31,15,37,19,23,28,36,23,47),
    oval(main,56,58,43,31),oval(ivory,62,74,31,15),
    oval(shade,39,74,12,8),oval(gleam,50,35,12,4),
    poly(ice,52,28,34,18,36,11,46,13,52,24,59,11,67,16),
    oval(ice,31,6,3,4),oval(ice,68,4,3,4),
    eye(74,52),smile(84,63,navy),oval('FF97A4',62,61,6,4),
    oval(gleam,28,54,5,5),oval(gleam,37,48,3,3)
  ]);
  subject('octopus','🐙','EF6F92',[
    poly(shade,17,55,12,77,3,72,3,86,16,90,32,68),
    poly(shade,83,55,88,77,97,72,97,86,84,90,68,68),
    oval(trim,33,79,11,16),oval(trim,67,79,11,16),
    oval(shade,50,76,10,15),oval(main,50,40,37,35),
    oval(gleam,39,15,10,4),oval(gleam,26,24,4,4),
    eye(33,40),eye(67,40),oval(ink,50,50,5,6),
    oval('FFA097',25,53,7,4),oval('FFA097',75,53,7,4)
  ]);
  subject('butterfly','🦋','F05DB1',[
    oval(shade,24,69,18,22),oval(shade,76,69,18,22),
    oval(main,23,35,22,25),oval(trim,77,35,22,25),
    oval(gleam,19,29,10,12),oval(gleam,81,29,10,12),
    oval(gold,23,73,8,9),oval(gold,77,73,8,9),
    poly(navy,48,36,33,4,46,13,50,30,54,13,67,4,52,36),
    oval(navy,50,62,8,27),oval(navy,50,40,16,15),
    oval(ivory,44,39,3,4),oval(ivory,56,39,3,4),smile(50,44,gold)
  ]);
  subject('bee','🐝','FFBE21',[
    oval('E2FCFF',35,29,19,21),oval('C2F2FF',64,28,16,21),
    poly(navy,20,50,1,58,20,67),oval(main,47,57,38,29),
    poly(navy,32,30,23,45,22,65,31,83,19,76,12,62,13,45,21,36),
    poly(navy,49,28,43,46,42,65,48,86,36,84,31,64,32,44,38,29),
    oval(trim,69,56,29,29),face(69,57),oval(gleam,65,36,8,3),
    oval('FF8764',49,67,5,3),oval('FF8764',89,67,5,3)
  ]);

  // Collectibles to find, decorate or bring to another character.
  subject('pizza','🍕','FFC540',[
    poly('CE6540',3,24,14,12,40,6,65,7,88,15,98,26,52,98),
    poly(main,9,30,28,22,50,20,72,23,92,31,51,95),
    poly('F29642',4,24,19,13,49,9,80,13,97,25,78,22,50,18,24,21),
    oval('F04B45',34,35,10,10),oval('F04B45',70,39,8,8),
    oval('F04B45',51,74,6,6),oval(gleam,38,21,7,2),
    eye(37,52),eye(64,52),smile(51,60),
    oval('FF897A',32,32,4,3)
  ]);
  subject('cupcake','🧁','F58FC4',[
    poly('4FABD9',11,53,89,53,79,93,21,93),
    poly('A8E3EF',17,61,23,61,30,92,24,92),
    poly('A8E3EF',83,61,77,61,70,92,76,92),
    oval(main,50,50,45,16),oval(trim,50,36,34,15),
    oval(trim,51,24,20,12),oval(berry,51,10,10,9),oval(white,49,7,3,2),
    poly(ivory,29,29,32,26,39,31,36,35),
    poly(gold,63,31,69,24,72,29,66,35),
    face(50,49)
  ]);
  subject('basketball','🏀','F68035',[
    oval(ink,50,50,47,47),oval(main,50,50,43,43),
    poly(ink,17,17,21,15,39,30,61,30,79,15,83,17,62,35,38,35),
    poly(ink,17,83,21,85,39,70,61,70,79,85,83,83,62,65,38,65),
    rect(ink,48,5,4,90),rect(ink,5,48,90,4),
    oval(gleam,34,18,6,3),oval(gleam,22,32,4,4)
  ]);
  subject('soccer','⚽','FFFBEF',[
    oval(ink,50,50,47,47),oval(main,50,50,44,44),
    poly(ink,50,30,70,45,62,67,38,67,30,45),
    poly(ink,34,8,50,4,66,8,50,18),rect(ink,48,14,4,21),
    poly(ink,14,21,19,38,6,53,6,36),poly(ink,86,21,81,38,94,53,94,36),
    poly(ink,16,35,35,44,33,48,15,39),poly(ink,84,35,65,44,67,48,85,39),
    poly(ink,42,65,31,80,44,95,17,80,27,78,38,64),
    poly(ink,58,65,69,80,56,95,83,80,73,78,62,64),
    poly('415173',38,44,49,36,58,43,48,40)
  ]);
  subject('planet','🪐','9668E5',[
    oval(main,50,49,36,36),oval(gleam,43,22,10,4),
    oval(shade,29,35,5,5),oval(shade,67,68,7,6),
    poly('EA873A',1,68,16,56,9,70,49,59,95,36,98,46,81,59,14,82),
    poly('FFCE67',1,66,16,54,8,66,57,53,91,36,84,31,100,32,91,45),
    poly('FFCE67',1,66,43,54,91,41,69,56,10,78),
    poly(ivory,9,69,39,60,77,47,33,65),
    eye(43,45),eye(68,36),smile(57,47),
    poly(ice,86,4,89,11,96,14,89,17,86,24,83,17,76,14,83,11)
  ]);
  subject('treasure','💎','BE6942',[
    rect(shade,7,35,86,56),oval(trim,50,34,43,26),
    rect(main,7,32,86,53),rect(navy,7,39,86,11),
    rect(gold,13,20,8,65),rect(gold,79,20,8,65),
    rect(gold,5,44,90,9),rect('FFDD7B',38,41,24,25),
    oval(navy,50,52,5,5),rect(navy,48,52,4,9),
    oval(gleam,50,20,16,4),
    poly(white,26,1,29,10,38,13,29,16,26,25,23,16,14,13,23,10),
    oval(ivory,17,73,3,3),oval(ivory,83,73,3,3)
  ]);
  subject('rainbow','🌈','FF5073',[
    // The center is open and shows the chosen background.
    poly(main,1,70,7,37,25,16,50,9,78,16,93,37,99,70,50,26),
    poly(trim,1,70,11,70,17,41,50,20,83,41,89,70,99,70,50,10),
    poly(gold,11,70,17,41,30,26,50,20,70,26,83,41,89,70,50,31),
    poly(gold,11,70,21,70,26,46,50,31,74,46,79,70,89,70,50,22),
    poly('3DC8B0',21,70,26,46,36,36,50,31,64,36,74,46,79,70,50,40),
    poly('3DC8B0',21,70,31,70,34,50,50,40,66,50,69,70,79,70,50,31),
    poly('747BEC',31,70,34,50,50,40,66,50,69,70,61,55,50,49,39,55),
    oval(ivory,18,74,18,13),oval(white,22,63,13,12),
    oval(ivory,82,74,18,13),oval(white,78,63,13,12)
  ]);

  function mix(a,b,fraction) {
    var out='';
    for (var i=0;i<6;i+=2) {
      var x=parseInt(a.slice(i,i+2),16),y=parseInt(b.slice(i,i+2),16);
      out+=('0'+Math.round(x+(y-x)*fraction).toString(16)).slice(-2);
    }
    return out.toUpperCase();
  }
  function palette(rgb) {
    var y=parseInt(rgb.slice(0,2),16)*0.299 + parseInt(rgb.slice(2,4),16)*0.587 + parseInt(rgb.slice(4),16)*0.114;
    return {'@':rgb,'+':rgb,'-':mix(rgb,y<84?'0D0C29':navy,0.31),
      '*':mix(rgb,white,0.46),'?':y<101?ivory:navy,'!':y<101?navy:white};
  }
  function find(key) {
    if (typeof key!=='string' || !subjects[key]) throw new Error('Choose a supported subject.');
    return subjects[key];
  }
  function integer(x,min,max) {
    return typeof x==='number' && Math.floor(x)===x && x>=min && x<=max;
  }
  function draw(noun,id,x,y,size,rgb) {
    var s=find(noun);
    if (typeof id!=='string' || !/^[a-z][a-z0-9_]{0,15}$/.test(id) ||
        /^(constructor|prototype|score|true|false|null|undefined)$/.test(id) ||
        !integer(x,0,100) || !integer(y,0,100) || !integer(size,6,40)) throw new Error('Invalid art placement.');
    if (rgb==null || rgb==='') rgb=s.fill;
    if (typeof rgb!=='string' || !/^[a-fA-F0-9]{6}$/.test(rgb)) throw new Error('Choose a six-digit color.');
    var swatches=palette(rgb.toUpperCase());
    var output=[['put',id,s.icon,x,y,size,'still'].join(' ')];
    s.lines.forEach(function(line) {
      var bits=line.split(' ');
      if(bits[1].length===1) bits[1]=swatches[bits[1]];
      output.push('draw '+id+' '+bits.join(' '));
    });
    return output;
  }
  return Object.freeze({
    keys:Object.freeze(Object.keys(subjects)),
    draw:draw,
    tints:function(noun){return find(noun).tints.slice();}
  });
});
