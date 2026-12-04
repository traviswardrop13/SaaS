// A parent sees this sale only when Apple actually offers its lifetime
// product at the campaign price. A reload never restarts the deadline.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const root = new URL("../public/", import.meta.url);
const source = readFileSync(new URL("cyber-monday.js", root), "utf8");
const context = { window: {} };
vm.runInNewContext(source, context, { filename: "cyber-monday.js" });
const sale = context.window.SonaCyberMonday;
const at = sale.startsAt + 1000;
const lifetime = {
  state: "paid", kind: "lifetime", id: "com.speaksona.app.lifetime",
  price: "$27.00", _p: { identifier: "com.speaksona.app.lifetime", price: 27, currencyCode: "USD" }
};
const change = (fields) => ({ ...lifetime, ...fields });
const product = (fields) => change({ _p: { ...lifetime._p, ...fields } });

assert.equal(sale.active(lifetime, at), true, "the actual discounted lifetime product qualifies");
assert.equal(sale.active(lifetime, sale.startsAt - 1), false, "no sale before its start");
assert.equal(sale.active(lifetime, sale.startsAt), true, "the start is inclusive");
assert.equal(sale.active(lifetime, sale.endsAt - 1), true, "the last second remains eligible");
assert.equal(sale.active(lifetime, sale.endsAt), false, "the absolute deadline ends the sale");
assert.equal(sale.active(lifetime, sale.endsAt + 86400000), false, "a later visit cannot restart it");
assert.equal(sale.active(null, at), false, "an unanswered store shows no promotion");
assert.equal(sale.active(change({ state: "owned" }), at), false, "existing owners see no sale");
assert.equal(sale.active(change({ state: "free" }), at), false, "a trial cannot be a lifetime sale");
assert.equal(sale.active(change({ kind: "monthly" }), at), false, "a subscription cannot qualify");
assert.equal(sale.active(change({ id: "another.product" }), at), false, "the correct product is required");
assert.equal(sale.active(change({ _p: null }), at), false, "a display string alone cannot claim a discount");
assert.equal(sale.active(product({ identifier: "another.product" }), at), false, "the underlying Apple product must agree");
assert.equal(sale.active(product({ price: 59.99 }), at), false, "an old cached full price shows no sale");
assert.equal(sale.active(product({ price: 27.99 }), at), false, "a nearby price does not qualify");
assert.equal(sale.active(product({ currencyCode: "CAD" }), at), false, "another dollar currency does not qualify");
assert.equal(sale.active(product({ price: NaN }), at), false, "an invalid price does not qualify");
assert.equal(sale.active(lifetime, NaN), false, "an invalid clock does not qualify");
assert.equal(sale.countdown(sale.endsAt - (86400 + 3661) * 1000), "1d 01h 01m 01s");
assert.equal(sale.countdown(sale.endsAt - 1), "0d 00h 00m 01s", "a fractional final second never reads zero early");
assert.equal(sale.countdown(sale.endsAt), "", "no expired countdown");
assert.equal(sale.countdown(NaN), "", "no invalid countdown");

const anotherContext = { window: {} };
vm.runInNewContext(source, anotherContext);
assert.equal(anotherContext.window.SonaCyberMonday.endsAt, sale.endsAt, "a new page keeps the same deadline");
console.log("PASS Cyber Monday: 23 price, eligibility, deadline and countdown checks");
