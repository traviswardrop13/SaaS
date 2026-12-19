/* This view is loaded by the browser dashboard only. The server checks the
   session and founder grant again for each page, update and video. */
(function () {
  "use strict";
  var host, ui, esc, data, generation = 0, current, lastHook = "";
  var pages = [
    ["start", "Start here"], ["hooks", "Hooks"], ["formats", "Video formats"],
    ["trends", "Today’s trends"], ["submit", "Submit & earnings"], ["help", "Help"]
  ];
  var labels = ["Set up your account", "Make your first video", "Submit it", "Post 3 times this week"];
  var platforms = {tiktok:"TikTok", instagram:"Instagram", x:"X", youtube:"YouTube"};
  var base = "/api/slp/creator";
  function by(id) { return document.getElementById(id); }
  function money(cents) { return "$" + (cents / 100).toFixed(cents % 100 ? 2 : 0); }
  function number(n) { return n.toLocaleString("en-US"); }
  function link(id, label) { return '<a class="btn ch-next" href="#creator/'+id+'">'+label+' <span aria-hidden="true">→</span></a>'; }
  function request(path, body) {
    var opts = {cache:"no-store"};
    if (body) {
      opts.method = "POST";
      opts.headers = {"Content-Type":"application/json"};
      opts.body = JSON.stringify(body);
    }
    return fetch(base + path, opts).then(function (r) {
      return r.json().then(function (j) {
        if (!r.ok || !j.ok) {
          var issue = new Error(j.error || "Couldn’t save that. Please try again.");
          issue.status = r.status;
          throw issue;
        }
        return j;
      });
    });
  }
  function heading(title, intro) {
    return '<h1 tabindex="-1">'+title+'</h1>' + (intro ? '<p class="ch-intro">'+intro+'</p>' : "");
  }
  function payLine(p) {
    return money(p.rateCents)+" for every "+number(p.viewsPerUnit)+" views, up to "+money(p.capCents)+
      " a video, bonuses at "+p.bonuses.map(function (b) {return b.views/1000+"K";}).join(" and ")+".";
  }
  function start() {
    var steps = [
      ["hooks", "Pick a hook.", "Choose your opening line."],
      ["formats", "Film with our script.", "30 seconds. Just your phone."],
      ["submit", "Post with #ad.", "Then submit your video link."]
    ];
    return '<div class="ch-welcome">'+heading("Your first video in 3 steps")+
      '<img width="78" height="78" src="/assets/crafted/echo-wave.webp" alt=""></div>'+
      '<div class="ch-steps">'+steps.map(function (s, i) {
        return '<a href="#creator/'+s[0]+'"><b class="ch-num">'+(i+1)+'</b><span><strong>'+s[1]+'</strong><small>'+s[2]+'</small></span><span aria-hidden="true">›</span></a>';
      }).join("")+'</div>'+link("hooks","Pick my first hook")+
      '<section class="ch-check"><h2>My checklist <span id="chProgress" aria-live="polite"></span></h2>'+
      labels.map(function (s, i) {
        return '<label><input type="checkbox" data-step="'+i+'" '+(data.checks[i]?"checked":"")+'><span>'+s+'</span></label>';
      }).join("")+'</section><p class="ch-note">'+payLine(data.pay)+'</p>';
  }
  function progress() {
    by("chProgress").textContent = data.checks.filter(Boolean).length+" of "+labels.length;
  }
  function saveStep(i, checked, input) {
    var gen = generation;
    if (input) input.disabled = true;
    request("", {step:i, checked:checked}).then(function () {
      if (gen !== generation || !input) return;
      data.checks[i] = checked;
      input.disabled = false;
      progress();
    }).catch(function () {
      if (gen !== generation) return;
      if (input) {input.disabled = false;input.checked = !checked;}
      ui.notify("Couldn’t save the checkmark. Try again.");
    });
  }
  function copyRow(line) {
    return '<div class="ch-line"><p>'+esc(line)+'</p><button type="button" class="btn ghost" data-copy>Copy</button></div>';
  }
  function hooks() {
    var types = [];
    data.hooks.forEach(function (h) { if (types.indexOf(h.type) < 0) types.push(h.type); });
    return heading("Pick a hook","Say this in the first two seconds. Choose one that sounds like you.")+
      '<div class="ch-filter"><select aria-label="Filter hooks by type" id="chType"><option value="">All hooks ('+data.hooks.length+')</option>'+
      types.map(function (t) {return '<option value="'+esc(t)+'">'+esc(t)+'</option>';}).join("")+
      '</select><a href="#creator/formats">See scripts →</a></div>'+
      '<div class="ch-lines" id="chHooks"></div>'+link("formats","Choose a script");
  }
  function filterHooks() {
    var type = by("chType").value;
    by("chHooks").innerHTML = data.hooks.filter(function (h) {
      return !type || h.type === type;
    }).map(function (h) {return copyRow(h.text);}).join("");
  }
  function formats() {
    return heading("Video formats","Choose one. Read the example aloud or make the script your own.")+
      '<div class="ch-stack">'+data.formats.map(function (f, i) {
        var script = lastHook ? f.script.replace("[Hook]",lastHook) : f.script;
        return '<details'+(i===0?" open":"")+'><summary><span class="ch-num">'+(i+1)+'</span>'+esc(f.title)+'</summary>'+
          '<div class="ch-detail"><p>'+esc(f.what)+'</p><h3>30-second script</h3>'+
          copyRow(script)+'<h3>What to show</h3><p>'+esc(f.show)+'</p><h3>Example</h3>'+copyRow(f.example)+'</div></details>';
      }).join("")+'</div>'+
      '<aside class="ch-note"><h2>Do and don’t</h2>'+
      '<p>Show Sona on your screen. Say “This is a paid ad for Sona Speech” and show #ad from the start.</p>'+
      '<p>Use a demo account. Never show a client’s face or name without a parent’s written permission.</p>'+
      '<p>Never say Sona diagnoses a child or replaces therapy.</p>'+
      '<p>“Built with Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her clinical fellowship.”</p></aside>'+
      link("submit","Submit my video");
  }
  function trends() {
    var card = data.trends;
    return heading("Today’s trends",card ? "Ideas from TikTok, Instagram and X." : "")+
      (card ? '<section class="ch-trends"><h2>'+esc(ui.niceDate(card.date))+' · 3 ideas</h2>'+
        card.items.map(function (t) {
          return '<article><h3>'+esc(t.what)+'</h3><p>'+esc(t.why)+'</p><p><b>Try it</b> '+esc(t.idea)+'</p></article>';
        }).join("")+'</section>' : '<p class="ch-note">While the first roundup is on its way, try a prompt below or <a href="#creator/formats">pick a video format</a>.</p>')+
      '<h2>Ask Grok yourself</h2><p class="ch-intro">Copy a prompt and paste it into Grok. Leave out client details.</p>'+
      '<div class="ch-lines">'+data.prompts.map(copyRow).join("")+'</div>';
  }
  function help() {
    var p = data.pay;
    var faqs = [
      ["How do I get paid?", "Submit a public video link and its views. We check the numbers and arrange payment with you directly. You earn "+money(p.rateCents)+" per full "+number(p.viewsPerUnit)+" views, up to "+money(p.capCents)+". Bonuses stack. "+p.bonuses.map(function(b){return "Add "+money(b.cents)+" at "+number(b.views)+" views.";}).join(" ")],
      ["When will I get paid?", "We count views for the first "+p.days+" days, including posting day. After review, check My earnings for Approved or Paid. Message us for your payment date."],
      ["Do I need followers?", "There’s no minimum follower count. Your video’s views are what count."],
      ["Can I show my clients?", "Film yourself or your demo screen. Never show a client’s face or name without a parent’s written permission. Keep client records and conversations private."],
      ["What does #ad mean?", "It tells parents Sona pays you for the video. Put #ad on screen at the start and in your caption. Say out loud that it’s a paid ad for Sona Speech."]
    ];
    return heading("Help","A few answers before you post.")+
      '<div class="ch-stack">'+faqs.map(function (q, i) {
        return '<details'+(i===0?" open":"")+'><summary>'+esc(q[0])+'</summary><p class="ch-detail">'+esc(q[1])+'</p></details>';
      }).join("")+'</div><button type="button" class="btn ch-next" id="chMessage">Message the Sona team</button>';
  }
  function submit() {
    var p = data.pay;
    return heading("Submit a video")+
      '<div id="chTotals" class="ch-totals" role="status">Loading earnings…</div>'+
      '<form id="chForm"><label>Video link<input name="url" type="url" placeholder="Paste the full link from your browser" required maxlength="2048"></label>'+
      '<label>Platform<select name="platform" required><option value="">Choose a platform</option>'+
      Object.keys(platforms).map(function (k) {return '<option value="'+k+'">'+platforms[k]+'</option>';}).join("")+'</select></label>'+
      '<div class="ch-pair"><label>Date posted<input type="date" name="posted" required></label>'+
      '<label>Current views<input type="number" name="views" inputmode="numeric" required min="0" step="1" placeholder="0"></label></div>'+
      '<label>Screenshot of views <span>(optional)</span><input type="file" name="proof" accept="image/png,image/jpeg,image/webp"></label>'+
      '<p class="ch-hint">Crop to the view count. Leave out names, faces and messages.</p>'+
      '<p class="ch-error" role="alert"></p><button class="btn ch-next" type="submit">Submit video</button></form>'+
      '<p class="ch-hint">We count views for the first '+p.days+' days, including the day you post. You can update the count until approval within that window.</p>'+
      '<section class="ch-history"><h2>My videos</h2><div id="chVideos"></div></section>';
  }
  var videoRead = 0;
  function loadVideos() {
    var gen = generation, read = ++videoRead;
    request("/videos").then(function (j) {
      if (gen !== generation || read !== videoRead) return;
      by("chTotals").innerHTML = '<div>This month<strong>'+money(j.monthCents)+'</strong></div><div>All time<strong>'+money(j.totalCents)+'</strong></div>';
      by("chVideos").innerHTML = j.videos.length ? j.videos.map(function (v, i) {
        return '<article><div><a target="_blank" rel="noopener noreferrer" href="'+esc(v.url)+'">'+esc(platforms[v.platform])+' · '+esc(ui.niceDate(v.posted))+' ↗</a>'+
          '<p>'+number(v.views)+' views · '+esc(v.status.charAt(0).toUpperCase()+v.status.slice(1))+'</p></div>'+
          '<div><strong>'+money(v.cents)+'</strong>'+(v.status==="submitted"?'<small>Estimate</small>':'')+'</div>'+
          (v.status==="submitted"?'<button class="btn ghost" data-update="'+i+'">Update views</button>':'')+'</article>';
      }).join("") : '<p>After you submit, your video and its status will appear here.</p>';
      by("chVideos").querySelectorAll("[data-update]").forEach(function (btn) {
        btn.onclick = function () {
          var v = j.videos[Number(btn.dataset.update)], form = by("chForm");
          form.reset();
          ["url","platform","posted","views"].forEach(function (key) {form.elements[key].value = v[key];});
          form.querySelector(".ch-error").textContent = "";
          form.querySelector("button").textContent = "Update views";
          form.scrollIntoView({block:"center"});
          form.elements.views.focus({preventScroll:true});
          form.elements.views.select();
        };
      });
    }).catch(function () {
      if (gen !== generation || read !== videoRead) return;
      by("chTotals").innerHTML = 'Couldn’t load earnings. <button class="btn ghost">Try again</button>';
      by("chTotals").querySelector("button").onclick = loadVideos;
    });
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
  function sendVideo(e) {
    e.preventDefault();
    var form = by("chForm"), fields = form.elements, btn = form.querySelector("button");
    if (btn.disabled) return;
    btn.disabled = true;
    var gen = generation, caption = btn.textContent;
    var post = {url:fields.url.value.trim(),platform:fields.platform.value,posted:fields.posted.value,views:Number(fields.views.value)};
    btn.textContent = "Sending…";
    form.querySelector(".ch-error").textContent = "";
    screenshot(fields.proof.files[0]).then(function (jpg) {
      if (jpg) post.screenshot = jpg;
      return request("/videos",post);
    }).then(function () {
      if (gen !== generation) return;
      form.reset();btn.disabled = false;btn.textContent = "Submit video";
      ui.notify("Video submitted. We’ll check the views.");
      saveStep(2,true);
      loadVideos();
      by("chVideos").scrollIntoView({block:"center"});
    }).catch(function (error) {
      if (gen !== generation) return;
      btn.disabled = false;btn.textContent = caption;
      form.querySelector(".ch-error").textContent = error.message;
    });
  }
  function render() {
    var views = {start:start,hooks:hooks,formats:formats,trends:trends,submit:submit,help:help};
    host.innerHTML = '<div class="ch-bar"><b>Creator Hub</b><select aria-label="Creator Hub section" id="chSection">'+
      pages.map(function (p) {return '<option value="'+p[0]+'" '+(current===p[0]?"selected":"")+'>'+p[1]+'</option>';}).join("")+
      '</select></div><nav class="ch-tabs" aria-label="Creator Hub">'+pages.map(function (p) {
        return '<a href="#creator/'+p[0]+'"'+(current===p[0]?' aria-current="page"':'')+'>'+p[1]+'</a>';
      }).join("")+'</nav>'+views[current]();
    by("chSection").onchange = function () {location.hash = "creator/"+this.value;};
    if (current === "start") {
      progress();
      host.querySelectorAll("[data-step]").forEach(function (input) {
        input.onchange = function () {saveStep(Number(input.dataset.step),input.checked,input);};
      });
    }
    if (current === "hooks") {by("chType").onchange = filterHooks;filterHooks();}
    if (current === "submit") {by("chForm").onsubmit = sendVideo;loadVideos();}
    if (current === "help") by("chMessage").onclick = function () {
      if (by("chatPanel").hidden) by("chatFab").click();
      else by("chatText").focus();
    };
    host.onclick = function (e) {
      var button = e.target.closest("[data-copy]");
      if (!button) return;
      var text = button.previousElementSibling.textContent, isHook = current === "hooks";
      ui.copy(text,button).then(function (ok) {
        if (ok && isHook) {lastHook = text;ui.notify("Hook copied. It’s ready in Video formats.");}
      });
    };
    host.querySelector("h1").focus({preventScroll:true});
  }
  function close(inside) {
    if (!inside) lastHook = "";
    generation++;
    data = null;
    if (host) {host.textContent = "";host.onclick = null;}
  }
  function open(el, section, helpers) {
    close(true);
    var gen = generation;
    host = el;ui = helpers;esc = ui.esc;
    current = pages.some(function (p) {return p[0] === section;}) ? section : "start";
    host.innerHTML = '<p role="status">Opening Creator Hub…</p>';
    request("").then(function (result) {
      if (gen !== generation) return;
      data = result;
      render();
    }).catch(function (err) {
      if (gen !== generation) return;
      if (err.status === 403) {location.replace("/creators");return;}
      if (err.status === 401) {host.innerHTML = '<a class="btn" href="/slp-login.html">Sign in again</a>';return;}
      host.innerHTML = '<p>Couldn’t open Creator Hub.</p><button class="btn ghost">Try again</button>';
      host.querySelector("button").onclick = function () {open(el,section,helpers);};
    });
  }
  window.SonaCreator = { open:open, close:close };
})();
