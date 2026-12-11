/* Sona Studio for clinicians. A dialog is bound to one immutable login reference.
 * The draft stays private until the clinician reviews it and sends its signed
 * proof. No free text, roster labels or credentials belong in the request. */
(function () {
  "use strict";
  var current = null;
  var games = { find: "Find the treasure", sequence: "Repeat the pattern", match: "Match the pairs" };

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
            play:"find",tone:"adventure",length:6,revision:0};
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
      var parsed = window.SonaBrief.parse(message, draft ? settings : null, catalog, settings);
      if (chosenKind) parsed.kind = chosenKind;
      if (chosenSound) parsed.sound = chosenSound;
      // Only known choices may cross the boundary, even if the parser evolves.
      return {
        kind:!gameOnly && parsed.kind === "book" ? "book" : "game",
        sound:sounds.indexOf(parsed.sound)>=0 ? parsed.sound : settings.sound,
        play:Object.prototype.hasOwnProperty.call(games,parsed.play) ? parsed.play : "find",
        interests:parsed.interests.filter(function (tag) { return !!tags[tag] && dismissed.indexOf(tag)<0; }).slice(0,5),
        tone:["calm","silly"].indexOf(parsed.tone)>=0 ? parsed.tone : "adventure",
        length:parsed.length===4 ? 4 : 6, revision:parsed.revision
      };
    }
    function describe(b) {
      return (b.kind==="book" ? "Book" : games[b.play]) + " · " + b.length +
        (b.kind==="book" ? " pages" : " turns") +
        (b.sound ? " · " + b.sound + (family.assigned && b.kind==="game" ? " from the plan" : " at the start") : "");
    }
    function generate() {
      var next = brief();
      if (!next.sound) { fail("Choose a sound to practice first."); return; }
      if (!next.interests.length) { fail("Tell me a favorite interest, or choose an idea below."); return; }
      if (shelf.length >= 8) { fail("This shelf is full. Remove an activity before adding another."); return; }
      mutate("create",next,function (r) {
        if (!r.draft || !r.activity || r.activity.sound!==next.sound || r.activity.kind!==next.kind ||
            !Array.isArray(r.activity.steps) || r.activity.steps.length!==next.length) {
          fail("This draft didn’t match your request. Try again.");
          return;
        }
        draft = r.activity; proof = r.draft; source = r.source; turn = 0;
        chat.push({question:message.trim() || next.interests.join(", "),answer:draft.title+" · "+describe(next)});
        chat = chat.slice(-5);
        settings = next;
        chosenKind = chosenSound = message = "";
        dismissed = [];
        render();
        focusPreview();
      });
    }
    function edited() {
      return message.trim() || dismissed.length || (draft && (settings.kind!==draft.kind || settings.sound!==draft.sound));
    }
    function publish() {
      if (!draft || !allowed || turn !== draft.steps.length-1 || !proof) return;
      if (edited()) { fail("Update your draft to review the changes before sending."); return; }
      mutate("publish",null,function (result) {
        var title = draft.title;
        sync(result);
        draft = proof = null;
        chat = []; message = ""; settings = Object.assign({},defaults);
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
      else welcome(grid,screen==="edit" && settings.interests.length ? tags[settings.interests[0]] : null);
    }
    function welcome(grid, art) {
      var box = el(grid,"aside","welcome");
      scene(box, art || {buddy:"dino",world:"jungle"}, art && art.item);
      var writing = el(box, "div", "copy");
      el(writing,"h3","",screen==="edit" ? "A little world of their own" : "Made just for this family");
      el(writing,"p","fine",screen==="edit" ? "Review each word and scene here. Only you decide what goes on their shelf." : "Their games and books are free to play in the Sona app.");
    }
    function editor(grid) {
      var left = el(grid,"div","editor");
      el(left,"h3","",draft ? "What would you change?" : "What do they love?");
      if (!draft) el(left,"p","intro","Tell me what lights them up. I’ll turn it into a game or picture book for home practice.");
      if (chat.length) {
        var log = el(left,"div","log");
        log.setAttribute("role","log");
        chat.forEach(function (line) {
          el(log,"p","question",line.question);
          el(log,"p","answer", line.answer);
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
      var wrap = el(left,"div","compose");
      var input = el(wrap,"textarea","message");
      input.id = "studioMessage";
      input.className += " ph-no-capture ph-sensitive";
      input.setAttribute("aria-label",draft ? "Describe your changes" : "Describe a game or book");
      input.setAttribute("aria-describedby","studioPrivacy");
      input.placeholder = draft ? "Add a dragon and make it sillier…" : "They love dinosaurs and space. Make it a treasure hunt!";
      input.maxLength = 400;
      input.autocomplete = "off";
      input.spellcheck = false;
      input.value = message;
      var summary = el(wrap,"div","matched");
      var run = button(wrap,"Create","primary",generate,"studioCreate");
      var hints = el(left,"div","hints");
      var suggestions = draft ? ["Sillier",settings.length===4?"Longer":"Shorter",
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
        run.textContent = draft ? "Update draft" : (pick.kind==="book" ? "Create book" : "Create game");
      }
      update();
      if (log) log.scrollTop = log.scrollHeight;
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
        var art = scene(box,{buddy:activity.buddy,world:step.world},step.item);
        if (i%2) art.className+=" ss-reflect";
        el(art,"span","badge",(isBook?"Page ":"Turn ")+(i+1)+" of "+total);
        var copy = el(box,"div","copy");
        var text = el(copy,"div","caption");
        text.setAttribute("aria-live","polite");
        el(text,"p","eyebrow",(section ? (source==="ai" ? "AI draft" : "Guided draft") : "On the shelf")+
          " · "+(isBook?"Picture book":games[activity.play]));
        el(text,"h3","",activity.title);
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
        el(desc,"span","fine",(item.kind==="book"?"Book":"Game")+" · "+item.sound+" sound");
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
