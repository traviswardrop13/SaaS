/* Sona Studio for clinicians. A dialog is bound to one immutable login reference.
 * The draft stays private until the clinician reviews it and sends its signed
 * proof. Guided messages stay here. The separate from-scratch path sends
 * only an adult-approved creative request, never the family record. */
(function () {
  "use strict";
  var current = null;
  var games = {
    world:"Adventure world",color:"Coloring album",build:"Build a vehicle",trail:"Island trail",race:"Treasure race",
    find:"Find the treasure",sequence:"Repeat the pattern",match:"Match the pairs"
  };
  var stageNames = {build:"Build",color:"Color",trail:"Trail",race:"Race",match:"Pairs",sequence:"Repeat",find:"Find"};
  var visits = {
    cook:"Prepare the ingredients for your recipe.",
    farm:"Tend the garden and gather the harvest.",
    pet:"Choose what your pet needs and care for it.",
    fish:"Cast your line and bring in the catch.",
    bake:"Create a treat in the bakery.",
    volley:"Return the ball over the net.",
    bowling:"Aim down the lane to knock over the pins.",
    putt:"Line up the ball and putt toward the hole.",
    skate:"Guide your skater through the course.",
    hoops:"Aim for the basket and shoot.",
    crane:"Guide the crane and place the pieces.",
    dig:"Explore the dig site and uncover a find.",
    circuits:"Connect the pieces to light up the circuit.",
    band:"Play along with the band.",
    sail:"Steer your boat on a voyage.",
    build:"Fit the pieces together to reveal the vehicle.",
    color:"Choose a paint color and tap the shapes to fill them.",
    trail:"Connect neighboring islands to collect the prizes in order.",
    race:"Steer across three lanes to collect treasures.",
    match:"Turn over the cards to find the pairs.",
    sequence:"Watch the pattern, then repeat it.",
    find:"Look for the matching treasure."
  };
  var options = {
    mission:{explore:"Explore",rescue:"Rescue",deliver:"Deliver"},
    vehicle:{rocket:"Rocket",rover:"Rover",sub:"Submarine",train:"Train",plane:"Plane",boat:"Boat"},
    palette:{sunset:"Sunset",lagoon:"Lagoon",berry:"Berry",mint:"Mint"},
    difficulty:{easy:"Easy",regular:"Regular",tricky:"Tricky"},
    hero:{auto:"By theme",bee:"Bee",bunny:"Bunny",cat:"Cat",dino:"Dinosaur",dragon:"Dragon",fox:"Fox",
      frog:"Frog",lion:"Lion",octopus:"Octopus",panda:"Panda",penguin:"Penguin",unicorn:"Unicorn"}
  };
  function has(object,key) { return Object.prototype.hasOwnProperty.call(object,key); }
  function designed(b) { return b.kind==="game" && ["world","build","color","trail","race"].indexOf(b.play)>=0; }

  function el(parent, tag, style, text) {
    var node = document.createElement(tag);
    if (style) node.className = "ss-" + style;
    if (text != null) node.textContent = text;
    parent.appendChild(node);
    return node;
  }
  function button(parent, label, style, action, id) {
    var node = el(parent, "button", style, label);
    node.type = "button";
    node.onclick = action;
    if (id) node.id = id;
    return node;
  }
  function image(parent, style, asset) {
    var img = el(parent, "img", style);
    img.src = "/assets/crafted/" + asset + ".webp";
    img.alt = "";
    return img;
  }
  // Only the bundled illustration names, never a generated URL or HTML.
  function scene(parent, art, item) {
    var wrap = el(parent, "div", "scene");
    wrap.setAttribute("aria-hidden","true");
    var place = /^(space|jungle|beach|candy|forest|mountain|sea|sky|snow)$/.test(art.world) ? art.world : "sky";
    var buddy = /^(bee|bunny|cat|dino|dragon|fox|frog|lion|octopus|panda|penguin|unicorn)$/.test(art.buddy) ? art.buddy : "fox";
    image(wrap, "background", "customize-" + place + "-v2");
    var pose = art.scene && /^(cheer|peek)$/.test(art.scene.pose) ? art.scene.pose : "rest";
    image(wrap, "guide", "buddy-" + buddy + "-" + pose);
    if (art.scene) {
      if (/^(rain|snow|stars|sunset|mist)$/.test(art.scene.weather)) wrap.setAttribute("data-weather",art.scene.weather);
      if (art.scene.layout%2) wrap.className+=" ss-flipped";
    }
    if (item) el(wrap, "span", "treasure", item);
    return wrap;
  }
  function sampleActivity(b,catalog) {
    // Show the same theme-aware stops as the offline generator. A signed
    // activity replaces this sample when the adult makes a draft.
    if (b.sound && b.interests.length) {
      var preview=window.SonaBrief.guided(b,catalog,"preview");
      if (preview) return preview;
    }
    return Object.assign({},b,{steps:new Array(b.length)});
  }
  function journey(parent, activity, active) {
    if (activity.play!=="world") return;
    var rail = el(parent,"ol","route");
    if (activity.steps.length===6) rail.className+=" ss-six";
    rail.setAttribute("aria-label","Activities in order");
    window.SonaBrief.route(activity).forEach(function (action,i) {
      var stop = el(rail,"li","stop",activity.levels?engineNames()[action]:stageNames[action]);
      if (active===i) stop.setAttribute("aria-current","step");
      else if (active>i) stop.className+=" ss-seen";
    });
  }
  // Render only path data from the bundled drawing pack. No markup or
  // server-supplied asset URLs enter the document.
  function draw(wrap, drawings, activity, index) {
    if (!drawings) return;
    var level = activity.levels && activity.levels[index];
    var setting = level && level.scene || activity.steps[index] && activity.steps[index].scene;
    if (!setting && !activity.design) return;
    // Workshop and paint stops in a world reuse the chosen vehicle,
    // exactly like StudioActivity.picture(at:) on the family device.
    var vehicleStage = activity.design && has(stageNames,level ? level.engine : activity.play);
    var picture = setting && !vehicleStage ? setting.motif : window.SonaBrief.picture(activity,index);
    var layers = drawings[picture];
    if (!/^(rocket|rover|sub|train|plane|boat|dino|cat|castle|flower|fish|robot|puppy|soccer|unicorn|butterfly|pizza|guitar)$/.test(picture) ||
        !Array.isArray(layers) || !layers.length || layers.length>128) return;
    var colors = window.SonaBrief.colors(activity.design && activity.design.palette || "sunset");
    var ns = "http://www.w3.org/2000/svg", art = document.createElementNS(ns,"svg");
    art.setAttribute("viewBox","0 0 320 240");
    art.setAttribute("data-picture",picture);
    art.setAttribute("class","ss-picture");
    art.setAttribute("stroke","#243655");
    art.setAttribute("stroke-width","4");
    art.setAttribute("stroke-linejoin","round");
    art.setAttribute("stroke-linecap","round");
    for (var i=0;i<layers.length;i++) {
      var layer = layers[i];
      if (!layer || typeof layer.path!=="string" || layer.path.length>12000 ||
          !/^M[MLCQZ0-9,.\s-]+$/i.test(layer.path) || !/^[0-7]$/.test(layer.ink) ||
          !/^[0-9a-f]{6}$/i.test(colors[layer.ink])) return;
      var path = document.createElementNS(ns,"path");
      path.setAttribute("d",layer.path);
      path.setAttribute("fill","#"+colors[layer.ink]);
      art.appendChild(path);
    }
    wrap.className+=" ss-illustrated";
    wrap.appendChild(art);
  }
  // All previews go through this path, including the guided review and
  // caseload planner. A branch adds every page in its second ending.
  function pageCount(activity) {
    return activity.steps.length + (activity.fork ? activity.fork.alternate.length : 0);
  }
  function engineNames() { return window.SonaBrief.engineNames || stageNames; }
  function choices(engines,length) {
    return Array.isArray(engines) ? engines.slice(0,length).filter(function (engine) {
      return typeof engine==="string" && has(engineNames(),engine);
    }) : [];
  }
  function routeFields(parent, length, engines, changed, prefix) {
    engines = choices(engines,length);
    var key = length + "/" + engines.join("/");
    if (parent.getAttribute("data-stops")===key) return;
    parent.setAttribute("data-stops",key);
    parent.textContent = "";
    var title = el(parent,"p","instruction","Plan the stops");
    el(parent,"p","fine","Choose a game for each stop or let Studio fill in the rest.");
    var fields = el(parent,"div","fields");
    function add(index) {
      var row = el(fields,"label","field","Stop "+(index+1));
      var select = el(row,"select","option");
      select.id = prefix+(index+1);
      el(select,"option","","Automatic").value="";
      var names=engineNames();
      Object.keys(names).forEach(function (id) { el(select,"option","",names[id]).value=id; });
      select.value=engines[index] || "";
      select.onchange=function () {
        var next=engines.slice();
        if (has(names,select.value)) next[index]=select.value;
        else next=next.slice(0,index);
        changed(next);
        var target=document.getElementById(select.id);
        if (target) target.focus({preventScroll:true});
      };
    }
    if (engines.length) button(title,"Clear stops","reset",function () { changed([]); });
    for (var i=0;i<length && i<=engines.length;i++) add(i);
  }
  // Explicit preferences are optional and travel only with a multi-stop world.
  // Automatic is represented by absence. Never pass parser objects through.
  function applyRules(recipe, picked) {
    if (!picked || recipe.kind!=="game" || recipe.play!=="world") return;
    var rules={}, easy=recipe.design && recipe.design.difficulty==="easy";
    var allowed=window.SonaBrief.sceneOptions;
    if ([2,3,4,5].indexOf(picked.goal)>=0) rules.goal=easy?Math.min(picked.goal,3):picked.goal;
    if (allowed.rewards.indexOf(picked.reward)>=0) rules.reward=picked.reward;
    if (allowed.obstacles.indexOf(picked.obstacle)>=0) rules.obstacle=easy?"none":picked.obstacle;
    if (Object.keys(rules).length) recipe.rules=rules;
  }
  function ruleFields(parent,recipe,changed,prefix) {
    var selected=recipe.rules || {}, easy=recipe.design.difficulty==="easy";
    var state=JSON.stringify([easy,selected]);
    if (state===parent.getAttribute("data-rules")) return;
    parent.setAttribute("data-rules",state);
    parent.textContent="";
    el(parent,"p","instruction","Game preferences");
    var fields=el(parent,"div","fields"), catalog=window.SonaBrief.sceneOptions;
    function field(key,label,values) {
      var control=el(el(fields,"label","field",label),"select","option");
      control.id=prefix+key.charAt(0).toUpperCase()+key.slice(1);
      el(control,"option","","Automatic").value="";
      values.forEach(function (id) {
        var value=String(id);
        el(control,"option","",value.charAt(0).toUpperCase()+value.slice(1)).value=value;
      });
      if (easy && key==="obstacle") { control.value="none"; control.disabled=true; }
      else control.value=selected[key] || "";
      control.onchange=function () {
        var value=key==="goal"?Number(control.value):control.value;
        changed(key,values.indexOf(value)>=0?value:null);
        var replacement=document.getElementById(control.id);
        if (replacement) replacement.focus({preventScroll:true});
      };
    }
    field("goal","Game goal",easy?[2,3]:[2,3,4,5]);
    field("reward","Reward",catalog.rewards);
    field("obstacle","Obstacle",catalog.obstacles);
    el(parent,"p","fine","Each game adapts the goal to its own rules. Classic games keep their usual settings."+
      (easy?" Easy mode keeps goals small and turns obstacles off.":""));
  }
  function validDraft(b,r) {
    var a = r && r.activity;
    if (!a || typeof r.draft!=="string" || !r.draft || !a.id || !a.title ||
        a.sound!==b.sound || a.kind!==b.kind || a.play!==b.play ||
        !Array.isArray(a.interests) || JSON.stringify(a.interests)!==JSON.stringify(b.interests) ||
        (b.design && (!a.design || Object.keys(options).some(function (k) { return b.design[k]!==a.design[k]; }))) ||
        !Array.isArray(a.steps) || a.steps.length!==b.length) return false;
    function validStep(step) {
      return step && typeof step.text==="string" && !!step.text.trim() && step.word && step.emoji;
    }
    if (!a.steps.every(validStep)) return false;
    if (a.fork && (b.kind!=="book" || !a.fork.left || !a.fork.right || !Array.isArray(a.fork.alternate) ||
        a.fork.alternate.length!==b.length-2 || !a.fork.alternate.every(function (step,i) {
          return validStep(step) && step.word===a.steps[i+2].word && step.emoji===a.steps[i+2].emoji;
        }))) return false;
    if (a.levels && (b.play!=="world" || !Array.isArray(a.levels) || a.levels.length!==b.length ||
        !a.levels.every(function (level) {
          return level && has(engineNames(),level.engine) && level.goal>=2 && level.goal<=5 && level.scene;
        }))) return false;
    if (b.engines && (!a.levels || b.engines.some(function (id,i) { return a.levels[i].engine!==id; }))) return false;
    if (b.rules && (!a.levels || a.levels.some(function (level) {
      return Object.keys(b.rules).some(function (key) { return b.rules[key]!==level[key]; });
    }))) return false;
    return true;
  }
  // Every draft has a story word. During a game the device can choose a
  // different spoken target to honor the current position or word list.
  function planNote(family) {
    if (family.customWords) return "The current plan’s custom word list supplies the spoken prompts.";
    if (!family.assigned) return "";
    var position={m:"middle",f:"end",mix:"mixed positions"}[family.position];
    if (position) return "The current plan uses "+(family.position==="mix"?position:"the "+position+" of words")+". Spoken prompts can differ from the story.";
    return "Spoken prompts follow the current plan if its words or positions change.";
  }
  function preview(box, activity, n, drawings, family, label) {
    var isBook=activity.kind==="book", fork=activity.fork, total=activity.steps.length;
    var alternate=n>=total, i=alternate ? n-total+2 : n;
    if (alternate) activity=Object.assign({},activity,{steps:activity.steps.slice(0,2).concat(fork.alternate)});
    var step=activity.steps[i], level=activity.levels && activity.levels[i], setting=level && level.scene || step.scene;
    var custom=designed(activity) && activity.design;
    var action=custom ? window.SonaBrief.route(activity)[i] : activity.play;
    var art=scene(box,{buddy:activity.buddy,world:step.world,scene:setting},action==="color" || action==="build" ? "" : step.item);
    art.setAttribute("data-mode",isBook?"book":activity.play);
    draw(art,drawings,activity,i);
    if (i%2 && !custom && !setting) art.className+=" ss-reflect";
    var index=(isBook?"Page ":custom?engineNames()[action]+" · ":"Turn ")+(i+1)+" of "+total;
    el(art,"span","badge",index);
    var copy=el(box,"div","copy"), text=el(copy,"div","caption");
    text.setAttribute("aria-live","polite");
    el(text,"p","eyebrow",label+" · "+(isBook?"Picture book":games[activity.play])+(custom?" · "+options.mission[custom.mission]:""));
    el(text,"h3","",activity.title);
    if (custom) {
      journey(text,activity,i);
      el(text,"p","instruction",visits[action]);
    }
    if (level && !has(stageNames,action)) {
      var specs=el(text,"p","level","Game goal "+level.goal+" · "+level.reward+" reward"+
        (level.obstacle==="none"?"":" · "+level.obstacle)+" · "+level.scene.weather);
      specs.className+=" ss-fine";
    }
    if (fork && i>1) el(text,"p","instruction",(alternate?"Second path · ":"First path · ")+(alternate ? fork.right : fork.left));
    el(text,"p","line",step.text);
    if (fork && i===1) el(text,"p","instruction","Choose “"+fork.left+"” or “"+fork.right+"”");
    var targets=el(copy,"div","targets");
    el(targets,"span","fine",activity.sound+" sound");
    var note = !isBook && planNote(family);
    if (note) el(targets,"span","fine","Story word");
    el(targets,"strong","word",step.emoji+" "+step.word);
    if (note) el(copy,"p","assigned",note);
    return {copy:copy,art:art,index:i,label:index,last:n===pageCount(activity)-1,
      next:fork && n===total-1 ? "Review second path →" : isBook?"Next page →":"Next turn →"};
  }
  function post(body, job) {
    var controller = new AbortController();
    if (job) job.controller=controller;
    var timeout = job ? Math.min(35000,job.deadline-Date.now()) :
      body.action==="create" ? (body.original ? 145000 : 48000) : 18000;
    var timer = setTimeout(function () { controller.abort(); },timeout);
    return fetch(job ? "/api/studio/jobs/slp" : "/api/slp/studio", {
      method:"POST", credentials:"same-origin", mode:"same-origin", redirect:"error", cache:"no-store",
      signal:controller.signal, headers:{"Content-Type":"application/json"}, body:JSON.stringify(body)
    }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (data) {
        if (job && ([500,502,504].indexOf(r.status)>=0 || (r.status===503 &&
            !(data && data.ok===false && data.state==="failed" && data.jobId===body.jobId)))) {
          throw new Error("Gateway lost the response");
        }
        if (r.ok && data && data.ok===true) {
          if (job && (data.jobId!==body.jobId || !(r.status===200 && data.state==="ready" ||
              r.status===202 && (data.state==="queued" || data.state==="running") &&
              Number.isInteger(data.retryAfter) && data.retryAfter>=1 && data.retryAfter<=30))) {
            return {ok:false,status:0};
          }
          return data;
        }
        return {ok:false,status:r.status,error:data && typeof data.error==="string" ? data.error : ""};
      });
    }).finally(function () { clearTimeout(timer); });
  }
  function jobID() {
    if (typeof window.crypto.randomUUID==="function") return window.crypto.randomUUID();
    var bytes=window.crypto.getRandomValues(new Uint8Array(16));
    bytes[6]=(bytes[6]&15)|64;
    bytes[8]=(bytes[8]&63)|128;
    var hex="";
    for (var i=0;i<16;i++) {
      if ([4,6,8,10].indexOf(i)>=0) hex+="-";
      hex+=("0"+bytes[i].toString(16)).slice(-2);
    }
    return hex;
  }
  // A single consent creates one ID. A lost reply can only cause a
  // status read, never another paid request or a synchronous fallback.
  function queuedBuild(dialog, status, body) {
    return new Promise(function (resolve,reject) {
      var id=jobID();
      var poll={action:"status",jobId:id,recipient:body.recipient};
      if (body.inv) poll.inv=body.inv;
      else poll.cid=body.cid;
      var job={deadline:Date.now()+360000}, timer, stopped=false, count=0, lost=0;
      function stop(result) {
        if (stopped) return;
        stopped=true;
        clearTimeout(timer);
        if (job.controller) job.controller.abort();
        dialog.stopStudioJob=null;
        if (result) resolve(result);
        else reject(new Error("Build unconfirmed"));
      }
      function later(seconds) {
        timer=setTimeout(function () { send(poll); },Math.max(5,seconds)*1000);
      }
      function send(payload) {
        if (stopped || dialog!==current || count>=73 || Date.now()>=job.deadline) return stop();
        count++;
        post(payload,job).then(function (result) {
          if (stopped || current!==dialog) return stop();
          if (!result.ok || result.state==="ready") return stop(result);
          lost=0;
          status.textContent=result.state==="queued" ?
            "Waiting for the builder. Keep Studio open to see your draft…" :
            "Writing and checking your draft. Nothing is shared until you approve it.";
          later(result.retryAfter);
        },function () {
          if (stopped || current!==dialog || ++lost>3) return stop();
          status.textContent="Checking whether your request went through…";
          later(5*lost);
        });
      }
      dialog.stopStudioJob=function () { stop(); };
      body.jobId=id;
      send(body);
    });
  }
  function close() {
    if (!current) return;
    var node = current;
    current = null;
    if (node.stopStudioJob) node.stopStudioJob();
    if (node.open && node.close) node.close();
    node.remove();
  }
  window.addEventListener("pagehide", close);

  function open(family, adapter) {
    if (!family || !!family.inv === !!family.cid || !family.username) return;
    close();
    if (window.SonaCopilot) window.SonaCopilot.close();
    adapter = adapter || {};
    var ref = family.inv ? {inv:family.inv} : {cid:family.cid};
    var recipient = family.recipient;
    var login = String(family.username);
    // Only games can swap in the child's existing homework words. Printed
    // pages need their exact words. Do not ask the server for a word list.
    var gameOnly = !!(family.customWords || (family.assigned && family.position && ["i","mix"].indexOf(family.position)<0));
    var dialog = current = el(document.body, "dialog", "dialog");
    dialog.id = "studioDialog";
    dialog.className += " noprint ph-no-capture ph-sensitive ph-no-record";
    dialog.setAttribute("data-ph-no-capture", "");
    dialog.setAttribute("aria-labelledby", "studioTitle");
    dialog.oncancel = function (e) { e.preventDefault(); close(); };
    dialog.onclose = function () { if (dialog === current) close(); };

    var head = el(dialog, "div", "head");
    image(head, "echo", "echo-wave");
    var identity = el(head, "div", "identity");
    el(identity, "h2", "", "Sona Studio").id = "studioTitle";
    el(identity, "p", "fine", (family.label ? family.label + " · " : "") + login);
    var tabs = el(head, "div", "tabs");
    button(head, "×", "close", close, "studioClose").setAttribute("aria-label","Close Studio");
    var status = el(dialog,"p","status");
    status.setAttribute("role","status");
    var err = el(dialog,"p","error");
    err.id = "studioError";
    err.setAttribute("role","alert");
    var body = el(dialog, "div", "body");
    if (dialog.showModal) dialog.showModal();
    else dialog.setAttribute("open","");

    var catalog, sounds, tags, settings, defaults, draft = null, proof, source;
    var chat = [], message = "", shelf = [], allowed = false, busy = false;
    var turn = 0, reading = null, screen = "edit", confirming = "", restriction = "";
    var chosenKind = "", chosenSound = "", dismissed = [];
    var imaginer = null, canImagine = false;
    var author = null, canAuthor = false, queueOriginals = false;
    var runtime = !!(window.SonaScript && window.SonaOriginal && window.SonaOriginalUI);
    function original(item) {
      return !!(item && (item.play==="script" || (Array.isArray(item.steps) && item.steps.some(function (s) { return s && has(s,"script"); }))));
    }
    var tuning = {}, drawings = adapter.art || null, refreshScene = null, remix = false;
    // Do not hold up a login, draft or removal if illustrations are offline.
    if (!drawings && !adapter.request) {
      fetch("/studio-art.json",{mode:"same-origin",credentials:"omit",redirect:"error"}).then(function (r) {
        return r.ok ? r.json() : null;
      }).then(function (data) {
        if (current!==dialog || !data) return;
        drawings=data;
        if (refreshScene) refreshScene();
      }).catch(function () { /* Sona's original buddy art stays visible. */ });
    }
    function clearNotices() { status.textContent = err.textContent = ""; }
    function fail(msg) { status.textContent = ""; err.textContent = msg; }
    function request(action, fields) {
      var payload = {action:action,recipient:recipient};
      if (ref.inv) payload.inv = ref.inv;
      else payload.cid = ref.cid;
      if (action === "imagine") { payload.action="create"; payload.imagine=fields; }
      if (action === "imaginePublish") { payload.action="publish"; payload.draft=fields; }
      if (action === "create") payload.brief = fields;
      if (action === "original") {
        payload.action="create"; payload.original=fields;
        if (queueOriginals) return queuedBuild(dialog,status,payload);
      }
      if (action === "publish") payload.draft = fields || proof;
      if (action === "remove") payload.id = fields;
      return (adapter.request || post)(payload);
    }

    function createScreen() { return canAuthor ? "original" : canImagine ? "imagine" : "edit"; }
    function canCreate(result) { return !family.shelfOnly && result.canCreate === true; }
    function sync(result) {
      shelf = result.activities;
      allowed = canCreate(result) && !restriction;
      canAuthor = !!(allowed && author && result.canCreateOriginal===true);
      canImagine = !!(allowed && imaginer && result.canImagine===true);
      if (!canImagine && imaginer) {
        imaginer.reset();
        if (screen==="imagine") screen="shelf";
      }
      queueOriginals = !!(canAuthor && result.queueOriginals===true && !adapter.request);
      if (!allowed || (!canAuthor && screen==="original")) screen = "shelf";
      if (!canCreate(result)) restriction = "Creating activities needs a Studio plan. Families can keep playing what you’ve shared for free.";
    }
    function load() {
      clearNotices();
      status.textContent = "Opening this family’s shelf…";
      body.textContent = "";
      request("list").then(function (result) {
        if (dialog !== current) return;
        if (!result.ok) return loadFailed(result.error);
        // A shelf can still be managed when an authoring plan has ended or
        // the bundled themes are unavailable.
        shelf = result.activities;
        if (!canCreate(result) && !(runtime && shelf.some(original))) { sync(result); render(); return; }
        var read = adapter.catalog ? Promise.resolve(adapter.catalog) :
          fetch("/studio-catalog.json").then(function (r) { return r.json(); });
        return read.then(function (data) {
          if (dialog !== current) return;
          catalog = data;
          tags = Object.create(null);
          data.interests.forEach(function (i) { tags[i.tag] = i; });
          var supported = (family.sounds || []).filter(function (s) { return Object.prototype.hasOwnProperty.call(data.words,s); });
          sounds = family.locked ? supported : Object.keys(data.words);
          if (!sounds.length) {
            restriction = "This family’s current sound isn’t available in Studio yet.";
          }
          var interests = (family.interests || []).filter(function (x) { return !!tags[x]; }).slice(0,5);
          defaults = {kind:"game",sound:supported[0] || "",interests:interests,
            play:"world",tone:"adventure",length:6,revision:0};
          settings = Object.assign({}, defaults);
          if (runtime) {
            var controls = {
              catalog:catalog, sounds:sounds, sound:defaults.sound, family:family, gameOnly:gameOnly,
              login:login, canCreate:function () { return canAuthor; }, full:function () { return shelf.length>=8; },
              mutate:mutate, fail:fail, clear:clearNotices, note:planNote(family),
              render:render, focus:focusPreview, author:function () { show("original"); },
              published:function (result,activity) {
                sync(result); show("shelf");
                status.textContent="“"+activity.title+"” is on the shelf for "+login+".";
              }
            };
            author = window.SonaOriginalUI.session(controls);
            var engine=window.SonaImagine;
            if (result.canImagine===true && engine && engine.interpret && engine.configure && engine.valid &&
                window.SonaImagineArt && window.SonaImagineGame && window.SonaImagineBook) {
              engine.configure(catalog);
              imaginer=window.SonaOriginalUI.session(Object.assign({},controls,{
                imagine:engine, canCreate:function () { return canImagine; }
              }));
            }
          }
          sync(result);
          if (allowed) screen=shelf.length>=8 ? "shelf" : createScreen();
          render();
          if (allowed && result.canCreateOriginal===true && !runtime) {
            fail("The from-scratch editor didn’t load. Refresh the dashboard to try again or use the guided editor.");
          }
        },function () {
          if (dialog !== current) return;
          restriction = "Themes couldn’t load. Reopen Studio to try again.";
          sync(result);
          render();
        });
      }).catch(function () { if (dialog === current) loadFailed(); });
    }
    function loadFailed(text) {
      fail(text || "Couldn’t open this family’s shelf. Check your connection.");
      button(body,"Try again","secondary",load);
    }
    function mutate(action, fields, onSuccess) {
      if (busy) return;
      busy = true;
      clearNotices();
      status.textContent = {original:"Keep Studio open while Sona writes and checks your draft. This may take up to two minutes…",create:"Putting your draft together…",publish:"Sending to this family…",remove:"Removing from this shelf…"}[action];
      if (action==="imagine") status.textContent="Building your private draft…";
      if (action==="imaginePublish") status.textContent="Sending to this family…";
      if (action==="original") {
        if (queueOriginals) status.textContent="Sending your idea. Keep Studio open to see the draft…";
        status.classList.add("ss-writing");
        body.setAttribute("aria-busy","true");
      }
      var controls = dialog.querySelectorAll("button:enabled:not(#studioClose), textarea:enabled, select:enabled, input:enabled");
      function ready() {
        busy = false;
        status.classList.remove("ss-writing");
        body.removeAttribute("aria-busy");
        controls.forEach(function (control) { control.disabled = false; });
      }
      controls.forEach(function (control) { control.disabled = true; });
      request(action,fields).then(function (result) {
        if (dialog !== current) return;
        ready();
        if (!result.ok && (action==="imagine" || action==="imaginePublish")) {
          if (result.status===410) {
            imaginer.reset(); show("imagine");
            return fail("This draft expired. Build a fresh draft before sharing.");
          }
          // A changed recipient must not leave any draft, editor or stale
          // shelf controls available until a fresh lookup for this family.
          if ([401,402,403,404,409].indexOf(result.status)>=0) {
            allowed=canAuthor=canImagine=false;
            imaginer.reset(); author.reset();
            refreshScene=draft=proof=reading=null;
            shelf=[]; chat=[]; message="";
            tabs.textContent=body.textContent="";
            return fail("The family login or your access changed. Reopen Studio to check the shelf.");
          }
          return fail(action==="imagine"?"Couldn’t build that draft. Try another idea.":"Couldn’t confirm sharing. Reopen Studio to check the shelf.");
        }
        if (!result.ok && action==="original" && result.status===410) {
          return fail("This draft expired. Nothing was sent to the family.");
        }
        if (!result.ok && action==="original") return fail(window.SonaOriginalUI.error(result.status));
        if (!result.ok) return fail(result.error || "Couldn’t finish that. Try again.");
        onSuccess(result);
      }).catch(function () {
        if (dialog !== current) return;
        ready();
        if (action==="original") return fail("We couldn’t confirm the build. Nothing was sent to the family. Review the idea before trying again.");
        fail(action === "create" ? "Couldn’t build that draft. Try again." : "Couldn’t confirm the change. Reopen Studio to check the shelf.");
      });
    }

    function brief() {
      var base = Object.assign({},settings);
      if (draft && draft.kind==="book") base.play="world";
      var parsed = window.SonaBrief.parse(message, draft || remix ? base : null, catalog, base);
      if (chosenKind) parsed.kind = chosenKind;
      if (chosenSound) parsed.sound = chosenSound;
      // Only known choices may cross the boundary, even if the parser evolves.
      var next = {
        kind:!gameOnly && parsed.kind === "book" ? "book" : "game",
        sound:sounds.indexOf(parsed.sound)>=0 ? parsed.sound : settings.sound,
        play:has(games,tuning.play) ? tuning.play : (has(games,parsed.play) ? parsed.play : "world"),
        interests:parsed.interests.filter(function (tag) { return !!tags[tag] && dismissed.indexOf(tag)<0; }).slice(0,5),
        tone:tuning.tone || (["calm","silly"].indexOf(parsed.tone)>=0 ? parsed.tone : "adventure"),
        length:tuning.length || (parsed.length===4 ? 4 : 6), revision:parsed.revision
      };
      if (next.kind==="book") next.play="find";
      if (next.play==="world") {
        var engines=choices(tuning.engines || parsed.engines,next.length);
        if (engines.length) next.engines=engines;
      }
      if (designed(next)) {
        var inferred = window.SonaBrief.design(Object.assign({},next,{design:parsed.design}),catalog);
        next.design = {};
        Object.keys(options).forEach(function (key) {
          var value = tuning[key] || inferred[key];
          if (has(options[key],value)) next.design[key]=value;
        });
      }
      applyRules(next,Object.assign({},parsed.rules,tuning.rules));
      return next;
    }
    function describe(b) {
      return (b.kind==="book" ? "Book" : games[b.play]) + " · " + b.length +
        (b.kind==="book" ? " pages" : (b.play==="world" ? " stops" : " turns")) +
        (b.sound ? " · " + b.sound + (family.assigned && b.kind==="game" ? " from the plan" : " at the start") : "");
    }
    function generate() {
      var next = brief();
      if (!next.sound) { fail("Choose a sound to practice first."); return; }
      if (!next.interests.length) { fail("Tell me a favorite interest, or choose an idea below."); return; }
      if (shelf.length >= 8) { fail("This shelf is full. Remove an activity before adding another."); return; }
      mutate("create",next,function (r) {
        if (!validDraft(next,r)) {
          fail("This draft didn’t match your request. Try again.");
          return;
        }
        draft = r.activity; proof = r.draft; source = r.source; turn = 0;
        chat.push({question:message.trim() || next.interests.join(", "),answer:draft.title+" · "+describe(next)});
        chat = chat.slice(-5);
        settings = next;
        chosenKind = chosenSound = message = "";
        dismissed = []; tuning = {}; remix = false;
        render();
        focusPreview();
      });
    }
    function edited() {
      return message.trim() || dismissed.length || Object.keys(tuning).length ||
        (draft && (settings.kind!==draft.kind || settings.sound!==draft.sound));
    }
    function publish() {
      if (!draft || !allowed || turn !== pageCount(draft)-1 || !proof) return;
      if (edited()) { fail("Update your draft to review the changes before sending."); return; }
      mutate("publish",null,function (result) {
        var title = draft.title;
        sync(result);
        draft = proof = null;
        chat = []; message = ""; settings = Object.assign({},defaults);
        tuning = {}; chosenKind = chosenSound = "";
        screen = "shelf"; turn = 0;
        render();
        status.textContent = "“" + title + "” is on the shelf for " + login + ".";
      });
    }
    function show(tab) {
      screen = tab; confirming = ""; reading = null;
      render();
    }
    function focusPreview() {
      var region = dialog.querySelector(".ss-review");
      if (!region) return;
      region.focus({preventScroll:true});
      if (window.matchMedia("(max-width:760px)").matches || region.getBoundingClientRect().bottom > dialog.getBoundingClientRect().bottom) {
        region.scrollIntoView({block:"start"});
      }
    }
    function render() {
      clearNotices();
      refreshScene = null;
      tabs.textContent = body.textContent = "";
      body.scrollTop = 0;
      if (allowed) {
        if (canAuthor) button(tabs, "From scratch", "tab", function () { show("original"); }, "studioFromScratch").setAttribute("aria-pressed",String(screen==="original"));
        if (canImagine) button(tabs,"Imagine","tab",function () { show("imagine"); },"studioImagine").setAttribute("aria-pressed",String(screen==="imagine"));
        button(tabs, canAuthor || canImagine ? "Guided" : "Create", "tab", function () { show("edit"); }, "studioEdit").setAttribute("aria-pressed",String(screen==="edit"));
        button(tabs, (canAuthor || canImagine ? "Shelf · " : "Family shelf · ")+shelf.length, "tab", function () { show("shelf"); }, "studioShelf").setAttribute("aria-pressed",String(screen==="shelf"));
      }
      var grid = el(body,"div","grid");
      if (screen==="imagine" && canImagine) { imaginer.draw(grid); return; }
      if (screen==="original" && canAuthor) { author.draw(grid); return; }
      if (screen==="edit") editor(grid);
      else library(grid);
      var item = screen==="edit" ? draft : reading;
      if (original(item)) {
        if (author) author.shelf(grid,item,function () { show("shelf"); });
        else el(grid,"p","empty","This version of Studio can’t preview the activity. Try reopening Studio.");
      } else if (item) review(grid,item);
      else if (screen==="edit") livePreview(el(grid,"aside","welcome"));
      else welcome(grid);
    }
    function welcome(grid) {
      var box = el(grid,"aside","welcome");
      scene(box,{buddy:"dino",world:"jungle"});
      var writing = el(box, "div", "copy");
      el(writing,"h3","","Made just for this family");
      el(writing,"p","fine","Their games and books are free to play in the Sona app.");
    }
    function livePreview(box) {
      var b = brief(), main = tags[b.interests[0]] || {buddy:"dino",world:"jungle"};
      var buddy = b.design && b.design.hero!=="auto" ? b.design.hero : main.buddy;
      var vehicle = b.design && b.play!=="color" ? options.vehicle[b.design.vehicle] : "";
      var key = JSON.stringify([b.kind,b.play,b.sound,b.interests,b.design,b.length,b.engines,b.rules,!!drawings]);
      if (box.getAttribute("data-scene")===key) return;
      box.setAttribute("data-scene",key);
      box.textContent="";
      var art = scene(box,{buddy:buddy,world:main.world},!b.design && main.item);
      var sample = sampleActivity(b,catalog);
      if (b.design) draw(art,drawings,sample,0);
      refreshScene = function () { livePreview(box); };
      var writing = el(box,"div","copy");
      if (b.design) el(writing,"p","eyebrow",options.mission[b.design.mission]+" · "+options.hero[buddy]+(vehicle?" · "+vehicle:""));
      el(writing,"h3","",b.kind==="book"?"A story of their own":b.play==="world"?"A little world of their own":games[b.play]);
      journey(writing,sample,-1);
      el(writing,"p","fine",b.kind==="game" && b.play!=="world" ? visits[b.play] :
        "Review each word and scene here before sending anything to the family.");
    }
    function editor(grid) {
      var left = el(grid,"div","editor");
      el(left,"h3","",draft || remix ? "What would you change?" : "What do they love?");
      if (!draft) el(left,"p","intro",remix ? "Make a new version for this family. The original stays on their shelf." :
        "Turn their interests into a whole adventure, a coloring album or a picture book.");
      if (chat.length) {
        var history;
        if (chat.length>1) {
          var earlier = el(left,"details","history");
          el(earlier,"summary","tune","Earlier ideas · "+(chat.length-1));
          history = el(earlier,"div","log");
        }
        var log = el(left,"div","log");
        log.setAttribute("role","log");
        chat.forEach(function (line,index) {
          var group = index===chat.length-1 ? log : history;
          el(group,"p","question",line.question);
          el(group,"p","answer",line.answer);
        });
      }
      var choices = el(left,"div","choices");
      var kinds = el(choices,"div","kinds");
      var kindButtons = ["game","book"].map(function (key) {
        return button(kinds,key==="book"?"Book":"Game","kind",function () {
          chosenKind = settings.kind = key;
          update();
        });
      });
      if (gameOnly) {
        kindButtons[1].disabled=true;
        el(left,"p","fine","Games use the current practice plan. Books need words with the sound at the start and no custom word list.");
      }
      var select = el(choices,"select","sound");
      select.setAttribute("aria-label",family.assigned ? "Target sound from this practice plan" : "Target sound at the start of words");
      if (!settings.sound) el(select,"option","","Sound…").value = "";
      sounds.forEach(function (s) { el(select,"option","",s+" sound").value=s; });
      select.value = settings.sound;
      select.disabled = sounds.length===1;
      select.onchange = function () { chosenSound=settings.sound=select.value; update(); };
      var shape = el(left,"div","shape");
      var mode = el(shape,"select","mode");
      mode.id="studioMode";
      mode.setAttribute("aria-label","Type of game or activity");
      Object.keys(games).forEach(function (key) { el(mode,"option","",games[key]).value=key; });
      mode.onchange=function () { tuning.play=mode.value; update(); };
      var panel = el(shape,"details","customize");
      panel.id="studioCustomize";
      var toggle = el(panel,"summary","tune","Customize");
      var palette = el(toggle,"span","swatches");
      palette.setAttribute("aria-hidden","true");
      var fields = el(panel,"div","fields"), inputs = {};
      function field(key,label,map) {
        var row = el(fields,"label","field",label);
        var control=el(row,"select","option");
        control.id="studio"+key[0].toUpperCase()+key.slice(1);
        inputs[key]=control;
        Object.keys(map).forEach(function (option) { el(control,"option","",map[option]).value=option; });
        control.onchange=function () {
          if (has(map,control.value)) tuning[key]=key==="length"?Number(control.value):control.value;
          update();
        };
      }
      field("mission","Mission",options.mission);
      field("hero","Buddy",options.hero);
      field("vehicle","Vehicle",options.vehicle);
      field("palette","Paint colors",options.palette);
      field("difficulty","Challenge",options.difficulty);
      field("length","Length",{"4":"Short · 4","6":"Long · 6"});
      field("tone","Mood",{adventure:"Adventure",silly:"Silly",calm:"Calm"});
      button(fields,"Reset choices","reset",function () {
        tuning={};
        update();
      },"studioResetDesign");
      var stops = el(panel,"div","stops");
      var rules = el(panel,"div","stops");
      var wrap = el(left,"div","compose");
      var input = el(wrap,"textarea","message");
      input.id = "studioMessage";
      input.className += " ph-no-capture ph-sensitive";
      input.setAttribute("aria-label",draft ? "Describe your changes" : "Describe a game or book");
      input.setAttribute("aria-describedby","studioPrivacy");
      input.placeholder = draft || remix ? "Add a dragon and make it sillier…" : "They love dinosaurs and space. Give them a rocket and a rescue mission!";
      input.maxLength = 400;
      input.autocomplete = "off";
      input.spellcheck = false;
      input.value = message;
      var summary = el(wrap,"div","matched");
      var run = button(wrap,"Create","primary",generate,"studioCreate");
      var hints = el(left,"div","hints");
      var suggestions = draft || remix ? ["Sillier",settings.length===4?"Longer":"Shorter",
        gameOnly ? "Matching pairs" : (settings.kind==="book"?"Make a game":"Make a book")] :
        ["Dinosaurs","Space","Ocean"];
      suggestions.forEach(function (hint) {
        button(hints,hint,"hint",function () {
          appendIdea(hint);
        });
      });
      var browse = el(hints,"select","browse");
      browse.setAttribute("aria-label","Browse all interests");
      el(browse,"option","","More ideas").value = "";
      Object.keys(tags).sort().forEach(function (tag) {
        el(browse,"option","",tag[0].toUpperCase()+tag.slice(1)).value=tag;
      });
      browse.onchange=function () { if(browse.value)appendIdea(browse.value); browse.value=""; };
      function appendIdea(hint) {
        input.value = ((input.value.trim()?input.value.trim()+" ":"")+hint).slice(0,400);
        dismissed = dismissed.filter(function (tag) { return tag!==hint.toLowerCase(); });
        input.focus(); input.oninput();
      }
      el(left,"p","privacy","Your message stays on this device. Only matched themes and practice settings go to the creator.").id="studioPrivacy";
      input.oninput = function () {
        message=input.value;
        chosenKind = chosenSound = "";
        clearNotices(); update();
      };
      input.onkeydown = function (e) {
        if (e.key==="Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); generate(); }
      };
      function update() {
        var pick = brief();
        kindButtons[0].setAttribute("aria-pressed",String(pick.kind==="game"));
        kindButtons[1].setAttribute("aria-pressed",String(pick.kind==="book"));
        select.value = pick.sound;
        mode.hidden = pick.kind==="book";
        mode.value = pick.play;
        stops.hidden=rules.hidden=pick.play!=="world";
        if (!stops.hidden) routeFields(stops,pick.length,pick.engines,function (next) {
          tuning.engines=next; update();
        },"studioEngine");
        if (!rules.hidden) ruleFields(rules,pick,function (key,value) {
          if (!tuning.rules) tuning.rules={};
          tuning.rules[key]=value;
          update();
        },"studioRule");
        Object.keys(inputs).forEach(function (key) {
          var value = has(options,key) ? pick.design && pick.design[key] : pick[key];
          inputs[key].parentNode.hidden=!value;
          if (value) inputs[key].value=value;
        });
        palette.textContent="";
        if (pick.design) window.SonaBrief.colors(pick.design.palette).slice(0,3).forEach(function (hex) {
          if (/^[0-9a-f]{6}$/i.test(hex)) el(palette,"span","dot").style.backgroundColor="#"+hex;
        });
        var cover = dialog.querySelector(".ss-welcome");
        if (cover) livePreview(cover);
        summary.textContent = "";
        if (pick.interests.length) {
          pick.interests.forEach(function (tag) {
            var chip = button(summary,tag+"  ×","chip",function () {
              dismissed.push(tag); update(); input.focus();
            });
            chip.setAttribute("aria-label","Remove theme "+tag);
          });
        } else if (message.trim()) el(summary,"span","fine","Try a favorite animal, sport or place.");
        el(summary,"p","fine",describe(pick));
        run.textContent = draft ? "Update draft" : pick.kind==="book" ? "Create book" :
          pick.play==="world" ? "Create world" : pick.play==="color" ? "Create album" : "Create game";
      }
      update();
      if (log) log.scrollTop = log.scrollHeight;
    }

    function remixed(activity) {
      // A remix copies only this family's supported choices. It has no proof
      // or old text and gets the currently permitted target before generation.
      settings=Object.assign({},defaults);
      settings.interests=activity.interests.filter(function (tag) { return !!tags[tag]; });
      settings.kind=gameOnly ? "game" : activity.kind;
      settings.play=gameOnly && activity.kind==="book" ? "world" : activity.play;
      settings.length=activity.steps.length;
      if (sounds.indexOf(activity.sound)>=0) settings.sound=activity.sound;
      if (activity.design) settings.design=Object.assign({},activity.design);
      tuning={}; dismissed=[]; chosenKind=chosenSound=message="";
      if (activity.levels) settings.engines=window.SonaBrief.route(activity).slice();
      remix=true;
      show("edit");
      dialog.querySelector("#studioMessage").focus();
    }
    function review(grid,activity) {
      var box = el(grid,"section","review");
      box.setAttribute("aria-label","Activity preview");
      box.tabIndex=-1;
      var isBook = activity.kind==="book";
      function paint() {
        var section = screen==="edit";
        var i = section ? turn : readingTurn;
        box.textContent="";
        var view = preview(box,activity,i,drawings,family,section ?
          (source==="ai" ? "AI draft" : "Guided draft") : "On the shelf");
        var copy = view.copy, last = view.last;
        refreshScene = function () { paint(); };
        var footer = el(copy,"div","actions");
        var back = button(footer,"Back","secondary",function () { move(-1); },"studioBack");
        back.disabled = i===0;
        if (!last) button(footer,view.next,"primary",function () { move(1); },"studioNext");
        else if (section) button(footer,"Send to "+login,"primary",publish,"studioPublish");
        else button(footer,"Done","secondary",function () { show("shelf"); });
        if (section) {
          el(copy,"p","fine",last ? "Free to play when the sound and words match the family’s current practice settings." : "Review every "+(isBook?"page":"turn")+" before sending.");
          button(copy,"Edit the idea","editLink",function () { dialog.querySelector("#studioMessage").focus(); });
        } else if (allowed && !draft && !edited() && shelf.length<8) {
          button(copy,"Remix for this family","secondary",function () { remixed(activity); },"studioRemix");
        }
      }
      function move(delta) {
        if (screen==="edit") turn+=delta;
        else readingTurn+=delta;
        paint();
        focusPreview();
      }
      paint();
    }
    var readingTurn = 0;
    function library(grid) {
      var left = el(grid,"section","library");
      el(left,"h3","","Family shelf");
      el(left,"p","intro",restriction || "Share up to 8 activities with this login. The family can play them for free.");
      if (!shelf.length) {
        el(left,"p","empty","No activities shared yet.").id = "studioShelfEmpty";
        if (allowed) button(left,"Create an activity","primary",function () { show(createScreen()); });
      }
      shelf.forEach(function (item) {
        var row = el(left,"div","row");
        var openItem = button(row,"","openItem",function () {
          reading = item; readingTurn = 0; confirming = ""; render(); focusPreview();
        });
        if (original(item)) el(openItem,"span","originalThumb",item.kind==="book"?"📖":"🕹️").setAttribute("aria-hidden","true");
        else image(openItem,"thumb","buddy-"+(/^[a-z]+$/.test(item.buddy)?item.buddy:"fox")+"-rest");
        var desc = el(openItem,"span","details");
        el(desc,"strong","",item.title);
        el(desc,"span","fine",(original(item)?(item.kind==="book"?"Original book":"Original game"):(item.kind==="book"?"Book":games[item.play]))+" · "+item.sound+" sound");
        if (confirming === item.id) {
          var choice = el(row,"div","confirm");
          el(choice,"p","","Remove this from the family’s shelf?");
          button(choice,"Keep","secondary",function () { confirming=""; render(); });
          button(choice,"Remove","danger",function () {
            mutate("remove",item.id,function (r) {
              sync(r); show("shelf"); status.textContent="Removed from this family’s shelf.";
            });
          },"studioConfirmRemove");
        } else {
          var remove = button(row,"Remove","remove",function () {
            confirming=item.id; render(); dialog.querySelector("#studioConfirmRemove").focus();
          });
          remove.setAttribute("data-studio-remove","");
          remove.setAttribute("aria-label","Remove "+item.title);
        }
      });
    }
    load();
  }
  window.SonaStudio = {open:open,close:close,view:{
    post:post,games:games,options:options,designed:designed,image:image,scene:scene,draw:draw,
    planNote:planNote,sample:sampleActivity,routeFields:routeFields,applyRules:applyRules,ruleFields:ruleFields,choices:choices,preview:preview,validDraft:validDraft,pageCount:pageCount
  }};
})();
