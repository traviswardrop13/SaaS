// Advisory review for Originals. Only the bundled VM interprets manuscript
// commands. Nothing submitted by a creator is evaluated as JavaScript.
// audit(brief, manuscript, catalog) returns compiler acceptance in valid.
// Pages are numbered from one, with alternate pages after the main path.
// Paths contain replayable VM events. A missing path on a truncated level
// means the search ran out of budget. Warnings never change acceptance.
(function (host) {
  'use strict';
  var common = typeof module === 'object' && module.exports;
  var vm = common ? require('./studio-script.js') : host.SonaScript;
  var writer = common ? require('./studio-original.js') : host.SonaOriginal;
  var reviewId = '11111111-2222-3333-4444-555555555555';
  var maxStates = 64, maxTransitions = 160, maxMillis = 450;
  function dict() { return Object.create(null); }

  // Only read event declarations and guard dependencies from *accepted*
  // scripts. Rule priority, guards, state updates and wins all come from
  // vm.events / vm.act. Ignore paint, score and other rewards unless a
  // condition can observe them. Swapping can transfer any actor's position.
  function dependencies(source) {
    var players = dict(), fields = dict(), coordinates = false;
    source.replace(/\r\n?/g,'\n').split('\n').forEach(function (line) {
      var pair = line.replace(/[ \t]+/g, ' ').split('->')[0].trim().split(' if ');
      var e = pair[0].split(' ');
      if (e[0] !== 'on') return;
      players[e[2]] = true;
      if (e[1] === 'drop') players[e[3]] = true;
      if (pair[1]) pair[1].split(' and ').forEach(function (guard) {
        var field = guard.match(/^[a-z0-9_.]+/)[0];
        if (/\.[xy]$/.test(field)) coordinates = true;
        if (field.indexOf('.') < 0) fields[field] = true;
      });
    });
    var keys = Object.keys(fields);
    return {
      players: Object.keys(players).sort(),
      key: function (s) {
        var values = keys.map(function (k) { return k === 'score' ? s.score : s.memory[k]; });
        s.actors.forEach(function (actor) {
          values.push(actor.visible ? 1 : 0);
          if (coordinates) values.push(actor.x,actor.y);
        });
        return values.join(',');
      }
    };
  }

  // A near-coincident center is a warning, not proof of an inaccessible
  // gesture. Compare co-enabled sources and choices for the same drop.
  function hotspots(state,events,active,overlaps) {
    var actors = dict(), sources = dict(), options = dict();
    state.actors.forEach(function (a) { actors[a.id] = a; });
    events.forEach(function (event) {
      active[event.id] = sources[event.id] = true;
      if (event.type === 'drop') {
        if (!options[event.id]) options[event.id] = dict();
        active[event.target] = options[event.id][event.target] = true;
      }
    });
    function compare(group) {
      var ids = Object.keys(group).sort();
      for (var i = 0; i < ids.length; i++) {
        for (var j = i+1; j < ids.length; j++) {
          var a = actors[ids[i]], b = actors[ids[j]];
          // Normalize the 4:3 stage to units of one percent of its height.
          var dx = (a.x-b.x)*4/3, dy = a.y-b.y;
          var limit = Math.max(7.5,Math.min(a.size,b.size)*0.45);
          if (dx*dx+dy*dy < limit*limit) overlaps[a.id+','+b.id] = [a.id,b.id];
        }
      }
    }
    compare(sources);
    Object.keys(options).forEach(function (id) { compare(options[id]); });
  }

  // Give actors stable roles based on enabled gestures and outcomes.
  // Drawing order breaks ties if two actors have the same role profile.
  function roleNames(nodes,active) {
    var roles = dict(), names = dict(), ids = [];
    nodes[0].state.actors.forEach(function (a,i) {
      if (!active[a.id]) return;
      ids.push(a.id);
      roles[a.id] = {position:i,features:dict()};
    });
    nodes.forEach(function (n) {
      n.edges.forEach(function (edge) {
        var e = edge.event;
        var tag = n.depth + ':' + e.type + ':' + (edge.to < 0 ? 'win' : 'play');
        roles[e.id].features[tag + (e.type === 'swipe' ? e.target : '')] = true;
        if (e.type === 'drop') roles[e.target].features['target:' + tag] = true;
      });
    });
    ids.forEach(function (id) { roles[id].key = Object.keys(roles[id].features).sort().join(','); });
    ids.sort(function (a,b) {
      var x = roles[a], y = roles[b];
      return x.key < y.key ? -1 : x.key > y.key ? 1 : x.position-y.position;
    }).forEach(function (id,i) { names[id] = i+1; });
    return names;
  }

  // Compare actual enabled inputs and their outcomes. Merge equivalent
  // states by partition refinement, then traverse from the start to give
  // classes stable numbers independent of rule order.
  function signature(nodes,active) {
    var names = roleNames(nodes,active);
    var table = nodes.map(function (n) {
      return n.edges.map(function (edge) {
        var e = edge.event, target = e.type === 'drop' ? names[e.target] : e.target;
        return [e.type + ':' + names[e.id] + ':' + target,edge.to];
      }).sort(function (a,b) { return a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0; });
    });
    var classes = nodes.map(function () { return 0; }), groups = 1, reps;
    do {
      var previous = groups, seen = dict();
      reps = [];
      classes = table.map(function (edges,i) {
        var key = classes[i] + JSON.stringify(edges.map(function (edge) {
          return [edge[0],edge[1] < 0 ? -1 : classes[edge[1]]];
        }));
        if (seen[key] === undefined) {
          seen[key] = reps.length;
          reps.push(i);
        }
        return seen[key];
      });
      groups = reps.length;
    } while (groups > previous);
    var order = [classes[0]], rows = [];
    for (var i = 0; i < order.length; i++) {
      rows.push(table[reps[order[i]]].map(function (edge) {
        if (edge[1] < 0) return [edge[0],-1];
        var group = classes[edge[1]];
        if (order.indexOf(group) < 0) order.push(group);
        return [edge[0],order.indexOf(group)];
      }));
    }
    return JSON.stringify(rows);
  }

  function path(nodes,i) {
    var moves = [];
    while (i > 0) {
      moves.push(nodes[i].via);
      i = nodes[i].parent;
    }
    return moves.reverse();
  }

  // Reverse reachability. A route to any unknown frontier is inconclusive.
  // Only count states that cannot possibly reach either that frontier or a
  // victory, even after many more inputs than the VM's hint search allows.
  function traps(nodes,level) {
    var queue = [];
    nodes.forEach(function (n,i) {
      if (n.open || n.edges.some(function (edge) { return edge.to < 0; })) {
        n.possible = true;
        queue.push(i);
      }
    });
    for (var i = 0; i < queue.length; i++) {
      nodes[queue[i]].from.forEach(function (parent) {
        if (!nodes[parent].possible) {
          nodes[parent].possible = true;
          queue.push(parent);
        }
      });
    }
    nodes.forEach(function (node,i) {
      if (node.possible) return;
      if (node.edges.length) {
        level.softLocks++;
        if (level.softLocks === 1) level.softLockPath = path(nodes,i);
      } else {
        level.deadEnds++;
        if (level.deadEnds === 1) level.deadEndPath = path(nodes,i);
      }
    });
  }

  function explore(source,start,level,deadline) {
    var deps = dependencies(source), visited = dict(), active = dict(), overlaps = dict(), nodes = [];
    function add(state,parent,via) {
      var key = deps.key(state);
      if (visited[key] !== undefined) {
        var prior = nodes[visited[key]];
        // Cosmetic movement cannot affect available events, yet it may
        // obscure a control. Check those positions without extra VM calls.
        if (state.actors.some(function (a,i) {
          var b = prior.state.actors[i];
          return a.x !== b.x || a.y !== b.y || a.size !== b.size;
        })) {
          if (prior.events) hotspots(state,prior.events,active,overlaps);
          else prior.samples.push(state);
        }
        return visited[key];
      }
      if (nodes.length >= maxStates) return null;
      visited[key] = nodes.length;
      nodes.push({state:state,parent:parent,via:via,open:true,edges:[],from:[],samples:[],
        depth:parent < 0 ? 0 : nodes[parent].depth+1});
      return visited[key];
    }
    add(start,-1,null);
    for (var i = 0; i < nodes.length && Date.now() < deadline; i++) {
      var here = nodes[i], result = vm.events(source,here.state);
      if (!result) continue;
      here.events = result.events;
      hotspots(here.state,result.events,active,overlaps);
      here.samples.forEach(function (sample) { hotspots(sample,result.events,active,overlaps); });
      here.open = false;
      for (var j = 0; j < result.events.length; j++) {
        if (level.transitions >= maxTransitions || Date.now() >= deadline) {
          here.open = true;
          break;
        }
        var e = result.events[j], next = vm.act(source,here.state,e);
        level.transitions++;
        if (!next) { here.open = true; continue; }
        var to = next.won ? -1 : add(next,i,e);
        if (to === null) { here.open = true; continue; }
        here.edges.push({event:e,to:to});
        if (next.won) {
          if (!level.winningMoves.length) level.winningMoves = path(nodes,i).concat(e);
        } else nodes[to].from.push(i);
      }
      if (level.transitions >= maxTransitions) break;
    }
    level.states = nodes.length;
    level.truncated = nodes.some(function (node) { return node.open; });
    level.overlapPairs = Object.keys(overlaps).sort().map(function (key) { return overlaps[key]; });
    traps(nodes,level);
    if (!level.truncated) {
      level.unused = deps.players.filter(function (id) { return !active[id]; });
      return signature(nodes,active);
    }

    // Large search space: salvage a win only by replaying every suggested
    // input. A missing hint cannot establish a dead end.
    if (!level.winningMoves.length) {
      var state = start, moves = [];
      while (moves.length < 16 && Date.now() < deadline) {
        var hint = vm.hint(source,state);
        if (!hint || Date.now() >= deadline) break;
        state = vm.act(source,state,hint);
        if (!state) break;
        moves.push(hint);
        if (state.won) { level.winningMoves = moves; break; }
      }
    }
    return null;
  }

  function inspectBook(steps,length,sceneCount) {
    function text(i) { return steps[i].text.toLowerCase().replace(/[^a-z]+/g,' ').trim(); }
    var divergent = false;
    for (var i = 2; i < length; i++) {
      if (text(i) !== text(i+length-2)) divergent = true;
    }
    return {
      divergent:divergent, distinctEndings:text(length-1) !== text(steps.length-1),
      distinctScenes:sceneCount, sharedOpening:2, alternatePages:steps.length-length
    };
  }

  function audit(brief,manuscript,catalog) {
    var deadline = Date.now() + maxMillis;
    var kind = brief && (brief.kind === 'book' || brief.kind === 'game') ? brief.kind : null;
    var summary = {scenes:0,totalMoves:0,distinctGameplay:0,distinctArt:0,deadEnds:0,
      softLocks:0,truncated:0,overlaps:0,unused:0,missingWords:0};
    var report = {valid:false,kind:kind,levels:[],book:null,summary:summary,warnings:[]};
    function warn(code) { if (report.warnings.indexOf(code) < 0) report.warnings.push(code); }
    var project;
    try {
      // Cue diagnostics remain useful when the manuscript cannot compile.
      var pages = manuscript && Array.isArray(manuscript.pages) ? manuscript.pages : [];
      writer.words(brief,catalog).forEach(function (word,i) {
        var text = pages[i] && pages[i].text;
        var present = typeof text === 'string' && text.length <= 150 &&
          text.toLowerCase().split(/[^a-z]+/).indexOf(word) >= 0;
        if (!present) { summary.missingWords++; warn('missing-word'); }
        report.levels.push({
          page:i+1,wordPresent:present,actors:0,layers:0,overlapPairs:[],unused:[],
          winningMoves:[],states:0,transitions:0,deadEnds:0,softLocks:0,deadEndPath:[],
          softLockPath:[],truncated:false,gameplay:'unverified',sameGameplayAs:null,sameArtAs:null
        });
      });
      project = writer.compile(brief,manuscript,catalog,reviewId);
    } catch (error) { project = null; }
    if (!project) { warn('invalid'); return report; }
    report.valid = true;
    var game = kind === 'game', art = dict(), logic = dict();
    var steps = project.steps.concat(project.fork ? project.fork.alternate : []);
    summary.scenes = steps.length;
    steps.forEach(function (step,i) {
      var level = report.levels[i], source = step.script;
      var state = Date.now() < deadline && vm.start(source,!game);
      if (!state) level.truncated = true;
      else {
        level.actors = state.actors.length;
        var image = [state.sky,state.ground];
        state.actors.forEach(function (a) {
          if (a.art) level.layers += a.art.length;
          if (a.visible) image.push([a.x,a.y,a.size,a.art || a.icon]);
        });
        var picture = JSON.stringify(image).toUpperCase();
        if (art[picture]) { level.sameArtAs = art[picture]; warn('same-art'); }
        else { art[picture] = level.page; summary.distinctArt++; }
        if (game) {
          // Reserve time for later turns even if this one branches heavily.
          var now = Date.now(), fairShare = Math.floor((deadline-now)/(steps.length-i));
          var pattern = explore(source,state,level,Math.min(deadline,now+fairShare));
          if (pattern && logic[pattern]) {
            level.gameplay = 'same';
            level.sameGameplayAs = logic[pattern];
            warn('same-gameplay');
          } else if (pattern) {
            level.gameplay = summary.distinctGameplay ? 'changed' : 'first';
            logic[pattern] = level.page;
            summary.distinctGameplay++;
          }
        } else level.gameplay = 'book';
      }
      if (level.truncated) { summary.truncated++; warn('truncated'); }
      if (level.deadEnds) { summary.deadEnds += level.deadEnds; warn('dead-end'); }
      if (level.softLocks) { summary.softLocks += level.softLocks; warn('soft-lock'); }
      if (level.unused.length) { summary.unused += level.unused.length; warn('unused'); }
      if (level.overlapPairs.length) { summary.overlaps += level.overlapPairs.length; warn('overlap'); }
      summary.totalMoves += level.winningMoves.length;
    });
    if (!game) {
      report.book = inspectBook(steps,project.steps.length,summary.distinctArt);
      if (!report.book.divergent) warn('same-path');
      if (!report.book.distinctEndings) warn('same-ending');
    }
    return report;
  }

  var api = {audit:audit};
  if (common) module.exports = api;
  if (host) host.SonaPlaytest = api;
})(typeof window === 'undefined' ? null : window);
