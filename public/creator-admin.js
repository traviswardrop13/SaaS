// Mounted only after /leads.html unlocks. Each load owns a fresh DOM subtree,
// so even a late screenshot response cannot repopulate a locked or refreshed page.
window.SonaCreatorAdmin = function (root, key) {
  "use strict";
  var peoplePath = "/api/founders/creators", videosPath = "/api/founders/creator/videos";
  var labels = { tiktok: "TikTok", instagram: "Instagram", youtube: "YouTube", x: "X" };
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
  function panel(name) {
    var details = node(root, "details");
    var title = node(details, "summary", name);
    var status = node(details, "div", "", "muted");
    status.setAttribute("role", "status");
    var box = node(details, "fieldset");
    function run(message, work) {
      if (box.disabled) return;
      box.disabled = true;
      status.textContent = message;
      status.className = "muted";
      work().then(function () {
        box.disabled = false;
        status.textContent = "";
      }).catch(function (err) {
        box.disabled = false;
        status.textContent = err.message || "Couldn't connect. Try again.";
        status.className = "err";
        status.appendChild(document.createTextNode(" "));
        button(status, "Refresh", function () { location.reload(); }, "ghost");
        if (details.open) status.scrollIntoView({ block: "nearest" });
      });
    }
    return { title: title, box: box, run: run };
  }

  root.textContent = "";
  var people = panel("Creator applicants");
  node(people.box, "p", "Enter the email from the application form. Approving sends one sign-in email.", "muted");
  var add = node(people.box, "form", null, "row"), email = node(add, "input");
  email.type = "email";
  email.required = true;
  email.autocomplete = "off";
  email.placeholder = "Applicant email";
  email.setAttribute("aria-label", "Applicant email");
  node(add, "button", "Add applicant").type = "submit";
  var applicants = node(people.box, "div");
  function loadPeople(data) {
    people.run(!data ? "Loading…" : data.action === "add" ? "Adding…" : "Sending sign-in link…", function () {
      return request(peoplePath, data).then(function (j) {
        if (data && data.action === "add") email.value = "";
        applicants.textContent = "";
        var pending = j.applicants.filter(function (a) { return !a.approved; }).length;
        people.title.textContent = "Creator applicants · " + pending + " waiting";
        if (!j.applicants.length) node(applicants, "p", "No applicants yet.", "muted");
        j.applicants.forEach(function (a) {
          var row = node(applicants, "div", null, "review");
          node(row, "strong", a.email, "info");
          if (a.approved) {
            var sent = a.mailStatus === "sent", failed = a.mailStatus === "failed";
            node(row, "span", "Approved · " + (sent ? "Email sent" : failed ? "Email failed" : "Sending…"), failed ? "bad" : "ok");
          }
          if (!a.approved || a.mailStatus === "failed") {
            button(row, a.approved ? "Retry email" : "Approve", function () { loadPeople({ action: "approve", email: a.email }); });
          }
        });
      });
    });
  }
  add.onsubmit = function (e) { e.preventDefault(); loadPeople({ action: "add", email: email.value.trim() }); };
  loadPeople();

  var videos = panel("Submitted videos");
  function evidence(parent, v) {
    var box = node(parent, "div");
    var b = button(box, "View screenshot", function () {
      var pic = box.querySelector("img");
      if (pic) { pic.remove(); b.textContent = "View screenshot"; return; }
      b.disabled = true;
      b.textContent = "Loading…";
      request(videosPath + "?id=" + encodeURIComponent(v.id) + "&version=" + encodeURIComponent(v.version)).then(function (j) {
        if (!/^data:image\/jpeg;base64,/.test(j.screenshot)) throw new Error();
        var image = node(box, "img");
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
  function video(v, pay) {
    var row = node(videos.box, "div", null, "review");
    var info = node(row, "div", null, "info");
    node(info, "strong", v.email);
    var meta = node(info, "div");
    if (/^https:\/\//i.test(v.url)) {
      var link = node(meta, "a", labels[v.platform] || "Video");
      link.href = v.url;
      link.target = "_blank";
      link.rel = "noopener noreferrer";
    }
    node(meta, "span", "· " + v.posted);
    node(meta, "span", "· " + v.views.toLocaleString("en-US") + " views");
    if (v.screenshot) evidence(info, v);
    else node(info, "span", "No screenshot", "muted");
    var actions = node(row, "div", null, "actions");
    node(actions, "span", states[v.status], "muted");
    var amount = node(actions, "span", usd(v.cents), "money");
    function decide(action, count) {
      var data = { action: action, id: v.id, version: v.version };
      if (action === "approve") data.views = count;
      loadVideos(data);
    }
    if (v.status === "submitted") {
      var count = node(node(actions, "label", "Checked views"), "input");
      count.type = "number";
      count.min = "0";
      count.required = true;
      count.inputMode = "numeric";
      count.value = v.views;
      count.oninput = function () {
        if (!count.checkValidity()) { amount.textContent = "—"; return; }
        // Preview only. The server calculates and stores the payout on approval.
        var n = Number(count.value), cents = Math.min(pay.capCents, Math.floor(n / pay.viewsPerUnit) * pay.rateCents);
        pay.bonuses.forEach(function (b) { if (n >= b.views) cents += b.cents; });
        amount.textContent = usd(cents);
      };
      button(actions, "Approve", function () { if (count.reportValidity()) decide("approve", Number(count.value)); });
      button(actions, "Reject", function () { if (confirm("Reject this video from " + v.email + "?")) decide("reject"); }, "ghost");
    } else if (v.status === "approved") {
      button(actions, "Mark paid", function () {
        if (confirm("Have you already paid " + v.email + " " + usd(v.cents) + "? This only records the payment.")) decide("paid");
      });
    }
  }
  function loadVideos(data) {
    videos.run(data ? "Saving…" : "Loading…", function () {
      var result = data ? request(videosPath, data).then(function () { return request(videosPath); }) : request(videosPath);
      return result.then(function (j) {
        videos.box.textContent = "";
        var review = j.videos.filter(function (v) { return v.status === "submitted"; }).length;
        var owed = j.videos.filter(function (v) { return v.status === "approved"; }).length;
        videos.title.textContent = "Submitted videos · " + review + " to review · " + owed + " to pay";
        node(videos.box, "p", "Check the first " + j.pay.days + " days of views before approving. Send payment yourself, then mark paid.", "muted");
        node(videos.box, "strong", "1099 review · " + usd(j.pay.taxCents) + " or more paid in " + j.year);
        if (!j.tax.length) node(videos.box, "p", "No creators have reached that amount yet.", "muted");
        j.tax.forEach(function (t) { node(videos.box, "p", t.email + " · " + usd(t.cents), "ok"); });
        if (!j.videos.length) node(videos.box, "p", "No videos yet.", "muted");
        j.videos.forEach(function (v) { video(v, j.pay); });
      });
    });
  }
  loadVideos();
};
