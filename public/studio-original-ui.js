/* Adult-only workspace. Every control and every retained draft belongs to the
 * current dialog, which is tied to one signed recipient. Never write the idea,
 * generated source or draft token to storage, an analytics event or a URL. */
(function (host) {
  "use strict";
  function node(box,tag,style,text) {
    var n=document.createElement(tag);
    if (style) n.className="ss-"+style;
    if (text!=null) n.textContent=text;
    box.appendChild(n);
    return n;
  }
  function button(box,label,style,run,id) {
    var n=node(box,"button",style,label);
    n.type="button";
    if (id) n.id=id;
    n.onclick=run;
    return n;
  }
  function approval(box,label,id,change) {
    var row=node(box,"label","approval"), check=node(row,"input");
    check.id=id;
    check.type="checkbox";
    check.onchange=change;
    node(row,"span","",label);
    return check;
  }
  function error(status) {
    return ({
      400:"Check your request. Use a short description without names, contact details or links.",
      401:"Please sign back in before making a new activity.",
      402:"Your plan doesn’t include creating new activities. Shared activities can still be played.",
      403:"This account can’t build a new activity right now.",
      404:"That family login is no longer available. Check your caseload.",
      409:"The family shelf or login changed. Reopen Studio and check the family before trying again.",
      422:"This draft didn’t pass review. Try a simpler idea with original characters and one clear goal.",
      429:"The AI build limit has been reached. Try later or use Guided.",
      503:"AI creation is unavailable right now. You can still use Guided."
    })[status] || "We couldn’t make that draft. Nothing was sent to the family.";
  }

  // Only the VM's flat color and geometry primitives cross this boundary.
  // Never interpret SVG text, element names, attributes or URLs from a scene.
  function sprite(el,actor) {
    el.textContent="";
    if (!actor.art || !actor.art.length) {
      el.textContent=actor.icon;
      return;
    }
    var ns="http://www.w3.org/2000/svg";
    var picture=document.createElementNS(ns,"svg");
    picture.setAttribute("viewBox","0 0 100 100");
    picture.setAttribute("aria-hidden","true");
    picture.setAttribute("focusable","false");
    actor.art.forEach(function (layer) {
      var p=layer.points, shape;
      if (!/^[a-fA-F0-9]{6}$/.test(layer.color)) return;
      if (layer.kind==="oval") {
        shape=document.createElementNS(ns,"ellipse");
        shape.setAttribute("cx",p[0]);shape.setAttribute("cy",p[1]);
        shape.setAttribute("rx",p[2]);shape.setAttribute("ry",p[3]);
      } else if (layer.kind==="rect") {
        shape=document.createElementNS(ns,"rect");
        shape.setAttribute("x",p[0]);shape.setAttribute("y",p[1]);
        shape.setAttribute("width",p[2]);shape.setAttribute("height",p[3]);
      } else if (layer.kind==="poly") {
        shape=document.createElementNS(ns,"polygon");
        shape.setAttribute("points",p.join(" "));
      } else return;
      shape.setAttribute("fill","#"+layer.color);
      picture.appendChild(shape);
    });
    if (picture.childNodes.length) el.appendChild(picture);
    else el.textContent=actor.icon;
  }

  // The interpreter owns the game state. The renderer never evaluates the
  // model's source, creates HTML from it, or turns it into a resource URL.
  function board(parent,src,book) {
    var vm=host.SonaScript, first=vm.start(src,book);
    if (!first) return false;
    var current=first, history=[], marks=[], allowed=[], drag=null;
    var frame=node(parent,"div","workbench");
    var mat=node(frame,"div","board");
    mat.id="originalBoard";
    mat.setAttribute("role",book?"img":"group");
    mat.setAttribute("aria-label",book?"Story illustration":"Play this turn. Use the move list for keyboard play.");
    var sky=node(mat,"div","light"), hill=node(mat,"div","horizon");
    var tools, instruction, score, undo, hint, moves;
    function actor(id) {
      return current.actors.filter(function (a) { return id===a.id; })[0];
    }
    function name(id) {
      var a=actor(id);
      return a ? a.icon+" "+a.id.replace(/_/g," ") : "";
    }
    function label(e) {
      if (e.type==="tap") return "Tap "+name(e.id);
      if (e.type==="swipe") return "Swipe "+name(e.id)+" "+e.target;
      return "Move "+name(e.id)+" onto "+name(e.target);
    }
    function cancel() {
      if (!drag) return;
      var item=drag.mark;
      drag=null;
      item.classList.remove("ss-picking");
      item.style.removeProperty("left"); item.style.removeProperty("top");
      item.style.left=item.dataset.originX; item.style.top=item.dataset.originY;
    }
    function play(e) {
      if (current.won || !e) return;
      var result=vm.act(src,current,e);
      if (!result) { instruction.textContent="Try another move. "+current.message; return; }
      if (history.length>=40) history.shift();
      history.push(current);
      current=result;
      draw();
    }
    function event(type,id,target) {
      return allowed.filter(function (e) {return e.type===type && e.id===id && e.target===target;})[0];
    }
    // Prefer a matching drop target. A swipe is recognized only when the
    // moving pointer misses any valid target and crosses a minimum distance.
    function finish(e) {
      if (!drag || e.pointerId!==drag.pointer) return;
      var grip=drag, box=mat.getBoundingClientRect();
      var dx=e.clientX-grip.x, dy=e.clientY-grip.y;
      cancel();
      if (dx*dx+dy*dy<81) {
        var selected=event("tap",grip.id,"");
        if (selected) play(selected);
        else instruction.textContent="Choose a move below or drag the piece.";
        return;
      }
      var best=Infinity, drop;
      allowed.forEach(function (choice) {
        if (choice.type!=="drop" || choice.id!==grip.id) return;
        var goal=actor(choice.target);
        var x=goal.x*box.width/100+box.left, y=goal.y*box.height/100+box.top;
        var d=Math.hypot(e.clientX-x,e.clientY-y);
        if (d<best && d<=Math.max(24,goal.size*box.height/170)) { best=d; drop=choice; }
      });
      var direction=Math.abs(dx)>Math.abs(dy)?(dx>0?"right":"left"):(dy>0?"down":"up");
      var move=drop || (Math.hypot(dx,dy)>20 && event("swipe",grip.id,direction));
      if (move) play(move);
      else instruction.textContent="That didn’t move it. "+current.message;
    }
    function bind(mark,id) {
      mark.onpointerdown=function (e) {
        if (e.isPrimary===false || e.button!==0 || drag || current.won || mark.disabled) return;
        e.preventDefault();
        drag={pointer:e.pointerId,id:id,x:e.clientX,y:e.clientY,mark:mark};
        mark.setPointerCapture(e.pointerId);
        mark.classList.add("ss-picking");
      };
      mark.onpointermove=function (e) {
        if (!drag || drag.pointer!==e.pointerId || mark!==drag.mark) return;
        var box=mat.getBoundingClientRect();
        mark.style.left=100*(e.clientX-box.left)/box.width+"%";
        mark.style.top=100*(e.clientY-box.top)/box.height+"%";
      };
      mark.onpointerup=finish;
      mark.onlostpointercapture=mark.onpointercancel=function (e) {
        if (drag && e.pointerId===drag.pointer) cancel();
      };
      mark.onclick=function (e) {
        if (e.detail!==0 || current.won) return;
        var tap=event("tap",id,"");
        if (tap) play(tap);
        else {
          moves.open=true;
          var action=moves.querySelector("button[data-piece='"+id+"']");
          if (action) action.focus();
        }
      };
      mark.onkeydown=function (e) {
        var move=event("swipe",id,{ArrowUp:"up",ArrowLeft:"left",ArrowDown:"down",ArrowRight:"right"}[e.key]);
        if (move) { e.preventDefault(); play(move); }
      };
    }
    current.actors.forEach(function (a) {
      var mark=node(mat,book?"span":"button","piece");
      if (!book) { mark.type="button"; bind(mark,a.id); }
      mark.dataset.originalActor=a.id;
      node(mark,"span","sprite");
      marks.push(mark);
    });
    if (!book) {
      var ribbon=node(frame,"div","ribbon");
      instruction=node(ribbon,"p","direction");
      instruction.id="originalHintText";
      instruction.setAttribute("role","status");
      score=node(ribbon,"span","points");
      tools=node(frame,"div","toolbar");
      undo=button(tools,"Undo","move",function () { if (history.length) { current=history.pop(); draw(); } },"originalUndo");
      button(tools,"Restart","move",function () { history=[]; current=first; draw(); },"originalReset");
      hint=button(tools,"Hint","move",function () {
        var next=vm.hint(src,current);
        instruction.textContent=next ? label(next) : "Try undoing a move or restarting this turn.";
      },"originalHint");
      moves=node(tools,"details","moves");
      moves.id="originalMoves";
      node(moves,"summary","move","Move list");
    }
    function draw() {
      cancel();
      sky.style.backgroundColor="#"+current.sky;
      hill.style.backgroundColor="#"+current.ground;
      var supported=book || current.won ? null : vm.events(src,current);
      allowed=supported ? supported.events : [];
      current.actors.forEach(function (a,i) {
        var mark=marks[i];
        mark.hidden=!a.visible;
        mark.dataset.originX=mark.style.left=a.x+"%";
        mark.dataset.originY=mark.style.top=a.y+"%";
        mark.style.width=(a.size*0.75)+"%";
        mark.style.height=a.size+"%";
        sprite(mark.firstChild,a);
        mark.firstChild.dataset.motion=a.fx;
        // The square hit area is 0.75 * size in board-width units. Allow
        // for emoji fonts with a 1.25em advance without shrinking the hit area.
        mark.firstChild.style.fontSize=(a.size*0.55)+"cqw";
        if (!book) {
          mark.disabled=!allowed.some(function (item) { return item.id===a.id; });
          mark.setAttribute("aria-label",name(a.id));
        }
      });
      if (book) {
        mat.setAttribute("aria-label",current.actors.filter(function(a){return a.visible;}).map(function(a){return name(a.id);}).join(", "));
        return;
      }
      mat.classList.toggle("ss-cleared",!!current.won);
      instruction.textContent=(current.won?"Turn complete! ":"")+current.message;
      score.textContent="★ "+current.score;
      score.setAttribute("aria-label",current.score+" game points");
      undo.disabled=!history.length; hint.disabled=!!current.won;
      var focused=moves.contains(document.activeElement) && document.activeElement.tagName==="BUTTON";
      while (moves.childNodes.length>1) moves.removeChild(moves.lastChild);
      moves.hidden=current.won;
      allowed.forEach(function (e) {
        var b=button(moves,label(e),"secondary",function () { play(e); });
        b.dataset.piece=e.id;
      });
      if (focused) (current.won ? undo : moves.querySelector("button") || moves.firstChild).focus({preventScroll:true});
    }
    draw();
    return true;
  }

  function session(ctx) {
    var writer=host.SonaOriginal, active=null, versions=[], idea="", turn=0;
    var kind="game", length=4, sound=ctx.sound, refresh=null, serial=0, pageIndex=null;
    function reset() {
      idea=""; active=null; versions=[]; turn=0; kind="game"; length=4; sound=ctx.sound; serial=0; pageIndex=null;
    }
    function adopt(version) {
      idea=""; active=version; turn=0; kind=version.item.kind; pageIndex=null;
      sound=version.item.sound; length=version.item.steps.length;
    }
    function identifiesFamily(text) {
      // Never append a label, family interest, session note or login to an
      // idea. Also catch a pasted account reference before it hits the wire.
      var lower=text.toLowerCase();
      var label=String(ctx.family.label || "").toLowerCase().trim();
      var personal=[ctx.login,label,ctx.family.inv,ctx.family.cid,ctx.family.recipient].some(function (value) {
        var ref=String(value||"").toLowerCase().trim();
        if (!ref || ref==="new family") return false;
        var text=lower.indexOf(ref);
        if (text<0) return false;
        if (ref.length>3) return true;
        return lower.split(/[^a-z0-9]+/).indexOf(ref)>=0;
      });
      if (label && label!=="new family") {
        var terms=lower.split(/[^a-z0-9]+/);
        personal=personal || label.split(/[^a-z0-9]+/).some(function (name) {
          return name.length>=3 && terms.indexOf(name)>=0;
        });
      }
      return personal;
    }
    // Only the small, validated plan travels to Studio. Each change is a new
    // signed draft. Undo restores the actual draft, never a reconstructed one.
    function imagineBuild() {
      if (!ctx.canCreate() || ctx.full() || !idea.trim()) return;
      if (identifiesFamily(idea)) return ctx.fail("Use fictional characters. Leave out names and family details.");
      var parsed=ctx.imagine.interpret(idea.trim(),active?active.plan:null,sound);
      if (!parsed.ok) return ctx.fail(parsed.note);
      var plan=parsed.plan;
      if (!ctx.imagine.valid(plan)) return ctx.fail("Try a different idea.");
      if (ctx.sounds.indexOf(plan.sound)<0) return ctx.fail("Choose a sound assigned to this family.");
      if (ctx.gameOnly && plan.kind==="book") return ctx.fail("This practice plan supports games only.");
      ctx.mutate("imagine",plan,function (result) {
        var item=result.activity, brief={kind:plan.kind,sound:plan.sound,length:4,idea:"A fictional adventure."};
        if (result.source!=="imagine" || typeof result.draft!=="string" || !result.draft.trim() ||
            !item || item.kind!==plan.kind || item.sound!==plan.sound || !writer.read(item,ctx.catalog) ||
            item.steps.length!==4 || versions.some(function (v) {return v.item.id===item.id || v.proof===result.draft;}) ||
            !writer.compile(brief,writer.manuscript(item),ctx.catalog,item.id)) {
          return ctx.fail("This draft couldn’t be checked. Nothing was shared.");
        }
        var version={item:item,proof:result.draft,plan:plan,number:++serial,reviewed:false};
        versions.splice(versions.indexOf(active)+1);
        versions.push(version);
        if (versions.length>5) versions.shift();
        adopt(version);
        ctx.render();ctx.focus();
      });
    }
    function imagineEditor(grid) {
      grid.classList.add("ss-authoring");
      var left=node(grid,"div","editor"), top=node(left,"div","originalTop");
      node(top,"h3","",active?"What should change?":"What do they love?");
      if (active) {
        button(top,"Start over","reset",function () {
          if (host.confirm("Clear the private Imagine drafts? Shared activities stay on the shelf.")) {
            reset();ctx.render();
          }
        },"imagineClear");
        var history=node(left,"div","versions"), position=versions.indexOf(active);
        function restore(offset) {
          if (idea.trim() && !host.confirm("Discard these edits and switch drafts?")) return;
          adopt(versions[position+offset]);ctx.render();ctx.focus();
        }
        button(history,"Undo","hint",function () {restore(-1);},"imagineUndo").disabled=position===0;
        button(history,"Redo","hint",function () {restore(1);},"imagineRedo").disabled=position===versions.length-1;
        node(history,"span","fine","Draft "+active.number+" · "+(kind==="book"?"Two endings":active.plan.actions.join(" → ")));
      } else {
        node(left,"p","intro","Describe a character, a place and what happens there. Make a game"+(ctx.gameOnly?"":" or a book with two endings")+", then ask for changes.");
      }
      var wrap=node(left,"div","compose"), input=node(wrap,"textarea","message");
      input.id="imagineIdea"; input.className+=" ph-no-capture ph-sensitive ph-no-record";
      input.maxLength=590;input.autocomplete="off";input.spellcheck=false;input.value=idea;
      input.placeholder=active?"Make the hero purple…":"A dinosaur drives a race car in space…";
      input.setAttribute("aria-label",active?"Changes to this draft":"Describe an adventure");
      input.setAttribute("aria-describedby","imaginePrivacy");
      var choices=node(wrap,"div","originalLength"), selector=node(choices,"select","option");
      selector.id="imagineSound";
      selector.setAttribute("aria-label","Practice sound");
      if (!sound) node(selector,"option","","Sound…").value="";
      ctx.sounds.forEach(function (s) {node(selector,"option","",s+" sound").value=s;});
      selector.value=sound;selector.disabled=!!active || ctx.sounds.length===1;
      selector.onchange=function () {sound=selector.value;ctx.clear();};
      var build=button(choices,active?"Build revision":"Build draft","primary",imagineBuild,"imagineBuild");
      function update() {
        build.disabled=ctx.full() || !idea.trim();
      }
      input.oninput=function () {
        ctx.clear();idea=input.value;
        var sendButton=document.getElementById("originalPublish"), check=document.getElementById("originalApprove");
        if (sendButton) sendButton.disabled=true;
        if (check) check.checked=false;
        update();
      };
      refresh=update;update();
      node(left,"p","privacy","Use fictional details only. Your words stay in this tab. Sona receives the selected options to build the draft, with no AI provider.").id="imaginePrivacy";
      if (ctx.full()) node(left,"p","fine","This shelf is full. Remove an activity to make room.");
      var hints=node(left,"div","hints");
      var examples=active?["Make the hero purple","Add a robot","Put them underwater"]:["Dinosaur race in space","A whale rescues a turtle","A unicorn coloring game"];
      if (active && kind==="game") examples.push("Make round 2 a swipe","Make it easier");
      if (!ctx.gameOnly) examples.push(!active?"A robot mystery book":kind==="game"?"Turn it into a mystery book":"Turn it into a racing game");
      examples.forEach(function (example) {
        button(hints,example,"hint",function () {
          input.value=example;input.oninput();input.focus();
        });
      });
      if (ctx.gameOnly) node(left,"p","fine","This family’s word settings support games only.");
      if (active) {
        node(left,"p","fine","Keep up to five drafts until you close Studio. Review every scene and approve your final draft within 30 minutes. Families play free.");
        review(grid,active.item);
      } else {
        var card=node(grid,"aside","sketch"), art=host.SonaImagineArt;
        var dino=art.draw("trex","dino",28,55,33), car=art.draw("racecar","car",72,62,34), planet=art.draw("planet","planet",56,23,20);
        board(card,["scene 434B9C 9175CD",dino.shift(),car.shift(),planet.shift()].concat(dino,car,planet).join("\n"),true);
        var copy=node(card,"div","copy");
        node(copy,"h3","","From a space race to a sea rescue");
        node(copy,"p","intro","Try a suggestion or type your own. Imagine recognizes a set of characters, settings and actions. Change colors, swap characters or ask for a new challenge.");
        node(copy,"p","fine","Only you see drafts. Check every scene before sharing. Families play free.");
      }
    }
    function ask(consent,build) {
      if (!ctx.canCreate() || ctx.full() || !consent.checked || build.disabled) return;
      var request={kind:kind,length:length,sound:sound,idea:idea.trim()};
      consent.checked=false; build.disabled=true;
      if (ctx.sounds.indexOf(sound)<0) return ctx.fail("Choose a sound first.");
      if (ctx.gameOnly && kind==="book") return ctx.fail("This practice plan supports games only.");
      if (active) {
        if (!active.reviewed) return ctx.fail("Read the full draft before asking for edits.");
        request.previous=writer.manuscript(active.item);
        if (pageIndex!==null) request.pageIndex=pageIndex;
      }
      if (identifiesFamily(request.idea) || !writer.validate(request,ctx.catalog)) {
        return ctx.fail("Describe a fictional world in plain words. Remove names, contact details, links and private information.");
      }
      ctx.mutate("original",request,function (result) {
        var item=result.activity;
        if (result.source!=="ai" || typeof result.draft!=="string" || !result.draft ||
            !item || item.kind!==kind || item.sound!==sound || !writer.read(item,ctx.catalog) ||
            item.steps.length!==length || (active && item.id===active.item.id) ||
            !writer.compile(request,writer.manuscript(item),ctx.catalog,item.id)) {
          ctx.fail("This draft couldn’t be checked. Nothing was shared.");
          return;
        }
        var version={item:item,proof:result.draft,reviewed:false,number:++serial};
        versions.push(version);
        if (versions.length>5) versions.shift();
        adopt(version);
        ctx.render();ctx.focus();
      });
    }
    function send(check) {
      if (!active || !active.proof || !active.reviewed || !check.checked || idea.trim() ||
          turn!==pageCount(active.item)-1 || !ctx.canCreate() || ctx.full()) return;
      var item=active.item;
      ctx.mutate(ctx.imagine?"imaginePublish":"publish",active.proof,function (result) {
        if (!Array.isArray(result.activities) || !result.activities.some(function (entry) { return entry.id===item.id; })) {
          ctx.fail("We couldn’t confirm that it reached this login. Reopen Studio to check this shelf before trying again.");
          return;
        }
        reset();ctx.published(result,item);
      });
    }
    function pageCount(item) {return item.steps.length+(item.fork?item.fork.alternate.length:0);}
    // Run on demand inside this adult dialog only. The analysis sees no
    // login, draft token, profile, recording, or idea. It cannot approve.
    function playtest(parent,item) {
      if (!host.SonaPlaytest) return;
      var book=item.kind==="book", panel=node(parent,"details","source");
      panel.id="originalPlaytest";
      node(panel,"summary","move",book?"Check both story paths":"Test all rounds");
      var output=node(panel,"div","testResult");
      output.setAttribute("role","status");
      panel.ontoggle=function () {
        if (!panel.open || output.childNodes.length) return;
        var brief={kind:item.kind,sound:item.sound,length:item.steps.length,idea:"Test this project."};
        var audit;
        try {audit=host.SonaPlaytest.audit(brief,writer.manuscript(item),ctx.catalog);} catch (_) {}
        if (!audit || !audit.valid) {
          node(output,"p","fine","Automatic checks are unavailable. Try each scene yourself.");
          return;
        }
        var report=audit.summary;
        if (book) {
          node(output,"strong","",report.scenes+" pages across both paths");
          node(output,"p","fine",report.distinctArt+" distinct illustrations. "+
            (audit.book.distinctEndings?"The final lines differ.":"Check the endings for repeated text."));
          if (!audit.book.divergent) node(output,"p","fine","The two paths have similar text. Check that the choice changes the story.");
        } else {
          node(output,"strong","",report.scenes+" rounds tested");
          audit.levels.forEach(function (level) {
            var notes=[], m=level.winningMoves.length;
            if (m) notes.push("One win takes "+m+(m===1?" move.":" moves."));
            if (level.sameGameplayAs) notes.push("Similar rules to round "+level.sameGameplayAs+".");
            if (level.deadEnds || level.softLocks) notes.push("A player can get stuck. Try a different route or revise this round.");
            if (level.overlapPairs.length) notes.push("Check for overlapping controls.");
            if (level.unused.length) notes.push("Check for controls that never activate.");
            if (level.truncated) notes.push("Only some routes were tested.");
            node(output,"p","fine","Round "+level.page+" · "+notes.join(" "));
          });
        }
        node(output,"p","fine","This checks structure only. Review every scene and practice word before sharing.");
      };
    }
    function review(grid,item,onDone) {
      var box=node(grid,"section","review");
      box.classList.add("ss-prototype");
      box.setAttribute("aria-label","Original activity preview");
      box.tabIndex=-1;
      if (!writer.read(item,ctx.catalog)) {
        node(box,"p","empty","We couldn’t verify this activity. Reopen Studio to check it again.");
        return;
      }
      var shelf=!!onDone, n=shelf?0:turn;
      var book=item.kind==="book", fork=item.fork, count=item.steps.length, total=pageCount(item);
      function go(delta) {
        n+=delta;
        if (!shelf) turn=n;
        paint();ctx.focus();
      }
      function paint() {
        var alt=n>=count, i=alt?n-count+2:n, last=n===total-1;
        var step=alt?fork.alternate[i-2]:item.steps[i];
        box.textContent="";
        var head=node(box,"div","originalHeading");
        node(head,"h3","",item.title);
        var location=(book?"Page ":"Turn ")+(i+1)+" of "+count;
        node(head,"p","fine",(shelf || !active.proof?"Family shelf":"Private draft")+" · "+location);
        if (!board(box,step.script,book)) {
          node(box,"p","empty","Couldn’t play this scene. Reopen Studio to check it again.");
          return;
        }
        var copy=node(box,"div","copy");
        if (book && i>1) node(copy,"p","eyebrow",(alt?"Second path · ":"First path · ")+(alt?fork.right:fork.left));
        var line=node(copy,"p","line",step.text);
        line.setAttribute("aria-live","polite");
        if (book && i===1) node(copy,"p","fine","The family can choose “"+fork.left+"” or “"+fork.right+"”. You’ll see both endings.");
        var target=node(copy,"div","targets");
        node(target,"span","fine",item.sound+" sound"+(!book&&ctx.note?" · story word":""));
        node(target,"strong","word",step.emoji+" "+step.word);
        var approvalBox, publish;
        if (!shelf && last) {
          active.reviewed=true;
          refresh();
          if (active.proof) {
            approvalBox=approval(copy,"I reviewed every "+(book?"page and both endings":"turn and its rules")+" for "+ctx.login+".","originalApprove",function () {
              publish.disabled=!approvalBox.checked || !!idea.trim();
            });
          }
        }
        var footer=node(copy,"div","actions");
        button(footer,"Back","secondary",function () { go(-1); },"originalBack").disabled=n===0;
        if (!last) {
          button(footer,book && n===count-1?"Review second path →":book?"Next page →":"Next turn →","primary",function () { go(1); },"originalNext");
        } else if (shelf) {
          button(footer,"Done","primary",onDone);
        } else if (active.proof) {
          publish=button(footer,"Send to "+ctx.login,"primary",function () { send(approvalBox); },"originalPublish");
          publish.disabled=true;
        } else {
          button(footer,"Describe changes","primary",function () { document.getElementById(ctx.imagine?"imagineIdea":"originalIdea").focus(); });
        }
        if (!book && ctx.note) node(copy,"p","fine",ctx.note);
        playtest(copy,item);
        var source=node(copy,"details","source");
        source.id="originalCode";
        node(source,"summary","move",book?"Scene instructions":"View game code");
        node(source,"pre","listing",step.script);
        if (!shelf) {
          node(copy,"p","fine",last ? "Families play for free when their practice settings match." :
              "Review "+(n+1)+" of "+total+" · "+(book?"Read both paths":"Try the game without a microphone")+" before sending.");
          button(copy,"Edit the idea","editLink",function () { document.getElementById(ctx.imagine?"imagineIdea":"originalIdea").focus(); });
        } else if (ctx.canCreate() && !active && !idea.trim() && !ctx.full() &&
                   !(book && ctx.gameOnly) && ctx.sounds.indexOf(item.sound)>=0) {
          button(copy,"Make a new version","secondary",function () {
            adopt({item:item,proof:null,reviewed:last});
            ctx.author();
            document.getElementById(ctx.imagine?"imagineIdea":"originalIdea").focus();
          },"originalRemix");
        }
      }
      paint();
    }
    function starter(grid,input) {
      var card=node(grid,"aside","sketch");
      var scene=node(card,"div","drawing");
      scene.setAttribute("aria-hidden","true");
      var title=node(scene,"span","spark",kind==="book"?"📖":"⚙️");
      title.setAttribute("aria-hidden","true");
      node(scene,"span","accentOne",kind==="book"?"🌙":"🪐");
      node(scene,"span","accentTwo",kind==="book"?"💫":"✨");
      var text=node(card,"div","copy"), book=kind==="book";
      node(text,"h3","",book?"Two endings, one story":"Invent a way to play");
      node(text,"p","intro",book?"Who wants something? What choice could change how the story ends?":"What happens when a player taps, drags or swipes? What changes as they play?");
      var sample=book?"A turtle carries the moon in a hat. Let readers sail to a silent garden or follow a trail of sparks. Give each choice a different ending.":
        "Help a bee light up a floating garden. Tap a flower to open it, drag the bee over to gather sparks, then swipe a cloud up to make a rainbow.";
      node(text,"p","ideaExample",sample);
      var use=button(text,"Use this idea","secondary",function () {
        input.value=sample; input.oninput(); input.focus();
      },"originalExample");
      use.hidden=!!idea;
      node(text,"p","fine","An example to get started. You can invent your own.");
    }
    function draw(grid) {
      grid.classList.add("ss-authoring");
      var left=node(grid,"div","editor");
      var top=node(left,"div","originalTop");
      node(top,"h3","",active?"What should change?":"Create from scratch");
      if (active || idea.trim()) button(top,"Start over","reset",function () {
        if (active && !host.confirm("Clear your private drafts and start over? Shared activities stay on the family shelf.")) return;
        reset();ctx.render();
      },"originalClear");
      if (active) {
        node(left,"p","intro","Describe your edits. The last five drafts stay here until you close Studio. Send each draft within 30 minutes of building it.");
        if (versions.length>1) {
          var versionList=node(left,"div","versions");
          versions.forEach(function (version) {
            var swap=button(versionList,"Draft "+version.number,"hint",function () {
              if (idea.trim() && !host.confirm("Discard these unsent edits and open another draft?")) return;
              adopt(version);ctx.render();ctx.focus();
            });
            swap.setAttribute("aria-pressed",String(version===active));
          });
        }
      } else {
        node(left,"p","intro","Describe your idea. Sona’s AI writes new game rules or a story with two endings for you to review.");
      }
      var choices=node(left,"div","choices");
      var kinds=node(choices,"div","kinds");
      ["game","book"].forEach(function (key) {
        var option=button(kinds,key==="book"?"Book":"Game","kind",function () {
          if (!active && key!==kind) { kind=key; ctx.render(); }
        },key==="book"?"originalBook":"originalGame");
        option.setAttribute("aria-pressed",String(key===kind));
        option.disabled=!!active || (key==="book" && ctx.gameOnly);
      });
      var selector=node(choices,"select","sound");
      selector.setAttribute("aria-label","Practice sound");
      selector.id="originalSound";
      if (!sound) node(selector,"option","","Sound…").value="";
      ctx.sounds.forEach(function (s) {node(selector,"option","",s+" sound").value=s;});
      selector.value=sound;
      selector.disabled=!!active || ctx.sounds.length===1;
      selector.onchange=function () {sound=selector.value;change();};
      if (ctx.gameOnly) node(left,"p","fine","Games can use this plan’s words. Books need a beginning sound and no custom word list.");
      var scope, wrap=node(left,"div","compose");
      var input=node(wrap,"textarea","message");
      input.id="originalIdea";input.className+=" ph-no-capture ph-sensitive ph-no-record";
      input.maxLength=600; input.autocomplete="off";input.spellcheck=false;
      input.value=idea;
      input.setAttribute("aria-label",active?"Changes for the AI":"Your creative idea");
      input.setAttribute("aria-describedby","originalPrivacy");
      input.placeholder=active?(kind==="book"?"Make the second ending funnier…":"Make each round a little trickier…"):
        kind==="book"?"A tiny inventor builds a home for a rain cloud…":"Drag fireflies into jars to light up a town…";
      var settings=node(wrap,"div","originalLength"), size=node(settings,"select","option");
      size.setAttribute("aria-label",kind==="book"?"Pages on each path":"Turns");
      size.id="originalLength";
      [4,6].forEach(function (n) {node(size,"option","",n+(kind==="book"?" pages per path":" turns")).value=String(n);});
      size.value=String(length);size.disabled=!!active;
      size.onchange=function () {length=Number(size.value);change();};
      var counter=node(settings,"span","fine");
      node(left,"p","privacy","Only include fictional details. Leave out real names, logins, health information and anything that could identify a child.").id="originalPrivacy";
      var consent=approval(left,"I’ve checked this idea and agree to send it"+(active?" and the reviewed draft":"")+" to Sona’s AI provider.","originalConsent",update);
      var build=button(left,active?"Build revision":kind==="book"?"Write book":"Build game","primary",function () { ask(consent,build); },"originalBuild");
      var fine=node(left,"p","fine");
      // The preview can move independently of the scene chosen for revision.
      // Use manuscript order, including both endings after the shared pages.
      function chooseScope() {
        var item=active.item, fork=item.fork, count=item.steps.length, example=input.placeholder;
        var field=node(left,"div","field");
        left.insertBefore(field,wrap);
        node(field,"label","","What can change?").htmlFor="originalScope";
        scope=node(field,"select","option");
        scope.id="originalScope";
        scope.className+=" ph-no-capture ph-sensitive ph-no-record";
        node(scope,"option","","Whole project").value="";
        for (var i=0;i<pageCount(item);i++) {
          var label="Round "+(i+1);
          if (fork) {
            var page=i<count?i+1:i-count+3;
            label="Page "+page+" · "+(i<2?"Both paths":i<count?fork.left:fork.right);
          }
          node(scope,"option","",label).value=String(i);
        }
        scope.value=pageIndex===null?"":String(pageIndex);
        var lockNote=node(field,"span","fine",fork?"The title, choices and all other pages stay the same.":
          "The title and all other rounds stay the same.");
        lockNote.id="originalLocks";
        function showScope() {
          lockNote.hidden=pageIndex===null;
          if (lockNote.hidden) scope.removeAttribute("aria-describedby");
          else scope.setAttribute("aria-describedby",lockNote.id);
          input.placeholder=lockNote.hidden?example:fork?"Add a tiny lantern to this page…":"Make the first move easier in this round…";
        }
        showScope();
        scope.onchange=function () {
          pageIndex=scope.selectedIndex===0?null:scope.selectedIndex-1;
          showScope();
          change();
        };
      }
      function update() {
        var needsReview=!!active && !active.reviewed;
        if (active && active.reviewed && !scope) chooseScope();
        consent.disabled=ctx.full() || needsReview;
        build.disabled=consent.disabled || !consent.checked || !sound || idea.trim().length<4;
        fine.textContent=ctx.full()?"This shelf is full. Remove an activity to make room.":needsReview?
          "Check the full draft to unlock revisions.":"Each build or revision uses AI. Playing, reviewing and sharing use no additional AI.";
        counter.textContent=idea.length+" / 600";
      }
      function change() {
        ctx.clear();
        idea=input.value;consent.checked=false;
        var sendButton=document.getElementById("originalPublish"),confirm=document.getElementById("originalApprove");
        if (sendButton) sendButton.disabled=true;
        if (confirm) confirm.checked=false;
        var example=document.getElementById("originalExample");
        if (example) example.hidden=!!idea;
        update();
      }
      input.oninput=change;
      refresh=update;
      update();
      if (active) review(grid,active.item);
      else starter(grid,input);
    }
    return {draw:ctx.imagine?imagineEditor:draw,shelf:review,reset:reset};
  }
  host.SonaOriginalUI={session:session,error:error};
})(window);
