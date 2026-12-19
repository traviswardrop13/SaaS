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
        if (!confirm("This refresh will discard unsaved changes. Continue?")) return;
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
        status.textContent = data && path === peoplePath && data.action === "approve" &&
          results[0].creators.some(function (c) { return c.email === data.email && !c.removed; })
          ? "Creator access confirmed for " + data.email + "." : "";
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

  function localTime(iso) {
    var d = new Date(iso);
    return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19).replace(/:00$/, "");
  }

  function dateCorrection(row, v, pay, editing) {
    var panel = node(row, "details", null, "correction");
    node(panel, "summary", "Correct posting time");
    var when = node(node(panel, "label", "Posting time (local)"), "input");
    when.type = "datetime-local";
    when.step = "1";
    when.required = true;
    if (v.joinedAt) when.min = localTime(v.joinedAt);
    if (v.submittedAt) when.max = localTime(v.submittedAt);
    when.value = localTime(v.posted);
    var original = when.value;
    var hint = node(panel, "div", "", "muted");
    hint.setAttribute("role", "status");
    var counts = node(panel, "div"), verified = [];
    var actions = node(panel, "div", null, "actions");
    var save = button(actions, "Save posting time", function () {
      if (!when.reportValidity() || !verified.every(function (input) { return input.reportValidity(); })) return;
      var data = { action: "correctDate", id: v.id, version: v.version, posted: posted() };
      var prompt = "Change the posting time for " + v.email + " to " + date(data.posted) +
        "? This recalculates the payout, first video bonus and view cutoff.";
      if (verified.length) {
        data.views = verified.map(function (input) { return Number(input.value); });
        prompt += " You verified " + count(data.views.reduce(function (a, b) { return a + b; }, 0)) + " views before the new cutoff.";
      }
      if (confirm(prompt)) load(videosPath, data);
    });
    button(actions, "Cancel", function () {
      if (when.value !== original) {
        when.value = original;
        update();
      }
      panel.open = false;
    }, "ghost");
    function posted() {
      return when.value === when.min ? v.joinedAt : new Date(when.value).toISOString();
    }
    function update() {
      var changed = when.value !== original;
      editing(changed);
      if (changed) panel.setAttribute("data-edited", v.id);
      else panel.removeAttribute("data-edited");
      verified = [];
      counts.textContent = "";
      hint.textContent = "Save or undo any view edits before changing the posting time.";
      save.disabled = !changed;
      if (!changed || !when.checkValidity()) return;
      var cutoff = Date.parse(posted()) + (v.terms && v.terms.days || pay.days) * 86400000;
      hint.textContent = "New cutoff " + date(cutoff) + ". Saving recalculates the payout.";
      if (v.pending && Date.parse(v.pending.reportedAt) >= cutoff) {
        hint.textContent += " The update arrived after this cutoff. Cancel and reject the update first.";
        save.disabled = true;
      } else if (Date.parse(v.reportedAt || v.submittedAt) >= cutoff) {
        hint.textContent += " Enter only views you verified before this cutoff.";
        v.links.forEach(function (link) {
          var input = node(node(counts, "label", "Eligible " + link.platform + " views"), "input");
          input.type = "number";
          input.inputMode = "numeric";
          input.min = "0";
          input.max = link.views;
          input.required = true;
          verified.push(input);
        });
      }
    }
    when.oninput = update;
    update();
    return when;
  }

  function video(parent, v, pay) {
    var row = node(parent, "div", null, "review");
    var heading = node(row, "div", null, "row");
    var report = v.pending || v;
    node(heading, "strong", v.pending ? "Update to review" : states[v.status]);
    var amount = node(heading, "span", usd(report.cents), "money");
    if (v.pending) {
      node(row, "div", usd(v.cents) + " approved for " + count(v.views) + " views", "ok");
      node(row, "div", v.links.map(function (link) { return link.platform + " " + count(link.views); }).join(" · "), "muted");
      node(row, "div", "Review the new total before paying.", "muted");
    }
    var pending = v.status === "submitted" || !!v.pending;
    var editable = !v.deleted && report.links.length && (pending || v.status === "approved");
    var open = Date.now() < Date.parse(v.closesAt);
    var details = node(row, "div", "", "muted");
    node(row, "div", "Posted " + date(v.posted), "muted");
    if (v.paidAt) node(row, "div", "Paid " + date(v.paidAt), "muted");
    if (editable) {
      node(row, "div", open ? "Update views until " + date(v.closesAt) + "." :
        pending ? "Counting closed. You can lower the counts before approval." : "Counting closed.", "muted");
    }
    var links = node(row, "div", null, "links");
    var inputs = [], paid, correction;
    report.links.forEach(function (l) {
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
      var changed = false, valid = true, total = report.views, cents = report.cents;
      inputs.forEach(function (input, i) {
        if (!input.checkValidity()) valid = false;
        if (Number(input.value) !== report.links[i].views) changed = true;
        total += Number(input.value) - report.links[i].views;
      });
      if (paid) paid.disabled = changed || !valid;
      if (correction) correction.disabled = changed || !valid;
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
        prompt = (action === "approve" ? "Approve this total for " : "Update views for ") + v.email + "? New total is " + amount.textContent + ".";
        if (pending && action === "update") prompt += " This still needs approval.";
      } else if (action === "reject") {
        prompt = v.pending ? "Reject the update from " + v.email + "? The approved " + usd(v.cents) + " stays owed." :
          "Reject this video from " + v.email + "?";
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
    if (v.status === "approved" && !v.pending) {
      if (v.canMarkPaid) {
        paid = button(actions, "Mark paid", function () { decide("paid"); });
      } else {
        node(row, "p", "Wait to pay. This video can still earn more. Refresh the totals after counting closes or the payout reaches its cap.", "muted");
        button(actions, "Refresh totals", function () { load(); }, "ghost");
      }
    }
    if (editable) {
      correction = dateCorrection(row, v, pay, function (editing) {
        inputs.forEach(function (input) { input.disabled = editing; });
        Array.prototype.forEach.call(actions.children, function (b) { b.disabled = editing; });
      });
    }
    preview();
  }

  function approvalForm() {
    var form = node(box, "form", null, "card approval");
    form.setAttribute("aria-label", "Approve a creator");
    form.autocomplete = "off";
    node(form, "strong", "Approve a creator");
    node(form, "p", "Use the Sona email from the Google Form. Approval starts the first video bonus window. Let the creator know when you approve them.", "muted");
    var fields = node(form, "div", null, "row");
    var email = node(node(fields, "label", "Sona email"), "input");
    email.type = "email";
    email.required = true;
    email.maxLength = 120;
    var handle = node(node(fields, "label", "Social handle (optional)"), "input");
    handle.maxLength = 81;
    handle.placeholder = "@handle";
    var check = node(form, "label", null, "approval-check");
    var reviewed = node(check, "input");
    reviewed.type = "checkbox";
    reviewed.required = true;
    check.appendChild(document.createTextNode("I reviewed this Google Form response and confirmed the applicant agreed to the program rules."));
    var submit = node(node(form, "div", null, "actions"), "button", "Approve creator");
    submit.type = "submit";
    submit.disabled = true;
    email.oninput = handle.oninput = function () {
      reviewed.checked = false;
      submit.disabled = true;
    };
    reviewed.onchange = function () { submit.disabled = !reviewed.checked || !email.checkValidity(); };
    form.onsubmit = function (event) {
      event.preventDefault();
      var address = email.value.trim().toLowerCase();
      if (submit.disabled || !reviewed.checked || !confirm("Approve Creator Hub access for " + address + "?")) return;
      load(peoplePath, { action: "approve", email: address, reviewed: true, handle: handle.value.trim() });
    };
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
      if (v.status === "submitted" || v.pending) waiting++;
      if (v.status === "approved") { g.owed += v.cents; total += v.cents; }
    });
    report.tax.forEach(function (t) { group(t.email).tax = t.cents; });
    summary.textContent = "Creators and videos · " + waiting + " to review · " + usd(total) + " owed";
    approvalForm();
    node(box, "p", "Check each post and its first " + report.pay.days + " days of views. Only approved videos count toward money owed. Wait for Mark paid to appear, then send payment yourself and record it here.", "muted");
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
        var description = [c.role, c.platform, c.handle, c.followers && c.followers + " followers"].filter(Boolean).join(" · ");
        if (description) node(info, "div", description, "muted");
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
