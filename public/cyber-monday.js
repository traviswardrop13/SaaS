// Parent paywall only. Apple owns the price and the entitlement; this
// campaign can label a real offer, but can never create or grant one.
(function () {
  "use strict";
  var startsAt = Date.UTC(2026, 11, 3, 7);
  var endsAt = Date.UTC(2026, 11, 7, 7); // Sunday Dec 6, midnight Mountain.
  var productId = "com.speaksona.app.lifetime";
  function active(plan, now) {
    var product = plan && plan._p;
    return typeof now === "number" && isFinite(now) && now >= startsAt && now < endsAt &&
      !!plan && plan.state === "paid" && plan.kind === "lifetime" && plan.id === productId &&
      !!product && product.identifier === productId && product.currencyCode === "USD" &&
      typeof product.price === "number" && Math.round(product.price * 100) === 2700;
  }
  function pad(n) { return n < 10 ? "0" + n : String(n); }
  function countdown(now) {
    if (typeof now !== "number" || !isFinite(now) || now >= endsAt) return "";
    var seconds = Math.ceil((endsAt - now) / 1000);
    return Math.floor(seconds / 86400) + "d " + pad(Math.floor(seconds / 3600) % 24) + "h " +
      pad(Math.floor(seconds / 60) % 60) + "m " + pad(seconds % 60) + "s";
  }
  window.SonaCyberMonday = {
    startsAt: startsAt, endsAt: endsAt, active: active, countdown: countdown,
    deadline: "Ends Sunday, Dec 6, at 11:59 p.m. Mountain."
  };
})();
