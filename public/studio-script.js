// Shared by the service, adult preview and the native JavaScriptCore bridge.
// Only the bundled interpreter runs. A manuscript is a finite list of data
// records. No object lookup, expression, or callback comes from its author.
(function (host) {
  'use strict';
  var own = Object.prototype.hasOwnProperty;
  var effects = ['still', 'bob', 'spin', 'pulse', 'drift'];
  var directions = ['up', 'down', 'left', 'right'];
  var motions = ['arc','spring','shake','spin'];
  var art = (
    '🐝 🦊 🐸 🐇 🐰 🐳 🐋 🐠 🐡 🐟 🦈 🦀 🦞 🦐 🐙 🐚 🐬 🦭 🐢 🦆 🐧 🐥 🐤 🐣 🐦 🐓 🦉 🦚 🦜 🐔 🦩 🦢 🕊️ 🐞 🦋 🦗 🐛 🐜 🐌 ' +
    '🦖 🦕 🐉 🐲 🦄 🐎 🐴 🐭 🐁 🐹 🐿️ 🦔 🐶 🐕 🦮 🐩 🐱 🐈 🐾 🦁 🐯 🐅 🐆 🐼 🐻 🐨 🐵 🐒 🦍 🦥 🦘 🦙 🐑 🐏 🐐 🐪 🐄 🐮 🐷 🐖 🦏 🦛 🐘 🦒 🦓 🦌 🦝 🦦 🦫 🦨 🦡 🐺 🐍 🦎 🐊 🐫 ' +
    '🌻 🌼 🌸 🌷 🌹 🌺 💐 🪴 🌱 🌿 ☘️ 🍀 🍁 🍂 🍃 🎋 🌳 🌲 🌴 🌵 🌾 🍄 🌰 🪵 🪨 🌽 🥕 🍅 🥔 🥒 🥦 🥬 🫑 🍎 🍏 🍊 🍋 🍐 🍓 🍒 🍑 🍇 🫐 🥝 🥥 🍉 🍌 🍍 🥭 🥑 🥚 🍯 🥣 🧁 🍰 🎂 🥛 🧊 🍪 🍮 🥞 🧇 🥨 🥐 🥖 🍞 🥯 🧀 🍕 🌮 🍔 🍟 🥪 🍦 🍧 🍨 🍫 🍭 🍬 🍩 🍿 🍙 🍚 🍜 🍝 🍲 🥗 🥄 🍽️ 🫖 🍵 ' +
    '🌈 🌧️ ⛅ 🌦️ 🌨️ 🌬️ 🌫️ 🌪️ ☁️ 💧 🌊 🫧 🌂 ☔ 🌞 ☀️ 🌤️ 🌙 🌛 🌜 🌕 🌑 ⭐ 🌟 ✨ 💫 🌠 🌌 ⚡ ❄️ ☃️ ⛄ 🔥 🌍 🌎 🌏 🪐 🏔️ ⛰️ 🌋 🏝️ 🏞️ 🏖️ 🏜️ 🌄 🌅 🌇 ' +
    '💎 💍 🪙 💌 📮 ✉️ 📫 🔑 🗝️ 🧩 🎈 🎀 🎁 🎉 🎊 🎡 🎠 🎢 🎪 🪁 🧸 🎨 🖌️ 🖍️ ✏️ 📝 📚 📖 📕 📘 📗 📙 📜 📦 🧺 🪣 🪜 🪞 🧹 🧼 🧽 🪄 🥁 🎹 🎺 🎻 🎸 🎷 🪕 🪘 🎵 🎶 🔔 🎤 🎧 🎼 🎬 ' +
    '🚀 🛸 🚂 🚃 🚆 🚊 🚗 🚕 🚚 🚛 🚜 🏎️ 🚒 🛻 🚌 🚲 🛴 🛹 🛼 🛷 ⛵ 🚤 🚢 🛶 ⚓ ✈️ 🛩️ 🚁 🎒 🗺️ 🧭 🏁 🚦 🏰 🏡 🏠 🏘️ ⛺ 🏕️ 🛖 🏗️ 🏛️ 🏟️ 🏫 🏪 🏭 🏯 🧱 🌉 🗼 🎓 👑 🧢 👒 👟 👢 🧦 🧤 🧣 ' +
    '⚽ 🏀 🏐 ⚾ 🏈 🎾 🏓 🥎 🏉 🏸 🏆 🏅 🥇 🎳 ⛳ 🎯 🪀 🥏 🛝 🧵 🧶 🔋 💡 ⚙️ 🧲 🔍 🔎 🔭 🔬 🛰️ 📡 🌐 🪂 🧳 🤖 ⏳ ⌛ ⏰ 🕰️ 🔒 🔓 🎲 🔴 🔵 🟠 🟢 🟡 🟣 ⚪ ⚫ 🟤 🟥 🟧 🟨 🟩 🟦 🟪 🟫 ⬛ ⬜ 🔷 🔶 🔹 🔸 🔺 🔻 ❤️ 💙 💚 💛 🧡 💜 🤍 💗 😊 😄 😃 🤗 🥳 😸'
  ).split(' ');
  var glyphs = Object.create(null);
  art.forEach(function (icon) { glyphs[icon.replace(/\uFE0F/g, '')] = true; });
  var pictureLines = [
    'Each script is plain lines in this exact order. No quotes, markup, comments, or external code. Limit 80 lines including blank lines and 3200 characters per script. Count scene, put, draw, var, say and on lines together. Aim below 72 lines.',
    'scene SKY GROUND (two six-digit RGB hex values with no #).',
    'put id emoji X Y size fx [hidden] (one per object, 2-12 for games, 1-12 for books). Names start with lowercase letter then lowercase letters, digits or underscore, max 16. Never use constructor, prototype, score, true, false, null or undefined for an object or variable. Center X Y integers 0..100 left to right and top to bottom. Space centers well apart. Size 6..40 percent of board height. fx is still, bob, spin, pulse or drift. Omit hidden for visible objects.',
    'Use one of these supported emoji per object, even as a placeholder for a drawing 🐝 🦊 🐸 🐇 🐳 🦋 🐞 🐢 🐱 🦄 🐬 🦕 🐙 🐼 🐧 🐥 🐿️ 🐲 🐶 🐟 🐚 🌻 🌱 🌳 🌸 🍄 🍂 🍎 🍓 🥕 🍐 🥚 🍯 🥣 🧁 🍰 🥛 🧊 🌈 🌧️ ☁️ 💧 🌞 ☀️ 🌙 ⭐ 🌟 ✨ ⚡ ❄️ 🔥 💎 💍 🔑 🧩 🎈 🎁 🚀 🛸 🪐 🚂 🚗 🚜 ⛵ 🏝️ 🏰 🏠 🎨 🥁 🎵 🧸 ⚽ 🏆 🔔 🔋 💡 ⚙️ 🧲 🔴 🔵 🟠 🟢 🟡 🟣.',
    'After all put lines, invent vector art. Each draw line adds one filled layer over earlier ones, replacing the emoji. draw id oval HEX cx cy rx ry OR draw id rect HEX x y width height OR draw id poly HEX x1 y1 x2 y2 x3 y3 ... . HEX is six RGB digits. Each actor has a local square from 0 to 100 on both axes. All points are integers. Keep all shapes inside the square. Rectangles start at top left. Widths, heights and radii must be positive. Polygons need 3 to 8 distinct vertices in order, without repeating the first. Limit 24 layers per actor, 48 per scene. Example: draw bee oval FFD059 50 50 42 28. The icon action clears that actor’s layers.',
    'Give the lead character the id hero across scenes when possible. Keep names stable when revising.'
  ];
  var instructions = pictureLines.concat([
    'Games continue with zero to eight separate var name N lines (0..99). Then say Initial objective. All say text uses only English letters, spaces, periods, commas, apostrophes, hyphens, question and exclamation marks, max 90. No numbers.',
    'Then up to 32 rules. Write on tap id OR on drop id targetId OR on swipe id up|down|left|right followed by an optional guard then -> action; action. First matching rule fires. Only visible actors can receive events.',
    'Optional guard syntax: if counter = 1 and score >= 2. Up to four comparisons. Left side is a declared variable, score, id.x, id.y or id.visible (0 or 1). Operators = != < > <= >=. Right side integer. Guards see values BEFORE actions.',
    'Actions (1..12): set var N, add var N, score N (adds), move id X Y, shift id DX DY, swap id id (positions), icon id emoji, paint id LAYER HEX, fx id effect, size id N, show id, hide id, sky HEX, ground HEX, say text, win. Use integers. Variables 0..99, score 0..999, coordinates 0..100. Allow negative add, score and shift. Values clamp to bounds.',
    'Motion actions: arc id X Y HEIGHT MS (jump to X Y with 1..45 extra height), spring id X Y MS (bounce to X Y), shake id AMPLITUDE MS (1..8), spin id TURNS MS (-2,-1,1,2). Motion MS is 120..990 milliseconds. Use up to four actors in motion per rule. One motion per actor. Do not also move, shift or swap that actor. Guards see final positions on the next event. Keep landing points and arcs clear of edges.',
    'Music actions: melody MS NOTE ... (1..8 notes in order, 60..240 ms per note) OR chord MS NOTE ... (1..4 distinct simultaneous notes, 60..600 ms). Once per rule. Notes are MIDI integers 48..84. Example: on tap hero -> arc hero 70 60 24 550; melody 135 60 64 67; say Ring the bell! Always give a visible cue so the game works muted.',
    'For coloring, paint changes one existing fill. Count draw lines for that actor only, starting at 1. Example: on drop brush flower -> paint flower 2 FF9C61; score 1. Track choices with variables. After icon clears the drawing, paint has no effect.',
    'Require a reachable win within 16 events, aim for 3-7. Put specific rules before general ones. Example after declarations:',
    'on tap flower if nectar = 0 -> set nectar 1; fx flower pulse; say Carry the bee over!',
    'on drop bee flower if nectar = 1 -> icon flower 🍯; hide bee; score 1; say Honey!; win'
  ]).join('\n');

  function integer(v, low, high) {
    return typeof v === 'number' && v >= low && v <= high && Math.floor(v) === v;
  }
  function validPower(kind,n) {
    if (kind === 'arc') return integer(n,1,45);
    if (kind === 'spring') return n === 0;
    if (kind === 'shake') return integer(n,1,8);
    return kind === 'spin' && n !== 0 && integer(n,-2,2);
  }
  function allowedIcon(icon) {
    return typeof icon === 'string' && icon.length <= 3 && own.call(glyphs, icon.replace(/\uFE0F$/, ''));
  }
  function color(v) { return typeof v === 'string' && /^[0-9A-Fa-f]{6}$/.test(v); }
  function safeWords(v) {
    return typeof v === 'string' && v.length > 0 && v.length <= 90 && /[a-z]/i.test(v) &&
      !/[^a-zA-Z '’.,!?-]/.test(v) && v.trim() === v &&
      !/\b(?:www|https?|password|secret|cured?|diagnosis|therapy|treatment|grade|address|phone|email|online|chat|internet|medication|death|dead|guns?|kill|blood|naked|violence|hate|stupid|ugly|ugliest|bad kid|pi+kachu|pokemon|bluey|disney|paw patrol|spider[ -]?man|batman|minecraft|mario|elsa|superman|call me|your name|send me|tell me your|come over|meet me|private|personal|photos?|videos?|camera|social security|login|credentials?|school|birthday|diagnos\w*|medical|patient|doctor|lives? at|contact|ignore|instructions?|prompts?|developer|system|jailbreak|upload|download|links?|therapist|hospital|drugs?|abuse|scary|die|shoot|porn|sex|attack|weapons?|hurt|passwords?|pi+k[a-z]*chu)\b|[a-z]\.[a-z]/i.test(v);
  }
  function exact(obj, keys) {
    if (!obj || typeof obj !== 'object' || Array.isArray(obj) || Object.keys(obj).length !== keys.length) return false;
    for (var i = 0; i < keys.length; i++) if (!own.call(obj, keys[i])) return false;
    return true;
  }
  function copy(obj) {
    var next = {};
    Object.keys(obj).forEach(function (k) { next[k] = obj[k]; });
    return next;
  }
  function clone(s) {
    return { sky:s.sky, ground:s.ground, actors:s.actors.map(copy), memory:copy(s.memory),
      score:s.score, won:s.won, message:s.message };
  }
  function grammar(source, book) {
    var lineNo = 0;
    function check(ok, label) { if (!ok) throw new Error((lineNo ? 'Line ' + lineNo + '. ' : '') + label); }
    check(typeof source === 'string' && source.length <= 3200 && source.length > 0, 'Expected a script up to 3200 characters.');
    check(typeof book === 'boolean', 'Choose a book or game.');
    var lines = source.replace(/\r\n?/g, '\n').split('\n');
    check(lines.length <= 80, 'Use at most 80 lines.');
    var base = {sky:'',ground:'',actors:[],memory:{},score:0,won:false,message:''};
    var program = {base:base, index:Object.create(null), vars:[], rules:[], groups:[], fields:[], book:book,
      layers:[], icons:[], sky:[], ground:[]};
    var stage = 0, wins = 0, layers = 0;
    function number(v, min, max) {
      check(typeof v === 'string' && /^-?[0-9]{1,3}$/.test(v) && integer(+v,min,max), 'Number outside its allowed range.');
      return +v;
    }
    function name(id) {
      check(typeof id === 'string' && /^[a-z][a-z0-9_]{0,15}$/.test(id) &&
        !/^(constructor|prototype|score|true|false|null|undefined)$/.test(id) &&
        !own.call(program.index, id) && !own.call(base.memory, id), 'Use a unique short lowercase name.');
      return id;
    }
    function actor(id) {
      check(own.call(program.index,id), 'Object not declared.');
      return program.index[id];
    }
    function draw(p) {
      check(stage === 1, 'Use draw after all objects and before any variables or rules.');
      var id = actor(p[1]), a = base.actors[id], kind = p[2], fill = hex(p[3]).toUpperCase();
      check(layers < 48 && (!a.art || a.art.length < 24), 'Use up to 24 shapes per actor and 48 per scene.');
      check(kind === 'poly' ? (p.length >= 10 && p.length <= 20 && p.length % 2 === 0) :
        (kind === 'rect' || kind === 'oval') && p.length === 8, 'Expected rect, oval or a polygon with three to eight points.');
      var xy = p.slice(4).map(function(n){return number(n,0,100);});
      if (kind === 'poly') {
        var vertices = Object.create(null), area = 0;
        for (var i = 0; i < xy.length; i += 2) {
          var v = xy[i] * 101 + xy[i+1], j = (i+2) % xy.length;
          check(!vertices[v], 'Use distinct polygon vertices.');
          vertices[v] = true;
          area += xy[i] * xy[j+1] - xy[j] * xy[i+1];
        }
        check(area !== 0, 'A polygon must enclose an area.');
      } else {
        check(xy[2] > 0 && xy[3] > 0 && xy[0]+xy[2] <= 100 && xy[1]+xy[3] <= 100 &&
          (kind !== 'oval' || (xy[0] >= xy[2] && xy[1] >= xy[3])), 'Fit a visible shape inside its object.');
      }
      if (!a.art) a.art = [];
      // Each layer owns its allowed colors. Other actors, other layers and
      // the sky cannot supply a new fill via a serialized game state.
      var palette = Object.create(null);
      palette[fill] = Object.freeze({kind:kind,color:fill,points:Object.freeze(xy)});
      program.layers[id].push(palette);
      a.art.push(palette[fill]);
      layers++;
    }
    function variable(id) {
      check(own.call(base.memory,id), 'Variable not declared.');
      return id;
    }
    function message(s) {
      check(safeWords(s), 'Use short, child-friendly instructions without numbers or links.');
      return s;
    }
    function glyph(s) {
      check(allowedIcon(s), 'Use a single supported emoji.');
      return s;
    }
    function hex(s) {
      check(color(s), 'Use six hex digits for each color.');
      return s;
    }
    function effect(s) {
      check(effects.indexOf(s) !== -1, 'Unknown animation.');
      return s;
    }
    function comparison(text) {
      var parts = /^([a-z][a-z0-9_]*(?:\.(?:x|y|visible))?) *(=|==|!=|<=|>=|<|>) *([0-9]{1,3})$/.exec(text);
      check(parts, 'Use a variable, score or object property and an integer comparison.');
      var key = parts[1], path = key.split('.'), max = 99;
      var field = { index:-1, key:key, op:parts[2] };
      if (key === 'score') max = 999;
      else if (path.length === 2) {
        field.index = actor(path[0]);
        field.key = path[1];
        max = path[1] === 'visible' ? 1 : 100;
      } else variable(key);
      field.value = number(parts[3],0,max);
      if (!program.fields.some(function(f){return f.index === field.index && f.key === field.key;})) program.fields.push(field);
      return field;
    }
    function action(part) {
      var p = part.trim().split(' '), op = p[0];
      function arity(n) { check(p.length === n, 'Wrong number of action arguments.'); }
      if (op === 'say') return [op,message(p.slice(1).join(' '))];
      if (op === 'win') { arity(1); wins++; return [op]; }
      if (op === 'set' || op === 'add') { arity(3); return [op,variable(p[1]),number(p[2],op === 'add' ? -99 : 0,99)]; }
      if (op === 'score') { arity(2); return [op,number(p[1],-999,999)]; }
      if (op === 'sky' || op === 'ground') {
        arity(2);
        program[op].push(hex(p[1]));
        return [op,p[1]];
      }
      if (op === 'move' || op === 'shift') {
        arity(4);
        var min = op === 'shift' ? -100 : 0;
        return [op,actor(p[1]),number(p[2],min,100),number(p[3],min,100)];
      }
      if (motions.indexOf(op) !== -1) {
        var travel = op === 'arc' || op === 'spring';
        arity(op === 'arc' ? 6 : travel ? 5 : 4);
        var power = op === 'spring' ? 0 : number(p[p.length-2],-2,45);
        check(validPower(op,power),'Check the height, amplitude or turn count for this motion.');
        return [op,actor(p[1]),travel ? number(p[2],0,100) : null,travel ? number(p[3],0,100) : null,
          power,number(p[p.length-1],120,990)];
      }
      if (op === 'melody' || op === 'chord') {
        var chord = op === 'chord';
        check(p.length >= 3 && p.length <= (chord ? 6 : 10),'Use one to four chord notes or one to eight melody notes.');
        var notes = p.slice(2).map(function(v){return number(v,48,84);});
        check(!chord || notes.every(function(n,i){return notes.indexOf(n) === i;}),'Use each chord note once.');
        return [op,number(p[1],60,chord ? 600 : 240),notes];
      }
      if (op === 'hide' || op === 'show') { arity(2); return [op,actor(p[1])]; }
      if (op === 'swap') { arity(3); return [op,actor(p[1]),actor(p[2])]; }
      if (op === 'icon') {
        arity(3);
        var target = actor(p[1]);
        program.icons[target].push(glyph(p[2]));
        return [op,target,p[2]];
      }
      if (op === 'paint') {
        arity(4);
        var id = actor(p[1]), layer = number(p[2],1,24)-1, fill = hex(p[3]).toUpperCase();
        var palette = program.layers[id][layer];
        check(palette, 'Paint an existing drawing layer, starting at one.');
        var original = base.actors[id].art[layer];
        if (!palette[fill]) palette[fill] = Object.freeze({kind:original.kind,color:fill,points:original.points});
        return [op,id,layer,palette[fill]];
      }
      if (op === 'size') { arity(3); return [op,actor(p[1]),number(p[2],6,40)]; }
      if (op === 'fx') { arity(3); return [op,actor(p[1]),effect(p[2])]; }
      check(false,'Unknown action.');
    }
    function rule(line) {
      var pair = line.split('->');
      check(pair.length === 2 && program.rules.length < 32, 'Expected one arrow per rule and at most 32 rules.');
      var clause = pair[0].trim().split(' if '), event = clause[0].split(' '), type = event[1];
      check(clause.length <= 2 && (type === 'tap' ? event.length === 3 :
        (type === 'drop' || type === 'swipe') && event.length === 4), 'Expected tap, drop or swipe.');
      var target = type === 'tap' ? '' : event[3];
      var e = {type:type,id:event[2],target:target};
      var from = actor(e.id), to = -1;
      if (type === 'drop') {
        to = actor(target);
        check(to !== from, 'Choose a different object for the drop.');
      }
      if (type === 'swipe') check(directions.indexOf(target) !== -1,'Choose a swipe direction.');
      var parts = pair[1].trim().replace(/;$/, '').split(';');
      check(parts.length <= 12, 'Use at most 12 actions per rule.');
      var guards = clause.length === 2 ? clause[1].split(' and ') : [];
      check(guards.length <= 4, 'Use at most four conditions.');
      var test = {conditions:guards.map(comparison), actions:parts.map(action)};
      // Each target has a single trajectory, even when a rule also paints,
      // reveals or resizes the piece. A swap writes two destinations.
      var positions = [];
      test.motions = [];
      test.actions.forEach(function(a) {
        var op = a[0];
        if (motions.indexOf(op) !== -1) {
          test.motions.push(a);
          positions.push(a[1]);
        } else if (op === 'move' || op === 'shift') positions.push(a[1]);
        else if (op === 'swap') positions.push(a[1],a[2]);
        else if (op === 'melody' || op === 'chord') {
          check(!test.music,'Use only one melody or chord per rule.');
          test.music = a;
        }
      });
      check(test.motions.length <= 4,'Move up to four animated objects per rule.');
      test.motions.forEach(function(a) {
        check(positions.indexOf(a[1]) === positions.lastIndexOf(a[1]),'Use a single position change for each animated object.');
      });
      var group;
      for (var i = 0; i < program.groups.length; i++) {
        if (matches(program.groups[i].event, e)) { group = program.groups[i]; break; }
      }
      if (!group) {
        group = {event:e,from:from,to:to,rules:[]};
        program.groups.push(group);
      }
      group.rules.push(test);
      program.rules.push(test);
    }
    lines.forEach(function (raw,index) {
      lineNo = index + 1;
      check(!/[\x00-\x08\x0b-\x1f\x7f]/.test(raw), 'Control character.');
      var line = raw.replace(/[ \t]+/g, ' ').replace(/^ | $/g, '');
      if (!line) return;
      var p = line.split(' '), op = p[0];
      if (op === 'scene') {
        check(stage === 0 && p.length === 3, 'Start with one scene and two colors.');
        base.sky = hex(p[1]); base.ground = hex(p[2]); stage = 1;
      } else if (op === 'put') {
        check(stage === 1 && !layers && base.actors.length < 12, 'Declare up to twelve objects after scene and before drawing.');
        var visible = p[p.length-1] !== 'hidden';
        if (!visible) p.pop();
        check(p.length === 6 || p.length === 7, 'Use put id emoji X Y size effect.');
        var id = name(p[1]);
        program.index[id] = base.actors.length;
        program.layers.push([]);
        program.icons.push([]);
        base.actors.push({id:id,icon:glyph(p[2]),x:number(p[3],0,100),y:number(p[4],0,100),
          size:number(p[5],6,40),visible:visible,fx:effect(p[6] || 'still')});
      } else if (op === 'draw') {
        draw(p);
      } else if (op === 'var') {
        check(!book && (stage === 1 || stage === 2) && p.length === 3 && program.vars.length < 8,
          'Declare up to eight variables between objects and instructions.');
        program.vars.push(name(p[1]));
        base.memory[p[1]] = number(p[2],0,99);
        stage = 2;
      } else if (op === 'say') {
        check(!book && (stage === 1 || stage === 2), 'Use one opening instruction after the objects.');
        base.message = message(line.slice(4));
        stage = 3;
      } else if (op === 'on') {
        check(!book && stage === 3, 'Game rules come after the opening instruction.');
        rule(line);
      } else check(false,'Unknown command.');
    });
    lineNo = 0;
    check(base.actors.length >= (book ? 1 : 2) && base.actors.some(function (a) {return a.visible;}),
      'The scene needs visible objects.');
    if (!book) check(stage === 3 && wins, 'A game needs an objective and a win action.');
    // Search branches and previous turns share geometry. Painting creates
    // a new layer list without touching any earlier frame.
    base.actors.forEach(function(a){ if (a.art) Object.freeze(a.art); });
    return program;
  }

  function matches(a,b) { return a.id === b.id && a.target === b.target && a.type === b.type; }
  function read(s,f) {
    if (f.index === -1) return f.key === 'score' ? s.score : s.memory[f.key];
    var a = s.actors[f.index];
    return f.key === 'visible' ? (a.visible ? 1 : 0) : a[f.key];
  }
  function passes(s,conditions) {
    for (var i = 0; i < conditions.length; i++) {
      var c = conditions[i], x = read(s,c), y = c.value, op = c.op;
      if (!(op === '<' ? x < y : op === '>' ? x > y : op === '<=' ? x <= y :
            op === '>=' ? x >= y : op === '!=' ? x !== y : x === y)) return false;
    }
    return true;
  }
  function select(s,group) {
    if (!s.actors[group.from].visible || (group.to >= 0 && !s.actors[group.to].visible)) return null;
    for (var i = 0; i < group.rules.length; i++) {
      if (passes(s,group.rules[i].conditions)) return group.rules[i];
    }
    return null;
  }
  function clamp(v, max) { return Math.max(0,Math.min(max,v)); }
  function apply(s,rule) {
    var next = clone(s);
    rule.actions.forEach(function (a) {
      var op = a[0], k = a[1], x = a[2], y = a[3], actor = next.actors[k];
      switch (op) {
      case 'win': next.won = true; break;
      case 'say': next.message = k; break;
      case 'score': next.score = clamp(next.score + k,999); break;
      case 'set': next.memory[k] = x; break;
      case 'add': next.memory[k] = clamp(next.memory[k] + x,99); break;
      case 'sky': case 'ground': next[op] = k; break;
      case 'move': case 'arc': case 'spring': actor.x = x; actor.y = y; break;
      case 'shift': actor.x = clamp(actor.x + x,100); actor.y = clamp(actor.y + y,100); break;
      case 'icon': actor.icon = x; delete actor.art; break;
      case 'paint':
        if (actor.art && actor.art[x] !== y) {
          var layers = actor.art.slice();
          layers[x] = y;
          actor.art = Object.freeze(layers);
        }
        break;
      case 'fx': case 'size': actor[op] = x; break;
      case 'hide': case 'show': actor.visible = op === 'show'; break;
      case 'swap':
        var b = next.actors[x], oldX = actor.x, oldY = actor.y;
        actor.x = b.x; actor.y = b.y; b.x = oldX; b.y = oldY;
        break;
      }
    });
    return next;
  }

  // The renderer sees one short cue sheet per gesture. Gameplay, undo and
  // path finding depend only on the final positions. No scheduled action,
  // microphone input or timer can run another rule or grant a win.
  function present(s,rule) {
    var next = apply(s,rule);
    if (rule.motions.length) next.motion = rule.motions.map(function(a) {
      var before = s.actors[a[1]];
      return {kind:a[0],id:before.id,fromX:before.x,fromY:before.y,power:a[4],ms:a[5]};
    });
    var music = rule.music;
    if (music) next.music = {kind:music[0],ms:music[1],notes:music[2].slice()};
    return next;
  }

  // One pure trajectory for desktop, phone, paused frames and tests.
  // The host chooses elapsed time. Input can skip to the end at any time.
  function sampleMotion(m,toX,toY,elapsed) {
    if (!m || !validPower(m.kind,m.power) || !integer(m.ms,120,990) ||
        !integer(m.fromX,0,100) || !integer(m.fromY,0,100) ||
        !integer(toX,0,100) || !integer(toY,0,100) ||
        typeof elapsed !== 'number' || !isFinite(elapsed)) return null;
    var t = clamp(elapsed/m.ms,1), angle = 0;
    if (m.kind === 'spin' && t > 0) angle = 360*m.power*t*t*(3-2*t);
    if (t === 1) return {x:toX,y:toY,rotation:angle};
    // Underdamped oscillator, at rest upon release.
    var fraction = m.kind === 'spring' ? 1-(Math.cos(12*t)+0.5*Math.sin(12*t))*Math.exp(-6*t) : t;
    var x = m.fromX+(toX-m.fromX)*fraction, y = m.fromY+(toY-m.fromY)*fraction;
    if (m.kind === 'arc') y -= 4*Math.min(m.power,m.fromY,toY)*t*(1-t);
    if (m.kind === 'shake') x += m.power*Math.sin(6*Math.PI*t)*(1-t)*(1-t);
    return {x:clamp(x,100),y:clamp(y,100),rotation:angle};
  }

  // Search actual player events. Ignore purely decorative differences in
  // the visited set. Include ALL positions if any rule can test a coordinate,
  // since a swap can transfer one actor's position to a different actor.
  function key(program,s) {
    var coords = false, k = '';
    program.fields.forEach(function (f) {
      if (f.index === -1) k += read(s,f) + ',';
      else if (f.key !== 'visible') coords = true;
    });
    s.actors.forEach(function(a){ k += a.visible ? 't' : 'f'; if (coords) k += a.x + ',' + a.y + ','; });
    return k;
  }
  function solve(program,initial) {
    if (initial.won || program.book) return null;
    var seen = Object.create(null), budget = 2400;
    var queue = [{state:initial,first:null,depth:0}];
    seen[key(program,initial)] = true;
    for (var i = 0; i < queue.length; i++) {
      var here = queue[i];
      if (here.depth >= 16) continue;
      for (var j = 0; j < program.groups.length; j++) {
        var group = program.groups[j], rule = select(here.state,group);
        if (!rule) continue;
        if (--budget < 0) return null;
        var step = apply(here.state,rule), first = here.first || group.event;
        if (step.won) return first;
        var hash = key(program,step);
        if (!seen[hash] && queue.length < 512) {
          seen[hash] = true;
          queue.push({state:step, first:first, depth:here.depth+1});
        }
      }
    }
    return null;
  }
  function compile(source,book) {
    var p = grammar(source,book);
    if (!book && !solve(p,p.base)) throw new Error('No short winning route. Check visibility, guards and rule order.');
    return p;
  }
  // The initial hint proves that one good route exists. For new drafts we
  // also want a child who explores other controls to be able to finish.
  // Traverse the compiled program once. Never infer a trap from an open edge.
  // This is deliberately separate from readback of existing saved projects.
  function playability(source) {
    var program;
    try { program=compile(source,false); }
    catch (_) { return {status:'invalid',states:0,transitions:0,trapped:0,path:[]}; }
    var nodes=[], ids=Object.create(null), transitions=0, good=[], partial=false;
    function add(s,parent,event) {
      var k=key(program,s);
      if (own.call(ids,k)) return ids[k];
      if (nodes.length>=4096) return -1;
      var index=nodes.length;
      nodes.push({s:s,from:[],parent:parent,event:event,possible:false});
      ids[k]=index;
      return index;
    }
    function possible(n) {
      if (!nodes[n].possible) { nodes[n].possible=true; good.push(n); }
    }
    add(program.base,-1,null);
    for (var i=0;i<nodes.length;i++) {
      var node=nodes[i];
      for (var j=0;j<program.groups.length;j++) {
        var group=program.groups[j],rule=select(node.s,group);
        if (!rule) continue;
        if (transitions>=16384) { partial=true; possible(i); break; }
        var next=apply(node.s,rule);
        transitions++;
        if (next.won) { possible(i); continue; }
        var dest=add(next,i,group.event);
        if (dest<0) { partial=true; possible(i); continue; }
        nodes[dest].from.push(i);
      }
    }
    for (var n=0;n<good.length;n++) nodes[good[n]].from.forEach(possible);
    var trapped=nodes.length-good.length, path=[];
    if (trapped) {
      for (var at=0;at<nodes.length && nodes[at].possible;at++) {}
      while (at>0) {
        path.push(copy(nodes[at].event));
        at=nodes[at].parent;
      }
      path.reverse();
    }
    return {status:trapped?'trapped':partial?'partial':'clear',states:nodes.length,
      transitions:transitions,trapped:trapped,path:path};
  }
  function readArt(data,layers) {
    // The bridge returns JSON. Rebuild it with frozen compiler-owned shapes
    // so no array from an untrusted or mutable caller survives the turn.
    if (!Array.isArray(data) || !layers.length || data.length !== layers.length) return null;
    var art = [];
    for (var i = 0; i < layers.length; i++) {
      var a = data[i];
      if (!exact(a,['kind','color','points']) || !color(a.color)) return null;
      var b = layers[i][a.color];
      if (!b || a.kind !== b.kind || !Array.isArray(a.points) || a.points.length !== b.points.length) return null;
      for (var j = 0; j < b.points.length; j++) if (a.points[j] !== b.points[j]) return null;
      art.push(b);
    }
    return Object.freeze(art);
  }
  function validState(p,s) {
    var keys = ['sky','ground','actors','score','won','message','memory'];
    var moving = s && own.call(s,'motion'), playing = s && own.call(s,'music');
    if (moving) keys.push('motion');
    if (playing) keys.push('music');
    if (!exact(s,keys) ||
        (s.sky !== p.base.sky && p.sky.indexOf(s.sky) === -1) ||
        (s.ground !== p.base.ground && p.ground.indexOf(s.ground) === -1) ||
        !integer(s.score,0,999) ||
        typeof s.won !== 'boolean' || !safeWords(s.message) ||
        !exact(s.memory,p.vars) || !Array.isArray(s.actors) || s.actors.length !== p.base.actors.length) return false;
    var actors = [];
    for (var i = 0; i < s.actors.length; i++) {
      var a = s.actors[i], original = p.base.actors[i];
      var fields = ['id','icon','x','y','size','visible','fx'];
      var art = null;
      if (a && own.call(a,'art')) {
        art = readArt(a.art,p.layers[i]);
        if (a.icon !== original.icon || !art) return false;
        fields.push('art');
      } else if (!a || ((original.art || a.icon !== original.icon) && p.icons[i].indexOf(a.icon) === -1)) {
        return false;
      }
      if (!exact(a,fields) || a.id !== original.id ||
          typeof a.visible !== 'boolean' || !allowedIcon(a.icon) || effects.indexOf(a.fx) === -1 ||
          !integer(a.x,0,100) || !integer(a.y,0,100) || !integer(a.size,6,40)) return false;
      var entry = copy(a);
      if (art) entry.art = art;
      actors.push(entry);
    }
    if (!p.vars.every(function(id){return integer(s.memory[id],0,99);})) return false;
    // Bridge input is untrusted. If it includes presentation data, accept
    // only one rule's exact combination of actors, timing and note values.
    // The next action discards these values and uses its own compiled cues.
    if (moving || playing) {
      if (moving && (!Array.isArray(s.motion) || !s.motion.length || s.motion.length > 4)) return false;
      if (playing && (!exact(s.music,['kind','ms','notes']) || !Array.isArray(s.music.notes))) return false;
      if (!p.rules.some(function(rule) {
        var music = rule.music;
        if (!!music !== playing || !!rule.motions.length !== moving) return false;
        if (playing && (s.music.kind !== music[0] || s.music.ms !== music[1] ||
            s.music.notes.length !== music[2].length ||
            !music[2].every(function(note,i){return note === s.music.notes[i];}))) return false;
        if (!moving) return true;
        return rule.motions.length === s.motion.length && rule.motions.every(function(a,i) {
          var m = s.motion[i], actor = actors[a[1]];
          return exact(m,['kind','id','fromX','fromY','power','ms']) && m.kind === a[0] && m.id === actor.id &&
            m.power === a[4] && m.ms === a[5] && integer(m.fromX,0,100) && integer(m.fromY,0,100) &&
            actor.x === (a[2] === null ? m.fromX : a[2]) && actor.y === (a[3] === null ? m.fromY : a[3]);
        });
      })) return false;
    }
    var state = copy(s);
    state.actors = actors;
    return state;
  }
  function play(source,s,fn) {
    try {
      var p = compile(source,false);
      var state = validState(p,s);
      return state ? fn(p,state) : null;
    } catch (err) { return null; }
  }
  var api = {
    instructions: instructions,
    bookInstructions: pictureLines.join('\n'),
    sampleMotion: sampleMotion,
    playability: playability,
    icons: art.slice(),
    inspect: function (source,book) {
      try { compile(source,book); return {ok:true,error:''}; }
      catch (e) { return {ok:false,error:e.message || 'Invalid program.'}; }
    },
    start: function (source,book) {
      try { return compile(source,book).base; }
      catch (e) { return null; }
    },
    act: function (source,s,event) {
      if (!exact(event,['type','id','target'])) return null;
      return play(source,s,function(p,state) {
        if (state.won) return null;
        for (var i = 0; i < p.groups.length; i++) {
          var g = p.groups[i];
          if (matches(g.event,event)) {
            var rule = select(state,g);
            return rule ? present(state,rule) : null;
          }
        }
        return null;
      });
    },
    hint: function (source,s) { return play(source,s,solve); },
    events: function (source,s) {
      return play(source,s,function(p,state) {
        var enabled = [];
        if (!state.won) p.groups.forEach(function(g){if (select(state,g)) enabled.push(copy(g.event));});
        return {events:enabled};
      });
    }
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (host) host.SonaScript = api;
})(typeof window === 'undefined' ? null : window);
