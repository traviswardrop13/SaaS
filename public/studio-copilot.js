/* Sona Studio • weekly planning. Private in-memory drafts, one immutable
 * login reference per row. There is no scheduled job and no homework write.
 * Only an explicit confirmation on one reviewed family can publish. */
(function (host) {
  "use strict";
  var current, view, brief;
  var DAY_LIMIT = 5, SHELF_LIMIT = 8, REQUEST_LIMIT = 240;
  var formats = {world:"Adventure world",book:"Picture book",color:"Coloring album",build:"Build a vehicle",
    trail:"Island trail",race:"Treasure race",match:"Match the pairs",sequence:"Repeat the pattern",find:"Find the treasure"};
  var tones = {adventure:"Adventure",silly:"Silly",calm:"Calm"};
  var lengths = {"4":"Short · 4","6":"Long · 6"};
  var designFields = {hero:"Buddy",mission:"Mission",vehicle:"Vehicle",palette:"Colors",difficulty:"Challenge"};
  var requestTimes = [];
  function has(object,key) { return Object.prototype.hasOwnProperty.call(object,key); }
  function node(parent,tag,style,text) {
    var item=parent.ownerDocument.createElement(tag);
    if (style) item.className="cp-"+style;
    if (text!=null) item.textContent=text;
    parent.appendChild(item);
    return item;
  }
  function button(parent,text,style,action,id) {
    var control=node(parent,"button",style,text);
    if (id) control.id="copilot"+id;
    control.type="button";
    control.onclick=action;
    return control;
  }
  function input(parent,type,placeholder) {
    var field=node(parent,"input","input");
    field.type=type;
    field.autocomplete="off";
    field.spellcheck=false;
    field.className+=" ph-no-capture ph-sensitive ph-no-record";
    if (placeholder) field.placeholder=placeholder;
    return field;
  }
  function select(parent,label,map,value,changed,id) {
    var holder=node(parent,"label","field",label);
    var field=node(holder,"select","select");
    field.setAttribute("aria-label",label);
    if (id) field.id="copilot"+id;
    Object.keys(map).forEach(function (key) { node(field,"option",null,map[key]).value=key; });
    field.value=String(value);
    field.onchange=function () { if (has(map,field.value)) changed(field.value); };
    return field;
  }
  function cap(word) { return word.charAt(0).toUpperCase()+word.slice(1); }
  function families(n) { return n===1?"1 family":n+" families"; }
  function activities(n) { return n===1?"1 activity":n+" activities"; }
  function dateText(date) { return date.toLocaleDateString("en-US",{weekday:"short",month:"short",day:"numeric"}); }
  function offset(date,n) { return new Date(date.getFullYear(),date.getMonth(),date.getDate()+n,12); }
  function iso(date) { return [date.getFullYear(),("0"+(date.getMonth()+1)).slice(-2),("0"+date.getDate()).slice(-2)].join("-"); }
  function activeDays(family) { return family.days.filter(function (d) { return !d.skipped; }); }
  function approved(day) { return day.sent || !!(day.approved && day.activity && day.proof && !day.expired); }
  function pending(family) { return activeDays(family).filter(function (d) { return !d.sent; }); }
  function drafts(family) { return pending(family).filter(function (d) { return !d.activity || d.expired; }); }
  function done(family) { return !!activeDays(family).length && !pending(family).length; }
  function canSend(family) {
    return family.state==="open" && pending(family).length && !family.uncertain && !problem(family) && activeDays(family).every(approved);
  }
  function problem(family) {
    if (family.state!=="open") return family.error || "Check the shelf before creating activities.";
    if (!activeDays(family).length) return "Include at least one day in this plan.";
    if (pending(family).length>family.capacity) return "Only "+family.capacity+" of 8 spaces left. Skip a day or make room in Studio.";
    if (family.days.some(function (d) { return !d.skipped && !d.sent && !d.sound; })) return "Choose a sound to practice.";
    if (family.days.some(function (d) { return !d.skipped && !d.sent && !d.tags.length; })) return "Add a favorite theme for each practice day.";
    return "";
  }
  function remaining() {
    var from=Date.now()-3600000;
    requestTimes=requestTimes.filter(function (t) { return t>from; });
    return Math.max(0,REQUEST_LIMIT-requestTimes.length);
  }
  function makeFamily(raw,catalog,tags) {
    var valid=(raw.sounds || []).filter(function (s) { return typeof s==="string" && has(catalog.words,s); });
    var sounds=raw.locked ? valid : Object.keys(catalog.words);
    var interests=[];
    (raw.interests || []).forEach(function (tag) {
      // Dashboard categories have a broader vocabulary than some themes.
      var match=has(tags,tag) ? tag : {animals:"zoo",building:"construction",food:"pizza"}[tag];
      if (typeof match==="string" && has(tags,match) && interests.indexOf(match)<0) interests.push(match);
    });
    return {
      ref:Object.freeze(raw.cid ? {cid:raw.cid,recipient:raw.recipient} : {inv:raw.inv,recipient:raw.recipient}),user:String(raw.username),
      label:String(raw.label || "Family"),picked:!!(raw.selected && sounds.length),locked:!!raw.locked,
      assigned:!!raw.assigned,customWords:!!raw.customWords,gameOnly:!!(raw.customWords || (raw.assigned && raw.position && ["i","mix"].indexOf(raw.position)<0)),
      due:raw.due,position:raw.position,sounds:sounds,sound:valid[0] || "",tags:interests.slice(0,5),
      state:"unchecked",error:"",capacity:0,days:[],uncertain:false
    };
  }
  function makeDay(family,date,format,index) {
    var tags=family.tags.slice();
    if (tags.length) tags=tags.slice(index%tags.length).concat(tags.slice(0,index%tags.length));
    return {
      date:date,format:family.gameOnly && format==="book"?"match":format,sound:family.sound,tags:tags,
      tone:format==="book"?"calm":"adventure",length:4,engines:[],rules:{},design:{},revision:index,
      activity:null,proof:"",error:"",source:"",sent:false,approved:false,turn:0
    };
  }
  // Every outgoing brief is assembled from approved choices. Never spread a
  // roster row, a parser result, an old draft or an input string into JSON.
  function settings(day,family,catalog,tags) {
    var format=day.format;
    if (!has(formats,format) || (family.gameOnly && format==="book")) return null;
    var inputBrief={
      kind:format==="book"?"book":"game",play:format==="book"?"find":format,
      interests:day.tags.filter(function (t,i) { return typeof t==="string" && has(tags,t) && day.tags.indexOf(t)===i; }).slice(0,5),
      length:day.length===6?6:4,sound:family.sounds.indexOf(day.sound)<0?"":day.sound,
      tone:has(tones,day.tone)?day.tone:"adventure",revision:day.revision%100
    };
    if (view.designed(inputBrief)) inputBrief.design=brief.design(Object.assign({},inputBrief,{design:day.design}),catalog);
    if (format==="world") {
      var engines=view.choices(day.engines,inputBrief.length);
      if (engines.length) inputBrief.engines=engines;
      view.applyRules(inputBrief,day.rules);
    }
    return inputBrief;
  }
  function forget(day) {
    day.approved=day.expired=false;
    day.proof=day.error=day.source="";
    day.activity=null;
    day.turn=0;
    day.revision=(day.revision+1)%100;
  }
  function close() {
    if (!current) return;
    var dialog=current;
    current=null;
    dialog.cleanup();
    if (dialog.open && dialog.close) dialog.close();
    dialog.remove();
  }
  host.addEventListener("pagehide",close);
  function open(roster,adapter) {
    if (!host.SonaStudio || !host.SonaBrief || !Array.isArray(roster)) return;
    view=host.SonaStudio.view;
    brief=host.SonaBrief;
    if (!view) return;
    close();
    host.SonaStudio.close();
    adapter=adapter || {};
    var dialog=current=node(document.body,"dialog","dialog");
    dialog.className+=" ss-dialog noprint ph-no-capture ph-sensitive ph-no-record";
    dialog.id="copilotDialog";
    dialog.setAttribute("data-ph-no-capture","");
    dialog.setAttribute("aria-labelledby","copilotTitle");
    var today=offset(new Date(),0), start=offset(today,(8-today.getDay())%7);
    var template=["world","","book","","color","",""];
    var catalog,art=adapter.art,tags=Object.create(null),all=[],rows=[],family,day;
    var search="",filter="all",batch=null,stopped=false,mode="choose",printing,deadline=0,fallbackTheme="";
    var head=node(dialog,"div","head");
    view.image(head,"echo","echo-wave");
    var identity=node(head,"div","identity");
    node(identity,"span","eyebrow",adapter.request?"Studio · Offline preview":"Sona Studio");
    node(identity,"h2",null,"Weekly Copilot").id="copilotTitle";
    var steps=node(head,"ol","steps");
    steps.setAttribute("aria-label","Weekly planning");
    ["Plan","Create","Review","Send"].forEach(function (label,i) {
      var li=node(steps,"li","step");
      node(li,"span","num",i+1);
      node(li,"span","name",label);
    });
    button(head,"×","close",askClose,"Close").setAttribute("aria-label","Close weekly planner");
    var note=node(dialog,"p","notice");
    note.setAttribute("role","status");
    var error=node(dialog,"p","error");
    error.setAttribute("role","alert");
    var stage=node(dialog,"div","stage");
    var foot=node(dialog,"div","foot");
    dialog.oncancel=function (e) { e.preventDefault(); askClose(); };
    dialog.onclose=function () { if (live()) close(); };
    function live() { return current===dialog; }
    function dirty() { return rows.some(function (f) { return pending(f).some(function (d) { return d.activity; }); }); }
    function askClose() {
      var text=batch?"This stops queued work. A request already in progress may finish. Close and discard private drafts?":
        "Close and discard unsent drafts? Anything already sent stays on its family’s shelf.";
      if (!(dirty() || batch) || host.confirm(text)) close();
    }
    function warnLeave(e) { if (dirty() || batch) { e.preventDefault(); e.returnValue=""; } }
    function warn(text) { note.textContent=""; error.textContent=text; }
    function info(text) { error.textContent=""; note.textContent=text; }
    function resetScreen(screen) {
      mode=screen;
      if (printing) { printing.remove(); printing=null; }
      stage.textContent=foot.textContent=note.textContent=error.textContent="";
      stage.setAttribute("data-mode",mode);
      stage.scrollTop=0;
      var stepIndex={choose:0,plan:1,review:2,send:3}[mode];
      Array.prototype.forEach.call(steps.children,function (li,i) {
        li.removeAttribute("aria-current");
        li.classList.toggle("cp-done",i<stepIndex);
        if (stepIndex===i) li.setAttribute("aria-current","step");
      });
    }
    function focusHeading() {
      var target=stage.querySelector("h3");
      if (target) { target.tabIndex=-1; target.focus({preventScroll:true}); }
    }
    function checkTime() {
      var changed=false;
      rows.forEach(function (f) {
        pending(f).forEach(function (d) {
          if (d.activity && !d.expired && !d.uncertain && Date.now()>=d.expires) {
            d.expired=changed=true;
            d.proof=""; d.approved=false;
            d.error="This draft expired. Rebuild and review it before sending.";
          }
        });
      });
      if (changed && !batch) {
        if (mode==="send") workspace("plan");
        warn("A private draft expired. Rebuild expired days before sending.");
      }
    }
    var timer=setInterval(checkTime,15000);
    host.addEventListener("beforeunload",warnLeave);
    dialog.cleanup=function () {
      stopped=true;
      clearInterval(timer);
      host.removeEventListener("beforeunload",warnLeave);
      if (printing) printing.remove();
      all.forEach(function (f) { f.days=[]; });
      all=rows=[];
      family=day=null;
    };
    if (dialog.showModal) dialog.showModal();
    else dialog.setAttribute("open","");
    function data(name) {
      return fetch("/studio-"+name+".json",{mode:"same-origin",credentials:"omit",redirect:"error",cache:"no-cache"})
        .then(function (r) { if (!r.ok) throw Error(); return r.json(); });
    }
    function startPlanner() {
      resetScreen("choose");
      info("Opening your planner…");
      (adapter.catalog?Promise.resolve(adapter.catalog):data("catalog")).then(function (bundle) {
        if (!live()) return;
        catalog=bundle;
        catalog.interests.forEach(function (t) { tags[t.tag]=t; });
        var users=Object.create(null),refs=Object.create(null);
        all=[];
        roster.forEach(function (raw) {
          if (!raw || !raw.username || !!raw.cid===!!raw.inv) return;
          var key=raw.cid?"kid/"+raw.cid:"invite/"+raw.inv;
          var user=String(raw.username).toLowerCase();
          if (users[user] || refs[key]) return;
          users[user]=refs[key]=true;
          all.push(makeFamily(raw,catalog,tags));
        });
        choose();
      }).catch(function () {
        if (!live()) return;
        warn("The theme library couldn’t load. Check your connection and try again.");
        button(foot,"Retry","primary",startPlanner);
      });
    }
    if (!art && !adapter.request) data("art").then(function (data) { if (live()) art=data; }).catch(function () {});
    function choose() {
      resetScreen("choose");
      var grid=node(stage,"div","chooser");
      var panel=node(grid,"div","roster");
      node(panel,"h3",null,"Who’s practicing?");
      node(panel,"p","muted","Families with a login can play for free. Creating a plan needs a clinician Studio subscription.");
      var tools=node(panel,"div","tools");
      var query=input(tools,"search","Find a family, sound or theme");
      query.setAttribute("aria-label","Search eligible logins");
      query.id="copilotSearch";
      query.value=search;
      query.oninput=function () { search=query.value.slice(0,120); fillList(); };
      var count=node(panel,"div","line");
      var showing=node(count,"span","muted");
      button(count,"Select visible","link",function () { matches().forEach(function (f) { if (f.sounds.length) f.picked=true; }); fillList(); },"All");
      button(count,"Clear all","link",function () { all.forEach(function (f) { f.picked=false; }); fallbackTheme=defaultTheme.value=""; fillList(); },"None");
      var list=node(panel,"div","list");
      list.setAttribute("aria-label","Available families");
      list.setAttribute("role","group");
      var schedule=node(grid,"aside","calendar");
      node(schedule,"div","eyebrow","Practice dates");
      node(schedule,"h3",null,"Set the rhythm");
      var week=node(schedule,"label","field","Week starting");
      var from=input(week,"date");
      from.id="copilotStart";
      from.min=iso(today); from.value=iso(start || today);
      from.onchange=function () {
        start=from.value && from.validity.valid ? new Date(from.value+"T12:00:00") : null;
        if (start && !isFinite(start.getTime())) start=null;
        calendar(); summary();
      };
      var shortcuts=node(schedule,"div","shortcuts");
      [[1,["world"]],[3,["world","","book","","color"]],[5,["world","match","book","color","world"]]].forEach(function (preset) {
        button(shortcuts,preset[0]+" day"+(preset[0]===1?"":"s"),"preset",function () {
          template=preset[1].slice();
          while (template.length<7) template.push("");
          calendar(); summary();
        });
      });
      var slots=node(schedule,"div","dates");
      var fallback={"":"Choose individually"};
      Object.keys(tags).sort().forEach(function (tag) { fallback[tag]=cap(tag); });
      var defaultTheme=select(schedule,"For families without a theme",fallback,fallbackTheme,function (tag) {
        fallbackTheme=tag;
      },"Fallback");
      node(schedule,"p","muted","Dates appear on the printout. Sending adds all approved days to the shelf immediately. Existing homework stays in place.");
      var chosen=node(foot,"div","footerText");
      var submit=button(foot,"Check shelves →","primary",checkShelves,"Check");
      function matches() {
        var q=search.trim().toLowerCase();
        return all.filter(function (f) {
          return !q || [f.label,f.user,f.sound,f.tags.join(" "),f.ref.inv?"pending":"linked"].join(" ").toLowerCase().indexOf(q)>=0;
        });
      }
      function fillList() {
        var results=matches();
        list.textContent="";
        showing.textContent=results.length+" of "+all.length+" logins";
        if (!results.length) node(list,"p","muted","No matching families.");
        results.forEach(function (f) {
          var label=node(list,"label","choice");
          var box=input(label,"checkbox");
          box.checked=f.picked; box.disabled=!f.sounds.length;
          box.className="cp-pick";
          var description=node(label,"div","grow");
          node(description,"strong",null,f.label);
          node(description,"div","muted",f.user+(f.ref.inv?" · Pending":"")+(f.tags.length?" · "+f.tags.join(", "):""));
          node(label,"span","tag",!f.sounds.length?"Unavailable":f.locked?f.sounds.join(" · "):f.sound || "Choose sound");
          box.onchange=function () { f.picked=box.checked && !!f.sounds.length; summary(); };
        });
        summary();
      }
      function calendar() {
        slots.textContent="";
        var choices=Object.assign({"":"Rest day"},formats);
        template.forEach(function (value,i) {
          var field=select(slots,start?dateText(offset(start,i)):"Day "+(i+1),choices,value,function (newFormat) {
            template[i]=newFormat;
            field.parentNode.classList.toggle("cp-rest",!newFormat);
            summary();
          },"Date"+i);
          field.parentNode.classList.toggle("cp-rest",!value);
        });
      }
      function summary() {
        var selected=all.filter(function (f) { return f.picked; });
        defaultTheme.parentNode.hidden=!selected.some(function (f) { return !f.tags.length; });
        var days=template.filter(Boolean).length;
        var volume=selected.length*days;
        var hint="",blocked=true;
        if (!start || !from.value || !from.validity.valid) hint="Choose today or a later date.";
        else if (!days || days>DAY_LIMIT) hint="Choose one to five practice days.";
        else if (!selected.length) hint="Select one or more families.";
        else if (!adapter.request && selected.length>remaining()) hint="Check fewer shelves or wait before trying again.";
        else if (!adapter.request && selected.length+volume*2>remaining()) hint="Plan fewer days or select fewer families to leave room for sending.";
        blocked=!!hint;
        if (!hint && template.indexOf("book")>=0 && selected.some(function (f) { return f.gameOnly; })) {
          hint="Matching games replace books for plans with custom lists or middle and final sounds.";
        }
        submit.disabled=blocked;
        chosen.textContent="";
        node(chosen,"strong",null,families(selected.length)+" · "+activities(volume));
        node(chosen,"div","muted",hint || "Check access and shelf space. No activities will be sent.");
      }
      fillList();
      calendar();
      focusHeading();
    }
    function request(f,action,fields) {
      if (!live() || (!adapter.request && (!remaining() || Date.now()<deadline))) {
        return Promise.resolve({ok:false,status:429});
      }
      var payload=Object.assign({action:action},f.ref);
      if (action==="create") payload.brief=fields;
      if (action==="publish") payload.draft=fields;
      if (!adapter.request) requestTimes.push(Date.now());
      return Promise.resolve().then(function () {
        if (!live()) return null;
        return (adapter.request || view.post)(payload);
      }).then(function (result) {
        if (result && result.status===429) { deadline=Date.now()+60000; stopped=true; }
        if (result && (result.status===401 || result.status===402 || result.status===403)) stopped=true;
        return result || {ok:false};
      }).catch(function () { return {ok:false}; });
    }
    function failure(r,fallback) {
      if (r.status===429) return "Studio reached its request limit. Wait before trying again.";
      if (r.status===401) return "Sign in again before continuing.";
      if (r.status===402 || r.status===403) return "Studio creation isn’t available on this account.";
      if (r.status===404) return "This login is unavailable. Reopen your caseload to check access.";
      return r.error || fallback;
    }
    function loadShelf(f) {
      return request(f,"list").then(function (r) {
        if (!live()) return;
        if (!r.ok || !Array.isArray(r.activities)) {
          f.state="error"; f.error=failure(r,"Couldn’t check this shelf. Try again.");
          return;
        }
        f.capacity=Math.max(0,SHELF_LIMIT-r.activities.length);
        f.state=r.canCreate===true?"open":"locked";
        f.error=f.state==="locked"?"Creating activities requires a clinician Studio plan. Shared activities stay free to play.":"";
        if (f.uncertain) {
          f.days.forEach(function (d) {
            if (!d.uncertain) return;
            if (r.activities.some(function (a) { return a.id===d.activity.id; })) markSent(d);
            else { d.uncertain=false; d.error="Not on the shelf. Check the plan and confirm again to retry."; }
          });
          f.uncertain=false;
        }
      });
    }
    // Two in-flight families at most. A shelf is never mutated concurrently
    // with itself. Stopping prevents all queued and subsequent requests.
    function run(list,title,work,finish,parallel) {
      if (batch || !list.length || !live()) return;
      batch=title; stopped=false;
      stage.textContent=foot.textContent=error.textContent=note.textContent="";
      var center=node(stage,"div","batch");
      view.image(center,"echo","echo-think");
      node(center,"h3",null,title);
      var status=node(center,"p","muted");
      status.setAttribute("role","status");
      var bar=node(center,"progress","progress");
      bar.max=list.length;
      bar.setAttribute("aria-label",title);
      var completed=0,next=0;
      var pause=button(foot,"Stop after current","secondary",function () {
        stopped=true; pause.disabled=true;
        info("Finishing the current requests…");
      },"Stop");
      function progress() {
        bar.value=completed;
        status.textContent=completed+" of "+list.length+" complete";
      }
      function worker() {
        if (stopped || !live() || next===list.length) return Promise.resolve();
        var item=list[next++];
        return work(item).then(function () {
          if (!live()) return;
          completed++; progress();
          return worker();
        });
      }
      progress(); focusHeading();
      var workers=[worker()];
      if (parallel) workers.push(worker());
      Promise.all(workers).then(function () {
        if (!live()) return;
        batch=null; finish(stopped);
      }).catch(function () {
        if (!live()) return;
        stopped=true; batch=null;
        finish(true);
        warn("Couldn’t finish the batch. Check each family’s status before continuing.");
      });
    }
    function checkShelves() {
      if (batch || !start) return;
      rows=all.filter(function (f) { return f.picked; });
      rows.forEach(function (f) {
        f.days=[];
        f.state="unchecked"; f.error="";
        template.forEach(function (format,i) {
          if (!format) return;
          var d=makeDay(f,offset(start,i),format,f.days.length);
          if (!d.tags.length && has(tags,fallbackTheme)) d.tags=[fallbackTheme];
          f.days.push(d);
        });
      });
      family=rows[0]; day=family.days[0];
      filter="all";
      run(rows,"Checking family shelves",loadShelf,function (paused) {
        family=rows.filter(function (f) { return f.state==="open"; })[0] || rows[0];
        day=family.days[0];
        workspace("plan");
        if (paused) warn("Shelf checks paused. Check the remaining families before creating.");
      },true);
    }
    function retryChecks(onlyOne) {
      var retry=onlyOne?[family]:rows.filter(function (f) { return f.state!=="open" || f.uncertain; });
      run(retry,"Checking family shelves",loadShelf,function () { checkTime(); workspace("plan"); },true);
    }
    function dayState(d) {
      return d.sent?"Sent":d.uncertain?"Check shelf":d.skipped?"Skipped":d.expired?"Expired":d.error?"Retry":
        approved(d)?"Approved":d.activity?"Review":"Planned";
    }
    function state(f) {
      if (done(f)) return "Sent";
      if (f.uncertain) return "Check shelf";
      if (f.state==="locked") return "Studio needed";
      if (problem(f)) return "Needs setup";
      if (pending(f).some(function (d) { return d.error; })) return "Retry";
      if (canSend(f)) return "Ready to send";
      var count=pending(f).filter(function (d) { return !!d.activity && !approved(d); }).length;
      return count?"Review "+count:"Ready to create";
    }
    function chooseRow(f) {
      if (!confirmChanges()) {
        var menu=stage.querySelector("#copilotMobile");
        if (menu) menu.value=String(rows.indexOf(family));
        return;
      }
      family=f;
      day=pending(f).filter(function (d) { return !approved(d); })[0] || activeDays(f)[0] || f.days[0];
      workspace(day.activity && !day.expired && !day.sent && !f.uncertain ? "review" : "plan");
    }
    function rosterPanel(grid) {
      var rail=node(grid,"aside","rail");
      var filters={all:"All families",setup:"Needs attention",create:"Ready to create",review:"Needs review",approved:"Ready to send",sent:"Sent"};
      function matches(f) {
        if (filter==="setup") return f.uncertain || !!problem(f) || pending(f).some(function (d) { return d.error; });
        if (filter==="create") return !problem(f) && !!drafts(f).length;
        if (filter==="review") return pending(f).some(function (d) { return d.activity && !approved(d); });
        if (filter==="approved") return canSend(f);
        return filter==="sent"?done(f):true;
      }
      var selector=select(rail,families(rows.length),filters,filter,function (val) { filter=val; refresh(); },"Filter");
      var list=node(rail,"div","families");
      function refresh() {
        list.textContent="";
        var filtered=rows.filter(matches);
        if (!filtered.length) node(list,"p","muted","No families in this view.");
        filtered.forEach(function (f) {
          var b=button(list,"","family",function () { chooseRow(f); });
          b.setAttribute("aria-pressed",String(f===family));
          var identity=node(b,"div","grow");
          node(identity,"strong",null,f.label);
          node(identity,"div","muted",f.user);
          var stateLabel=node(identity,"span","familyState",state(f));
          if (canSend(f) || done(f)) stateLabel.className+=" cp-success";
          else if (problem(f) || f.uncertain) stateLabel.className+=" cp-trouble";
          var dots=node(b,"div","dots");
          activeDays(f).forEach(function (d) {
            var dot=node(dots,"span","dot");
            dot.setAttribute("data-status",d.sent?"sent":approved(d)?"approved":d.error?"retry":d.activity?"review":"planned");
          });
          if (f===family) list.scrollTop=Math.max(0,b.offsetTop-list.offsetTop-80);
        });
      }
      refresh();
      var menu={"":"Switch family…"};
      rows.forEach(function (f,i) { menu[String(i)]=f.label+" · "+f.user+" · "+state(f); });
      select(rail,"Current family",menu,rows.indexOf(family),function (i) { if (i!=="") chooseRow(rows[+i]); },"Mobile").parentNode.className+=" cp-mobile";
      selector.parentNode.className+=" cp-desktop";
    }
    function workspace(screen) {
      if (batch || !live()) return;
      resetScreen(screen);
      var grid=node(stage,"div","workspace");
      rosterPanel(grid);
      var panel=node(grid,"div","work");
      var heading=node(panel,"div","line");
      var who=node(heading,"div","grow");
      node(who,"h3",null,family.label);
      node(who,"div","muted",family.user+(family.ref.inv?" · Pending":" · Linked")+
        (family.state==="open"?" · "+family.capacity+" free shelf spaces":""));
      if (activeDays(family).length && activeDays(family).every(approved) && !family.uncertain && family.state==="open") {
        button(heading,"Print plan","secondary",printPlan,"Print");
      }
      if (family.state!=="open" || family.uncertain) {
        var caution=node(panel,"div","warning");
        node(caution,"p",null,family.uncertain ? "Delivery couldn’t be confirmed. Check the shelf before trying again." : problem(family));
        button(caution,"Check this shelf","secondary",function () { retryChecks(true); },"Retry");
        actions();
        focusHeading(); return;
      }
      if (screen==="send") { confirmation(panel); focusHeading(); return; }
      if (family.due && iso(family.days[family.days.length-1].date)>family.due) {
        node(panel,"p","warning","This week extends past the current homework due date. Check the practice plan before sharing.");
      }
      var tabs=node(panel,"div","tabs");
      tabs.setAttribute("role","group");
      tabs.setAttribute("aria-label","Daily activities");
      family.days.forEach(function (d,i) {
        var pick=button(tabs,"","day",function () {
          if (!confirmChanges()) return;
          day=d; workspace(d.activity && !d.expired ? "review":"plan");
        },"Day"+i);
        pick.setAttribute("aria-pressed",String(day===d));
        node(pick,"small",null,dateText(d.date));
        node(pick,"strong",null,formats[d.format]);
        node(pick,"span","familyState",dayState(d));
      });
      if (day.error) node(panel,"p","warning",day.error);
      if (screen==="review" && day.activity) { review(panel); return; }
      else if (day.sent || done(family) && !day.skipped) sent(panel);
      else editor(panel);
      actions();
      focusHeading();
    }
    function confirmChanges() {
      var text=stage.querySelector("#copilotMessage");
      return !text || !text.value.trim() || host.confirm("Leave without applying this idea?");
    }
    function change(changeFn,whole) {
      if (batch || family.uncertain || day.sent) return false;
      var focusId=document.activeElement && document.activeElement.id;
      var scrollY=stage.scrollTop;
      var details=stage.querySelector(".cp-custom");
      if (details) day.open=details.open;
      var targets=whole ? pending(family) : [day];
      var snapshots=targets.map(function (d) { return JSON.stringify(settings(d,family,catalog,tags)); });
      if (!confirmChanges() || (targets.some(function (d) { return d.activity; }) &&
        !host.confirm("Changing a draft clears its review. Rebuild the changed days before sending?"))) {
        var draftText=stage.querySelector("#copilotMessage");
        var restored=draftText && draftText.value;
        workspace("plan");
        stage.scrollTop=scrollY;
        var message=stage.querySelector("#copilotMessage");
        if (message && restored) { message.value=restored; message.oninput(); message.focus(); }
        return false;
      }
      targets.forEach(function (d,i) {
        changeFn(d);
        if (snapshots[i]!==JSON.stringify(settings(d,family,catalog,tags))) forget(d);
      });
      workspace("plan");
      stage.scrollTop=scrollY;
      var replacement=focusId && document.getElementById(focusId);
      if (replacement && !replacement.disabled) replacement.focus({preventScroll:true});
      return true;
    }
    function editor(panel) {
      var issue=problem(family);
      var line=node(panel,"div","line");
      if (issue) node(line,"div","warning",issue);
      if (!issue && !day.skipped) node(line,"div","muted",day.activity?"Changing a day resets its review.":"Personalize "+dateText(day.date)+" or reuse this theme for the week.");
      var toggle=button(line,day.skipped?"Restore day":"Skip day","link",function () {
        if (!confirmChanges() || (day.activity && !host.confirm("Discard this private draft and skip the day?"))) return;
        if (!day.skipped && activeDays(family).length<2) return;
        day.skipped=!day.skipped;
        forget(day); workspace("plan");
      },"Skip");
      toggle.disabled=!day.skipped && activeDays(family).length<2;
      if (day.skipped) return;
      var fields=node(panel,"div","form");
      var choices={"":"Choose sound"};
      family.sounds.forEach(function (sound) { choices[sound]=sound+" sound"; });
      var sound=select(fields,family.locked?"Assigned sound":"Target sound",choices,day.sound,function (s) {
        change(function (d) { d.sound=s; });
      },"Sound");
      sound.disabled=family.sounds.length===1;
      var modes=Object.assign({},formats);
      if (family.gameOnly) delete modes.book;
      select(fields,"Activity",modes,day.format,function (format) { change(function (d) { d.format=format; }); },"Format");
      select(fields,"Mood",tones,day.tone,function (tone) { change(function (d) { d.tone=tone; }); },"Tone");
      select(fields,"Length",lengths,day.length,function (n) { change(function (d) {
        d.length=+n; d.engines=d.engines.slice(0,+n);
      }); },"Length");
      if (family.gameOnly) node(panel,"div","muted","Games follow this family’s current plan. Books need initial sounds and no custom list.");
      var duo=node(panel,"div","duo");
      var theme=node(duo,"div","theme");
      node(theme,"strong",null,"What do they love?");
      var idea=node(theme,"textarea","input");
      idea.id="copilotMessage";
      idea.setAttribute("aria-label","Describe this day’s activity");
      idea.setAttribute("aria-describedby","copilotPrivacy");
      idea.autocomplete="off"; idea.spellcheck=false; idea.maxLength=400;
      idea.className+=" ph-no-capture ph-sensitive ph-no-record";
      idea.placeholder="A silly space rescue with dinosaurs and a team of robots…";
      var hint=node(theme,"p","muted","Your words stay here. Only matching themes and settings go to the creator.");
      hint.id="copilotPrivacy";
      var parse=button(theme,"Apply idea","secondary",applyIdea,"Apply");
      var tagsBox=node(theme,"div","tags");
      parse.disabled=true;
      idea.oninput=function () {
        parse.disabled=!idea.value.trim();
        dialog.querySelectorAll("[data-build], #copilotConfirm, #copilotPrint").forEach(function (control) {
          control.disabled=!!idea.value.trim() || (control.dataset.requests && !adapter.request && +control.dataset.requests>remaining());
        });
      };
      idea.onkeydown=function (e) {
        if (e.key==="Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); applyIdea(); }
      };
      function applyIdea() {
        if (!idea.value.trim()) return;
        var previous=settings(day,family,catalog,tags);
        var pick=brief.parse(idea.value,previous,catalog,previous);
        var wanted=pick.kind==="book"?"book":pick.play;
        var restricted=family.sounds.indexOf(pick.sound)<0 || (family.gameOnly && wanted==="book");
        var rawIdea=idea.value;
        idea.value="";
        var applied=change(function (d) {
          d.tags=pick.interests.filter(function (name) { return has(tags,name); }).slice(0,5);
          if (family.sounds.indexOf(pick.sound)>=0) d.sound=pick.sound;
          if (has(modes,wanted)) d.format=wanted;
          d.tone=pick.tone; d.length=pick.length;
          d.design=pick.design || {};
          d.engines=view.choices(pick.engines,pick.length);
          d.rules=pick.rules || {};
        });
        if (!applied) {
          var restore=stage.querySelector("#copilotMessage");
          if (restore) { restore.value=rawIdea; restore.oninput(); restore.focus(); }
          return;
        }
        if (restricted) info("Kept the activity within this family’s current practice settings.");
        else if (JSON.stringify(previous)===JSON.stringify(settings(day,family,catalog,tags))) {
          info("No changes matched. Try a favorite theme or choose a game below.");
        }
      }
      day.tags.forEach(function (tag) {
        button(tagsBox,cap(tag)+" ×","chip",function () {
          change(function (d) { d.tags=d.tags.filter(function (key) { return key!==tag; }); });
        }).setAttribute("aria-label","Remove theme "+tag);
      });
      var allTags={"":"Choose a favorite…"};
      Object.keys(tags).sort().forEach(function (t) { if (day.tags.indexOf(t)<0) allTags[t]=cap(t); });
      if (day.tags.length<5) select(theme,"Add theme",allTags,"",function (name) {
        if (name) change(function (d) { d.tags=d.tags.concat(name); });
      },"Theme");
      if (pending(family).length>1 && day.tags.length && day.sound) {
        button(theme,"Use sound & themes all week","link",function () {
          change(function (d) { d.sound=day.sound; d.tags=day.tags.slice(); },true);
        },"ApplyWeek");
      }
      var cover=node(duo,"div","cover");
      var b=settings(day,family,catalog,tags);
      var main=tags[b.interests[0]] || {world:"sky",buddy:"fox"};
      var buddy=b.design && b.design.hero!=="auto"?b.design.hero:main.buddy;
      var artBox=view.scene(cover,{world:main.world,buddy:buddy},main.item);
      if (b.design) view.draw(artBox,art,view.sample(b,catalog),0);
      var summary=node(cover,"div","coverCopy");
      node(summary,"div","eyebrow",dateText(day.date)+" · "+(day.sound || "Pick sound"));
      node(summary,"strong",null,formats[day.format]);
      if (day.format==="world") {
        var route=brief.route(view.sample(b,catalog));
        if (route && brief.engineNames) node(summary,"p","muted",route.map(function (id) { return brief.engineNames[id]; }).join(" → "));
      } else node(summary,"p","muted",b.length+(b.kind==="book"?" illustrated pages":" turns")+" · "+tones[b.tone]);
      if (b.design) {
        var tune=node(panel,"details","custom");
        tune.open=!!day.open;
        tune.ontoggle=function () { if (tune.isConnected) day.open=tune.open; };
        node(tune,"summary","summary",day.format==="world"?"Choose games, buddy & colors":"Choose buddy, colors & difficulty");
        var design=node(tune,"div","form");
        Object.keys(designFields).forEach(function (key) {
          select(design,designFields[key],view.options[key],b.design[key],function (value) {
            change(function (d) { d.design[key]=value; });
          },"Design"+cap(key));
        });
        if (day.format==="world") view.routeFields(node(tune,"div","stops"),day.length,day.engines,function (engines) {
          change(function (d) { d.engines=engines; });
        },"copilotEngine");
        if (day.format==="world") view.ruleFields(node(tune,"div","stops"),b,function (key,value) {
          change(function (d) { d.rules[key]=value; });
        },"copilotRule");
        button(tune,"Reset to theme","link",function () { change(function (d) { d.design={}; d.engines=[]; d.rules={}; }); });
      }
      var controls=node(panel,"div","line");
      if (day.activity && !day.expired) button(controls,"Back to review","secondary",function () { workspace("review"); },"Return");
      if (b.sound && b.interests.length && family.capacity && pending(family).length<=family.capacity) {
        var create=button(controls,day.activity?"Rebuild this day":"Create this day","secondary",function () {
          if (!confirmChanges() || (day.activity && !day.expired && !host.confirm("Replace this private draft?"))) return;
          forget(day); generate([family],true);
        },"CreateDay");
        create.setAttribute("data-build","");
      }
      if (!problem(family) && drafts(family).length>1 && rows.length>1) {
        var oneWeek=button(controls,"Create only for "+family.user,"secondary",function () {
          if (confirmChanges()) generate([family],false);
        },"CreateWeek");
        oneWeek.setAttribute("data-build","");
      }
    }
    function summaryLabel() {
      var approvedCount=0,total=0,sentCount=0;
      rows.forEach(function (f) {
        activeDays(f).forEach(function (d) {
          total++;
          if (d.sent) sentCount++;
          else if (approved(d)) approvedCount++;
        });
      });
      return approvedCount+" approved · "+sentCount+" of "+total+" sent";
    }
    function actions() {
      var left=node(foot,"div","footerText");
      node(left,"strong",null,summaryLabel());
      var canBuild=rows.filter(function (f) { return !f.uncertain && !problem(f) && drafts(f).length; });
      var unchecked=rows.filter(function (f) { return f.state==="error" || f.state==="unchecked" || f.uncertain; });
      var count=canBuild.reduce(function (n,f) { return n+drafts(f).length; },0);
      if (!rows.some(function (f) { return f.days.some(function (d) { return d.sent || d.uncertain; }); })) {
        button(left,"Change families or dates","link",function () {
          if (!host.confirm("Clear this week’s edits and unsent drafts to change the schedule?")) return;
          rows.forEach(function (f) { f.days=[]; });
          rows=[]; fallbackTheme=""; choose();
        },"Change");
      }
      if (unchecked.length) button(foot,"Check remaining · "+unchecked.length,"secondary",function () {
        if (confirmChanges()) retryChecks(false);
      },"Resume");
      if (canSend(family)) {
        button(foot,"Check & send →","primary",function () {
          if (!confirmChanges()) return;
          checkTime(); if (canSend(family)) workspace("send");
        },"Confirm");
      } else if (mode!=="review" && count) {
        node(left,"div","muted",families(canBuild.length)+" ready for private drafts. "+(rows.length-canBuild.length ?
          families(rows.length-canBuild.length)+" excluded from this batch." : "Review before sending."));
        if (canBuild.length>5) {
          var firstBatch=button(foot,"First 5 families","secondary",function () {
            if (confirmChanges()) generate(canBuild.slice(0,5),false);
          },"SmallBatch");
          firstBatch.setAttribute("data-build","");
          firstBatch.title="Create a smaller group to review within 30 minutes";
        }
        var create=button(foot,"Create "+count+(count===1?" draft":" drafts"),"primary",function () {
          if (confirmChanges()) generate(canBuild,false);
        },"Build");
        create.setAttribute("data-build","");
        create.dataset.requests=count;
        create.title="Create private drafts for "+families(canBuild.length);
        if (!adapter.request && count>remaining()) create.disabled=true;
      } else if (mode!=="review") {
        var waiting=nextFamily();
        if (waiting) button(foot,"Next family →","primary",function () { chooseRow(waiting); },"NextFamily");
      }
    }
    function generate(ready,single) {
      var list=[];
      if (batch) return;
      ready.forEach(function (f) {
        if (f.uncertain || f.state!=="open" || pending(f).length>f.capacity) return;
        (single?[day]:drafts(f)).forEach(function (d) {
          var b=settings(d,f,catalog,tags);
          if (!d.sent && !d.skipped && b && b.sound && b.interests.length) list.push({family:f,day:d,brief:b});
        });
      });
      if (!list.length) { warn("Choose a sound and at least one theme first."); return; }
      var errors=0, guided=0,ai=0,first;
      run(list,"Creating private drafts",function (item) {
        var d=item.day,f=item.family;
        if (f.state!=="open") { errors++; return Promise.resolve(); }
        var requested=Date.now();
        return request(f,"create",item.brief).then(function (r) {
          if (!live()) return;
          if (!r.ok || !view.validDraft(item.brief,r)) {
            errors++;
            d.error=r.ok?"The draft didn’t match this day. Create it again.":failure(r,"Couldn’t create this draft. Try again.");
            if (!r.ok && [401,402,403,404,409].indexOf(r.status)>=0) { f.state="error"; f.error=d.error; }
            return;
          }
          var repeated=rows.some(function (other) {
            return other.days.some(function (prior) { return prior.activity && (prior.activity.id===r.activity.id || prior.proof===r.draft); });
          });
          if (repeated) { d.error="That draft was already used. Create it again."; errors++; return; }
          if (!first) first=item;
          d.activity=r.activity;
          d.proof=r.draft;
          d.source=r.source==="ai"?"AI draft":"Guided draft";
          d.turn=0;
          d.approved=d.expired=false;
          d.expires=requested+30*60*1000;
          d.error="";
          if (r.source==="ai") ai++; else guided++;
        });
      },function (paused) {
        checkTime();
        if (first) { family=first.family; day=first.day; }
        workspace(first && !day.expired?"review":"plan");
        var text=ai+" AI · "+guided+" guided · "+errors+" to retry. ";
        if (paused) warn(text+"Creation paused. Return to the planner to continue.");
        else if (errors) warn(text+"Check each flagged day. Successful drafts are still private.");
        else info(text+"Drafts are private for 30 minutes. Review each day before sending.");
      },true);
    }
    function review(panel) {
      var controls=node(panel,"div","line");
      node(controls,"strong",null,"Review "+dateText(day.date)+" · "+(day.turn+1)+" of "+view.pageCount(day.activity));
      if (!day.sent) button(controls,"Edit day","link",function () { workspace("plan"); },"Edit");
      var box=node(panel,"article","preview");
      box.className+=" ss-review";
      var text=view.preview(box,day.activity,day.turn,art,family,day.sent?"Sent":day.source);
      var summary=node(foot,"div","footerText");
      node(summary,"strong",null,family.user+" · "+dateText(day.date));
      node(summary,"div","muted",summaryLabel());
      var actions=node(foot,"div","reviewButtons");
      function move(event,delta) {
        day.turn+=delta;
        workspace("review");
        // Keyboard review can proceed one page at a time. Deliberately
        // stop at approval so a held Enter key cannot approve the day.
        var target=dialog.querySelector(delta===1?"#copilotNext":"#copilotPrevious");
        if (target && !event.detail) target.focus({preventScroll:true});
      }
      if (day.turn>0) button(actions,"Back","secondary",function (e) { move(e,-1); },"Previous");
      if (!text.last) button(actions,text.next,"primary",function (e) { move(e,1); },"Next");
      else if (!day.sent && !approved(day)) {
        button(actions,"Approve this day","primary",function () {
          checkTime();
          if (!day.proof || day.expired || family.uncertain) { workspace("plan"); return; }
          day.approved=true;
          var next=pending(family).filter(function (d) { return !approved(d) && d.activity && !d.expired; })[0] ||
            pending(family).filter(function (d) { return !approved(d); })[0];
          if (next) { day=next; workspace(day.activity && !day.expired?"review":"plan"); }
          else { workspace("plan"); info("Every day for "+family.user+" is approved. Review delivery details when ready."); }
        },"Approve");
      } else button(actions,"Back to plan","secondary",function () { workspace("plan"); });
      if (approved(day) && !day.sent) button(text.copy,"Undo approval","link",function () {
        day.approved=false;
        workspace("review");
      },"Undo");
      if (!day.sent) node(text.copy,"p","muted",day.activity.fork?
        "Check both endings. Approval saves your review here. Nothing is sent yet.":
        "Check the story and practice settings. Approval keeps this draft private.");
      box.tabIndex=-1;
      box.focus({preventScroll:true});
      requestAnimationFrame(function () {
        if (!live() || !box.isConnected) return;
        var preview=box.getBoundingClientRect(), frame=stage.getBoundingClientRect();
        if (preview.bottom>frame.bottom) stage.scrollTop+=Math.min(preview.top-frame.top-12,preview.bottom-frame.bottom+12);
      });
    }
    function confirmation(panel) {
      if (!canSend(family)) { workspace("plan"); return; }
      node(panel,"h4",null,"Send to "+family.user+" now?");
      node(panel,"p","muted","Sending adds every approved day now. The family plays for free when the sound and words match their current practice settings. Print the schedule for practice dates.");
      activeDays(family).forEach(function (d) {
        var line=node(panel,"div","approved");
        view.image(line,"thumb","buddy-"+(/^[a-z]+$/.test(d.activity.buddy)?d.activity.buddy:"fox")+"-rest");
        var caption=node(line,"div","grow");
        node(caption,"strong",null,d.activity.title);
        node(caption,"p","muted",dateText(d.date)+" · "+d.sound+" sound · "+formats[d.format]+" · "+(d.sent?"Sent":d.source));
        button(line,"Preview","link",function () { day=d; day.turn=0; workspace("review"); });
      });
      var confirm=node(panel,"label","ack");
      var check=input(confirm,"checkbox");
      check.id="copilotReady";
      node(confirm,"span",null,"I reviewed these activities and checked the family login.");
      button(foot,"Back to plan","secondary",function () { workspace("plan"); },"Cancel");
      var send=button(foot,"Send "+activities(pending(family).length)+" to "+family.user,"primary",function () {
        checkTime();
        if (check.checked && canSend(family)) publish();
      },"Send");
      send.disabled=true;
      check.onchange=function () { send.disabled=!check.checked; };
    }
    function markSent(d) {
      d.sent=true; d.proof=""; d.error=""; d.uncertain=false;
    }
    function publish() {
      if (batch || mode!=="send" || !canSend(family)) return;
      var f=family;
      // The shelf prepends. Work backwards so the first practice day lands
      // first. A partial response stops this family until rechecked.
      run(pending(f).reverse(),"Sending to "+f.user,function (d) {
        if (!live() || !approved(d) || d.sent || d.expired || Date.now()>=d.expires) {
          stopped=true; checkTime(); return Promise.resolve();
        }
        return request(f,"publish",d.proof).then(function (r) {
          if (!live()) return;
          if (r.ok && Array.isArray(r.activities) && r.activities.some(function (a) { return a.id===d.activity.id; })) {
            markSent(d); f.capacity=Math.max(0,SHELF_LIMIT-r.activities.length);
            return;
          }
          stopped=true;
          d.error=failure(r,"Couldn’t confirm delivery. Recheck this shelf.");
          if (r.status===400) { d.expired=true; d.proof=""; d.approved=false; }
          else f.uncertain=d.uncertain=true;
        });
      },function () {
        var next=pending(f).filter(function (d) { return !!d.error; })[0] || pending(f)[0];
        day=next || activeDays(f)[0];
        workspace("plan");
        if (next) warn("Sending stopped. "+activities(pending(f).length)+" still need confirmation for "+f.user+".");
        else info("Sent to "+f.user+". Print this family’s weekly plan or move to the next family.");
      },false);
    }
    function nextFamily() {
      var startIndex=rows.indexOf(family)+1;
      return rows.slice(startIndex).concat(rows.slice(0,startIndex)).filter(function (f) {
        return f!==family && !done(f);
      })[0];
    }
    function sent(panel) {
      var message=node(panel,"div","successPanel");
      view.image(message,"echo","echo-cheer");
      node(message,"h4",null,done(family)?"Ready on the family shelf":"Already on the family shelf");
      node(message,"p","muted","Shared activities stay available to play for free. You can manage the shelf in Sona Studio.");
      button(message,"Preview again","secondary",function () { day.turn=0; workspace("review"); });
    }
    // Build a separate document from this family's approved activities only.
    // No login, label, proof, prompt, other roster entries or remote media.
    function printPlan() {
      if (batch || family.uncertain || !activeDays(family).every(approved)) return;
      if (printing) printing.remove();
      printing=node(dialog,"iframe","print");
      printing.title="Weekly practice plan";
      printing.setAttribute("aria-hidden","true");
      printing.tabIndex=-1;
      var page=printing.contentDocument;
      page.title="Sona weekly practice";
      var days=activeDays(family);
      if (days.length>=4) page.body.className="compact";
      node(page.head,"style",null,
        "@page{margin:18mm}body{font:15px/1.45 system-ui,sans-serif;color:#192f40;max-width:720px;margin:auto}"+
        "h1{color:#086d73;font-size:30px;margin:0}h2{font-size:17px;margin:5px 0}p{margin:4px 0}"+
        "article{padding:14px 0;border-top:1px solid #88999b;break-inside:avoid}header{margin-bottom:20px}"+
        "b{color:#086d73;letter-spacing:.05em}footer{font-size:13px;margin-top:18px}"+
        "body{overflow-wrap:anywhere}.compact{font-size:13px;line-height:1.35}.compact h1{font-size:25px}"+
        ".compact h2{font-size:15px;margin:3px 0}.compact article{padding:9px 0}.compact p{margin:3px 0}"+
        ".compact header{margin-bottom:12px}.compact footer{margin-top:10px}");
      var header=node(page.body,"header");
      node(header,"h1",null,"My Sona week");
      node(header,"p",null,"Week of "+dateText(start)+", "+start.getFullYear());
      node(header,"p",null,done(family)?"Open your Sona shelf. Each title appears when its sound and words match your practice settings.":"Approved preview · Some activities have not been sent.");
      var gameNote=view.planNote(family);
      if (gameNote && days.some(function (d) { return d.format!=="book"; })) node(header,"p",null,"Games · "+gameNote);
      days.forEach(function (d) {
        var card=node(page.body,"article");
        node(card,"b",null,"□  "+dateText(d.date)+"   ·   "+formats[d.format]);
        node(card,"h2",null,d.activity.title);
        if (d.format==="world") node(card,"p",null,brief.route(d.activity).map(function (id) { return brief.engineNames[id]; }).join("   →   "));
        if (d.activity.fork) node(card,"p",null,"Story paths • "+d.activity.fork.left+" or "+d.activity.fork.right);
        var wordNote=d.format!=="book" && gameNote;
        var words=d.activity.steps.map(function (s) { return s.word; }).join("  ·  ");
        node(card,"p",null,d.sound+" sound · "+(wordNote?"Story words · ":"")+words);
      });
      node(page.body,"footer",null,"Sona   •   A note for next time ________________________________________");
      try { printing.contentWindow.focus(); printing.contentWindow.print(); }
      catch (e) { warn("Printing is unavailable in this browser. Try a browser that allows printing."); }
      var printButton=dialog.querySelector("#copilotPrint");
      if (printButton) printButton.focus({preventScroll:true});
    }
    startPlanner();
  }
  host.SonaCopilot={open:open,close:close};
})(window);
