/* Creator Hub, shared by the SLP dashboard and the clinicians' app.
   Keep drafts in this view only. No caseload, analytics or local storage. */
(function () {
  "use strict";
  var active;
  var pages = [["start", "Make"], ["hooks", "Hooks"], ["trends", "Trends"], ["videos", "Videos"], ["help", "Help"]];
  var platforms = ["TikTok", "Instagram", "YouTube Shorts", "Facebook"];
  var questions = [
    ["What ages do you work with most?", "For example, ages 3 to 5"],
    ["What’s the #1 question parents ask you?", "What do you hear most often?"],
    ["What sound do you work on the most?", "For example, the R sound"],
    ["Tell us one funny or sweet moment from a session.", "Keep it general. No names."]
  ];
  var parts = [["hook", "Hook", "First 2 seconds"], ["say", "What to say"], ["show", "What to show"], ["ending", "Ending"]];
  var icons = {
    start:"M4 5h16a2 2 0 0 1 2 2v13H2V7a2 2 0 0 1 2-2Zm-2 5h20M8 5l-3 5m10-5-3 5m9-5-3 5",
    hooks:"M3 13V9a5 5 0 0 1 5-5M3 13h7v7H3zM14 13V9a5 5 0 0 1 5-5m-5 9h7v7h-7z",
    trends:"M2 18l7-7 4 4 9-10m-7 0h7v7",
    videos:"M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Zm6 4 6 4-6 4z",
    help:"M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM9 9a3 3 0 1 1 4 2.8c-1 .4-1 1.2-1 2.2m0 3v.1",
    next:"M4 12h16m-6-6 6 6-6 6",
    copy:"M9 9h12v12H9zM5 15H3V3h12v2",
    clock:"M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM12 6v6l4 2",
    check:"M4 12l5 5L20 6",
    message:"M21 14a4 4 0 0 1-4 4H9l-6 4V7a4 4 0 0 1 4-4h10a4 4 0 0 1 4 4z"
  };
  function icon(name) {
    return '<svg class="ui-icon" aria-hidden="true" viewBox="0 0 24 24"><path d="'+icons[name]+'"/></svg>';
  }
  function esc(value) {
    return String(value).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  }
  function money(cents) { return "$" + (cents / 100).toFixed(cents % 100 ? 2 : 0); }
  function number(n) { return n.toLocaleString("en-US"); }
  function pad(n) { return ("0" + n).slice(-2); }
  function localTime(iso) {
    var d = new Date(iso);
    return d.getFullYear()+"-"+pad(d.getMonth()+1)+"-"+pad(d.getDate())+"T"+pad(d.getHours())+":"+pad(d.getMinutes());
  }
  function date(iso) {
    return new Date(iso.length === 10 ? iso+"T12:00:00" : iso).toLocaleDateString("en-US", {month:"short", day:"numeric", year:"numeric"});
  }
  function heading(title, body) {
    return '<header class="ch-heading"><h2>'+title+'</h2>'+(body ? '<p>'+body+'</p>' : '')+'</header>';
  }
  function options(list) {
    return list.map(function (v) {return '<option>'+esc(v)+'</option>';}).join("");
  }
  function field(label, name, values) {
    return '<label>'+label+'<select name="'+name+'" required><option value="">Choose…</option>'+options(values)+'</select></label>';
  }
  function rules() {
    return '<ul class="ch-rules"><li>Show the Sona app in your video.</li>'+
      '<li>Say and show that Sona pays you near the start. Turn on “Paid partnership” or put <b>#ad</b> up front.</li>'+
      '<li>Never show a client’s face or name without their parent’s written permission.</li>'+
      '<li>You’re paid for views, never for your own clients.</li>'+
      '<li>Post on all four platforms if you can. Views add up.</li></ul>';
  }
  function rates(p) {
    return money(p.rateCents)+' per '+number(p.viewsPerUnit)+' views in the first '+p.days+' days, up to '+money(p.capCents)+' per video.';
  }
  function errorBox() { return '<p class="ch-error" role="alert" tabindex="-1" hidden></p>'; }
  function problem(el, message) {
    var p = el.querySelector(".ch-error");
    p.textContent = message;
    p.hidden = !message;
    if (message) p.focus();
  }
  function request(path, body) {
    var opts = {cache:"no-store"};
    if (body) {
      opts.method = "POST";
      opts.headers = {"Content-Type":"application/json"};
      opts.body = JSON.stringify(body);
    }
    return fetch("/api/slp/creator"+path, opts).then(function (r) {
      return r.json().catch(function () {return {};}).then(function (data) {
        if (!r.ok || !data.ok) throw new Error(data.error || "Couldn’t finish that. Please try again.");
        return data;
      });
    }, function () {throw new Error("Check your connection and try again.");});
  }
  function copy(button, line) {
    var label = button.innerHTML;
    function done() {
      button.innerHTML = icon("check")+"Copied";
      window.setTimeout(function () {button.innerHTML = label;button.disabled = false;}, 1500);
    }
    function manual() {
      var box = document.createElement("textarea");
      box.readOnly = true;
      box.value = line;
      box.setAttribute("aria-label", "Select and copy this text");
      button.parentNode.insertAdjacentElement("afterend", box);
      box.focus();
      box.select();
      box.onblur = function () {box.remove();button.disabled = false;};
      try {
        if (document.execCommand("copy")) {box.remove(); done();button.focus();}
      } catch (ignore) { /* Selection stays available for manual copy. */ }
    }
    button.disabled = true;
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(line).then(done, manual);
    else manual();
  }
  // Only an image painted onto a fresh canvas leaves the browser, without
  // location metadata. The server checks the file format and size again.
  function screenshot(file) {
    if (!file) return Promise.resolve(null);
    return new Promise(function (resolve, reject) {
      var bad = new Error("Choose a smaller PNG, JPEG or WebP screenshot.");
      if (!/^image\/(png|jpeg|webp)$/.test(file.type) || file.size > 15000000) {reject(bad);return;}
      var img = new Image(), url = URL.createObjectURL(file);
      img.onerror = function () {URL.revokeObjectURL(url);reject(bad);};
      img.onload = function () {
        URL.revokeObjectURL(url);
        try {
          var canvas = document.createElement("canvas"), scale = Math.min(1, 1600 / Math.max(img.width,img.height));
          canvas.width = Math.max(1,Math.round(img.width*scale));
          canvas.height = Math.max(1,Math.round(img.height*scale));
          var ctx = canvas.getContext("2d");
          ctx.fillStyle = "#fff";ctx.fillRect(0,0,canvas.width,canvas.height);
          ctx.drawImage(img,0,0,canvas.width,canvas.height);
          var jpg = canvas.toDataURL("image/jpeg",0.8);
          if (jpg.length > 500*1024) jpg = canvas.toDataURL("image/jpeg",0.54);
          if (jpg.length > 500*1024 || jpg.indexOf("data:image/jpeg;base64,") !== 0) {reject(bad);return;}
          resolve(jpg);
        } catch (e) {reject(bad);}
      };
      img.src = url;
    });
  }

  function Hub(host, ui, section) {
    var hub = this, data, pay, ledger, timer, offset, current = section, closed = false;
    var root = document.createElement("div");
    var panes = {}, question, answers, script, remaining, editing, checks;
    root.className = "ch-root";
    host.innerHTML = "";
    host.appendChild(root);
    function by(id) {return root.querySelector("#"+id);}
    function now() {return Date.now() + offset;}
    function reset() {
      question = 0;
      answers = ["", "", "", ""];
      script = null;
      checks = [false, false];
      editing = false;
    }
    reset();
    this.host = host;
    this.close = function () {
      closed = true;
      window.clearInterval(timer);
      root.remove();
    };
    this.open = function (name) {
      current = pages.some(function (p) {return p[0] === name;}) ? name : "start";
      if (!panes.start) return;
      pages.forEach(function (p) {
        var id = p[0], link = by("chNav-"+id);
        panes[id].hidden = id !== current;
        if (id === current) link.setAttribute("aria-current", "page");
        else link.removeAttribute("aria-current");
      });
      if (current === "videos" && ledger && !by("chForm")) videos();
      if (current === "hooks" && !by("chHooks")) hooks();
      if (current === "trends" && !panes.trends.firstChild) trends();
      if (current === "help" && !by("chMessage")) help();
      window.scrollTo(0, 0);
    };
    function load() {
      root.innerHTML = '<p class="ch-note" role="status">Opening Creator Hub…</p>';
      request("").then(ready, function (err) {
        if (closed) return;
        root.innerHTML = '<p role="alert">'+esc(err.message)+'</p><button class="btn" id="chReload">Try again</button>';
        by("chReload").onclick = load;
      });
    }
    function ready(result) {
      if (closed) return;
      data = result;
      pay = data.pay;
      offset = Date.parse(data.now) - Date.now();
      root.innerHTML = '<h1>Creator Hub</h1>';
      if (data.removed) {
        root.insertAdjacentHTML("beforeend", heading("Creator access closed", "Questions about your account or a payment?")+messageButton());
        by("chMessage").onclick = function () {ui.message();};
        return;
      }
      if (!data.approved) {apply(); return;}
      root.insertAdjacentHTML("beforeend", '<nav id="chSection" aria-label="Creator Hub">'+pages.map(function (p) {
        return '<a href="#creator/'+p[0]+'" id="chNav-'+p[0]+'">'+icon(p[0])+p[1]+'</a>';
      }).join("")+'</nav>');
      pages.forEach(function (p) {
        var pane = document.createElement("section");
        pane.setAttribute("aria-labelledby", "chNav-"+p[0]);
        panes[p[0]] = pane;
        root.appendChild(pane);
      });
      hub.open(current);
      getLedger();
    }
    function getLedger() {
      panes.start.innerHTML = panes.videos.innerHTML = '<p class="ch-note" role="status">Checking your videos…</p>';
      request("/videos").then(function (result) {
        if (closed) return;
        ledger = result;
        panes.videos.innerHTML = "";
        start();
        if (current === "videos") videos();
      }, function (err) {
        if (closed) return;
        [panes.start, panes.videos].forEach(function (pane) {
          pane.innerHTML = '<p role="alert">'+esc(err.message)+'</p><button class="btn">Try again</button>';
          pane.querySelector("button").onclick = getLedger;
        });
      });
    }

    function apply() {
      var offer = data.firstVideoUsed ?
        '<div class="ch-deal"><b>Earn '+rates(pay)+'</b><p>The first-video offer has already been used.</p></div>' :
        '<div class="ch-deal"><b>Earn '+money(pay.bonusCents)+' for your first video</b>'+
        '<p>Post within '+pay.bonusHours+' hours of joining. Any view count qualifies.</p></div>'+
        '<p class="ch-note">Other videos earn '+rates(pay)+'</p>';
      root.insertAdjacentHTML("beforeend", '<div class="ch-welcome"><div>'+heading("Get paid to post about Sona", "No followers needed. We’ll help you write your script.")+'</div>'+
        '<img src="/assets/crafted/echo-wave.webp" width="88" height="88" alt=""></div>'+offer+
        '<form id="chApply" class="ch-stack" autocomplete="off"><div class="ch-grid">'+
        field("Your role", "role", ["SLP","SLPA","Student","Other"])+field("Main platform", "platform", platforms)+
        '<label>Handle<input name="handle" required placeholder="@yourhandle" autocapitalize="none" spellcheck="false" maxlength="80"></label>'+
        field("Followers", "followers", ["0–999","1K–9,999","10K–99,999","100K+"])+'</div>'+
        '<details><summary>Creator rules</summary>'+rules()+'</details>'+
        '<label class="ch-check"><input type="checkbox" required name="agree">I agree to the creator rules.</label>'+errorBox()+
        '<button class="btn" type="submit">Apply and start now '+icon("next")+'</button>'+
        '<p class="ch-note ch-center">Instant approval.'+(data.firstVideoUsed ? "" : " Your "+pay.bonusHours+" hours start when you apply.")+'</p></form>');
      by("chApply").onsubmit = function (e) {
        e.preventDefault();
        var form = this, f = form.elements, button = form.querySelector("button");
        problem(form, "");
        button.disabled = true;
        button.textContent = "Joining…";
        request("", {role:f.role.value, platform:f.platform.value, handle:f.handle.value.trim(), followers:f.followers.value, agree:f.agree.checked}).then(function (result) {
          if (closed) return;
          current = "start";
          if (location.hash !== "#creator/start") location.hash = "creator/start";
          ready(result);
        }, function (err) {
          button.disabled = false;
          button.textContent = "Apply and start now";
          problem(form, err.message);
        });
      };
    }

    function countdown() {
      var el = by("chCountdown");
      if (!el) return;
      var t = Math.ceil((Date.parse(data.approvedAt)+pay.bonusHours*3600000-now()) / 1000);
      if (t <= 0) {
        window.clearInterval(timer);
        el.parentNode.innerHTML = "The first-video window has closed. You can still earn "+rates(pay);
      } else el.textContent = Math.floor(t/3600)+"h "+pad(Math.floor(t/60)%60)+"m "+pad(t%60)+"s";
    }
    function start() {
      window.clearInterval(timer);
      var first = !ledger.firstVideoUsed && !data.firstVideoUsed && ledger.videos.length === 0;
      panes.start.innerHTML = heading(first ? "Make my first video" : "Make another video",
        script ? "Your 30-second script is ready. Make it sound like you." :
          "Answer a couple of quick questions and we’ll write your "+(first ? "first" : "next")+" script.")+
        (first ? '<div class="ch-bonus">'+icon("clock")+'<b>'+money(pay.bonusCents)+' first-video bonus</b><span id="chCountdown" role="timer" aria-label="Time left to post"></span></div>' : "")+
        '<div id="chMake" class="ch-panel"></div>';
      if (first) {timer = window.setInterval(countdown, 1000);countdown();}
      if (script) showScript();
      else ask();
    }
    function ask() {
      var q = questions[question], last = question === questions.length-1;
      by("chMake").innerHTML = '<form id="chQuestion" class="ch-stack" autocomplete="off">'+
        '<div class="ch-progress">Question '+(question+1)+' of '+questions.length+
        '<div aria-hidden="true">'+questions.map(function (_, i) {return '<i'+(i<=question ? ' class="on"' : '')+'></i>';}).join("")+'</div></div>'+
        '<label for="chAnswer" class="ch-prompt">'+q[0]+'</label>'+
        '<textarea id="chAnswer" maxlength="300" rows="3" placeholder="'+q[1]+'" '+(question ? "" : "required")+'>'+esc(answers[question])+'</textarea>'+
        '<p class="ch-note" id="chPrivacy">No names or private details. Only your answers go to the AI writer.</p>'+errorBox()+
        '<div class="ch-actions">'+(question ? '<button class="ch-link" type="button" id="chQBack">Back</button><button class="btn ghost" type="button" id="chSkip">Skip</button>' : "")+
        '<button class="btn" id="chQNext" type="submit">'+(last ? "Write script" : "Next")+icon("next")+'</button></div></form>';
      var form = by("chQuestion"), input = by("chAnswer");
      input.setAttribute("aria-describedby", "chPrivacy");
      input.oninput = function () {answers[question] = input.value;};
      function step(delta, skip) {
        var answer = skip ? "" : input.value.trim();
        if (delta > 0 && !question && !answer) {problem(form, "Please tell us an age or age range.");input.focus();return;}
        // Catch obvious names before transmission. The route also checks
        // all four answers, including names split across two fields.
        var text = answer.replace(/\b(?:Sona Speech|App Store|Early Elementary|Middle School|High School|Elementary School|Speech Practice)\b/g, "app");
        if (delta > 0 && /\b[A-Z][a-z]+(?:[-'][A-Z][a-z]+)?\s+[A-Z][a-z]+\b/.test(text)) {
          problem(form, "Leave out full names. Try “a child” instead.");
          return;
        }
        answers[question] = answer;
        if (last && delta > 0) {input.value = answer;writeScript(form);return;}
        question += delta;
        ask();
        by("chAnswer").focus();
      }
      if (question) {
        by("chQBack").onclick = function () {step(-1, false);};
        by("chSkip").onclick = function () {step(1, true);};
      }
      form.onsubmit = function (e) {e.preventDefault();step(1, false);};
    }
    function writeScript(form) {
      var button = script ? by("chRetry") : by("chQNext"), label = button.innerHTML;
      function busy(value) {
        Array.prototype.forEach.call(form.querySelectorAll("button,textarea"), function (b) {b.disabled = value;});
        button.innerHTML = value ? "Writing…" : label;
      }
      problem(form, "");
      busy(true);
      request("/script", {answers:answers.slice()}).then(function (result) {
        if (closed || !root.contains(form)) return;
        script = result.script;
        remaining = result.remaining;
        editing = false;
        start();
        if (current === "start") {window.scrollTo(0, 0);by("chScriptTitle").focus();}
      }, function (err) {
        busy(false);
        problem(form, err.message);
      });
    }
    function showScript() {
      var box = by("chMake");
      box.innerHTML = '<div class="ch-between"><h3 id="chScriptTitle" tabindex="-1">Your script</h3>'+
        '<button class="ch-link" id="chEdit">'+(editing ? "Done editing" : "Edit script")+'</button></div>'+
        parts.map(function (p) {
          var id = "chPart-"+p[0], text = esc(script[p[0]]);
          return '<div class="ch-part"><label for="'+id+'">'+p[1]+(p[2] ? '<small>'+p[2]+'</small>' : "")+'</label>'+
            (editing ? '<textarea id="'+id+'" rows="3" data-part="'+p[0]+'">'+text+'</textarea>' : '<p>'+text+'</p>')+'</div>';
        }).join("")+errorBox()+
        '<div class="ch-actions"><button class="btn ghost" id="chRetry" '+(remaining ? "" : "disabled")+'>Try another</button>'+
        '<button class="btn" id="chCopy">'+icon("copy")+'Copy script</button></div>'+
        '<div class="ch-between"><button class="ch-link" id="chRevise">Edit answers</button><span class="ch-note">'+remaining+' scripts left today</span></div>'+
        '<div class="ch-checklist"><h3>Ready to post?</h3>'+
        ['Film it on your phone.', 'Post it with the “Paid partnership” label on.'].map(function (line, i) {
          return '<label class="ch-check"><input type="checkbox" '+(checks[i] ? "checked" : "")+'>'+line+'</label>';
        }).join("")+'<a href="#creator/videos" class="btn ghost">Paste the link here '+icon("next")+'</a></div>';
      Array.prototype.forEach.call(box.querySelectorAll("textarea"), function (el) {
        el.oninput = function () {script[el.getAttribute("data-part")] = el.value;};
      });
      Array.prototype.forEach.call(box.querySelectorAll("input"), function (el, i) {
        el.onchange = function () {checks[i] = el.checked;};
      });
      by("chEdit").onclick = function () {editing = !editing;showScript();by(editing ? "chPart-hook" : "chEdit").focus();};
      by("chRetry").onclick = function () {writeScript(box);};
      by("chCopy").onclick = function () {
        copy(this, parts.map(function (part) {return part[1]+"\n"+script[part[0]];}).join("\n\n"));
      };
      by("chRevise").onclick = function () {question = 0;script = null;start();by("chAnswer").focus();};
    }

    function lines(list, rows) {
      list.innerHTML = rows.map(function (row) {
        return '<div class="ch-line"><div>'+(row.type ? '<span class="ch-category">'+esc(row.type)+'</span>' : "")+
          '<p>'+esc(row.text)+'</p></div><button class="btn ghost" type="button">'+icon("copy")+'Copy</button></div>';
      }).join("");
      Array.prototype.forEach.call(list.querySelectorAll("button"), function (btn, i) {
        btn.onclick = function () {copy(btn, rows[i].text);};
      });
    }
    function hooks() {
      var types = [];
      data.hooks.forEach(function (h) {if (types.indexOf(h.type) < 0) types.push(h.type);});
      panes.hooks.innerHTML = heading("Hooks", "Pick a first line that sounds like you. Say it in the first two seconds.")+
        '<div class="ch-filter"><select id="chType" aria-label="Filter hooks by topic"><option value="">All topics</option>'+options(types)+'</select>'+
        '<span class="ch-note" role="status" id="chCount"></span></div><div class="ch-list" id="chHooks"></div>';
      function filter() {
        var type = by("chType").value, rows = data.hooks.filter(function (h) {return !type || h.type === type;});
        by("chCount").textContent = rows.length+" hooks";
        lines(by("chHooks"), rows);
      }
      by("chType").onchange = filter;
      filter();
    }
    function trends() {
      var card = data.trends;
      panes.trends.innerHTML = heading("Today’s trends", "Video ideas from TikTok, Instagram and X.")+
        (card ? '<div class="ch-panel ch-trends"><div class="ch-between"><b>Latest roundup</b><span class="ch-note">'+esc(date(card.date))+'</span></div>'+
          card.items.map(function (t, i) {
            return '<article><span aria-hidden="true">'+(i+1)+'</span><div><h3>'+esc(t.what)+'</h3><p>'+esc(t.why)+'</p>'+
              '<p><b>Try it</b> '+esc(t.idea)+'</p></div></article>';
          }).join("")+'</div>' :
          '<p class="ch-deal">The first roundup is on its way. <a href="#creator/hooks">Pick a hook</a> while you wait.</p>')+
        '<h3 class="ch-subhead">Ask Grok yourself</h3><p class="ch-note">Copy a prompt into Grok. Leave out all client details.</p><div class="ch-list" id="chPrompts"></div>';
      lines(by("chPrompts"), data.prompts.map(function (t) {return {text:t};}));
    }
    function messageButton() {
      return '<button class="btn" id="chMessage">'+icon("message")+'Message the Sona team</button>';
    }
    function help() {
      var faq = [
        ["How do I get paid?", 'Add your post in <a href="#creator/videos">Videos</a>. The Sona team checks your views and pays you directly. '+
          'Post your first video within '+pay.bonusHours+' hours of joining to earn a flat '+money(pay.bonusCents)+'. A late first video and later videos earn '+rates(pay)],
        ["When?", "We review each video before payment. You can track its status in Videos. Message us for the timing of your payout."],
        ["Do I need followers?", "No. You can start with a brand new account."],
        ["Can I show my clients?", "Only with written permission from their parent. Try filming yourself or a screen recording without any client details."],
        ["What is “Paid partnership”?", "It’s a label that tells viewers you’re being paid. Turn it on when posting, or put #ad up front where everyone can see it."]
      ];
      panes.help.innerHTML = heading("Rules and help")+'<div class="ch-panel">'+rules()+'</div>'+
        '<h3 class="ch-subhead">Common questions</h3>'+faq.map(function (q) {
          return '<details><summary>'+q[0]+'</summary><p>'+q[1]+'</p></details>';
        }).join("")+messageButton();
      by("chMessage").onclick = function () {ui.message();};
    }

    function videos(message) {
      var pending = ledger.videos.some(function (v) {return v.bonus && v.status === "submitted";});
      var bonus = ledger.bonusEarned ? "earned" : pending ? "in review" :
        ledger.videos.length || ledger.firstVideoUsed || data.firstVideoUsed ? "not earned" : "not yet earned";
      panes.videos.innerHTML = heading("My videos and earnings")+
        (message ? '<p role="status" class="ch-deal">'+message+'</p>' : "")+
        '<div class="ch-totals"><p>This month<b>'+money(ledger.monthCents)+'</b></p><p>All time<b>'+money(ledger.allCents)+'</b></p>'+
        '<button id="chRefresh" class="ch-link">Refresh</button></div>'+
        '<p class="ch-note">Approved and paid totals · '+money(pay.bonusCents)+' bonus '+bonus+'</p>'+
        '<p id="chRefreshError" class="ch-error" role="alert"></p>'+
        (ledger.videos.length ? '<button class="btn" id="chNewVideo">Add a video '+icon("next")+'</button><h3 class="ch-subhead">Your videos</h3>' : "")+
        ledger.videos.map(function (video, i) {
          var canEdit = (video.status === "submitted" || video.status === "approved") &&
            (!video.closesAt || Date.parse(video.closesAt) > now());
          var update = video.pending;
          return '<article class="ch-video"><div class="ch-between"><b>'+esc(date(video.posted))+'</b><span class="chip">'+
            esc(video.status.charAt(0).toUpperCase()+video.status.slice(1))+'</span></div>'+
            '<p>'+video.links.map(function (l) {return esc(l.platform);}).join(" · ")+'</p>'+
            '<div class="ch-between"><span>'+number(video.views)+' views</span><b>'+
              (video.status === "submitted" ? "Est. " : "")+money(video.status === "rejected" ? 0 : video.cents)+'</b></div>'+
            (update ? '<div class="ch-update"><b>Update in review</b><p>'+
              update.links.map(function (l) {return esc(l.platform);}).join(" · ")+'</p>'+
              '<div class="ch-between"><span>'+number(update.views)+' views</span><b>Est. '+money(update.cents)+'</b></div>'+
              '<p class="ch-note">Your approved earnings stay in your totals during review.</p></div>' : "")+
            (canEdit ? '<button class="ch-link" data-update="'+i+'">Update views or add links</button>' : "")+'</article>';
        }).join("")+'<form id="chForm" class="ch-panel ch-stack" autocomplete="off"></form>';
      by("chRefresh").onclick = function () {
        var btn = this;
        btn.disabled = true;
        btn.textContent = "Checking…";
        by("chRefreshError").textContent = "";
        request("/videos").then(function (result) {
          if (closed || !root.contains(btn)) return;
          // A draft may have started while the request was in flight.
          if (!by("chCancel").hidden) {btn.textContent = "Refresh";return;}
          var firstUsed = !ledger.firstVideoUsed && !ledger.videos.length && (result.firstVideoUsed || result.videos.length);
          ledger = result;
          if (firstUsed) start();
          videos();
        }, function (err) {
          if (closed || !root.contains(btn)) return;
          btn.disabled = !by("chCancel").hidden;
          btn.textContent = "Refresh";
          by("chRefreshError").textContent = err.message;
        });
      };
      if (by("chNewVideo")) by("chNewVideo").onclick = function () {
        by("chForm").scrollIntoView({block:"start"});
      };
      videoForm();
      Array.prototype.forEach.call(panes.videos.querySelectorAll("[data-update]"), function (btn) {
        btn.onclick = function () {
          if (by("chSave").disabled) return;
          videoForm(ledger.videos[Number(btn.getAttribute("data-update"))]);
          by("chForm").scrollIntoView({block:"start"});
        };
      });
    }

    function videoForm(old) {
      var form = by("chForm");
      var approved = old && old.status === "approved";
      var saveLabel = approved ? "Submit update" : old ? "Save changes" : "Submit video";
      form.innerHTML = '<h3>'+(old ? "Update your video" : "Paste your video link")+'</h3>'+
        '<p class="ch-note">Add up to '+pay.maxLinks+' links for the same video. Views add up across platforms.</p>'+
        (approved ? '<p class="ch-note">We’ll review the new views before payment. Your approved '+money(old.cents)+' stays in your totals.</p>' : "")+
        '<div id="chLinks"></div><button class="ch-link" type="button" id="chAdd">+ Add another platform</button>'+
        '<label>Date and time posted<input type="datetime-local" name="posted" min="'+localTime(data.approvedAt)+'" required '+(old ? "disabled" : "")+'></label>'+
        '<label>Screenshot of views <small>Optional</small><input type="file" name="proof" accept="image/jpeg,image/png,image/webp"></label>'+
        '<p class="ch-note">'+(old && old.screenshot ? "A change in links or views clears the old screenshot. " : "")+
        'Crop out names and faces.</p>'+errorBox()+
        '<div class="ch-actions"><button type="button" id="chCancel" class="btn ghost" hidden>Cancel</button>'+
        '<button type="submit" id="chSave" class="btn">'+saveLabel+'</button></div>';
      var add = by("chAdd"), links = by("chLinks"), fields = form.elements, send = by("chSave");
      function setDirty(value) {
        by("chCancel").hidden = !value;
        by("chRefresh").disabled = value;
        Array.prototype.forEach.call(panes.videos.querySelectorAll("[data-update]"), function (btn) {btn.disabled = value;});
        if (by("chNewVideo")) by("chNewVideo").hidden = !!old;
      }
      function changed() {setDirty(true);}
      form.onchange = form.oninput = changed;
      by("chCancel").onclick = function () {videoForm();};
      setDirty(!!old);
      function addLink(link) {
        var row = document.createElement("div");
        row.className = "ch-link-row";
        row.innerHTML = '<div class="ch-grid"><label>Platform<select name="platform">'+options(platforms)+'</select></label>'+
          '<label>Current views<input type="number" inputmode="numeric" min="0" step="1" placeholder="0" name="views" required></label></div>'+
          '<label>Video link<input type="url" name="url" placeholder="https://…" inputmode="url" autocapitalize="none" spellcheck="false" required></label>';
        var platform = row.querySelector("select"), url = row.querySelector('[name="url"]');
        if (link) {
          platform.value = link.platform;
          platform.disabled = url.readOnly = true;
          url.value = link.url;
          var views = row.querySelector('[name="views"]');
          views.value = link.views;
          if (approved) old.links.forEach(function (original) {
            if (original.url === link.url) views.min = original.views;
          });
        } else if (links.children.length) {
          var used = Array.prototype.map.call(links.querySelectorAll("select"), function (s) {return s.value;});
          platform.value = platforms.filter(function (p) {return used.indexOf(p) === -1;})[0];
          row.insertAdjacentHTML("beforeend", '<button type="button" class="ch-link">Remove link</button>');
          row.querySelector("button").onclick = function () {row.remove();add.hidden = false;add.focus();};
        }
        links.appendChild(row);
        add.hidden = links.children.length >= pay.maxLinks;
      }
      if (old) {
        fields.posted.value = localTime(old.posted);
        (old.pending || old).links.forEach(addLink);
      } else addLink();
      add.onclick = function () {changed();addLink();links.lastChild.querySelector("select").focus();};
      form.onsubmit = function (e) {
        e.preventDefault();
        if (send.disabled) return;
        changed();
        var when = fields.posted.value;
        var body = {
          posted:old ? old.posted : when === localTime(data.approvedAt) ? data.approvedAt : new Date(when).toISOString(),
          links:Array.prototype.map.call(links.children, function (row) {
            return {platform:row.querySelector("select").value, url:row.querySelector('[name="url"]').value.trim(),
              views:Number(row.querySelector('[name="views"]').value)};
          })
        };
        if (old) {body.id = old.id;body.version = old.version;}
        problem(form, "");
        var enabled = form.querySelectorAll("button:enabled, input:enabled, select:enabled");
        function busy(value) {
          Array.prototype.forEach.call(enabled, function (el) {el.disabled = value;});
          send.textContent = value ? "Saving…" : saveLabel;
        }
        busy(true);
        screenshot(fields.proof.files[0]).then(function (jpg) {
          if (closed) return;
          if (jpg) body.screenshot = jpg;
          return request("/videos", body);
        }).then(function (result) {
          if (closed) return;
          if (old) ledger.videos[ledger.videos.indexOf(old)] = result.video;
          else {
            ledger.videos.unshift(result.video);
            reset();
            start();
          }
          videos(result.video.pending ? "Update submitted for review." : old ? "Video updated." : "Video submitted. We’ll check your views.");
          if (current === "videos") window.scrollTo(0, 0);
        }).catch(function (err) {
          busy(false);
          problem(form, err.message);
        });
      };
    }
    load();
  }
  function unmount() {
    if (active) active.close();
    active = null;
  }
  function mount(host, ui, section) {
    if (active && active.host === host) {active.open(section);return;}
    unmount();
    active = new Hub(host, ui, section);
  }
  window.CreatorHub = {mount:mount, unmount:unmount};
})();
