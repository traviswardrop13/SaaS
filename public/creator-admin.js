// /leads.html mounts this only after the founder key works. Locking removes
// this subtree, including any screenshot, even if a request finishes later.
window.SonaCreatorAdmin = function (root, key) {
  "use strict";
  var peoplePath = "/api/founders/creators", videosPath = "/api/founders/creator/videos";
  var states = { submitted: "Submitted", approved: "Approved", rejected: "Rejected", paid: "Paid" };

  function node(parent, tag, text, css) {
    var el = document.createElement(tag);
    if (text != null) el.textContent = text;
    if (css) el.className = css;
    parent.appendChild(el);
    return el;
  }
  function button(parent, text, action, css) {
    var b = node(parent, "button", text, css);
    b.type = "button";
    b.onclick = action;
    return b;
  }
  function usd(cents) { return "$" + (cents / 100).toFixed(2); }
  function date(time) { return new Date(time).toLocaleString(); }
  function count(n) { return n.toLocaleString("en-US"); }
  function request(path, data) {
    var headers = { "x-founder-key": key }, opts = { headers: headers, cache: "no-store", redirect: "error" };
    if (data) {
      headers["Content-Type"] = "application/json";
      opts.method = "POST";
      opts.body = JSON.stringify(data);
    }
    return fetch(path, opts).then(function (r) { return r.json(); }).then(function (j) {
      if (!j || !j.ok) throw new Error(j && j.error || "Please refresh and try again.");
      return j;
    });
  }

  root.textContent = "";
  var panel = node(root, "details");
  var summary = node(panel, "summary", "Creators and videos");
  var status = node(panel, "div", "", "muted");
  status.setAttribute("role", "status");
  var box = node(panel, "fieldset"), checkingPayment = false;

  function load(path, data) {
    if (box.disabled) return;
    var dirty = box.querySelectorAll("[data-edited]");
    for (var i = 0; i < dirty.length; i++) {
      if (!data || dirty[i].getAttribute("data-edited") !== data.id) {
        if (!confirm("This refresh will discard unsaved view counts. Continue?")) return;
        break;
      }
    }
    if (data && data.action === "paid") checkingPayment = true;
    box.disabled = true;
    status.textContent = data ? "Saving…" : "Loading…";
    status.className = "muted";
    var save = data ? request(path, data) : Promise.resolve();
    save.then(function () {
      if (!root.contains(panel)) return;
      return Promise.all([request(peoplePath), request(videosPath)]).then(function (results) {
        box.textContent = "";
        render(results[0].creators, results[1]);
        box.disabled = false;
        checkingPayment = false;
        status.textContent = "";
      });
    }).catch(function (err) {
      // A write may have succeeded even when its reply or the new list
      // never arrived. Hide stale amounts and retry only the two reads.
      box.textContent = "";
      summary.textContent = "Creators and videos";
      box.disabled = false;
      status.textContent = (err.message || "Couldn’t connect.") +
        (checkingPayment ? " Refresh to check the payment record. Don’t send money again." : "") + " ";
      status.className = "err";
      button(status, "Refresh", function () { load(); }, "ghost");
      panel.open = true;
      if (root.contains(panel)) status.scrollIntoView({ block: "nearest" });
    });
  }

  function evidence(parent, v) {
    var holder = node(parent, "div");
    var b = button(holder, "View screenshot", function () {
      var pic = holder.querySelector("img");
      if (pic) { pic.remove(); b.textContent = "View screenshot"; return; }
      b.disabled = true;
      b.textContent = "Loading…";
      request(videosPath + "?id=" + encodeURIComponent(v.id) + "&version=" + encodeURIComponent(v.version)).then(function (j) {
        if (!/^data:image\/jpeg;base64,/.test(j.screenshot)) throw new Error();
        var image = node(holder, "img");
        image.alt = "View count screenshot";
        image.src = j.screenshot;
        b.textContent = "Hide screenshot";
        b.disabled = false;
      }).catch(function () {
        b.disabled = false;
        b.textContent = "Retry screenshot";
      });
    }, "ghost");
  }

  function video(parent, v, pay) {
    var row = node(parent, "div", null, "review");
    var heading = node(row, "div", null, "row");
    node(heading, "strong", states[v.status]);
    var amount = node(heading, "span", usd(v.cents), "money");
    var pending = v.status === "submitted";
    var editable = !v.deleted && v.links.length && (pending || v.status === "approved");
    var open = Date.now() < Date.parse(v.closesAt);
    var details = node(row, "div", "", "muted");
    node(row, "div", "Posted " + date(v.posted), "muted");
    if (v.paidAt) node(row, "div", "Paid " + date(v.paidAt), "muted");
    if (editable) {
      node(row, "div", open ? "Update views until " + date(v.closesAt) + "." :
        pending ? "Counting closed. You can lower the counts before approval." : "Counting closed.", "muted");
    }
    var links = node(row, "div", null, "links");
    var inputs = [], paid;
    v.links.forEach(function (l) {
      var cell = node(links, "div");
      if (/^https:\/\/www\.(tiktok|instagram|youtube|facebook)\.com\//.test(l.url)) {
        var link = node(cell, "a", l.platform);
        link.href = l.url;
        link.target = "_blank";
        link.rel = "noopener noreferrer";
      } else {
        node(cell, "span", l.platform);
      }
      if (editable && (pending || open)) {
        var input = node(cell, "input");
        input.setAttribute("aria-label", l.platform + " views");
        input.type = "number";
        input.min = "0";
        if (!open) input.max = l.views;
        input.required = true;
        input.inputMode = "numeric";
        input.value = l.views;
        input.oninput = preview;
        inputs.push(input);
      } else {
        node(cell, "div", count(l.views) + " views", "muted");
      }
    });
    if (pending && v.screenshot) evidence(row, v);
    if (pending && !v.screenshot) node(row, "div", "No screenshot", "muted");
    var actions = node(row, "div", null, "actions");

    // Only a preview while editing. The server owns the recorded amounts.
    function preview() {
      var changed = false, valid = true, total = v.views, cents = v.cents;
      inputs.forEach(function (input, i) {
        if (!input.checkValidity()) valid = false;
        if (Number(input.value) !== v.links[i].views) changed = true;
        total += Number(input.value) - v.links[i].views;
      });
      if (paid) paid.disabled = changed || !valid;
      if (changed || !valid) row.setAttribute("data-edited", v.id);
      else row.removeAttribute("data-edited");
      // Keep the original rate or flat bonus if the deal changes later.
      var terms = v.terms || pay;
      if (changed && !v.bonus) cents = Math.min(terms.capCents, Math.floor(total / terms.viewsPerUnit) * terms.rateCents);
      details.textContent = v.deleted ? "Account deleted" : (valid ? count(total) + " views" : "Enter a whole number for each platform") +
        (v.bonus ? " · First video bonus" : "") + (changed ? " · Unsaved" : "");
      amount.textContent = valid ? usd(cents) : "—";
      return valid;
    }
    function decide(action) {
      var data = { action: action, id: v.id, version: v.version };
      var prompt;
      if (action === "approve" || action === "update") {
        if (!inputs.every(function (input) { return input.reportValidity(); })) return;
        preview();
        data.views = inputs.map(function (input) { return Number(input.value); });
        prompt = (action === "approve" ? "Approve this video from " : "Update views for ") + v.email + "? Amount to pay is " + amount.textContent + ".";
      } else if (action === "reject") {
        prompt = "Reject this video from " + v.email + "?";
      } else {
        prompt = "Have you already paid " + v.email + " " + usd(v.cents) + "? This records the payment and locks the amount. It sends no money.";
      }
      if (confirm(prompt)) load(videosPath, data);
    }
    if (pending) {
      button(actions, "Approve", function () { decide("approve"); });
      button(actions, "Reject", function () { decide("reject"); }, "ghost");
    }
    if (editable && open) button(actions, "Update views", function () { decide("update"); }, "ghost");
    if (v.status === "approved") paid = button(actions, "Mark paid", function () { decide("paid"); });
    preview();
  }

  function render(creators, report) {
    // Retain earlier submissions and payment records even after access ends.
    var groups = Object.create(null), total = 0, waiting = 0;
    function group(email) {
      if (!groups[email]) groups[email] = { email: email, videos: [], owed: 0 };
      return groups[email];
    }
    creators.forEach(function (c) { group(c.email).creator = c; });
    report.videos.forEach(function (v) {
      var g = group(v.email);
      g.videos.push(v);
      if (v.status === "submitted") waiting++;
      if (v.status === "approved") { g.owed += v.cents; total += v.cents; }
    });
    report.tax.forEach(function (t) { group(t.email).tax = t.cents; });
    summary.textContent = "Creators and videos · " + waiting + " to review · " + usd(total) + " owed";
    node(box, "p", "Check each post and its first " + report.pay.days + " days of views. Only approved videos count toward money owed. Send payment yourself, then mark paid.", "muted");
    node(box, "p", "1099 review flags anyone paid over " + usd(report.pay.taxCents) + " in " + report.year + ".", "muted");
    var emails = Object.keys(groups);
    if (!emails.length) node(box, "p", "No creators yet.", "muted");
    emails.forEach(function (email) {
      var g = groups[email], c = g.creator;
      var card = node(box, "div", null, "creator");
      var top = node(card, "div", null, "row");
      var info = node(top, "div");
      node(info, "strong", email);
      if (c) {
        node(info, "div", [c.role, c.platform, c.handle, c.followers + " followers"].join(" · "), "muted");
        node(info, "div", "Joined " + date(c.approvedAt), "muted");
      }
      node(info, "div", usd(g.owed) + " owed", "ok");
      if (g.tax) node(info, "div", "1099 review · " + usd(g.tax) + " paid this year", "bad");
      if (c && !c.removed) {
        button(top, "Remove creator", function () {
          if (confirm("Remove " + email + " from Creator Hub? They lose access. Videos and payment records stay here.")) {
            load(peoplePath, { action: "remove", email: email });
          }
        }, "ghost");
      } else if (c) node(top, "strong", "Removed", "muted");
      if (!g.videos.length) node(card, "p", "No videos yet.", "muted");
      g.videos.forEach(function (v) { video(card, v, report.pay); });
    });
  }
  load();
};
