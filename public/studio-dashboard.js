/* Sona Studio for clinicians. A dialog is bound to one immutable login reference.
 * The draft stays private until the clinician reviews it and sends its signed
 * proof. No free text, roster labels or credentials belong in the request. */
(function () {
  "use strict";
  var current = null;
  var games = {
    world:"Adventure world",color:"Coloring album",build:"Build a vehicle",trail:"Island trail",race:"Treasure race",
    find:"Find the treasure",sequence:"Repeat the pattern",match:"Match the pairs"
  };
  var stageNames = {build:"Build",color:"Color",trail:"Trail",race:"Race",match:"Pairs",sequence:"Repeat",find:"Find"};
  var visits = {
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
    image(wrap, "guide", "buddy-" + buddy + "-rest");
    if (item) el(wrap, "span", "treasure", item);
    return wrap;
  }
  function journey(parent, activity, active) {
    if (activity.play!=="world") return;
    var rail = el(parent,"ol","route");
    rail.setAttribute("aria-label","Activities in order");
    window.SonaBrief.route(activity).forEach(function (action,i) {
      var stop = el(rail,"li","stop",stageNames[action]);
      if (active===i) stop.setAttribute("aria-current","step");
      else if (active>i) stop.className+=" ss-seen";
    });
  }
  // Render only path data from the bundled drawing pack. No markup or
  // server-supplied asset URLs enter the document.
  function draw(wrap, drawings, activity, index) {
    if (!drawings || !activity.design) return;
    var picture = window.SonaBrief.picture(activity,index);
    var layers = drawings[picture];
    if (!/^(rocket|rover|sub|train|plane|boat|dino|cat|castle|flower|fish|robot|puppy|soccer|unicorn|butterfly|pizza|guitar)$/.test(picture) ||
        !Array.isArray(layers) || !layers.length || layers.length>128) return;
    var colors = window.SonaBrief.colors(activity.design.palette);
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
  function post(body) {
    var controller = new AbortController();
    var timer = setTimeout(function () { controller.abort(); }, body.action==="create" ? 48000 : 18000);
    return fetch("/api/slp/studio", {
      method:"POST", credentials:"same-origin", mode:"same-origin", redirect:"error", cache:"no-store",
      signal:controller.signal, headers:{"Content-Type":"application/json"}, body:JSON.stringify(body)
    }).then(function (r) { return r.json(); }).finally(function () { clearTimeout(timer); });
  }
  function close() {
    if (!current) return;
    var node = current;
    current = null;
    if (node.open && node.close) node.close();
    node.remove();
  }
  window.addEventListener("pagehide", close);

  function open(family, adapter) {
    if (!family || !!family.inv === !!family.cid || !family.username) return;
    close();
    adapter = adapter || {};
    var ref = family.inv ? {inv:family.inv} : {cid:family.cid};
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
      var payload = {action:action};
      if (ref.inv) payload.inv = ref.inv;
      else payload.cid = ref.cid;
      if (action === "create") payload.brief = fields;
      if (action === "publish") payload.draft = proof;
      if (action === "remove") payload.id = fields;
      return (adapter.request || post)(payload);
    }

    function sync(result) {
      shelf = result.activities;
      allowed = result.canCreate === true && !restriction;
      if (!allowed) screen = "shelf";
      if (result.canCreate !== true) restriction = "Creating activities needs a Studio plan. Families can keep playing what you’ve shared for free.";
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
        if (!result.canCreate) { sync(result); render(); return; }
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
          sync(result);
          render();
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
      status.textContent = {create:"Putting your draft together…",publish:"Sending to this family…",remove:"Removing from this shelf…"}[action];
      var controls = dialog.querySelectorAll("button:enabled:not(#studioClose), textarea:enabled, select:enabled");
      function ready() {
        busy = false;
        controls.forEach(function (control) { control.disabled = false; });
      }
      controls.forEach(function (control) { control.disabled = true; });
      request(action,fields).then(function (result) {
        if (dialog !== current) return;
        ready();
        if (!result.ok) return fail(result.error || "Couldn’t finish that. Try again.");
        onSuccess(result);
      }).catch(function () {
        if (dialog !== current) return;
        ready();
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
      if (designed(next)) {
        var inferred = window.SonaBrief.design(Object.assign({},next,{design:parsed.design}),catalog);
        next.design = {};
        Object.keys(options).forEach(function (key) {
          var value = tuning[key] || inferred[key];
          if (has(options[key],value)) next.design[key]=value;
        });
      }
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
        if (!r.draft || !r.activity || r.activity.sound!==next.sound || r.activity.kind!==next.kind ||
            r.activity.play!==next.play || (next.design && (!r.activity.design || Object.keys(options).some(function (key) {
              return next.design[key]!==r.activity.design[key];
            }))) ||
            !Array.isArray(r.activity.steps) || r.activity.steps.length!==next.length) {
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
      if (!draft || !allowed || turn !== draft.steps.length-1 || !proof) return;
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
        button(tabs, "Create", "tab", function () { show("edit"); }, "studioEdit").setAttribute("aria-pressed",String(screen==="edit"));
        button(tabs, "Family shelf · "+shelf.length, "tab", function () { show("shelf"); }, "studioShelf").setAttribute("aria-pressed",String(screen==="shelf"));
      }
      var grid = el(body,"div","grid");
      if (screen==="edit") editor(grid);
      else library(grid);
      var item = screen==="edit" ? draft : reading;
      if (item) review(grid,item);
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
      var key = JSON.stringify([b.kind,b.play,b.interests,b.design,b.length,!!drawings]);
      if (box.getAttribute("data-scene")===key) return;
      box.setAttribute("data-scene",key);
      box.textContent="";
      var art = scene(box,{buddy:buddy,world:main.world},!b.design && main.item);
      var sample = Object.assign({},b,{steps:new Array(b.length)});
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
        var step = activity.steps[i], total = activity.steps.length, last = i===total-1;
        box.textContent = "";
        var custom = designed(activity) && activity.design;
        var action = custom ? window.SonaBrief.route(activity)[i] : activity.play;
        var art = scene(box,{buddy:activity.buddy,world:step.world},action==="color" || action==="build" ? "" : step.item);
        art.setAttribute("data-mode",isBook?"book":activity.play);
        if (custom) {
          draw(art,drawings,activity,i);
          refreshScene = function () { draw(art,drawings,activity,i); };
        } else {
          refreshScene = null;
          if (i%2) art.className+=" ss-reflect";
        }
        el(art,"span","badge",(isBook?"Page ":custom?stageNames[action]+" · ":"Turn ")+(i+1)+" of "+total);
        var copy = el(box,"div","copy");
        var text = el(copy,"div","caption");
        text.setAttribute("aria-live","polite");
        el(text,"p","eyebrow",(section ? (source==="ai" ? "AI draft" : "Guided draft") : "On the shelf")+
          " · "+(isBook?"Picture book":games[activity.play])+(custom?" · "+options.mission[custom.mission]:""));
        el(text,"h3","",activity.title);
        if (custom) {
          journey(text,activity,i);
          el(text,"p","instruction",visits[action]);
        }
        el(text,"p","line",step.text);
        var targets = el(copy,"div","targets");
        el(targets,"span","fine",activity.sound+" sound");
        if (family.assigned && !isBook) el(targets,"strong","assigned","Uses your assigned words during play");
        else el(targets,"strong","word",step.emoji+" "+step.word);
        var footer = el(copy,"div","actions");
        var back = button(footer,"Back","secondary",function () { move(-1); },"studioBack");
        back.disabled = i===0;
        if (!last) button(footer,isBook?"Next page →":"Next turn →","primary",function () { move(1); },"studioNext");
        else if (section) button(footer,"Send to "+login,"primary",publish,"studioPublish");
        else button(footer,"Done","secondary",function () { show("shelf"); });
        if (section) {
          el(copy,"p","fine",last ? "This family can play it for free." : "Review every "+(isBook?"page":"turn")+" before sending.");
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
        if (allowed) button(left,"Create an activity","primary",function () { show("edit"); });
      }
      shelf.forEach(function (item) {
        var row = el(left,"div","row");
        var openItem = button(row,"","openItem",function () {
          reading = item; readingTurn = 0; confirming = ""; render(); focusPreview();
        });
        image(openItem,"thumb","buddy-"+(/^[a-z]+$/.test(item.buddy)?item.buddy:"fox")+"-rest");
        var desc = el(openItem,"span","details");
        el(desc,"strong","",item.title);
        el(desc,"span","fine",(item.kind==="book"?"Book":games[item.play])+" · "+item.sound+" sound");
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
  window.SonaStudio = {open:open,close:close};
})();
